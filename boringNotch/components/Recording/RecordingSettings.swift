//
//  RecordingSettings.swift
//  boringNotch
//

import AVFoundation
import Defaults
import KeyboardShortcuts
import SwiftUI

struct RecordingSettings: View {
    @Default(.recordingEnabled) private var enabled
    @Default(.recordingFPS) private var fps
    @Default(.recordingCursor) private var cursor
    @Default(.recordingSystemAudio) private var systemAudio
    @Default(.recordingMicrophone) private var microphone
    @Default(.recordingCountdown) private var countdown
    @Default(.recordingFolderPath) private var folderPath
    @State private var micStatus = AVCaptureDevice.authorizationStatus(for: .audio)
    @State private var hasScreenAccess = CGPreflightScreenCaptureAccess()

    private var microphoneSupported: Bool {
        if #available(macOS 15.0, *) { return true }
        return false
    }

    var body: some View {
        Form {
            Section {
                Toggle("Enable screen recording", isOn: $enabled)
                    .onChange(of: enabled) { _, _ in ScreenRecordingManager.shared.applyEnabledState() }
                HStack {
                    Image(systemName: hasScreenAccess ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(hasScreenAccess ? .green : .orange)
                    Text(hasScreenAccess ? "Screen Recording access is on" : "Screen Recording access is off")
                    Spacer()
                    if !hasScreenAccess {
                        Button("Allow…") {
                            _ = CGRequestScreenCaptureAccess()
                            hasScreenAccess = CGPreflightScreenCaptureAccess()
                            if !hasScreenAccess, let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
                                NSWorkspace.shared.open(url)
                            }
                        }
                    }
                }
            } footer: {
                Text("Records an area, a window or the whole screen to an MP4. Press the shortcut and pick what to record; the notch then shows options and a Start button (pressing the shortcut again also starts). Press the shortcut once more to stop. While this is off, the shortcuts are released. Uses the same Screen Recording permission as screenshots.")
                    .foregroundStyle(.secondary)
                    .font(.caption)
            }

            Section("Shortcuts") {
                KeyboardShortcuts.Recorder("Record area or window:", name: .recordingArea)
                KeyboardShortcuts.Recorder("Record full screen:", name: .recordingFullscreen)
                Button("Restore Default Shortcuts") { ScreenRecordingManager.shared.resetShortcuts() }
            }
            .disabled(!enabled)

            Section {
                Toggle("Record system audio", isOn: $systemAudio)
                Toggle("Record the microphone", isOn: $microphone)
                    .disabled(!microphoneSupported)
                if !microphoneSupported {
                    Text("The microphone needs macOS 15 or later.").font(.caption).foregroundStyle(.secondary)
                } else if micStatus == .denied || micStatus == .restricted {
                    HStack {
                        Text("Microphone access is off").foregroundStyle(.orange)
                        Spacer()
                        Button("Open Settings…") {
                            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") {
                                NSWorkspace.shared.open(url)
                            }
                        }
                    }
                } else if micStatus == .notDetermined && microphone {
                    Text("macOS will ask for microphone access the first time you record.").font(.caption).foregroundStyle(.secondary)
                }
            } header: {
                Text("Audio")
            } footer: {
                Text("These are the starting choices. Before each recording starts, the notch shows a panel where you can change them (including switching the microphone on) and press Start. While recording, the notch has a Mic on/off button, so you can mute yourself without stopping. The microphone is saved as its own audio track, separate from system audio.")
                    .foregroundStyle(.secondary)
                    .font(.caption)
            }
            .disabled(!enabled)

            Section("Video") {
                Picker("Frame rate", selection: $fps) {
                    Text("30 fps").tag(30)
                    Text("60 fps").tag(60)
                }
                Toggle("Show the mouse cursor", isOn: $cursor)
                Picker("Countdown before starting", selection: $countdown) {
                    Text("None").tag(0)
                    Text("3 seconds").tag(3)
                    Text("5 seconds").tag(5)
                }
            }
            .disabled(!enabled)

            Section {
                HStack {
                    Text("Folder")
                    Spacer()
                    Text(folderPath ?? "Movies/Mildly Interesting Notch")
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.head)
                    Button("Choose…") { RecordingStore.chooseFolder() }
                    if folderPath != nil { Button("Reset") { RecordingStore.resetFolder() } }
                }
            } header: {
                Text("Output")
            } footer: {
                Text("Files are MP4 (H.264, with AAC audio). They are written in short pieces as you record, so if the app quits or crashes, what was recorded so far still plays. The notch and this app's other windows are left out of the recording.")
                    .foregroundStyle(.secondary)
                    .font(.caption)
            }
            .disabled(!enabled)
        }
        .accentColor(.effectiveAccent)
        .navigationTitle("Recording")
        .onAppear {
            micStatus = AVCaptureDevice.authorizationStatus(for: .audio)
            hasScreenAccess = CGPreflightScreenCaptureAccess()
        }
    }
}
