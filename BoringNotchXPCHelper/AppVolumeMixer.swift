//
//  AppVolumeMixer.swift
//  BoringNotchXPCHelper
//
//  Per-app volume with Core Audio process taps. For an app whose volume is not
//  100%: a tap captures its audio and mutes the original, and the captured audio
//  is played to the current output device at the chosen gain.
//
//  Fail-safes: a volume of 100% removes the tap entirely; if a tap receives only
//  silence from an app that is playing (what a denied permission looks like) it
//  is removed so the app is never left muted; all taps end when the helper does.
//

import AudioToolbox
import CoreAudio
import Foundation
import os

private let mixerLog = Logger(subsystem: "mildlyinteresting.notch", category: "mixer")

// MARK: - Core Audio helpers

private let systemObject = AudioObjectID(kAudioObjectSystemObject)

private func audioProperty<T>(
    _ object: AudioObjectID, _ selector: AudioObjectPropertySelector, as type: T.Type,
    qualifier: UnsafeMutableRawPointer? = nil, qualifierSize: UInt32 = 0, default initial: T
) -> T? {
    var address = AudioObjectPropertyAddress(
        mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain
    )
    var value = initial
    var size = UInt32(MemoryLayout<T>.size)
    let status = AudioObjectGetPropertyData(object, &address, qualifierSize, qualifier, &size, &value)
    return status == noErr ? value : nil
}

/// macOS's own "which app is this process working for" lookup. It is a private function, so it is
/// looked up by name at runtime; if it ever disappears we fall back to matching by bundle id.
private let responsiblePIDLookup: (@convention(c) (pid_t) -> pid_t)? = {
    guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "responsibility_get_pid_responsible_for_pid")
    else { return nil }
    return unsafeBitCast(symbol, to: (@convention(c) (pid_t) -> pid_t).self)
}()

private func responsiblePID(of pid: pid_t) -> pid_t {
    guard let lookup = responsiblePIDLookup else { return pid }
    let result = lookup(pid)
    return result > 0 ? result : pid
}

private struct AudioProcessObject {
    var object: AudioObjectID
    var pid: pid_t
    var responsiblePID: pid_t
    var bundleID: String
    var outputting: Bool
}

