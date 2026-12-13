//
//  TaskManagerSettings.swift
//  boringNotch
//

import Defaults
import SwiftUI

struct TaskManagerSettings: View {
    @Default(.taskManagerEnabled) private var enabled
    @Default(.taskManagerInterval) private var interval
    @Default(.taskManagerShowAll) private var showAll
    @Default(.taskManagerSortByMemory) private var sortByMemory

    var body: some View {
        Form {
            Section {
                Toggle("Show a Tasks tab in the notch", isOn: $enabled)
            } footer: {
                Text("Lists running apps with CPU and memory, with Quit and Force Quit. It only reads processes while the Tasks tab is open. It reads other processes through the background helper, and Force Quit only works on your own processes.")
                    .foregroundStyle(.secondary)
                    .font(.caption)
            }
            Section("Defaults") {
                Picker("Refresh every", selection: $interval) {
                    Text("1 second").tag(1.0)
                    Text("2 seconds").tag(2.0)
                    Text("5 seconds").tag(5.0)
                }
                Picker("Show", selection: $showAll) {
                    Text("Apps (helper processes added in)").tag(false)
                    Text("All processes").tag(true)
                }
                Picker("Sort by", selection: $sortByMemory) {
                    Text("CPU").tag(false)
                    Text("Memory").tag(true)
                }
            }
            .disabled(!enabled)
        }
        .accentColor(.effectiveAccent)
        .navigationTitle("Tasks")
    }
}
