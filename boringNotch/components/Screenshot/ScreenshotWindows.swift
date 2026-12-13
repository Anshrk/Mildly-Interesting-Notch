//
//  ScreenshotWindows.swift
//  boringNotch
//
//  The small windows around a capture: a thumbnail with quick actions, an image
//  pinned on top of everything, and short text messages.
//

import AppKit
import SwiftUI

/// A borderless panel that floats above other windows without taking focus from them.
private class FloatingPanel: NSPanel {
    init(size: NSSize) {
        super.init(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        level = .floating
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

private func visibleFrameOfMouseScreen() -> NSRect {
    let mouse = NSEvent.mouseLocation
    return (NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main)?.visibleFrame
        ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
}

// MARK: - Toast

@MainActor
enum ScreenshotToast {
    private static var panel: FloatingPanel?
    private static var task: Task<Void, Never>?

    static func show(_ message: String, swatch: NSColor? = nil) {
        task?.cancel()
        panel?.orderOut(nil)

        let view = NSHostingView(rootView: ToastView(message: message, swatch: swatch))
        let size = view.fittingSize
        let toast = FloatingPanel(size: size)
        toast.ignoresMouseEvents = true
        toast.contentView = view
        let area = visibleFrameOfMouseScreen()
        toast.setFrameOrigin(NSPoint(x: area.midX - size.width / 2, y: area.minY + 60))
        toast.orderFrontRegardless()
        panel = toast

        task = Task {
            try? await Task.sleep(for: .seconds(2.2))
            guard !Task.isCancelled else { return }
            toast.orderOut(nil)
            if panel === toast { panel = nil }
        }
    }
}

private struct ToastView: View {
    let message: String
    let swatch: NSColor?

    var body: some View {
        HStack(spacing: 8) {
            if let swatch {
                Circle().fill(Color(nsColor: swatch)).frame(width: 14, height: 14)
                    .overlay(Circle().stroke(Color.white.opacity(0.5), lineWidth: 1))
            }
            Text(message).font(.system(size: 13, weight: .medium)).foregroundStyle(.white)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Capsule().fill(Color.black.opacity(0.82)))
        .padding(8)
    }
}

// MARK: - Thumbnail

@MainActor
enum ScreenshotThumbnail {
    private static var panel: FloatingPanel?
    private static var task: Task<Void, Never>?
    private static var hovering = false

    static func show(image: CGImage, scale: CGFloat, url: URL?, onCopy: @escaping () -> Void) {
        close()
        let nsImage = NSImage(cgImage: image, size: NSSize(width: CGFloat(image.width) / scale, height: CGFloat(image.height) / scale))

        let aspect = nsImage.size.width / max(nsImage.size.height, 1)
        let height = min(150, 220 / max(aspect, 0.01))
        let size = NSSize(width: min(220, height * aspect) + 16, height: height + 16)

        let thumbnail = FloatingPanel(size: size)
        thumbnail.contentView = NSHostingView(rootView: ThumbnailView(
            image: nsImage,
            hasFile: url != nil,
            onHover: { hovering = $0 },
            onOpen: {
                if let url { NSWorkspace.shared.open(url) }
                close()
            },
            onCopy: {
                onCopy()
                ScreenshotToast.show("Copied")
            },
            onPin: {
                PinnedImage.pin(nsImage)
                close()
            },
            onReveal: {
                if let url { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                close()
            },
            onClose: { close() }
        ))
        let area = visibleFrameOfMouseScreen()
        thumbnail.setFrameOrigin(NSPoint(x: area.maxX - size.width - 16, y: area.minY + 16))
        thumbnail.orderFrontRegardless()
        panel = thumbnail

        // Goes away on its own, unless the pointer is on it.
        task = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(6))
                guard !Task.isCancelled else { return }
                if !hovering {
                    close()
                    return
                }
            }
        }
    }

    static func close() {
        task?.cancel()
        task = nil
        hovering = false
        panel?.orderOut(nil)
        panel = nil
    }
}

private struct ThumbnailView: View {
    let image: NSImage
    let hasFile: Bool
    let onHover: (Bool) -> Void
    let onOpen: () -> Void
    let onCopy: () -> Void
    let onPin: () -> Void
    let onReveal: () -> Void
    let onClose: () -> Void
    @State private var hovering = false

    var body: some View {
        ZStack {
            Image(nsImage: image)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.25), lineWidth: 1))
                .onTapGesture(perform: onOpen)

            if hovering {
                VStack {
                    HStack {
                        Spacer()
                        round("xmark", help: "Close", action: onClose)
                    }
                    Spacer()
                    HStack(spacing: 6) {
                        round("doc.on.doc", help: "Copy", action: onCopy)
                        round("pin", help: "Pin to screen", action: onPin)
                        if hasFile { round("folder", help: "Show in Finder", action: onReveal) }
                    }
                }
                .padding(6)
                .transition(.opacity)
            }
        }
        .padding(8)
        .onHover { inside in
            hovering = inside
            onHover(inside)
        }
        .animation(.easeOut(duration: 0.12), value: hovering)
    }

    private func round(_ symbol: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 24, height: 24)
                .background(Circle().fill(Color.black.opacity(0.7)))
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

// MARK: - Pinned image

@MainActor
enum PinnedImage {
    private static var panels: [PinnedPanel] = []

    static func pin(_ image: NSImage) {
        let area = visibleFrameOfMouseScreen()
        var size = image.size
        let limit = min(area.width, area.height) * 0.8
        let factor = min(1, limit / max(size.width, size.height))
        size = NSSize(width: size.width * factor, height: size.height * factor)

        let panel = PinnedPanel(size: size)
        panel.contentView = NSHostingView(rootView: PinnedView(image: image, onClose: { [weak panel] in
            guard let panel else { return }
            panel.orderOut(nil)
            panels.removeAll { $0 === panel }
        }))
        panel.setFrameOrigin(NSPoint(x: area.midX - size.width / 2, y: area.midY - size.height / 2))
        panel.orderFrontRegardless()
        panels.append(panel)
    }

    fileprivate static func remove(_ panel: PinnedPanel) {
        panel.orderOut(nil)
        panels.removeAll { $0 === panel }
    }
}

private final class PinnedPanel: FloatingPanel {
    override init(size: NSSize) {
        super.init(size: size)
        isMovableByWindowBackground = true
    }

    override func cancelOperation(_ sender: Any?) {
        Task { @MainActor in PinnedImage.remove(self) }
    }
}

private struct PinnedView: View {
    let image: NSImage
    let onClose: () -> Void
    @State private var hovering = false

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Image(nsImage: image)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 4))
            if hovering {
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 22, height: 22)
                        .background(Circle().fill(Color.black.opacity(0.7)))
                }
                .buttonStyle(.plain)
                .padding(6)
                .help("Unpin (or press Esc)")
            }
        }
        .onHover { hovering = $0 }
        .onTapGesture(count: 2, perform: onClose)
    }
}
