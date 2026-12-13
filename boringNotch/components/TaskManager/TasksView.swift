//
//  TasksView.swift
//  boringNotch
//
//  Tasks tab: the busiest apps by CPU or memory, with Quit and Force Quit.
//

import Defaults
import SwiftUI

struct TasksView: View {
    @ObservedObject var monitor = ProcessMonitor.shared
    @Default(.taskManagerSortByMemory) private var sortByMemory
    @Default(.taskManagerShowAll) private var showAll

    private var sortedRows: [TaskRow] {
        let sorted = monitor.rows.sorted {
            sortByMemory ? $0.memoryBytes > $1.memoryBytes : $0.cpuPercent > $1.cpuPercent
        }
        return Array(sorted.prefix(40))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Text("Tasks")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.gray)
                Spacer()
                chip("Apps", selected: !showAll) { showAll = false }
                chip("All", selected: showAll) { showAll = true }
                Divider().frame(height: 12)
                chip("CPU", selected: !sortByMemory) { sortByMemory = false }
                chip("Memory", selected: sortByMemory) { sortByMemory = true }
            }

            if sortedRows.isEmpty {
                Text("Reading processes…")
                    .font(.system(size: 12))
                    .foregroundStyle(.gray)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: 2) {
                        ForEach(sortedRows) { row in
                            TaskRowView(row: row, icon: monitor.icon(for: row.id))
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear { monitor.start() }
        .onDisappear { monitor.stop() }
        .onChange(of: showAll) { _, _ in monitor.refreshNow() }
    }

    private func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: selected ? .semibold : .regular))
                .foregroundStyle(selected ? .white : .gray)
        }
        .buttonStyle(.plain)
    }
}

private struct TaskRowView: View {
    let row: TaskRow
    let icon: NSImage?
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 8) {
            Group {
                if let icon {
                    Image(nsImage: icon).resizable().aspectRatio(contentMode: .fit)
                } else {
                    Image(systemName: row.isApp ? "app" : "gearshape")
                        .foregroundStyle(.gray)
                }
            }
            .frame(width: 16, height: 16)

            Text(row.name)
                .font(.system(size: 12))
                .foregroundStyle(.white)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 4)

            if hovering && row.canEnd {
                Button { ProcessMonitor.shared.quit(row) } label: {
                    Image(systemName: "xmark.circle").foregroundStyle(.gray)
                }
                .buttonStyle(.plain)
                .help("Quit")
                Button { ProcessMonitor.shared.forceQuit(row) } label: {
                    Image(systemName: "bolt.circle").foregroundStyle(.orange)
                }
                .buttonStyle(.plain)
                .help("Force Quit")
            }

            Text(String(format: "%.1f%%", row.cpuPercent))
                .font(.system(size: 11).monospacedDigit())
                .foregroundStyle(row.cpuPercent > 50 ? .orange : .gray)
                .frame(width: 52, alignment: .trailing)
            Text(ByteCountFormatter.string(fromByteCount: Int64(row.memoryBytes), countStyle: .memory))
                .font(.system(size: 11).monospacedDigit())
                .foregroundStyle(.gray)
                .frame(width: 66, alignment: .trailing)
        }
        .padding(.horizontal, 8)
        .frame(height: 26)
        .background(RoundedRectangle(cornerRadius: 6).fill(hovering ? Color.white.opacity(0.1) : Color.clear))
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
    }
}
