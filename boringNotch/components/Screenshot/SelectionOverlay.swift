//
//  SelectionOverlay.swift
//  boringNotch
//
//  A dimmed overlay on every screen for choosing what to capture. Drag to
//  select an area; press Space to switch to picking a window; Esc cancels.
//

import AppKit

enum CaptureSelection {
    /// A rectangle in global AppKit coordinates, on one screen.
    case area(rect: CGRect, screen: NSScreen)
    case window(id: CGWindowID)
    case cancelled
}

@MainActor
final class SelectionOverlay {
    struct WindowInfo {
        let id: CGWindowID
        /// Global AppKit coordinates (origin bottom-left of the primary display).
        let frame: CGRect
    }

    fileprivate(set) var windowMode = false
    fileprivate(set) var hoverWindow: WindowInfo?
    fileprivate var allowWindowSwitch = true

    private var panels: [OverlayPanel] = []
    private var windows: [WindowInfo] = []
    private var completion: ((CaptureSelection) -> Void)?
    private var lastActivity = Date()
    private var idleTask: Task<Void, Never>?

    func begin(startInWindowMode: Bool, allowWindowSwitch: Bool, completion: @escaping (CaptureSelection) -> Void) {
        self.completion = completion
        self.windowMode = startInWindowMode
        self.allowWindowSwitch = allowWindowSwitch
        windows = Self.onScreenWindows()
        hoverWindow = windowAt(NSEvent.mouseLocation)

        for screen in NSScreen.screens {
            let panel = OverlayPanel(screen: screen, controller: self)
            panels.append(panel)
            panel.orderFrontRegardless()
        }
        let underMouse = panels.first { $0.frame.contains(NSEvent.mouseLocation) } ?? panels.first
        underMouse?.makeKey()
        refresh()

        // Safety net: the overlay covers every screen, so never leave it up if nothing happens.
        lastActivity = Date()
        idleTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2))
                guard let self else { return }
                if Date().timeIntervalSince(self.lastActivity) > 30 {
                    self.finish(.cancelled)
                    return
                }
            }
        }
    }

    func noteActivity() { lastActivity = Date() }

    func finish(_ selection: CaptureSelection) {
        guard let completion else { return }
        self.completion = nil
        idleTask?.cancel()
        idleTask = nil
        let closing = panels
        panels = []
        closing.forEach { $0.orderOut(nil) }
        // Events already on their way can still reach these windows, so keep them
        // (and this controller) alive for one more turn of the run loop.
        DispatchQueue.main.async { _ = closing; _ = self }
        completion(selection)
    }

    fileprivate func toggleWindowMode() {
        guard allowWindowSwitch else { return }
        windowMode.toggle()
        hoverWindow = windowAt(NSEvent.mouseLocation)
        refresh()
    }

    fileprivate func mouseMoved() {
        noteActivity()
        guard windowMode else { return }
        let found = windowAt(NSEvent.mouseLocation)
        if found?.id != hoverWindow?.id {
            hoverWindow = found
            refresh()
        }
    }

    fileprivate func refresh() {
        panels.forEach { $0.contentView?.needsDisplay = true }
    }

    private func windowAt(_ point: CGPoint) -> WindowInfo? {
        windows.first { $0.frame.contains(point) }
    }

    /// Normal app windows, front to back.
    private static func onScreenWindows() -> [WindowInfo] {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
            as? [[String: Any]] else { return [] }
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        return list.compactMap { entry in
            guard (entry[kCGWindowLayer as String] as? Int) == 0,
                  let id = entry[kCGWindowNumber as String] as? CGWindowID,
                  let boundsDictionary = entry[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: boundsDictionary),
                  bounds.width > 40, bounds.height > 40,
                  (entry[kCGWindowAlpha as String] as? Double ?? 1) > 0.01
            else { return nil }
            let frame = CGRect(x: bounds.minX, y: primaryHeight - bounds.maxY, width: bounds.width, height: bounds.height)
            return WindowInfo(id: id, frame: frame)
        }
    }
}

// MARK: - Panel

private final class OverlayPanel: NSPanel {
    init(screen: NSScreen, controller: SelectionOverlay) {
        super.init(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isFloatingPanel = true
        level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()))
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        isReleasedWhenClosed = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        acceptsMouseMovedEvents = true
        let view = OverlayView(frame: NSRect(origin: .zero, size: screen.frame.size), screen: screen, controller: controller)
        contentView = view
        setFrame(screen.frame, display: false)
        initialFirstResponder = view
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

// MARK: - View

private final class OverlayView: NSView {
    private weak var controller: SelectionOverlay?
    private let screen: NSScreen
    private var dragStart: NSPoint?
    private var dragCurrent: NSPoint?

