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
var tabs: [TabModel] {
    var result = [
        TabModel(label: "Home", icon: "house.fill", view: .home),
        TabModel(label: "Shelf", icon: "tray.fill", view: .shelf),
        TabModel(label: "Clipboard", icon: "doc.on.clipboard.fill", view: .clipboard),
        TabModel(label: "Camera", icon: "web.camera.fill", view: .camera),
    ]
    if Defaults[.floatingNotesEnabled] && Defaults[.floatingNotesShowTab] {
        result.append(TabModel(label: "Notes", icon: "note.text", view: .notes))
    }
    if Defaults[.taskManagerEnabled] {
        result.append(TabModel(label: "Tasks", icon: "cpu.fill", view: .tasks))
    }
    if Defaults[.mixerEnabled] {
        result.append(TabModel(label: "Volume", icon: "speaker.wave.2.fill", view: .mixer))
    }
    return result
}

struct TabSelectionView: View {
    @ObservedObject var coordinator = BoringViewCoordinator.shared
    @Default(.floatingNotesEnabled) private var notesEnabled
    @Default(.floatingNotesShowTab) private var notesTab
    @Default(.taskManagerEnabled) private var tasksTab
    @Default(.mixerEnabled) private var mixerTab
    @Namespace var animation
    /// Reads the tab list in `body` so toggling the setting re-renders the row.
    private var currentTabs: [TabModel] { _ = notesEnabled; _ = notesTab; _ = tasksTab; _ = mixerTab; return tabs }
    var body: some View {
        HStack(spacing: 0) {
            ForEach(currentTabs) { tab in
                    TabButton(label: tab.label, icon: tab.icon, selected: coordinator.currentView == tab.view, horizontalPadding: currentTabs.count > 6 ? 6 : (currentTabs.count > 5 ? 8 : (currentTabs.count > 4 ? 11 : 15))) {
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
    }
}

#Preview {
    BoringHeader().environmentObject(BoringViewModel())
}
