//
//  FloatingNotesPanel.swift
//  boringNotch
//
//  A scratchpad panel that floats above other windows, across Spaces and
//  over full-screen apps, without activating the app until you click it.
//

import AppKit
import SwiftUI

final class FloatingNotesPanel: NSPanel {
    private unowned let manager: FloatingNotesManager

    @MainActor
    init(manager: FloatingNotesManager) {
        self.manager = manager
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 360),
            styleMask: [.titled, .closable, .resizable, .fullSizeContentView, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        isFloatingPanel = true
        appearance = NSAppearance(named: .darkAqua)
        isOpaque = false
        backgroundColor = .clear
        level = .floating
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = false
        isReleasedWhenClosed = false
        isMovableByWindowBackground = true
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        standardWindowButton(.miniaturizeButton)?.isHidden = true
        standardWindowButton(.zoomButton)?.isHidden = true
        minSize = NSSize(width: 360, height: 220)
        setFrameAutosaveName("FloatingNotesPanel")
        if !setFrameUsingName("FloatingNotesPanel") { center() }

        contentView = NSHostingView(rootView: FloatingNotesView(manager: manager))
    }

    /// Grows or shrinks the panel to fit the text, keeping its top edge in place.
    func fit(toContentHeight height: CGFloat) {
        let chrome: CGFloat = 60  // title bar area + footer
        let maxHeight = (screen ?? NSScreen.main)?.visibleFrame.height ?? 800
        let target = min(max(height + chrome, 200), maxHeight * 0.8)
        guard abs(target - frame.height) > 1 else { return }
        var newFrame = frame
        newFrame.origin.y += newFrame.height - target
        newFrame.size.height = target
        setFrame(newFrame, display: true, animate: false)
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    /// Esc hides the notes.
    override func cancelOperation(_ sender: Any?) {
        Task { @MainActor in manager.hide() }
    }

    override func close() {
        Task { @MainActor in manager.hide() }
    }
}