private func allAudioProcesses() -> [AudioProcessObject] {
    var address = AudioObjectPropertyAddress(
        mSelector: kAudioHardwarePropertyProcessObjectList,
        mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain
    )
    var size: UInt32 = 0
    guard AudioObjectGetPropertyDataSize(systemObject, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
    var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
    guard AudioObjectGetPropertyData(systemObject, &address, 0, nil, &size, &ids) == noErr else { return [] }

    return ids.compactMap { id in
        guard let pid = audioProperty(id, kAudioProcessPropertyPID, as: pid_t.self, default: 0) else { return nil }
        let running = audioProperty(id, kAudioProcessPropertyIsRunningOutput, as: UInt32.self, default: 0) ?? 0
        var bundle = ""
        if let value = audioProperty(id, kAudioProcessPropertyBundleID, as: Unmanaged<CFString>?.self, default: nil),
           let string = value {
            bundle = string.takeRetainedValue() as String
        }
        return AudioProcessObject(
            object: id, pid: pid, responsiblePID: responsiblePID(of: pid), bundleID: bundle, outputting: running != 0
        )
    }
}

/// The app's own process plus its helper processes (for example `com.brave.Browser.helper`).
private func processes(forKey key: String, mainPID: pid_t) -> [AudioProcessObject] {
    allAudioProcesses().filter {
        $0.pid == mainPID || $0.responsiblePID == mainPID
            || $0.bundleID == key || $0.bundleID.hasPrefix(key + ".")
    }
}

private func defaultOutputUID() -> String? {
    guard let device = audioProperty(systemObject, kAudioHardwarePropertyDefaultOutputDevice, as: AudioObjectID.self, default: 0),
          device != 0,
          let uid = audioProperty(device, kAudioDevicePropertyDeviceUID, as: Unmanaged<CFString>?.self, default: nil),
          let string = uid
    else { return nil }
    return string.takeRetainedValue() as String
}

// MARK: - One tap

/// Plain boxes read by the audio thread. A stale read for a moment is harmless here.
private final class FloatBox {
    var value: Float
    init(_ value: Float) { self.value = value }
}

@available(macOS 14.2, *)
private final class TapSession {
    let key: String
    let mainPID: pid_t
    let objects: Set<AudioObjectID>
    let gain: FloatBox
    let peak = FloatBox(0)
    let created = Date()

    private var tapID = AudioObjectID(kAudioObjectUnknown)
    private var aggregateID = AudioObjectID(kAudioObjectUnknown)
    private var procID: AudioDeviceIOProcID?

    init?(key: String, mainPID: pid_t, objects: [AudioObjectID], gain: Float) {
        self.key = key
        self.mainPID = mainPID
        self.objects = Set(objects)
        self.gain = FloatBox(gain)

        guard let outputUID = defaultOutputUID() else {
            mixerLog.notice("tap \(key, privacy: .public): no default output device")
            return nil
        }

        let description = CATapDescription(stereoMixdownOfProcesses: objects)
        description.uuid = UUID()
        description.muteBehavior = .mutedWhenTapped  // the original is silenced while the tap runs
        description.name = "Mixer: \(key)"
        let tapStatus = AudioHardwareCreateProcessTap(description, &tapID)
        guard tapStatus == noErr else {
            mixerLog.notice("tap \(key, privacy: .public): create tap failed, status \(tapStatus, privacy: .public)")
            return nil
        }

        let aggregate: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Mixer \(key)",
            kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceMainSubDeviceKey: outputUID,
            kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: outputUID]],
            kAudioAggregateDeviceTapListKey: [[
                kAudioSubTapUIDKey: description.uuid.uuidString,
                kAudioSubTapDriftCompensationKey: true,
            ]],
        ]
        let aggregateStatus = AudioHardwareCreateAggregateDevice(aggregate as CFDictionary, &aggregateID)
        guard aggregateStatus == noErr else {
            mixerLog.notice("tap \(key, privacy: .public): create aggregate failed, status \(aggregateStatus, privacy: .public)")
            stop()
            return nil
        }

        let gainBox = self.gain
        let peakBox = self.peak
        let status = AudioDeviceCreateIOProcIDWithBlock(&procID, aggregateID, nil) { _, input, _, output, _ in
            let inputs = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
            let outputs = UnsafeMutableAudioBufferListPointer(output)
            let g = gainBox.value
            for index in 0..<outputs.count {
                guard let destination = outputs[index].mData?.assumingMemoryBound(to: Float.self) else { continue }
                let outCount = Int(outputs[index].mDataByteSize) / MemoryLayout<Float>.size
                guard index < inputs.count, let source = inputs[index].mData?.assumingMemoryBound(to: Float.self) else {
                    for k in 0..<outCount { destination[k] = 0 }
                    continue
                }
                let inCount = Int(inputs[index].mDataByteSize) / MemoryLayout<Float>.size
                let n = min(inCount, outCount)
                var p: Float = 0
                for k in 0..<n {
                    p = max(p, abs(source[k]))
                    destination[k] = source[k] * g
                }
                if n < outCount { for k in n..<outCount { destination[k] = 0 } }
                if p > peakBox.value { peakBox.value = p }
            }
        }
        let startStatus = status == noErr && procID != nil ? AudioDeviceStart(aggregateID, procID) : status
        guard startStatus == noErr else {
            mixerLog.notice("tap \(key, privacy: .public): start failed, status \(startStatus, privacy: .public)")
            stop()
            return nil
        }
        mixerLog.notice("tap \(key, privacy: .public): started on \(objects.count, privacy: .public) process(es)")
    }

    func stop() {
        if let procID, aggregateID != kAudioObjectUnknown {
            AudioDeviceStop(aggregateID, procID)
            AudioDeviceDestroyIOProcID(aggregateID, procID)
        }
        procID = nil
        if aggregateID != kAudioObjectUnknown { AudioHardwareDestroyAggregateDevice(aggregateID) }
        if tapID != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tapID) }
        aggregateID = AudioObjectID(kAudioObjectUnknown)
        tapID = AudioObjectID(kAudioObjectUnknown)
    }
}

// MARK: - Registry

@available(macOS 14.2, *)
final class AppVolumeMixer {
    static let shared = AppVolumeMixer()

    private let queue = DispatchQueue(label: "mixer.registry")
    private var sessions: [String: TapSession] = [:]
    private var failed: Set<String> = []
    /// Apps we have heard real sound from through a tap. A permission problem is silent from the start, so an app
    /// that has been heard once is never treated as denied, however quiet it gets later (a pause, a quiet intro).
    private var heardSound: Set<String> = []
    private var timer: DispatchSourceTimer?
    private var listenerInstalled = false

    private init() {}

    func snapshot() -> MixerSnapshot {
        queue.sync {
            let processes = allAudioProcesses().map {
                AudioProcessInfo(
                    pid: $0.pid, bundleID: $0.bundleID, responsiblePID: $0.responsiblePID, outputting: $0.outputting
                )
            }
            var sessionInfo = sessions.map { MixerSession(key: $0.key, gain: $0.value.gain.value, failed: false) }
            sessionInfo += failed.map { MixerSession(key: $0, gain: 1, failed: true) }
            return MixerSnapshot(processes: processes, sessions: sessionInfo)
        }
    }

