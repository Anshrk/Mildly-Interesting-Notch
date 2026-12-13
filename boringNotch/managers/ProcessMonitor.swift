//
//  ProcessMonitor.swift
//  boringNotch
//
//  Samples running processes through the XPC helper and turns them into rows
//  for the Tasks tab. It only polls while the tab is on screen.
//

import AppKit
import Defaults

struct TaskRow: Identifiable, Equatable {
    let id: Int32  // pid
    var name: String
    var cpuPercent: Double
    var memoryBytes: UInt64
    var isApp: Bool
    var canEnd: Bool
}

@MainActor
final class ProcessMonitor: ObservableObject {
    static let shared = ProcessMonitor()

    @Published private(set) var rows: [TaskRow] = []

    private var task: Task<Void, Never>?
    private var previous: [Int32: (cpu: UInt64, at: UInt64)] = [:]
    private var icons: [Int32: NSImage] = [:]

    private init() {}

    // MARK: - Polling

    func start() {
        guard task == nil else { return }
        task = Task { [weak self] in
            // A second quick sample right away, because CPU % needs two samples.
            await self?.refresh()
            try? await Task.sleep(for: .milliseconds(600))
            while !Task.isCancelled {
                await self?.refresh()
                let interval = Defaults[.taskManagerInterval]
                try? await Task.sleep(for: .seconds(interval))
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
        previous = [:]
        icons = [:]
    }

    func refreshNow() {
        Task { await refresh() }
    }

    func icon(for pid: Int32) -> NSImage? { icons[pid] }

    // MARK: - Building rows

    private func refresh() async {
        let samples = await XPCHelperClient.shared.processSnapshot()
        guard !samples.isEmpty else { return }
        let now = DispatchTime.now().uptimeNanoseconds

        // CPU % of one core over the time since the last sample, like Activity Monitor.
        var cpu: [Int32: Double] = [:]
        for sample in samples {
            if let last = previous[sample.pid], now > last.at, sample.cpuNanoseconds >= last.cpu {
                cpu[sample.pid] = Double(sample.cpuNanoseconds - last.cpu) / Double(now - last.at) * 100
            } else {
                cpu[sample.pid] = 0
            }
        }
        previous = Dictionary(uniqueKeysWithValues: samples.map { ($0.pid, (cpu: $0.cpuNanoseconds, at: now)) })

        let apps = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }
        let appsByPID = Dictionary(uniqueKeysWithValues: apps.map { ($0.processIdentifier, $0) })
        for app in apps { icons[app.processIdentifier] = app.icon }

        let myPID = getpid()
        let myUID = getuid()
        func canEnd(_ s: ProcessSample) -> Bool { s.uid == myUID && s.pid > 1 && s.pid != myPID }

        if Defaults[.taskManagerShowAll] {
            rows = samples.map { s in
                TaskRow(
                    id: s.pid,
                    name: appsByPID[s.pid]?.localizedName ?? s.name,
                    cpuPercent: cpu[s.pid] ?? 0,
                    memoryBytes: s.footprint,
                    isApp: appsByPID[s.pid] != nil,
                    canEnd: canEnd(s)
                )
            }
        } else {
            // Apps view: add each helper process (renderers, GPU processes, ...) to the app that started it.
            let parent = Dictionary(uniqueKeysWithValues: samples.map { ($0.pid, $0.ppid) })
            func owner(of pid: Int32) -> Int32? {
                var current = pid
                for _ in 0..<12 {
                    if appsByPID[current] != nil { return current }
                    guard let next = parent[current], next > 1, next != current else { return nil }
                    current = next
                }
                return nil
            }
            var totals: [Int32: (cpu: Double, memory: UInt64)] = [:]
            for s in samples {
                guard let root = owner(of: s.pid) else { continue }
                var entry = totals[root] ?? (0, 0)
                entry.cpu += cpu[s.pid] ?? 0
                entry.memory += s.footprint
                totals[root] = entry
            }
            let byPID = Dictionary(uniqueKeysWithValues: samples.map { ($0.pid, $0) })
            rows = totals.compactMap { pid, total in
                guard let app = appsByPID[pid], let sample = byPID[pid] else { return nil }
                return TaskRow(
                    id: pid, name: app.localizedName ?? sample.name,
                    cpuPercent: total.cpu, memoryBytes: total.memory,
                    isApp: true, canEnd: canEnd(sample)
                )
            }
        }
    }

    // MARK: - Ending tasks

    /// Asks the app to quit normally (it can still ask to save). Other processes get SIGTERM.
    func quit(_ row: TaskRow) {
        if let app = NSRunningApplication(processIdentifier: row.id) {
            app.terminate()
        } else {
            Task { _ = await XPCHelperClient.shared.terminateProcess(pid: row.id, force: false) }
        }
        scheduleRefresh()
    }

    /// Kills the process immediately, after confirming. Unsaved work is lost.
    func forceQuit(_ row: TaskRow) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Force quit \(row.name)?"
        alert.informativeText = "It will close immediately and unsaved changes will be lost."
        alert.addButton(withTitle: "Force Quit")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }

        Task {
            let ended = await XPCHelperClient.shared.terminateProcess(pid: row.id, force: true)
            if !ended { NSSound.beep() }
            scheduleRefresh()
        }
    }

    private func scheduleRefresh() {
        Task {
            try? await Task.sleep(for: .milliseconds(700))
            await refresh()
        }
    }
}
