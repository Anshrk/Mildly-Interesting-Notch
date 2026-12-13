//
//  WindowSettings.swift
//  boringNotch
//

import AppKit
import Defaults
import KeyboardShortcuts
import SwiftUI
import UniformTypeIdentifiers

struct WindowSettings: View {
    @Default(.windowManagementEnabled) private var enabled
    @Default(.windowGap) private var gap
    @Default(.windowCycleSizes) private var cycleSizes
    @Default(.windowIgnoredApps) private var ignoredApps
    @State private var accessibilityAuthorized = false

    var body: some View {
        Form {
            Section {
                Toggle("Enable window management", isOn: $enabled)
                    .disabled(!accessibilityAuthorized)
                    .onChange(of: enabled) { _, _ in WindowManager.shared.applyEnabledState() }

                if !accessibilityAuthorized {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Accessibility access is required to move other apps' windows.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Button("Request Accessibility") {
                            XPCHelperClient.shared.requestAccessibilityAuthorization()
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .padding(.top, 4)
                }
            } footer: {
                Text("Snap the focused window with keyboard shortcuts, like Rectangle. While this is off, none of the shortcuts below are active, so other apps can use them.")
                    .foregroundStyle(.secondary)
                    .font(.caption)
            }

            Section("Behavior") {
                HStack {
                    Text("Gap between windows")
                    Slider(value: $gap, in: 0...40, step: 1)
                    Text("\(Int(gap)) pt")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .frame(width: 44, alignment: .trailing)
                }
                Toggle("Repeat Left/Right Half to cycle half, two thirds, one third", isOn: $cycleSizes)
            }
            .disabled(!enabled)

            Section {
                if ignoredApps.isEmpty {
                    Text("No ignored apps")
                        .foregroundStyle(.secondary)
                }
                ForEach(ignoredApps, id: \.self) { bundleID in
                    HStack {
                        Text(Self.displayName(for: bundleID))
                        Spacer()
                        Button {
                            ignoredApps.removeAll { $0 == bundleID }
                        } label: {
                            Image(systemName: "minus.circle")
                        }
                        .buttonStyle(.borderless)
                        .help("Stop ignoring this app")
                    }
                }
                Button("Add App…") { addIgnoredApp() }
            } header: {
                Text("Ignored Apps")
            } footer: {
                Text("Shortcuts do nothing while one of these apps is in front.")
                    .foregroundStyle(.secondary)
                    .font(.caption)
            }
            .disabled(!enabled)

            ForEach(WindowAction.Group.allCases) { group in
                Section(group.rawValue) {
                    ForEach(WindowAction.allCases.filter { $0.group == group }) { action in
                        KeyboardShortcuts.Recorder("\(action.title):", name: action.shortcutName)
                    }
                }
                .disabled(!enabled)
            }

            Section {
                Button("Restore Default Shortcuts") { WindowManager.shared.resetShortcuts() }
            } footer: {
                Text("Defaults match Rectangle, so turn one of them off if it is running. If a shortcut does nothing, another app (Raycast, for example) probably already uses it.")
                    .foregroundStyle(.secondary)
                    .font(.caption)
            }
            .disabled(!enabled)
        }
        .accentColor(.effectiveAccent)
        .navigationTitle("Windows")
        .task {
            accessibilityAuthorized = await XPCHelperClient.shared.isAccessibilityAuthorized()
        }
        .onAppear { XPCHelperClient.shared.startMonitoringAccessibilityAuthorization() }
        .onDisappear { XPCHelperClient.shared.stopMonitoringAccessibilityAuthorization() }
        .onReceive(NotificationCenter.default.publisher(for: .accessibilityAuthorizationChanged)) { notification in
            if let granted = notification.userInfo?["granted"] as? Bool {
                accessibilityAuthorized = granted
            }
        }
    }

    private func addIgnoredApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = false
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = "Ignore"
        guard panel.runModal() == .OK, let url = panel.url,
              let bundleID = Bundle(url: url)?.bundleIdentifier,
              !ignoredApps.contains(bundleID)
        else { return }
        ignoredApps.append(bundleID)
    }

    private static func displayName(for bundleID: String) -> String {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return bundleID }
        return FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
    }
}
