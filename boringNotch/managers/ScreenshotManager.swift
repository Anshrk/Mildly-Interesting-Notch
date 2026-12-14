//
//  ScreenshotManager.swift
//  boringNotch
//
//  Screenshots with ScreenCaptureKit: area, full screen and window capture,
//  text recognition (OCR) and a color picker. Needs the Screen Recording permission.
//

import AppKit
import Defaults
import KeyboardShortcuts
import ScreenCaptureKit
import UniformTypeIdentifiers
import Vision
import os

private let screenshotLog = Logger(subsystem: "mildlyinteresting.notch", category: "screenshot")

@MainActor
final class ScreenshotManager {
    static let shared = ScreenshotManager()

    enum Mode { case area, fullscreen, window, text, color }

    private struct Capture {
        let image: CGImage
        /// Pixels per point of the screen it came from.
        let scale: CGFloat
    }

    private var registered = false
    private var busy = false
    private var overlay: SelectionOverlay?
    private var sampler: NSColorSampler?

    private let shortcuts: [(KeyboardShortcuts.Name, Mode)] = [
        (.screenshotArea, .area),
        (.screenshotFullscreen, .fullscreen),
        (.screenshotWindow, .window),
        (.screenshotText, .text),
        (.screenshotColor, .color),
    ]

    private init() {}

    // MARK: - Setup

    /// Registers the hotkeys once, then turns them on or off to match the setting.
    func start() {
        if !registered {
            registered = true
            for (name, mode) in shortcuts {
                KeyboardShortcuts.onKeyDown(for: name) { [weak self] in self?.run(mode) }
            }
        }
        applyEnabledState()
    }

    /// While disabled the hotkeys are released, so other apps can use those key combinations.
    func applyEnabledState() {
        guard registered else { return }
        let names = shortcuts.map(\.0)
        if Defaults[.screenshotEnabled] {
            KeyboardShortcuts.enable(names)
        } else {
            KeyboardShortcuts.disable(names)
        }
    }

    func resetShortcuts() {
        KeyboardShortcuts.reset(shortcuts.map(\.0))
    }

    // MARK: - Running a capture

    func run(_ mode: Mode) {
        guard Defaults[.screenshotEnabled], !busy else { return }
        if mode == .color {
            pickColor()
            return
        }
        guard ensureScreenAccess() else { return }

        if mode == .fullscreen {
            busy = true
            Task {
                defer { busy = false }
                await captureFullscreen()
            }
            return
        }

        busy = true
        let overlay = SelectionOverlay()
        self.overlay = overlay
        overlay.begin(
            startInWindowMode: mode == .window,
            allowWindowSwitch: mode == .area || mode == .window
        ) { [weak self] selection in
            guard let self else { return }
            self.overlay = nil
            Task {
                defer { self.busy = false }
                await self.handle(selection, mode: mode)
            }
        }
    }

    private func handle(_ selection: CaptureSelection, mode: Mode) async {
        if case .cancelled = selection { return }
        // Let the overlay finish disappearing so it is not in the picture.
        try? await Task.sleep(for: .milliseconds(150))
        do {
            let capture: Capture
            switch selection {
            case .area(let rect, let screen):
                capture = try await captureArea(rect, on: screen, includeCursor: mode == .area && Defaults[.screenshotIncludeCursor])
            case .window(let id):
                capture = try await captureWindow(id)
            case .cancelled:
                return
            }
            if mode == .text {
                await copyText(from: capture.image)
            } else {
                deliver(capture)
            }
        } catch {
            report(error)
        }
    }

    private func captureFullscreen() async {
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main else { return }
        do {
            deliver(try await captureArea(screen.frame, on: screen, includeCursor: Defaults[.screenshotIncludeCursor]))
        } catch {
            report(error)
        }
    }

    // MARK: - Capturing

    private func display(for screen: NSScreen, in content: SCShareableContent) -> SCDisplay? {
        let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
        return content.displays.first { $0.displayID == number?.uint32Value }
    }

