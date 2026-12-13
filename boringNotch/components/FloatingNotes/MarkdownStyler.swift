//
//  MarkdownStyler.swift
//  boringNotch
//
//  Live Markdown styling for the notes editor. It only changes attributes
//  (font, color, ...) and never the characters, so the text stays plain
//  Markdown. Markers such as `**` stay visible but dimmed.
//

import AppKit

enum MarkdownStyler {
    struct Config: Equatable {
        var fontSize: CGFloat
        var monospaced: Bool
    }

    // MARK: - Public

    static func baseFont(_ config: Config) -> NSFont {
        config.monospaced
            ? .monospacedSystemFont(ofSize: config.fontSize, weight: .regular)
            : .systemFont(ofSize: config.fontSize)
    }

    static func baseAttributes(_ config: Config) -> [NSAttributedString.Key: Any] {
        [
            .font: baseFont(config),
            .foregroundColor: NSColor.labelColor,
            .paragraphStyle: paragraphStyle,
        ]
    }

    static func apply(to storage: NSTextStorage, config: Config) {
        let text = storage.string as NSString
        let full = NSRange(location: 0, length: text.length)
        storage.beginEditing()
        storage.setAttributes(baseAttributes(config), range: full)

        var inFence = false
        var fenceLanguage = ""
        let codeFont = NSFont.monospacedSystemFont(ofSize: max(config.fontSize - 1, 9), weight: .regular)

        text.enumerateSubstrings(in: full, options: [.byLines, .substringNotRequired]) { _, line, _, _ in
            let content = text.substring(with: line)
            let trimmed = content.trimmingCharacters(in: .whitespaces)

            if trimmed.hasPrefix("```") {
                storage.addAttributes([.font: codeFont, .foregroundColor: dim, .backgroundColor: codeBackground], range: line)
                if inFence {
                    inFence = false
                } else {
                    inFence = true
                    fenceLanguage = trimmed.dropFirst(3).trimmingCharacters(in: .whitespaces).lowercased()
                }
                return
            }

            if inFence {
                storage.addAttributes([.font: codeFont, .backgroundColor: codeBackground], range: line)
                SyntaxHighlighter.highlight(in: storage, line: line, text: text, language: fenceLanguage)
                return
            }

            styleLine(storage, text: text, line: line, content: content, config: config)
        }
        storage.endEditing()
    }

    // MARK: - Block level

    private static func styleLine(
        _ storage: NSTextStorage, text: NSString, line: NSRange, content: String, config: Config
    ) {
        let whole = NSRange(location: 0, length: (content as NSString).length)

        if let m = headingRegex.firstMatch(in: content, range: whole) {
            let level = m.range(at: 1).length
            let scale: [CGFloat] = [1.6, 1.4, 1.2, 1.1, 1.05, 1.0]
            let font = NSFont.systemFont(ofSize: config.fontSize * scale[min(level, 6) - 1], weight: .bold)
            storage.addAttribute(.font, value: font, range: line)
            storage.addAttribute(.foregroundColor, value: dim, range: shifted(m.range(at: 1), by: line))
        } else if quoteRegex.firstMatch(in: content, range: whole) != nil {
            storage.addAttribute(.foregroundColor, value: NSColor.secondaryLabelColor, range: line)
        } else if ruleRegex.firstMatch(in: content, range: whole) != nil {
            storage.addAttribute(.foregroundColor, value: dim, range: line)
        } else if let m = checklistRegex.firstMatch(in: content, range: whole) {
            let box = shifted(m.range(at: 2), by: line)
            let done = (content as NSString).substring(with: m.range(at: 3)).lowercased() == "x"
            storage.addAttributes([
                .foregroundColor: NSColor.controlAccentColor,
                .font: NSFont.monospacedSystemFont(ofSize: config.fontSize, weight: .bold),
            ], range: box)
            if done {
                let rest = NSRange(location: box.upperBound, length: line.upperBound - box.upperBound)
                storage.addAttributes([
                    .foregroundColor: NSColor.secondaryLabelColor,
                    .strikethroughStyle: NSUnderlineStyle.single.rawValue,
                ], range: rest)
            }
        } else if let m = bulletRegex.firstMatch(in: content, range: whole) {
            storage.addAttribute(.foregroundColor, value: NSColor.controlAccentColor, range: shifted(m.range(at: 1), by: line))
        }

        styleInline(storage, content: content, line: line)
    }

    // MARK: - Inline

