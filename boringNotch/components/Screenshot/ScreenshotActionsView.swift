//
//  ScreenshotActionsView.swift
//  boringNotch
//
//  The notch's Screenshot tab: the capture you just took, and buttons for what to do with it.
//

import SwiftUI

struct ScreenshotActionsView: View {
    @ObservedObject var session = ScreenshotSession.shared

    var body: some View {
        if let pending = session.pending {
            HStack(alignment: .top, spacing: 14) {
                preview(pending)
                VStack(alignment: .leading, spacing: 8) {
                    header(pending)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                        tile("Copy", "doc.on.doc", done: pending.copied) { session.copyImage() }
                        tile("Save", "square.and.arrow.down", done: pending.savedURL != nil) { session.save() }
                        tile("Pin", "pin", done: pending.pinned) { session.pin() }
                        tile("Copy Text", "text.viewfinder", busy: session.recognizingText) { session.copyText() }
                        tile("AirDrop", "airplayaudio") { session.shareViaAirDrop() }
                        if pending.savedURL != nil {
                            tile("Show File", "folder") { session.revealInFinder() }
                        } else {
                            tile("Discard", "trash") { session.dismiss() }
                        }
                    }
                }
            }
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        } else {
            Text("No screenshot waiting.\nTake one with your screenshot shortcut.")
                .font(.system(size: 12))
                .foregroundStyle(.gray)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func preview(_ pending: ScreenshotSession.Pending) -> some View {
        Image(nsImage: pending.nsImage)
            .resizable()
            .aspectRatio(contentMode: .fit)
            .frame(width: 190, height: 130)
            .background(Color.white.opacity(0.06))
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.white.opacity(0.2), lineWidth: 1))
    }

    private func header(_ pending: ScreenshotSession.Pending) -> some View {
        HStack(spacing: 8) {
            Text(pending.pixelSize)
                .font(.system(size: 11).monospacedDigit())
                .foregroundStyle(.gray)
            Spacer()
            if let message = pending.message {
                Text(message)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.green)
                    .transition(.opacity)
            }
            Button { session.dismiss() } label: {
                Image(systemName: "xmark.circle.fill").foregroundStyle(.gray)
            }
            .buttonStyle(.plain)
            .help("Done")
        }
        .animation(.easeOut(duration: 0.15), value: pending.message)
    }

    private func tile(
        _ title: String, _ symbol: String, done: Bool = false, busy: Bool = false, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                ZStack {
                    if busy {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: done ? "checkmark" : symbol)
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(done ? .green : .white)
                    }
                }
                .frame(height: 20)
                Text(title)
                    .font(.system(size: 10))
                    .foregroundStyle(.gray)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.08)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
