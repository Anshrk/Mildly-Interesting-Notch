//
//  RecordingTabView.swift
//  boringNotch
//
//  The notch's Recording tab: progress while recording, with a Stop button and a
//  microphone switch, then the finished file.
//

import SwiftUI

struct RecordingTabView: View {
    @ObservedObject var recorder = ScreenRecordingManager.shared

    var body: some View {
        Group {
            switch recorder.state {
            case .idle:
                Text("Not recording.").foregroundStyle(.gray)
            case .ready:
                ready
            case .countdown(let remaining):
                VStack(spacing: 6) {
                    Text("\(remaining)").font(.system(size: 44, weight: .semibold, design: .rounded)).foregroundStyle(.white)
                    Text("Recording starts…  (press the shortcut again to cancel)")
                        .font(.system(size: 11)).foregroundStyle(.gray)
                }
            case .recording:
                recording
            case .finishing:
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Saving…").foregroundStyle(.gray)
                }
            case .finished(let url):
                finished(url)
            }
        }
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: Ready (before recording starts)

    private var ready: some View {
        HStack(spacing: 22) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Image(systemName: "record.circle").foregroundStyle(.red)
                    Text("Ready to record").font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                }
                Text(recorder.readyDescription)
                    .font(.system(size: 22, weight: .medium, design: .rounded))
                    .foregroundStyle(.white)
                Text("The notch closes when you press Start.")
                    .font(.system(size: 11)).foregroundStyle(.gray)
            }

            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    option(
                        recorder.microphoneChoice ? "Mic on" : "Mic off",
                        recorder.microphoneChoice ? "mic.fill" : "mic.slash.fill",
                        on: recorder.microphoneChoice,
                        help: "Record the microphone"
                    ) { recorder.setReadyMicrophone(!recorder.microphoneChoice) }
                    option(
                        recorder.systemAudioChoice ? "System audio" : "No system audio",
                        recorder.systemAudioChoice ? "speaker.wave.2.fill" : "speaker.slash.fill",
                        on: recorder.systemAudioChoice,
                        help: "Record the sound your Mac plays"
                    ) { recorder.systemAudioChoice.toggle() }
                }
                HStack(spacing: 8) {
                    Button { recorder.cancelReady() } label: {
                        Text("Cancel")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14).padding(.vertical, 7)
                            .background(Capsule().fill(Color.white.opacity(0.12)))
                    }
                    .buttonStyle(.plain)
                    Button { Task { await recorder.startRecording() } } label: {
                        Label("Start", systemImage: "record.circle.fill")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 16).padding(.vertical, 7)
                            .background(Capsule().fill(Color.red))
                    }
                    .buttonStyle(.plain)
                }
                Text(recorder.message ?? " ")
                    .font(.system(size: 10)).foregroundStyle(.orange).lineLimit(2).frame(height: 24)
            }
        }
    }

    private func option(_ title: String, _ symbol: String, on: Bool, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(on ? Color.white : Color.gray)
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(Capsule().fill(Color.white.opacity(on ? 0.18 : 0.08)))
        }
        .buttonStyle(.plain)
        .help(help)
    }

    // MARK: Recording

    private var recording: some View {
        HStack(spacing: 22) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    PulsingDot()
                    Text("Recording").font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                }
                Text(Self.format(recorder.elapsed))
                    .font(.system(size: 34, weight: .medium, design: .rounded).monospacedDigit())
                    .foregroundStyle(.white)
                HStack(spacing: 10) {
                    badge(recorder.systemAudioOn ? "speaker.wave.2.fill" : "speaker.slash.fill", "System audio",
                          on: recorder.systemAudioOn)
                }
            }

            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    if recorder.microphoneAvailable {
                        Button { recorder.setMicrophone(!recorder.microphoneOn) } label: {
                            Label(recorder.microphoneOn ? "Mic on" : "Mic off",
                                  systemImage: recorder.microphoneOn ? "mic.fill" : "mic.slash.fill")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(recorder.microphoneOn ? Color.white : Color.gray)
                                .padding(.horizontal, 12).padding(.vertical, 7)
                                .background(Capsule().fill(Color.white.opacity(recorder.microphoneOn ? 0.18 : 0.08)))
                        }
                        .buttonStyle(.plain)
                        .help("Turn the microphone on or off while recording")
                    }
                    Button { Task { await recorder.stop() } } label: {
                        Label("Stop", systemImage: "stop.fill")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14).padding(.vertical, 7)
                            .background(Capsule().fill(Color.red))
                    }
                    .buttonStyle(.plain)
                }
                Text(recorder.message ?? " ")
                    .font(.system(size: 11)).foregroundStyle(.green).frame(height: 14)
            }
        }
    }

    private func badge(_ symbol: String, _ title: String, on: Bool) -> some View {
        Label(title, systemImage: symbol)
            .font(.system(size: 11))
            .foregroundStyle(on ? Color.gray : Color.gray.opacity(0.5))
    }

    // MARK: Finished

    private func finished(_ url: URL?) -> some View {
        VStack(spacing: 10) {
            if let url {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                    Text("Saved").font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                    Text(Self.format(recorder.elapsed)).font(.system(size: 12).monospacedDigit()).foregroundStyle(.gray)
                }
                Text(url.lastPathComponent).font(.system(size: 11)).foregroundStyle(.gray).lineLimit(1).truncationMode(.middle)
                HStack(spacing: 8) {
                    pill("Show in Finder", "folder") { recorder.revealInFinder(url) }
                    pill("Open", "play.fill") { NSWorkspace.shared.open(url) }
                    pill("Done", "checkmark") { recorder.dismiss() }
                }
            } else {
                Text("Nothing was saved.").font(.system(size: 12)).foregroundStyle(.gray)
                pill("Done", "checkmark") { recorder.dismiss() }
            }
        }
    }

    private func pill(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.white)
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(Capsule().fill(Color.white.opacity(0.12)))
        }
        .buttonStyle(.plain)
    }

    private static func format(_ seconds: TimeInterval) -> String {
        let total = Int(seconds)
        let h = total / 3600, m = (total % 3600) / 60, s = total % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%02d:%02d", m, s)
    }
}

private struct PulsingDot: View {
    @State private var bright = true
    var body: some View {
        Circle()
            .fill(Color.red)
            .frame(width: 10, height: 10)
            .opacity(bright ? 1 : 0.35)
            .onAppear {
                withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { bright = false }
            }
    }
}