    /// `rect` is in global AppKit coordinates and lies on `screen`.
    private func captureArea(_ rect: CGRect, on screen: NSScreen, includeCursor: Bool) async throws -> Capture {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let display = display(for: screen, in: content) else { throw CaptureError.noDisplay }

        let scale = screen.backingScaleFactor
        let configuration = SCStreamConfiguration()
        // sourceRect is in points, relative to the display, with the origin at its top-left.
        configuration.sourceRect = Self.displayRect(for: rect, onScreenFrame: screen.frame)
        configuration.width = Int((rect.width * scale).rounded())
        configuration.height = Int((rect.height * scale).rounded())
        configuration.showsCursor = includeCursor
        configuration.captureResolution = .best

        let filter = SCContentFilter(display: display, excludingWindows: [])
        let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration)
        return Capture(image: image, scale: scale)
    }

    private func captureWindow(_ id: CGWindowID) async throws -> Capture {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let window = content.windows.first(where: { $0.windowID == id }) else { throw CaptureError.noWindow }

        // The screen the window mostly sits on decides the resolution.
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        let appKitFrame = CGRect(
            x: window.frame.minX, y: primaryHeight - window.frame.maxY,
            width: window.frame.width, height: window.frame.height
        )
        let screen = NSScreen.screens.max {
            $0.frame.intersection(appKitFrame).width * $0.frame.intersection(appKitFrame).height
                < $1.frame.intersection(appKitFrame).width * $1.frame.intersection(appKitFrame).height
        } ?? NSScreen.main
        let scale = screen?.backingScaleFactor ?? 2

        let configuration = SCStreamConfiguration()
        configuration.width = Int((window.frame.width * scale).rounded())
        configuration.height = Int((window.frame.height * scale).rounded())
        configuration.showsCursor = false
        configuration.ignoreShadowsSingleWindow = true
        configuration.captureResolution = .best

        let filter = SCContentFilter(desktopIndependentWindow: window)
        let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration)
        return Capture(image: image, scale: scale)
    }

    // MARK: - After the capture

    private func deliver(_ capture: Capture) {
        screenshotLog.notice("captured \(capture.image.width)x\(capture.image.height) at \(capture.scale, privacy: .public)x")
        guard let png = Self.pngData(capture.image, scale: capture.scale) else {
            ScreenshotToast.show("Could not create the image")
            return
        }

        // What happens automatically; anything else is chosen from the notch tab or thumbnail.
        var savedURL: URL?
        if Defaults[.screenshotSaveToFile] {
            savedURL = ScreenshotStore.save(png)
            if savedURL == nil { ScreenshotToast.show("Could not save the file") }
        }
        let copied = Defaults[.screenshotCopyToClipboard]
        if copied { Self.copyToClipboard(capture.image, scale: capture.scale, png: png) }

        switch Defaults[.screenshotPresentation] {
        case "notch":
            ScreenshotSession.shared.present(image: capture.image, scale: capture.scale, png: png, savedURL: savedURL, copied: copied)
        case "thumbnail":
            ScreenshotThumbnail.show(image: capture.image, scale: capture.scale, url: savedURL) {
                Self.copyToClipboard(capture.image, scale: capture.scale, png: png)
            }
        default:
            if savedURL != nil || copied { ScreenshotToast.show(copied ? "Screenshot copied" : "Screenshot saved") }
        }
    }

    /// Converts a rectangle in screen coordinates (origin at the bottom-left of the main display) to
    /// points relative to one display's top-left, which is what ScreenCaptureKit's sourceRect expects.
    static func displayRect(for rect: CGRect, onScreenFrame frame: CGRect) -> CGRect {
        CGRect(x: rect.minX - frame.minX, y: frame.maxY - rect.maxY, width: rect.width, height: rect.height)
    }

    static func pngData(_ image: CGImage, scale: CGFloat) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else {
            screenshotLog.error("could not create a PNG encoder")
            return nil
        }
        // 72 dpi per point, so a retina capture is tagged 144 dpi.
        let properties: [CFString: Any] = [kCGImagePropertyDPIWidth: 72 * scale, kCGImagePropertyDPIHeight: 72 * scale]
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            screenshotLog.error("PNG encoding failed for a \(image.width)x\(image.height) image")
            return nil
        }
        return data as Data
    }

    static func copyToClipboard(_ image: CGImage, scale: CGFloat, png: Data) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setData(png, forType: .png)
        let nsImage = NSImage(cgImage: image, size: NSSize(width: CGFloat(image.width) / scale, height: CGFloat(image.height) / scale))
        if let tiff = nsImage.tiffRepresentation { pasteboard.setData(tiff, forType: .tiff) }
    }

    // MARK: - Text recognition

    private func copyText(from image: CGImage) async {
        let text = await Self.recognizeText(in: image)
        guard !text.isEmpty else {
            ScreenshotToast.show("No text found")
            return
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        ScreenshotToast.show("Copied \(text.count) characters")
    }

    static func recognizeText(in image: CGImage) async -> String {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let request = VNRecognizeTextRequest()
                request.recognitionLevel = .accurate
                request.usesLanguageCorrection = true
                request.automaticallyDetectsLanguage = true
                do {
                    try VNImageRequestHandler(cgImage: image).perform([request])
                    let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
                    continuation.resume(returning: lines.joined(separator: "\n"))
                } catch {
                    continuation.resume(returning: "")
                }
            }
        }
    }

    // MARK: - Color picker

    private func pickColor() {
        let sampler = NSColorSampler()
        self.sampler = sampler
        sampler.show { [weak self] color in
            self?.sampler = nil
            guard let color = color?.usingColorSpace(.sRGB) else { return }
            let text = Self.format(color, asRGB: Defaults[.screenshotColorFormat] == "rgb")
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
            ScreenshotToast.show("Copied \(text)", swatch: color)
        }
    }

    static func format(_ color: NSColor, asRGB: Bool) -> String {
        let r = Int((color.redComponent * 255).rounded())
        let g = Int((color.greenComponent * 255).rounded())
        let b = Int((color.blueComponent * 255).rounded())
        return asRGB
            ? "rgb(\(r), \(g), \(b))"
            : String(format: "#%02X%02X%02X", r, g, b)
    }

    // MARK: - Permission and errors

    private enum CaptureError: LocalizedError {
        case noDisplay, noWindow
        var errorDescription: String? {
            switch self {
            case .noDisplay: return "Could not find that display."
            case .noWindow: return "That window is no longer on screen."
            }
        }
    }

    /// True when screen recording is allowed. Otherwise asks, and explains how to allow it.
    func ensureScreenAccess() -> Bool {
        if CGPreflightScreenCaptureAccess() { return true }
        _ = CGRequestScreenCaptureAccess()
        if CGPreflightScreenCaptureAccess() { return true }
        showPermissionAlert()
        return false
    }

    func showScreenRecordingAlert() { showPermissionAlert() }

    private func showPermissionAlert() {
        let alert = NSAlert()
        alert.messageText = "Screenshots need Screen Recording access"
        alert.informativeText = "Turn on Mildly Interesting Notch in System Settings → Privacy & Security → Screen & System Audio Recording, then quit and reopen the app."
        alert.addButton(withTitle: "Open System Settings")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn,
           let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }

    private func report(_ error: Error) {
        if (error as? SCStreamError)?.code == .userDeclined {
            showPermissionAlert()
        } else {
            ScreenshotToast.show("Capture failed: \(error.localizedDescription)")
        }
    }
}