    private static func styleInline(_ storage: NSTextStorage, content: String, line: NSRange) {
        let whole = NSRange(location: 0, length: (content as NSString).length)

        for m in boldRegex.matches(in: content, range: whole) {
            addTrait(.boldFontMask, to: storage, range: shifted(m.range, by: line))
            dimMarkers(storage, outer: shifted(m.range, by: line), inner: shifted(m.range(at: 2), by: line))
        }
        for m in italicRegex.matches(in: content, range: whole) {
            addTrait(.italicFontMask, to: storage, range: shifted(m.range, by: line))
            dimMarkers(storage, outer: shifted(m.range, by: line), inner: shifted(m.range(at: 2), by: line))
        }
        for m in strikeRegex.matches(in: content, range: whole) {
            let r = shifted(m.range, by: line)
            storage.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: r)
            dimMarkers(storage, outer: r, inner: shifted(m.range(at: 1), by: line))
        }
        for m in linkRegex.matches(in: content, range: whole) {
            storage.addAttributes([
                .foregroundColor: NSColor.controlAccentColor,
                .underlineStyle: NSUnderlineStyle.single.rawValue,
            ], range: shifted(m.range(at: 1), by: line))
            storage.addAttribute(.foregroundColor, value: dim, range: shifted(m.range(at: 2), by: line))
        }
        for m in codeRegex.matches(in: content, range: whole) {
            let r = shifted(m.range, by: line)
            let size = (storage.attribute(.font, at: r.location, effectiveRange: nil) as? NSFont)?.pointSize ?? 13
            storage.addAttributes([
                .font: NSFont.monospacedSystemFont(ofSize: size, weight: .regular),
                .backgroundColor: codeBackground,
            ], range: r)
            dimMarkers(storage, outer: r, inner: shifted(m.range(at: 1), by: line))
        }
    }

    // MARK: - Helpers

    private static func shifted(_ range: NSRange, by line: NSRange) -> NSRange {
        NSRange(location: range.location + line.location, length: range.length)
    }

    /// Dims the characters of `outer` that are not part of `inner`.
    private static func dimMarkers(_ storage: NSTextStorage, outer: NSRange, inner: NSRange) {
        let head = NSRange(location: outer.location, length: inner.location - outer.location)
        let tail = NSRange(location: inner.upperBound, length: outer.upperBound - inner.upperBound)
        if head.length > 0 { storage.addAttribute(.foregroundColor, value: dim, range: head) }
        if tail.length > 0 { storage.addAttribute(.foregroundColor, value: dim, range: tail) }
    }

    private static func addTrait(_ trait: NSFontTraitMask, to storage: NSTextStorage, range: NSRange) {
        storage.enumerateAttribute(.font, in: range) { value, sub, _ in
            guard let font = value as? NSFont else { return }
            storage.addAttribute(.font, value: NSFontManager.shared.convert(font, toHaveTrait: trait), range: sub)
        }
    }

    private static let dim = NSColor.tertiaryLabelColor
    private static let codeBackground = NSColor.labelColor.withAlphaComponent(0.08)

    private static let paragraphStyle: NSParagraphStyle = {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 2
        style.paragraphSpacing = 2
        return style
    }()

    private static func regex(_ pattern: String) -> NSRegularExpression {
        // Patterns are constants, so a failure here is a programmer error.
        try! NSRegularExpression(pattern: pattern)
    }

    private static let headingRegex = regex(#"^(#{1,6})\s"#)
    private static let quoteRegex = regex(#"^\s*>"#)
    private static let ruleRegex = regex(#"^\s*(-{3,}|\*{3,}|_{3,})\s*$"#)
    private static let checklistRegex = regex(checklistPattern)
    private static let bulletRegex = regex(#"^\s*([-*+]|\d+\.)\s"#)
    private static let boldRegex = regex(#"(\*\*|__)(?=\S)(.+?)(?<=\S)\1"#)
    private static let italicRegex = regex(#"(?<![\*\w])(\*|_)(?=\S)([^*_\n]+?)(?<=\S)\1(?![\*\w])"#)
    private static let strikeRegex = regex(#"~~(?=\S)(.+?)(?<=\S)~~"#)
    private static let linkRegex = regex(#"\[([^\]\n]+)\]\(([^)\n]+)\)"#)
    private static let codeRegex = regex(#"`([^`\n]+)`"#)
}

// MARK: - Checklist pattern

extension MarkdownStyler {
    /// `- [ ] task` / `- [x] task`. Group 2 is the `[ ]` box, group 3 its state.
    static let checklistPattern = #"^(\s*[-*+]\s)(\[( |x|X)\])(?=\s|$)"#
}
