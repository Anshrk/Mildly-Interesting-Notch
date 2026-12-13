//
//  ScreenshotSettings.swift
//  boringNotch
//

import Defaults
import KeyboardShortcuts
import SwiftUI

struct ScreenshotSettings: View {
    @Default(.screenshotEnabled) private var enabled
    @Default(.screenshotCopyToClipboard) private var copyToClipboard
    @Default(.screenshotSaveToFile) private var saveToFile
    @Default(.screenshotPresentation) private var presentation
    @Default(.screenshotIncludeCursor) private var includeCursor
    @Default(.screenshotFolderPath) private var folderPath
    @Default(.screenshotColorFormat) private var colorFormat
    @State private var hasAccess = CGPreflightScreenCaptureAccess()

    var body: some View {
        Form {
            Section {
                Toggle("Enable screenshot tools", isOn: $enabled)
                    .onChange(of: enabled) { _, _ in ScreenshotManager.shared.applyEnabledState() }
                HStack {
                    Image(systemName: hasAccess ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(hasAccess ? .green : .orange)
                    Text(hasAccess ? "Screen Recording access is on" : "Screen Recording access is off")
                    Spacer()
                    if !hasAccess {
                        Button("Allow…") {
                            _ = CGRequestScreenCaptureAccess()
                            hasAccess = CGPreflightScreenCaptureAccess()
                            if !hasAccess, let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
                                NSWorkspace.shared.open(url)
                            }
                        }
                    }
                }
            } footer: {
                Text("Capture an area, the whole screen or a window. While this is off, none of the shortcuts below are active, so other apps (such as Shottr) can use them. After allowing Screen Recording, quit and reopen the app.")
                    .foregroundStyle(.secondary)
                    .font(.caption)
            }

            Section("Shortcuts") {
                KeyboardShortcuts.Recorder("Capture area:", name: .screenshotArea)
                KeyboardShortcuts.Recorder("Capture full screen:", name: .screenshotFullscreen)
                KeyboardShortcuts.Recorder("Capture window:", name: .screenshotWindow)
                KeyboardShortcuts.Recorder("Copy text from area (OCR):", name: .screenshotText)
                KeyboardShortcuts.Recorder("Pick a color:", name: .screenshotColor)
                Button("Restore Default Shortcuts") { ScreenshotManager.shared.resetShortcuts() }
            }
            .disabled(!enabled)

            Section {
                Picker("After capturing, show", selection: $presentation) {
                    Text("Actions in the notch").tag("notch")
                    Text("A thumbnail in the corner").tag("thumbnail")
                    Text("Nothing").tag("none")
                }
                Toggle("Automatically copy to clipboard (off: copy from the notch tab)", isOn: $copyToClipboard)
                Toggle("Automatically save to a file (off: save from the notch tab)", isOn: $saveToFile)
                if saveToFile {
                    HStack {
                        Text("Folder")
                        Spacer()
                        Text(folderPath ?? "Pictures/Mildly Interesting Notch/Screenshots")
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.head)
                        Button("Choose…") { ScreenshotStore.chooseFolder() }
                        if folderPath != nil { Button("Reset") { ScreenshotStore.resetFolder() } }
                    }
                }
                Toggle("Include the mouse cursor", isOn: $includeCursor)
            } header: {
                Text("Output")
            } footer: {
                Text("With the notch option, the notch opens to a Screenshot tab with the capture and buttons to copy, save, pin, copy its text, or send it by AirDrop. The tab goes away when you press Done or after ten minutes. Screenshots are PNG files at full retina resolution.")
                    .foregroundStyle(.secondary)
                    .font(.caption)
            }
            .disabled(!enabled)

            Section("Color picker") {
                Picker("Copy colors as", selection: $colorFormat) {
                    Text("Hex (#FF8800)").tag("hex")
                    Text("RGB (rgb(255, 136, 0))").tag("rgb")
                }
            }
            .disabled(!enabled)
        }
        .accentColor(.effectiveAccent)
        .navigationTitle("Screenshots")
        .onAppear { hasAccess = CGPreflightScreenCaptureAccess() }
    }
}
