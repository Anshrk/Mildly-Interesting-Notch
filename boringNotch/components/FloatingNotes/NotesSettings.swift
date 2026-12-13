//
//  NotesSettings.swift
//  boringNotch
//

import Defaults
import KeyboardShortcuts
import SwiftUI

struct NotesSettings: View {
    @Default(.floatingNotesEnabled) private var enabled
    @Default(.floatingNotesAutoSize) private var autoSize
    @Default(.floatingNotesShowTab) private var showTab
    @Default(.floatingNotesDefaultExtension) private var fileExtension
    @Default(.floatingNotesOpacity) private var opacity
    @Default(.floatingNotesTransparent) private var transparent
    @Default(.floatingNotesFontSize) private var fontSize
    @Default(.floatingNotesMonospaced) private var monospaced

    var body: some View {
        Form {
            Section {
                Toggle("Enable floating notes", isOn: $enabled)
                    .onChange(of: enabled) { _, isOn in
                        if !isOn { FloatingNotesManager.shared.disable() }
                    }
                Toggle("Show a Notes tab in the notch", isOn: $showTab)
                KeyboardShortcuts.Recorder("Toggle notes:", name: .toggleFloatingNotes)
            } footer: {
                Text("A scratchpad that floats above other windows. Press the shortcut again, or Esc, to hide it. Notes are saved as Markdown files in Application Support/boringNotch/Notes.")
                    .foregroundStyle(.secondary)
                    .font(.caption)
            }
            Section {
                HStack {
                    Text("Default file extension")
                    Spacer()
                    TextField("md", text: $fileExtension)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 80)
                        .multilineTextAlignment(.trailing)
                }
            } header: {
                Text("Files")
            } footer: {
                Text("Used when you export a note or share it via AirDrop. You can still change the name and extension each time. Notes themselves are always stored as Markdown.")
                    .foregroundStyle(.secondary)
                    .font(.caption)
            }
            .disabled(!enabled)
            Section("Appearance") {
                HStack {
                    Text("Opacity")
                    Slider(value: $opacity, in: 0.3...1)
                        .onChange(of: opacity) { _, _ in FloatingNotesManager.shared.applyOpacity() }
                }
                Stepper("Font size: \(Int(fontSize))", value: $fontSize, in: 10...32)
                Toggle("See-through (frosted) background", isOn: $transparent)
                Toggle("Monospaced font", isOn: $monospaced)
                Toggle("Auto-size window to fit the note", isOn: $autoSize)
            }
            .disabled(!enabled)
        }
        .accentColor(.effectiveAccent)
        .navigationTitle("Notes")
    }
}
