//
//  MixerView.swift
//  boringNotch
//
//  Volume tab: system volume, output device, and a slider for each app that is playing.
//

import SwiftUI

struct MixerView: View {
    @ObservedObject var mixer = MixerManager.shared
    @ObservedObject var volume = VolumeManager.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            systemRow

            if mixer.apps.isEmpty {
                Text("Nothing is playing right now. Apps show up here when they play sound.")
                    .font(.system(size: 12))
                    .foregroundStyle(.gray)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: 2) {
                        ForEach(mixer.apps) { app in
                            MixerAppRow(app: app)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear { mixer.start() }
        .onDisappear { mixer.stop() }
    }

    private var systemRow: some View {
        HStack(spacing: 8) {
            Image(systemName: volume.isMuted || volume.rawVolume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill")
                .foregroundStyle(.gray)
                .frame(width: 18)
            Slider(
                value: Binding(
                    get: { Double(volume.rawVolume) },
                    set: { volume.setAbsolute(Float32($0)) }
                ),
                in: 0...1
            )
            .controlSize(.small)

            Menu {
                ForEach(mixer.outputDevices) { device in
                    Button {
                        mixer.selectOutputDevice(device)
                    } label: {
                        if device.id == mixer.defaultDeviceID {
                            Label(device.name, systemImage: "checkmark")
                        } else {
                            Text(device.name)
                        }
                    }
                }
            } label: {
                Image(systemName: "hifispeaker")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("Output device")
        }
        .padding(.horizontal, 8)
        .frame(height: 28)
    }
}

private struct MixerAppRow: View {
    let app: MixerApp
    @ObservedObject private var mixer = MixerManager.shared

    var body: some View {
        HStack(spacing: 8) {
            Group {
                if let icon = app.icon {
                    Image(nsImage: icon).resizable().aspectRatio(contentMode: .fit)
                } else {
                    Image(systemName: "app").foregroundStyle(.gray)
                }
            }
            .frame(width: 18, height: 18)

            Text(app.name)
                .font(.system(size: 12))
                .foregroundStyle(app.outputting ? .white : .gray)
                .lineLimit(1)
                .frame(width: 96, alignment: .leading)

            if app.unavailable {
                Text("Can't change this app's volume. Allow System Audio Recording in Privacy settings.")
                    .font(.system(size: 10))
                    .foregroundStyle(.orange)
                    .lineLimit(2)
                Spacer(minLength: 0)
            } else {
                Slider(
                    value: Binding(get: { app.gain }, set: { mixer.setGain($0, for: app) }),
                    in: 0...1
                )
                .controlSize(.small)
                Text("\(Int((app.gain * 100).rounded()))%")
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(.gray)
                    .frame(width: 36, alignment: .trailing)
                Button { mixer.toggleMute(app) } label: {
                    Image(systemName: app.gain == 0 ? "speaker.slash.fill" : "speaker.wave.1.fill")
                        .foregroundStyle(app.gain == 0 ? .orange : .gray)
                        .frame(width: 18)
                }
                .buttonStyle(.plain)
                .help(app.gain == 0 ? "Unmute" : "Mute")
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 28)
    }
}
