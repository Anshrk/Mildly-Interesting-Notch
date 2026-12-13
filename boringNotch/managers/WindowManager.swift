//
//  WindowManager.swift
//  boringNotch
//
//  Rectangle-style window snapping. The main app is sandboxed, so the actual
//  window reads and moves happen in the XPC helper (see WindowControl.swift
//  in BoringNotchXPCHelper). This class works out where the window should go.
//
//  Coordinates: AppKit uses y-up with the origin at the bottom-left of the
//  primary display. Accessibility (AX) uses y-down from its top-left. Frames
//  from and to the helper are AX frames; all layout here is done in AppKit space.
//

import AppKit
import Defaults
import KeyboardShortcuts

@MainActor
final class WindowManager {
    static let shared = WindowManager()

    private var registered = false
    private var warnedAboutAccessibility = false

    /// Frame (AX space) a window had before we first moved it, so Restore can put it back.
    private var originalFrames: [String: CGRect] = [:]
    /// Frame (AX space) we last set, to tell our own result from a manual move.
    private var lastApplied: [String: CGRect] = [:]
    private var keyOrder: [String] = []

    private init() {}

    // MARK: - Setup

    /// Registers the hotkeys once, then turns them on or off to match the setting.
    func start() {
        if !registered {
            registered = true
            for action in WindowAction.allCases {
                KeyboardShortcuts.onKeyDown(for: action.shortcutName) { [weak self] in
                    self?.perform(action)
                }
            }
        }
        applyEnabledState()
    }

    /// While disabled the hotkeys are released, so other apps can use those key combinations.
    func applyEnabledState() {
        guard registered else { return }
        if Defaults[.windowManagementEnabled] {
            KeyboardShortcuts.enable(WindowAction.allShortcutNames)
        } else {
            KeyboardShortcuts.disable(WindowAction.allShortcutNames)
        }
    }

    func resetShortcuts() {
        KeyboardShortcuts.reset(WindowAction.allShortcutNames)
    }

    func perform(_ action: WindowAction) {
        guard Defaults[.windowManagementEnabled] else { return }
        Task { await run(action) }
    }

    // MARK: - Running an action

    private func run(_ action: WindowAction) async {
        // The notch and the notes panel never take focus, so this is the app you were using.
        guard let frontPID = NSWorkspace.shared.frontmostApplication?.processIdentifier,
              let info = await XPCHelperClient.shared.focusedWindowInfo(pid: frontPID) else {
            await handleNoWindow()
            return
        }
        // Check the app that owns the window we are about to move.
        if let bundleID = NSRunningApplication(processIdentifier: info.pid)?.bundleIdentifier,
           Defaults[.windowIgnoredApps].contains(bundleID) {
            return
        }

        let key = "\(info.pid)-\(info.windowHash)"
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        let current = Self.appKitRect(fromAX: info.frame, primaryHeight: primaryHeight)
        let screens = NSScreen.screens
        guard let screen = Self.screen(for: current, in: screens) else { return }
        let gap = CGFloat(Defaults[.windowGap])

        // Restore puts the window back exactly where it was before we moved it.
        if action == .restore {
            guard let original = originalFrames[key] else {
                NSSound.beep()
                return
            }
            if let result = await XPCHelperClient.shared.setFocusedWindowFrame(pid: info.pid, original) {
                lastApplied[key] = result
            }
            originalFrames[key] = nil
            lastApplied[key] = nil
            return
        }

        var visible = screen.visibleFrame
        let target: CGRect
        switch action {
        case .leftHalf, .rightHalf:
            target = cycledRect(for: action, current: current, visible: visible, gap: gap)
        case .almostMaximize:
            target = visible.insetBy(dx: visible.width * 0.05, dy: visible.height * 0.05).integral
        case .maximizeHeight:
            target = CGRect(x: current.minX, y: visible.minY + gap, width: current.width, height: visible.height - 2 * gap).integral
        case .center:
            let size = CGSize(width: min(current.width, visible.width), height: min(current.height, visible.height))
            target = CGRect(
                x: visible.midX - size.width / 2, y: visible.midY - size.height / 2,
                width: size.width, height: size.height
            ).integral
        case .larger, .smaller:
            let step: CGFloat = action == .larger ? 15 : -15
            var resized = current.insetBy(dx: -step, dy: -step)
            resized.size.width = min(max(resized.width, 150), visible.width)
            resized.size.height = min(max(resized.height, 100), visible.height)
            target = resized.integral
        case .nextDisplay, .previousDisplay:
            guard screens.count > 1, let index = screens.firstIndex(of: screen) else {
                NSSound.beep()
                return
            }
            let offset = action == .nextDisplay ? 1 : screens.count - 1
            let destination = screens[(index + offset) % screens.count]
            target = Self.move(current, from: visible, to: destination.visibleFrame)
            visible = destination.visibleFrame
        default:
            guard let tile = action.tile else { return }
            target = tile.rect(in: visible, gap: gap)
        }

        // Remember the original frame, unless the window is just where our last move left it.
        if let applied = lastApplied[key], Self.approximatelyEqual(applied, info.frame), originalFrames[key] != nil {
            // Chained snaps keep the first original.
        } else {
            remember(key: key, original: info.frame)
        }

        guard var result = await XPCHelperClient.shared.setFocusedWindowFrame(pid: info.pid, 
            Self.axRect(fromAppKit: target, primaryHeight: primaryHeight)
        ) else {
            return
        }

        // A window with a minimum size can end up bigger than the target and
        // hang off the screen, so nudge it back inside.
        let placed = Self.appKitRect(fromAX: result, primaryHeight: primaryHeight)
        let fixed = Self.clamp(placed, into: visible)
        if fixed != placed,
           let adjusted = await XPCHelperClient.shared.setFocusedWindowFrame(pid: info.pid, 
               Self.axRect(fromAppKit: fixed, primaryHeight: primaryHeight)
           ) {
            result = adjusted
        }
        lastApplied[key] = result
    }

