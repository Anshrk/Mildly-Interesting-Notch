//
//  WindowControl.swift
//  BoringNotchXPCHelper
//
//  Reads and moves the focused window of the frontmost app through the
//  Accessibility API. This lives in the helper because the main app is
//  sandboxed and cannot control other apps' windows.
//

import AppKit
import ApplicationServices

extension BoringNotchXPCHelper {
    @objc func focusedWindowInfo(pid: Int32, with reply: @escaping ([NSNumber]?) -> Void) {
        guard let target = focusedWindow(pid: pid), !isFullScreen(target.window),
              let frame = frame(of: target.window) else {
            reply(nil)
            return
        }
        reply([
            NSNumber(value: frame.origin.x), NSNumber(value: frame.origin.y),
            NSNumber(value: frame.size.width), NSNumber(value: frame.size.height),
            NSNumber(value: target.pid),
            NSNumber(value: Int(bitPattern: CFHash(target.window))),
        ])
    }

    @objc func setFocusedWindowFrame(
        pid: Int32, x: Double, y: Double, width: Double, height: Double,
        with reply: @escaping ([NSNumber]?) -> Void
    ) {
        guard let target = focusedWindow(pid: pid), !isFullScreen(target.window) else {
            reply(nil)
            return
        }

        // Apps with "enhanced user interface" animate AX changes, which makes
        // resizing lag. Turn it off while we work and restore it afterwards.
        let enhancedKey = "AXEnhancedUserInterface" as CFString
        var enhancedValue: CFTypeRef?
        let wasEnhanced = AXUIElementCopyAttributeValue(target.app, enhancedKey, &enhancedValue) == .success
            && (enhancedValue as? Bool) == true
        if wasEnhanced { AXUIElementSetAttributeValue(target.app, enhancedKey, kCFBooleanFalse) }

        var origin = CGPoint(x: x, y: y)
        var size = CGSize(width: width, height: height)
        if let positionValue = AXValueCreate(.cgPoint, &origin), let sizeValue = AXValueCreate(.cgSize, &size) {
            // Position, size, position: resizing can shift the window when it
            // hits a screen edge, so the position is set again afterwards.
            AXUIElementSetAttributeValue(target.window, kAXPositionAttribute as CFString, positionValue)
            AXUIElementSetAttributeValue(target.window, kAXSizeAttribute as CFString, sizeValue)
            AXUIElementSetAttributeValue(target.window, kAXPositionAttribute as CFString, positionValue)
        }

        if wasEnhanced { AXUIElementSetAttributeValue(target.app, enhancedKey, kCFBooleanTrue) }

        guard let result = frame(of: target.window) else {
            reply(nil)
            return
        }
        reply([
            NSNumber(value: result.origin.x), NSNumber(value: result.origin.y),
            NSNumber(value: result.size.width), NSNumber(value: result.size.height),
        ])
    }

    // MARK: - Helpers

    /// The focused window of the app with this process id.
    ///
    /// The caller supplies the pid because this helper has no app run loop:
    /// `NSWorkspace.frontmostApplication` goes stale here, and the system-wide
    /// Accessibility "focused application" query fails with cannotComplete.
    private func focusedWindow(pid: pid_t) -> (app: AXUIElement, window: AXUIElement, pid: pid_t)? {
        guard AXIsProcessTrusted() else { return nil }
        let appElement = AXUIElementCreateApplication(pid)

        var windowValue: CFTypeRef?
        let windowResult = AXUIElementCopyAttributeValue(appElement, kAXFocusedWindowAttribute as CFString, &windowValue)
        guard windowResult == .success, let windowValue, CFGetTypeID(windowValue) == AXUIElementGetTypeID() else {
            return nil
        }
        return (appElement, windowValue as! AXUIElement, pid)
    }

    private func isFullScreen(_ window: AXUIElement) -> Bool {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window, "AXFullScreen" as CFString, &value) == .success else { return false }
        return (value as? Bool) == true
    }

    private func frame(of window: AXUIElement) -> CGRect? {
        var positionValue: CFTypeRef?
        var sizeValue: CFTypeRef?
        var point = CGPoint.zero
        var size = CGSize.zero
        guard AXUIElementCopyAttributeValue(window, kAXPositionAttribute as CFString, &positionValue) == .success,
              AXUIElementCopyAttributeValue(window, kAXSizeAttribute as CFString, &sizeValue) == .success,
              let positionValue, let sizeValue,
              AXValueGetValue(positionValue as! AXValue, .cgPoint, &point),
              AXValueGetValue(sizeValue as! AXValue, .cgSize, &size)
        else { return nil }
        return CGRect(origin: point, size: size)
    }
}
