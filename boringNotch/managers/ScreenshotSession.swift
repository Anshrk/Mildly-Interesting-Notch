//
//  ScreenshotSession.swift
//  boringNotch
//
//  Holds the screenshot you just took while you decide what to do with it. The
//  notch shows it in a Screenshot tab (see ScreenshotActionsView) that exists
//  only while a capture is waiting.
//

import AppKit
import Defaults

@MainActor
final class ScreenshotSession: ObservableObject {
    static let shared = ScreenshotSession()

    struct Pending {
        let image: CGImage
        let scale: CGFloat
        let png: Data
        var savedURL: URL?
        var copied = false
        var pinned = false
        /// A short result such as "Copied text" shown next to the buttons.
        var message: String?

        var pixelSize: String { "\(image.width) × \(image.height)" }
        var nsImage: NSImage {
            NSImage(cgImage: image, size: NSSize(width: CGFloat(image.width) / scale, height: CGFloat(image.height) / scale))
        }
    }

    @Published private(set) var pending: Pending?
    @Published private(set) var recognizingText = false

    /// Set by the app delegate: opens the notch on the Screenshot tab.
    var showInNotch: (() -> Void)?

    private var expiry: Task<Void, Never>?
    private var messageTask: Task<Void, Never>?

    private init() {}

    var hasPending: Bool { pending != nil }

    // MARK: - Lifecycle

    func present(image: CGImage, scale: CGFloat, png: Data, savedURL: URL?, copied: Bool) {
        pending = Pending(image: image, scale: scale, png: png, savedURL: savedURL, copied: copied)
        // A forgotten capture does not stay in the tab bar forever.
        expiry?.cancel()
        expiry = Task { [weak self] in
            try? await Task.sleep(for: .seconds(600))
            guard !Task.isCancelled else { return }
            self?.dismiss()
        }
        showInNotch?()
    }

    func dismiss() {
        expiry?.cancel()
        expiry = nil
        pending = nil
        recognizingText = false
        // Do not leave the notch on a tab that no longer exists.
        if BoringViewCoordinator.shared.currentView == .screenshot {
            BoringViewCoordinator.shared.currentView = .home
        }
    }

    private func update(_ change: (inout Pending) -> Void, message: String) {
        guard var current = pending else { return }
        change(&current)
        current.message = message
        pending = current
        messageTask?.cancel()
        messageTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.5))
            guard !Task.isCancelled, var latest = self?.pending else { return }
            latest.message = nil
            self?.pending = latest
        }
    }

    // MARK: - Actions

    func copyImage() {
        guard let current = pending else { return }
        ScreenshotManager.copyToClipboard(current.image, scale: current.scale, png: current.png)
        update({ $0.copied = true }, message: "Copied")
    }

    func save() {
        guard let current = pending else { return }
        if current.savedURL != nil {
            update({ _ in }, message: "Already saved")
            return
        }
        if let url = ScreenshotStore.save(current.png) {
            update({ $0.savedURL = url }, message: "Saved")
        } else {
            update({ _ in }, message: "Could not save")
        }
    }

    func revealInFinder() {
        guard let url = pending?.savedURL else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    func pin() {
        guard let current = pending else { return }
        PinnedImage.pin(current.nsImage)
        update({ $0.pinned = true }, message: "Pinned")
    }

    func copyText() {
        guard let current = pending, !recognizingText else { return }
        recognizingText = true
        Task {
            let text = await ScreenshotManager.recognizeText(in: current.image)
            recognizingText = false
            if text.isEmpty {
                update({ _ in }, message: "No text found")
            } else {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(text, forType: .string)
                update({ _ in }, message: "Copied \(text.count) characters")
            }
        }
    }

    func shareViaAirDrop() {
        guard let current = pending else { return }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("ScreenshotShare", isDirectory: true)
        try? FileManager.default.removeItem(at: folder)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("Screenshot.png")
        guard (try? current.png.write(to: url)) != nil else {
            update({ _ in }, message: "Could not prepare the file")
            return
        }
        guard let service = NSSharingService(named: .sendViaAirDrop), service.canPerform(withItems: [url]) else {
            update({ _ in }, message: "AirDrop isn't available")
            return
        }
        NSApp.activate(ignoringOtherApps: true)
        service.perform(withItems: [url])
    }
}
