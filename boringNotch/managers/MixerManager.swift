//
//  MixerManager.swift
//  boringNotch
//
//  Per-app volume and output device choice for the Volume tab. The audio work
//  itself is done by the XPC helper (see AppVolumeMixer.swift there).
//

import AppKit
import CoreAudio
import Defaults

struct MixerApp: Identifiable, Equatable {
    let id: String  // bundle identifier
    var name: String
    var pid: Int32
    var icon: NSImage?
    var outputting: Bool
    var gain: Double
    /// The helper could not control this app (no permission, or it cannot be tapped).
    var unavailable: Bool
}

struct OutputDevice: Identifiable, Hashable {
    let id: AudioObjectID
    let name: String
}

@MainActor
final class MixerManager: ObservableObject {
    static let shared = MixerManager()

    @Published private(set) var apps: [MixerApp] = []
    @Published private(set) var outputDevices: [OutputDevice] = []
    @Published private(set) var defaultDeviceID: AudioObjectID = 0

    private var task: Task<Void, Never>?
    /// What to restore when un-muting.
    private var gainBeforeMute: [String: Double] = [:]

    private init() {}

    // MARK: - Polling (only while the Volume tab is open)

    /// Apps that were playing at the last refresh, to notice when one starts.
    private var previouslyOutputting: Set<String> = []

    func start() {
        guard task == nil else { return }
        task = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refresh()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
    }

    private func refresh() async {
        loadOutputDevices()
        guard let snapshot = await XPCHelperClient.shared.mixerSnapshot() else { return }

        let saved = Defaults[.mixerAppGains]
        let running = NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && $0.bundleIdentifier != nil
        }

        var result: [MixerApp] = []
        var nowOutputting: Set<String> = []
        for app in running {
            guard let key = app.bundleIdentifier else { continue }
            let pid = app.processIdentifier
            let owned = snapshot.processes.filter {
                $0.pid == pid || $0.responsiblePID == pid
                    || $0.bundleID == key || $0.bundleID.hasPrefix(key + ".")
            }
            guard !owned.isEmpty else { continue }

            let outputting = owned.contains { $0.outputting }
            let gain = saved[key] ?? 1
            let session = snapshot.sessions.first { $0.key == key }
            let failed = session?.failed == true
            let wasOutputting = previouslyOutputting.contains(key)

            // Show apps that are playing, or that have a volume set so it can be changed back.
            guard outputting || gain < 1 || session != nil else { continue }
            result.append(MixerApp(
                id: key, name: app.localizedName ?? key, pid: pid, icon: app.icon,
                outputting: outputting, gain: gain, unavailable: Self.showsUnavailable(failed: failed, outputting: outputting)
            ))
            if outputting { nowOutputting.insert(key) }

            // A saved volume is applied again when the app starts playing, even after a relaunch.
            if Self.shouldReapply(gain: gain, outputting: outputting, hasSession: session != nil, failed: failed, wasOutputting: wasOutputting) {
                _ = await XPCHelperClient.shared.setAppVolume(key: key, mainPID: pid, gain: Float(gain))
            }
        }
        previouslyOutputting = nowOutputting
        apps = result.sorted {
            if $0.outputting != $1.outputting { return $0.outputting }
            return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    // MARK: - Rules

    /// The "allow System Audio Recording" warning only makes sense for an app that is playing sound.
    static func showsUnavailable(failed: Bool, outputting: Bool) -> Bool { failed && outputting }

    /// Whether to apply a saved volume to an app now. It applies when the app is playing below 100%
    /// and has no tap yet. A tap that failed is not retried every refresh, only when the app has just
    /// started playing, so a real permission problem does not retry every two seconds.
    static func shouldReapply(gain: Double, outputting: Bool, hasSession: Bool, failed: Bool, wasOutputting: Bool) -> Bool {
        guard gain < 1, outputting, !hasSession else { return false }
        return !failed || !wasOutputting
    }

    // MARK: - Changing volume

    func setGain(_ gain: Double, for app: MixerApp) {
        let clamped = max(0, min(gain, 1))
        var saved = Defaults[.mixerAppGains]
        if clamped >= 0.999 { saved[app.id] = nil } else { saved[app.id] = clamped }
        Defaults[.mixerAppGains] = saved

        if let index = apps.firstIndex(where: { $0.id == app.id }) {
            apps[index].gain = clamped
            apps[index].unavailable = false
        }
        Task {
            let ok = await XPCHelperClient.shared.setAppVolume(key: app.id, mainPID: app.pid, gain: Float(clamped))
            // Failing to tap an app that is not playing is normal: there is nothing to tap yet, and
            // the saved volume is applied when it starts. Only a playing app points to a permission problem.
            if !ok, let index = apps.firstIndex(where: { $0.id == app.id }) {
                apps[index].unavailable = Self.showsUnavailable(failed: true, outputting: apps[index].outputting)
            }
        }
    }

    func toggleMute(_ app: MixerApp) {
        if app.gain > 0 {
            gainBeforeMute[app.id] = app.gain
            setGain(0, for: app)
        } else {
            setGain(gainBeforeMute[app.id] ?? 1, for: app)
        }
    }

    /// Puts every app back to 100% and removes all taps.
    func resetAll() {
        Defaults[.mixerAppGains] = [:]
        gainBeforeMute = [:]
        for index in apps.indices { apps[index].gain = 1; apps[index].unavailable = false }
        Task { await XPCHelperClient.shared.resetAppVolumes() }
    }

    // MARK: - Output devices

    private func loadOutputDevices() {
        let system = AudioObjectID(kAudioObjectSystemObject)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr else { return }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &ids) == noErr else { return }

        outputDevices = ids.compactMap { id in
            // Only devices that can play sound.
            var streams = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyStreams,
                mScope: kAudioDevicePropertyScopeOutput, mElement: kAudioObjectPropertyElementMain
            )
            var streamSize: UInt32 = 0
            guard AudioObjectGetPropertyDataSize(id, &streams, 0, nil, &streamSize) == noErr, streamSize > 0
            else { return nil }

            var nameAddress = AudioObjectPropertyAddress(
                mSelector: kAudioObjectPropertyName,
                mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain
            )
            var name: Unmanaged<CFString>?
            var nameSize = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
            guard AudioObjectGetPropertyData(id, &nameAddress, 0, nil, &nameSize, &name) == noErr,
                  let string = name?.takeRetainedValue() as String?
            else { return nil }
            return OutputDevice(id: id, name: string)
        }

        var defaultAddress = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain
        )
        var device = AudioObjectID(0)
        var deviceSize = UInt32(MemoryLayout<AudioObjectID>.size)
        if AudioObjectGetPropertyData(system, &defaultAddress, 0, nil, &deviceSize, &device) == noErr {
            defaultDeviceID = device
        }
    }

    func selectOutputDevice(_ device: OutputDevice) {
        var id = device.id
        let system = AudioObjectID(kAudioObjectSystemObject)
        // Both the normal output and the one used for system sounds, like the Sound settings do.
        for selector in [kAudioHardwarePropertyDefaultOutputDevice, kAudioHardwarePropertyDefaultSystemOutputDevice] {
            var address = AudioObjectPropertyAddress(
                mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain
            )
            AudioObjectSetPropertyData(system, &address, 0, nil, UInt32(MemoryLayout<AudioObjectID>.size), &id)
        }
        defaultDeviceID = device.id
    }
}
