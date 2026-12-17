//
//  TabSelectionView.swift
//  boringNotch
//
//  Created by Hugo Persson on 2024-08-25.
//

import Defaults
import SwiftUI

struct TabModel: Identifiable {
    var id: String { label }
    let label: String
    let icon: String
    let view: NotchViews
}

/// The tabs currently shown. The Notes tab only appears when floating notes and its tab are enabled.
@MainActor var tabs: [TabModel] {
    var result = [
        TabModel(label: "Home", icon: "house.fill", view: .home),
        TabModel(label: "Shelf", icon: "tray.fill", view: .shelf),
        TabModel(label: "Clipboard", icon: "doc.on.clipboard.fill", view: .clipboard),
        TabModel(label: "Camera", icon: "web.camera.fill", view: .camera),
    ]
    if Defaults[.floatingNotesEnabled] && Defaults[.floatingNotesShowTab] {
        result.append(TabModel(label: "Notes", icon: "note.text", view: .notes))
    }
    if Defaults[.mixerEnabled] {
        result.append(TabModel(label: "Volume", icon: "speaker.wave.2.fill", view: .mixer))
    }
    if Defaults[.pluginsEnabled] && PluginManager.shared.hasEnabledPlugins {
        result.append(TabModel(label: "Plugins", icon: "puzzlepiece.extension.fill", view: .plugins))
    }
    if ScreenRecordingManager.shared.isActive {
        result.insert(TabModel(label: "Recording", icon: "record.circle", view: .recording), at: 0)
    }
    if ScreenshotSession.shared.hasPending {
        // First, so it is never pushed under the camera cutout by the other tabs.
        result.insert(TabModel(label: "Screenshot", icon: "camera.viewfinder", view: .screenshot), at: 0)
    }
    return result
}

struct TabSelectionView: View {
    @ObservedObject var coordinator = BoringViewCoordinator.shared
    @Default(.floatingNotesEnabled) private var notesEnabled
    @Default(.floatingNotesShowTab) private var notesTab
    @Default(.mixerEnabled) private var mixerTab
    @Default(.pluginsEnabled) private var pluginsTab
    @ObservedObject private var pluginManager = PluginManager.shared
    @ObservedObject private var screenshotSession = ScreenshotSession.shared
    @ObservedObject private var recorder = ScreenRecordingManager.shared
    @Namespace var animation
    /// Reads the tab list in `body` so toggling the setting re-renders the row.
    private var currentTabs: [TabModel] { _ = notesEnabled; _ = notesTab; _ = mixerTab; _ = pluginsTab; _ = pluginManager.plugins; _ = screenshotSession.pending; _ = recorder.state; return tabs }
    var body: some View {
        HStack(spacing: 0) {
            ForEach(currentTabs) { tab in
                    TabButton(label: tab.label, icon: tab.icon, selected: coordinator.currentView == tab.view, horizontalPadding: currentTabs.count > 6 ? 4 : (currentTabs.count > 5 ? 8 : (currentTabs.count > 4 ? 11 : 15))) {
                        coordinator.selectTab(tab.view)
                    }
                    .frame(height: 26)
                    .foregroundStyle(tab.view == coordinator.currentView ? .white : .gray)
                    .background {
                        if tab.view == coordinator.currentView {
                            Capsule()
                                .fill(coordinator.currentView == tab.view ? Color(nsColor: .secondarySystemFill) : Color.clear)
                                .matchedGeometryEffect(id: "capsule", in: animation)
                        } else {
                            Capsule()
                                .fill(coordinator.currentView == tab.view ? Color(nsColor: .secondarySystemFill) : Color.clear)
                                .matchedGeometryEffect(id: "capsule", in: animation)
                                .hidden()
                        }
                    }
            }
        }
        .clipShape(Capsule())
        .onChange(of: currentTabs.map(\.view)) { _, views in
            // The Plugins tab can go away (last plugin off, master switch off) while it is showing.
            if coordinator.currentView == .plugins && !views.contains(.plugins) { coordinator.currentView = .home }
        }
    }
}

#Preview {
    BoringHeader().environmentObject(BoringViewModel())
}