    /// Left/right half: pressing again steps through half, two thirds and one third.
    private func cycledRect(for action: WindowAction, current: CGRect, visible: CGRect, gap: CGFloat) -> CGRect {
        guard let tiles = action.cycle else { return action.tile!.rect(in: visible, gap: gap) }
        let rects = tiles.map { $0.rect(in: visible, gap: gap) }
        guard Defaults[.windowCycleSizes],
              let index = rects.firstIndex(where: { Self.approximatelyEqual($0, current) })
        else { return rects[0] }
        return rects[(index + 1) % rects.count]
    }

    private func remember(key: String, original: CGRect) {
        originalFrames[key] = original
        keyOrder.removeAll { $0 == key }
        keyOrder.append(key)
        // Keep the memory bounded: forget the oldest windows.
        while keyOrder.count > 50 {
            let oldest = keyOrder.removeFirst()
            originalFrames[oldest] = nil
            lastApplied[oldest] = nil
        }
    }

    private func handleNoWindow() async {
        if await XPCHelperClient.shared.isAccessibilityAuthorized() {
            NSSound.beep()  // No window, or it is full screen.
            return
        }
        guard !warnedAboutAccessibility else {
            NSSound.beep()
            return
        }
        warnedAboutAccessibility = true
        let alert = NSAlert()
        alert.messageText = "Window management needs Accessibility access"
        alert.informativeText = "Open Settings → Windows and grant access, then try the shortcut again."
        alert.addButton(withTitle: "Open Settings")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn {
            SettingsWindowController.shared.showWindow()
        }
    }

    // MARK: - Geometry helpers

    private static func appKitRect(fromAX rect: CGRect, primaryHeight: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: primaryHeight - rect.maxY, width: rect.width, height: rect.height)
    }

    private static func axRect(fromAppKit rect: CGRect, primaryHeight: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: primaryHeight - rect.maxY, width: rect.width, height: rect.height)
    }

    /// The screen the window mostly sits on.
    private static func screen(for rect: CGRect, in screens: [NSScreen]) -> NSScreen? {
        let best = screens.max { a, b in
            a.frame.intersection(rect).area < b.frame.intersection(rect).area
        }
        if let best, best.frame.intersection(rect).area > 0 { return best }
        return NSScreen.main ?? screens.first
    }

    /// Same relative position and size on another display.
    private static func move(_ rect: CGRect, from source: CGRect, to destination: CGRect) -> CGRect {
        let relX = (rect.minX - source.minX) / source.width
        let relY = (rect.minY - source.minY) / source.height
        let relW = rect.width / source.width
        let relH = rect.height / source.height
        return CGRect(
            x: destination.minX + relX * destination.width,
            y: destination.minY + relY * destination.height,
            width: min(relW * destination.width, destination.width),
            height: min(relH * destination.height, destination.height)
        ).integral
    }

    private static func clamp(_ rect: CGRect, into bounds: CGRect) -> CGRect {
        var result = rect
        if result.maxX > bounds.maxX { result.origin.x = bounds.maxX - result.width }
        if result.maxY > bounds.maxY { result.origin.y = bounds.maxY - result.height }
        if result.minX < bounds.minX { result.origin.x = bounds.minX }
        if result.minY < bounds.minY { result.origin.y = bounds.minY }
        return result
    }

    private static func approximatelyEqual(_ a: CGRect, _ b: CGRect, tolerance: CGFloat = 3) -> Bool {
        abs(a.minX - b.minX) <= tolerance && abs(a.minY - b.minY) <= tolerance
            && abs(a.width - b.width) <= tolerance && abs(a.height - b.height) <= tolerance
    }
}

private extension CGRect {
    var area: CGFloat { isNull ? 0 : width * height }
}
