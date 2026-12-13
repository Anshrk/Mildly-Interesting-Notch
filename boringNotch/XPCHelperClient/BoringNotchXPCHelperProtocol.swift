//
//  BoringNotchXPCHelperProtocol.swift
//  BoringNotchXPCHelper
//
//  Created by Alexander on 2025-11-16.
//

import Foundation

/// One running process, as measured by the helper. Sent over XPC as JSON.
struct ProcessSample: Codable {
    var pid: Int32
    var ppid: Int32
    var uid: UInt32
    var name: String
    /// Memory footprint in bytes, like Activity Monitor's Memory column.
    var footprint: UInt64
    /// Total CPU time used so far. Callers subtract two samples to get a rate.
    var cpuNanoseconds: UInt64
}

/// An app-owned audio process, as Core Audio reports it.
struct AudioProcessInfo: Codable {
    var pid: Int32
    var bundleID: String
    /// The app macOS holds responsible for this process (the same grouping Activity Monitor uses).
    /// For example Safari for its shared WebKit audio process. Equals `pid` for ordinary apps.
    var responsiblePID: Int32
    /// True while it is playing sound.
    var outputting: Bool
}

/// An app whose volume the helper is currently changing.
struct MixerSession: Codable {
    var key: String  // the app's bundle identifier
    var gain: Float
    /// The tap received no audio from an app that was playing, so it was removed and the app plays normally.
    var failed: Bool
}

struct MixerSnapshot: Codable {
    var processes: [AudioProcessInfo]
    var sessions: [MixerSession]
}

/// The protocol that this service will vend as its API. This protocol will also need to be visible to the process hosting the service.
@objc protocol BoringNotchXPCHelperProtocol {
    func isAccessibilityAuthorized(with reply: @escaping (Bool) -> Void)
    func requestAccessibilityAuthorization()
    func ensureAccessibilityAuthorization(_ promptIfNeeded: Bool, with reply: @escaping (Bool) -> Void)
    // Keyboard backlight / CoreBrightness access (performed by the helper)
    func isKeyboardBrightnessAvailable(with reply: @escaping (Bool) -> Void)
    func currentKeyboardBrightness(with reply: @escaping (NSNumber?) -> Void)
    func setKeyboardBrightness(_ value: Float, with reply: @escaping (Bool) -> Void)
    // Screen brightness access (performed by the helper)
    func isScreenBrightnessAvailable(with reply: @escaping (Bool) -> Void)
    func currentScreenBrightness(with reply: @escaping (NSNumber?) -> Void)
    func setScreenBrightness(_ value: Float, with reply: @escaping (Bool) -> Void)
    // Clipboard history: press ⌘V in the frontmost app (needs Accessibility)
    func postPasteKeystroke(with reply: @escaping (Bool) -> Void)
    // Window management (needs Accessibility). Frames use Accessibility coordinates:
    // origin at the top-left of the primary display, y growing downwards.
    /// The app is passed in by the caller (the main app can see which app is in front; this helper cannot reliably).
    /// Replies [x, y, width, height, pid, windowHash] for that app's focused window, or nil.
    func focusedWindowInfo(pid: Int32, with reply: @escaping ([NSNumber]?) -> Void)
    /// Moves and resizes that app's focused window. Replies with the frame it ended up with: [x, y, width, height].
    /// JSON-encoded `[ProcessSample]` for every process the helper is allowed to read.
    func processSnapshot(with reply: @escaping (Data?) -> Void)
    /// SIGTERM (or SIGKILL when `force`). Only the user's own processes, never pid 1 or the helper.
    func terminateProcess(pid: Int32, force: Bool, with reply: @escaping (Bool) -> Void)
    // Per-app volume (Core Audio process taps, macOS 14.2+).
    /// JSON-encoded `MixerSnapshot`.
    func mixerSnapshot(with reply: @escaping (Data?) -> Void)
    /// Sets one app's volume (0...1). 1 removes the tap. `key` is the bundle id; `mainPID` is the app's own process.
    func setAppVolume(key: String, mainPID: Int32, gain: Float, with reply: @escaping (Bool) -> Void)
    /// Removes every tap, so all apps play at their normal volume.
    func resetAppVolumes(with reply: @escaping (Bool) -> Void)
    func setFocusedWindowFrame(pid: Int32, x: Double, y: Double, width: Double, height: Double, with reply: @escaping ([NSNumber]?) -> Void)
}

/*
 To use the service from an application or other process, use NSXPCConnection to establish a connection to the service by doing something like this:

     connectionToService = NSXPCConnection(serviceName: "mildlyinteresting.notch.BoringNotchXPCHelper")
     connectionToService.remoteObjectInterface = NSXPCInterface(with: (any BoringNotchXPCHelperProtocol).self)
     connectionToService.resume()

 Once you have a connection to the service, you can use it like this:

     if let proxy = connectionToService.remoteObjectProxy as? BoringNotchXPCHelperProtocol {
         proxy.performCalculation(firstNumber: 23, secondNumber: 19) { result in
             NSLog("Result of calculation is: \(result)")
         }
     }

 And, when you are finished with the service, clean up the connection like this:

     connectionToService.invalidate()
*/