    init(frame: NSRect, screen: NSScreen, controller: SelectionOverlay) {
        self.screen = screen
        self.controller = controller
        super.init(frame: frame)
        addTrackingArea(NSTrackingArea(
            rect: .zero, options: [.mouseMoved, .activeAlways, .inVisibleRect], owner: self, userInfo: nil
        ))
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func resetCursorRects() { addCursorRect(bounds, cursor: .crosshair) }

    private var selection: NSRect? {
        guard let start = dragStart, let current = dragCurrent else { return nil }
        return NSRect(
            x: min(start.x, current.x), y: min(start.y, current.y),
            width: abs(start.x - current.x), height: abs(start.y - current.y)
        )
    }

    // MARK: Events

    override func mouseMoved(with event: NSEvent) {
        NSCursor.crosshair.set()
        controller?.mouseMoved()
    }

    override func rightMouseDown(with event: NSEvent) {
        controller?.finish(.cancelled)
    }

    override func mouseDown(with event: NSEvent) {
        controller?.noteActivity()
        guard let controller else { return }
        if controller.windowMode {
            if let window = controller.hoverWindow { controller.finish(.window(id: window.id)) }
            return
        }
        dragStart = convert(event.locationInWindow, from: nil)
        dragCurrent = dragStart
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        controller?.noteActivity()
        guard controller?.windowMode == false else { return }
        dragCurrent = convert(event.locationInWindow, from: nil)
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        guard let controller, !controller.windowMode, let rect = selection else { return }
        dragStart = nil
        dragCurrent = nil
        needsDisplay = true
        guard rect.width >= 4, rect.height >= 4 else { return }
        let global = rect.offsetBy(dx: screen.frame.minX, dy: screen.frame.minY)
        controller.finish(.area(rect: global, screen: screen))
    }

    override func keyDown(with event: NSEvent) {
        controller?.noteActivity()
        switch event.keyCode {
        case 53: controller?.finish(.cancelled)  // Esc
        case 49: controller?.toggleWindowMode()  // Space
        default: break
        }
    }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.withAlphaComponent(0.3).setFill()
        bounds.fill()

        var highlight: NSRect?
        let windowMode = controller?.windowMode ?? false
        if windowMode {
            if let window = controller?.hoverWindow {
                let local = window.frame.offsetBy(dx: -screen.frame.minX, dy: -screen.frame.minY)
                if local.intersects(bounds) { highlight = local.intersection(bounds) }
            }
        } else {
            highlight = selection
        }

        if let rect = highlight {
            // Cut a clear hole so the selected area shows through undimmed.
            NSColor.clear.setFill()
            rect.fill(using: .copy)
            if windowMode {
                NSColor.controlAccentColor.withAlphaComponent(0.18).setFill()
                rect.fill()
            }
            NSColor.white.withAlphaComponent(0.9).setStroke()
            let outline = NSBezierPath(rect: rect.insetBy(dx: 0.5, dy: 0.5))
            outline.lineWidth = 1
            outline.stroke()
            drawLabel(for: rect)
        } else {
            drawHint()
        }
    }

    private func drawLabel(for rect: NSRect) {
        let scale = screen.backingScaleFactor
        let text = "\(Int(rect.width * scale)) × \(Int(rect.height * scale))"
        drawPill(text, near: rect)
    }

    private func drawHint() {
        let text = (controller?.windowMode ?? false)
            ? "Click a window · Space for area · Right-click or Esc to cancel"
            : "Drag to select · Space for window · Right-click or Esc to cancel"
        let size = pillSize(text)
        let origin = NSPoint(x: bounds.midX - size.width / 2, y: bounds.maxY - 80)
        drawPillBox(text, at: origin, size: size)
    }

    private func pillAttributes() -> [NSAttributedString.Key: Any] {
        [.font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium), .foregroundColor: NSColor.white]
    }

    private func pillSize(_ text: String) -> NSSize {
        let size = (text as NSString).size(withAttributes: pillAttributes())
        return NSSize(width: size.width + 16, height: size.height + 8)
    }

    private func drawPill(_ text: String, near rect: NSRect) {
        let size = pillSize(text)
        var origin = NSPoint(x: rect.maxX - size.width, y: rect.minY - size.height - 6)
        if origin.y < 4 { origin.y = rect.minY + 6 }  // not enough room below: put it inside
        origin.x = max(4, min(origin.x, bounds.maxX - size.width - 4))
        drawPillBox(text, at: origin, size: size)
    }

    private func drawPillBox(_ text: String, at origin: NSPoint, size: NSSize) {
        let box = NSRect(origin: origin, size: size)
        NSColor.black.withAlphaComponent(0.75).setFill()
        NSBezierPath(roundedRect: box, xRadius: 6, yRadius: 6).fill()
        (text as NSString).draw(at: NSPoint(x: box.minX + 8, y: box.minY + 4), withAttributes: pillAttributes())
    }
}