    func setVolume(key: String, mainPID: pid_t, gain: Float) -> Bool {
        queue.sync {
            failed.remove(key)
            // 100% means no tap at all, so normal playback is never touched.
            if gain >= 0.999 {
                sessions[key]?.stop()
                sessions[key] = nil
                stopTimerIfIdle()
                return true
            }
            if let existing = sessions[key] {
                existing.gain.value = gain
                return true
            }
            let objects = processes(forKey: key, mainPID: mainPID).map(\.object)
            guard !objects.isEmpty,
                  let session = TapSession(key: key, mainPID: mainPID, objects: objects, gain: gain)
            else {
                mixerLog.notice("setVolume \(key, privacy: .public): could not tap, \(objects.count, privacy: .public) matching process(es)")
                failed.insert(key)
                return false
            }
            sessions[key] = session
            startTimer()
            installOutputListener()
            return true
        }
    }

    func resetAll() -> Bool {
        queue.sync {
            sessions.values.forEach { $0.stop() }
            sessions = [:]
            failed = []
            heardSound = []
            stopTimerIfIdle()
            return true
        }
    }

    // MARK: Housekeeping (runs on `queue`)

    private func startTimer() {
        guard timer == nil else { return }
        let source = DispatchSource.makeTimerSource(queue: queue)
        source.schedule(deadline: .now() + 2, repeating: 2)
        source.setEventHandler { [weak self] in self?.tick() }
        source.resume()
        timer = source
    }

    private func stopTimerIfIdle() {
        guard sessions.isEmpty else { return }
        timer?.cancel()
        timer = nil
    }

    /// Picks up helper processes that started later, and removes taps that only hear silence.
    private func tick() {
        for (key, session) in sessions {
            let current = processes(forKey: key, mainPID: session.mainPID)

            let playing = current.contains { $0.outputting }
            if session.peak.value > 0 { heardSound.insert(key) }
            if playing, session.peak.value == 0, !heardSound.contains(key), Date().timeIntervalSince(session.created) > 5 {
                // The app is playing but we hear nothing: most likely no permission. Give its sound back.
                mixerLog.notice("tap \(key, privacy: .public): heard only silence from a playing app, removing it")
                session.stop()
                sessions[key] = nil
                failed.insert(key)
                continue
            }

            if Set(current.map(\.object)) != session.objects, !current.isEmpty {
                let gain = session.gain.value
                session.stop()
                if let rebuilt = TapSession(key: key, mainPID: session.mainPID, objects: current.map(\.object), gain: gain) {
                    sessions[key] = rebuilt
                } else {
                    sessions[key] = nil
                    failed.insert(key)
                }
            }
        }
        stopTimerIfIdle()
    }

    /// Headphones plugged in, or a new output chosen: rebuild every tap so it plays to the new device.
    private func installOutputListener() {
        guard !listenerInstalled else { return }
        listenerInstalled = true
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain
        )
        AudioObjectAddPropertyListenerBlock(systemObject, &address, queue) { [weak self] _, _ in
            guard let self else { return }
            for (key, session) in self.sessions {
                let gain = session.gain.value
                session.stop()
                let objects = processes(forKey: key, mainPID: session.mainPID).map(\.object)
                if !objects.isEmpty,
                   let rebuilt = TapSession(key: key, mainPID: session.mainPID, objects: objects, gain: gain) {
                    self.sessions[key] = rebuilt
                } else {
                    self.sessions[key] = nil
                    self.failed.insert(key)
                }
            }
            self.stopTimerIfIdle()
        }
    }
}

// MARK: - XPC entry points

extension BoringNotchXPCHelper {
    // Process taps exist from macOS 14.2; on 14.0 and 14.1 the mixer reports "unavailable".

    @objc func mixerSnapshot(with reply: @escaping (Data?) -> Void) {
        guard #available(macOS 14.2, *) else {
            reply(nil)
            return
        }
        reply(try? JSONEncoder().encode(AppVolumeMixer.shared.snapshot()))
    }

    @objc func setAppVolume(key: String, mainPID: Int32, gain: Float, with reply: @escaping (Bool) -> Void) {
        guard #available(macOS 14.2, *) else {
            reply(false)
            return
        }
        reply(AppVolumeMixer.shared.setVolume(key: key, mainPID: mainPID, gain: max(0, min(gain, 1))))
    }

    @objc func resetAppVolumes(with reply: @escaping (Bool) -> Void) {
        guard #available(macOS 14.2, *) else {
            reply(true)
            return
        }
        reply(AppVolumeMixer.shared.resetAll())
    }
}
