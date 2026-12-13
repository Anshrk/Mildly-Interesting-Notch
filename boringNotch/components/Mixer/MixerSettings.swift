//
//  MixerSettings.swift
//  boringNotch
//

import Defaults
import SwiftUI

struct MixerSettings: View {
    @Default(.mixerEnabled) private var enabled

    var body: some View {
        Form {
            Section {
                Toggle("Show a Volume tab in the notch", isOn: $enabled)
            } footer: {
                Text("Set the volume of individual apps, change the output device and adjust the system volume. Per-app volume uses macOS's audio tap feature. The first time you change an app, macOS asks for System Audio Recording permission. Audio is processed on your Mac and is never recorded or sent anywhere. Volumes stay in effect until you quit the app, and they are restored when an app plays sound again.")
                    .foregroundStyle(.secondary)
                    .font(.caption)
            }
            Section {
                Button("Reset All App Volumes to 100%") { MixerManager.shared.resetAll() }
            }
            .disabled(!enabled)
        }
        .accentColor(.effectiveAccent)
        .navigationTitle("Volume")
    }
}
