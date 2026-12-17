//
//  PluginSettings.swift
//  boringNotch
//
//  Settings page: turn plugins on after seeing what they can do, edit their preferences, install and remove.
//

import AppKit
import Defaults
import SwiftUI

struct PluginSettings: View {
    @Default(.pluginsEnabled) private var enabled
    @ObservedObject private var manager = PluginManager.shared
    @State private var installError: String?

    var body: some View {
        Form {
            Section {
                Toggle("Enable plugins (beta)", isOn: $enabled)
            } footer: {
                Text("Beta: the plugin system is new and may change between versions. Plugins add small tools to a Plugins tab. They are JavaScript with no network or file access. They can only do what you approve here. Nothing is downloaded by the app: you install a plugin by choosing its folder.")
                    .foregroundStyle(.secondary).font(.caption)
            }

            Section("Installed") {
                if manager.plugins.isEmpty {
                    Text("No plugins yet. Use Install Plugin, or put a plugin folder in the Plugins folder.").foregroundStyle(.secondary)
                }
                ForEach(manager.plugins) { plugin in PluginRow(plugin: plugin) }
                ForEach(manager.loadProblems.sorted(by: { $0.key < $1.key }), id: \.key) { name, reason in
                    Label("\(name): \(reason)", systemImage: "exclamationmark.triangle").foregroundStyle(.orange).font(.caption)
                }
            }
            .disabled(!enabled)

            Section {
                Button("Install Plugin…") { chooseFolder() }
                Button("Open Plugins Folder") { NSWorkspace.shared.open(manager.pluginsDirectory) }
                Button("Reload Plugins") { manager.reload() }
                if let installError { Text(installError).foregroundStyle(.red).font(.caption) }
            }
            .disabled(!enabled)
        }
        .accentColor(.effectiveAccent)
        .navigationTitle("Plugins (beta)")
        .onAppear { manager.reload() }
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.prompt = "Install"
        panel.message = "Choose a plugin folder (it contains manifest.json)."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { _ = try manager.install(from: url); installError = nil }
        catch { installError = error.localizedDescription }
    }
}

private struct PluginRow: View {
    let plugin: InstalledPlugin
    @ObservedObject private var manager = PluginManager.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: plugin.manifest.symbol).frame(width: 22)
                VStack(alignment: .leading) {
                    Text("\(plugin.manifest.name)  \(plugin.manifest.version)").font(.headline)
                    Text("\(plugin.manifest.description) By \(plugin.manifest.author).").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Toggle("", isOn: Binding(get: { manager.isEnabled(plugin.id) }, set: { toggle($0) })).labelsHidden()
            }
            let wanted = plugin.manifest.requestedPermissions
            Text(wanted.isEmpty ? "Can only keep its own data." : "Can: " + wanted.map(\.summary).joined(separator: "; ") + ".")
                .font(.caption).foregroundStyle(.secondary)

            if manager.isEnabled(plugin.id) {
                ForEach(plugin.manifest.preferences ?? [], id: \.name) { PreferenceField(plugin: plugin, pref: $0) }
            }
            Button("Remove", role: .destructive) { manager.uninstall(plugin.id) }.controlSize(.small)
        }
        .padding(.vertical, 4)
    }

    private func toggle(_ on: Bool) {
        guard on else { manager.disable(plugin.id); return }
        let pending = manager.pendingPermissions(for: plugin)
        guard !pending.isEmpty else { manager.enable(plugin); return }
        let alert = NSAlert()
        alert.messageText = "Allow \(plugin.manifest.name) to:"
        alert.informativeText = pending.map { "• " + $0.summary }.joined(separator: "\n")
            + "\n\nOnly turn this on if you trust the author, \(plugin.manifest.author)."
        alert.addButton(withTitle: "Allow")
        alert.addButton(withTitle: "Cancel")
        if alert.runModal() == .alertFirstButtonReturn { manager.enable(plugin) } else { manager.objectWillChange.send() }
    }
}

private struct PreferenceField: View {
    let plugin: InstalledPlugin
    let pref: PluginPreference
    @ObservedObject private var manager = PluginManager.shared
    @State private var text = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if pref.type == "toggle" {
                Toggle(pref.title, isOn: Binding(
                    get: { manager.preferenceValue(pref, plugin: plugin.id) == "true" },
                    set: { manager.setPreference($0 ? "true" : "false", named: pref.name, plugin: plugin.id) }))
            } else {
                TextField(pref.title, text: $text)
                    .onAppear { text = manager.preferenceValue(pref, plugin: plugin.id) }
                    .onChange(of: text) { _, value in manager.setPreference(value, named: pref.name, plugin: plugin.id) }
            }
            if let help = pref.description { Text(help).font(.caption).foregroundStyle(.secondary) }
        }
    }
}
