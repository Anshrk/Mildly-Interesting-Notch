//
//  MarkdownEditor.swift
//  boringNotch
//
//  An NSTextView-based editor that styles Markdown as you type, toggles
//  checklist boxes on click and continues lists when you press Return.
//

import AppKit
import SwiftUI

struct MarkdownEditor: NSViewRepresentable {
    @Binding var text: String
    var config: MarkdownStyler.Config
    /// Called with the height the text needs, for the "auto-size" option.
    var onContentHeight: ((CGFloat) -> Void)?

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        // TextKit 1 on purpose: the styler and the height measurement use NSLayoutManager.
        let storage = NSTextStorage()
        let layoutManager = NSLayoutManager()
        storage.addLayoutManager(layoutManager)
        let container = NSTextContainer(size: NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude))
        container.widthTracksTextView = true
        layoutManager.addTextContainer(container)

        let textView = NoteTextView(frame: .zero, textContainer: container)
        textView.minSize = .zero
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.drawsBackground = false
        textView.isRichText = true  // required for per-range styling; paste is forced to plain text
        textView.importsGraphics = false
        textView.allowsUndo = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.textContainerInset = NSSize(width: 4, height: 8)
        textView.delegate = context.coordinator

        let scroll = NSScrollView()
        scroll.documentView = textView
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false

        context.coordinator.textView = textView
        textView.string = text
        context.coordinator.restyle()
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let textView = context.coordinator.textView else { return }
        var needsRestyle = false
        if textView.string != text {
            context.coordinator.isUpdating = true
            textView.string = text
            context.coordinator.isUpdating = false
            needsRestyle = true
        }
        if context.coordinator.appliedConfig != config { needsRestyle = true }
        if needsRestyle { context.coordinator.restyle() }
    }

    // MARK: - Coordinator

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: MarkdownEditor
        weak var textView: NoteTextView?
        var isUpdating = false
        var appliedConfig: MarkdownStyler.Config?

        init(_ parent: MarkdownEditor) { self.parent = parent }

        func textDidChange(_ notification: Notification) {
            guard !isUpdating, let textView else { return }
            parent.text = textView.string
            if !textView.hasMarkedText() { restyle() }
        }

        func restyle() {
            guard let textView, let storage = textView.textStorage else { return }
            let config = parent.config
            MarkdownStyler.apply(to: storage, config: config)
            textView.typingAttributes = MarkdownStyler.baseAttributes(config)
            appliedConfig = config
            reportHeight()
        }

        private func reportHeight() {
            guard let textView, let layout = textView.layoutManager,
                  let container = textView.textContainer, let report = parent.onContentHeight
            else { return }
            layout.ensureLayout(for: container)
            let height = layout.usedRect(for: container).height + textView.textContainerInset.height * 2
            DispatchQueue.main.async { report(height) }
        }

        /// Return on a list or checklist line starts the next item; Return on an empty item ends the list.
        func textView(_ textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            guard selector == #selector(NSResponder.insertNewline(_:)) else { return false }
            let ns = textView.string as NSString
            let caret = textView.selectedRange()
            guard caret.length == 0 else { return false }

            let lineRange = ns.lineRange(for: NSRange(location: caret.location, length: 0))
            var contentRange = lineRange
            while contentRange.length > 0,
                  ns.character(at: contentRange.upperBound - 1) == 10 || ns.character(at: contentRange.upperBound - 1) == 13 {
                contentRange.length -= 1
            }
            guard caret.location == contentRange.upperBound else { return false }

            let line = ns.substring(with: contentRange)
            guard let m = Self.listRegex.firstMatch(in: line, range: NSRange(location: 0, length: (line as NSString).length))
            else { return false }
            let l = line as NSString
            let indent = l.substring(with: m.range(at: 1))
            let marker = l.substring(with: m.range(at: 2))
            let rest = l.substring(with: m.range(at: 3))

            if rest.trimmingCharacters(in: .whitespaces).isEmpty {
                textView.insertText("", replacementRange: contentRange)
                return true
            }

            let next: String
            if marker.contains("[") {
                next = indent + marker.prefix(2) + "[ ] "
            } else if let number = Int(marker.trimmingCharacters(in: CharacterSet(charactersIn: ". "))) {
                next = indent + "\(number + 1). "
            } else {
                next = indent + marker
            }
            textView.insertText("\n" + next, replacementRange: caret)
            return true
        }

        /// 1 = indent, 2 = marker (`- `, `- [ ] `, `1. `), 3 = the item text.
        private static let listRegex = try! NSRegularExpression(
            pattern: #"^(\s*)([-*+]\s\[[ xX]\]\s|[-*+]\s|\d+\.\s)(.*)$"#
        )
    }
}

// MARK: - Text view

final class NoteTextView: NSTextView {
    /// Clicking a `[ ]` / `[x]` box toggles it.
    override func mouseDown(with event: NSEvent) {
        if toggleCheckbox(at: event) { return }
        super.mouseDown(with: event)
    }

    private func toggleCheckbox(at event: NSEvent) -> Bool {
        guard let layout = layoutManager, let container = textContainer else { return false }
        var point = convert(event.locationInWindow, from: nil)
        point.x -= textContainerOrigin.x
        point.y -= textContainerOrigin.y
        // Ignore clicks below the last line, which would otherwise map to the last character.
        let used = layout.usedRect(for: container)
        guard point.y >= 0, point.y <= used.maxY, point.x >= 0 else { return false }

        let index = layout.characterIndex(for: point, in: container, fractionOfDistanceBetweenInsertionPoints: nil)
        let ns = string as NSString
        guard index < ns.length else { return false }

        let lineRange = ns.lineRange(for: NSRange(location: index, length: 0))
        let line = ns.substring(with: lineRange)
        guard let m = try? NSRegularExpression(pattern: MarkdownStyler.checklistPattern)
            .firstMatch(in: line, range: NSRange(location: 0, length: (line as NSString).length))
        else { return false }

        let box = NSRange(location: m.range(at: 2).location + lineRange.location, length: m.range(at: 2).length)
        guard NSLocationInRange(index, box) else { return false }

        let stateRange = NSRange(location: box.location + 1, length: 1)
        let isDone = ns.substring(with: stateRange).lowercased() == "x"
        let replacement = isDone ? " " : "x"
        if shouldChangeText(in: stateRange, replacementString: replacement) {
            replaceCharacters(in: stateRange, with: replacement)
            didChangeText()
        }
        return true
    }

    /// Keeps pasted content as plain Markdown text.
    override func paste(_ sender: Any?) { pasteAsPlainText(sender) }
}
