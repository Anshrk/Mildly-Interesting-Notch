//
//  ProcessMonitoring.swift
//  BoringNotchXPCHelper
//
//  Reads per-process CPU time and memory with libproc, and ends processes.
//  This lives in the helper because the sandboxed main app cannot read or
//  signal other processes.
//

import Darwin
import Foundation

extension BoringNotchXPCHelper {
    @objc func processSnapshot(with reply: @escaping (Data?) -> Void) {
        var timebase = mach_timebase_info_data_t()
        mach_timebase_info(&timebase)

        let expected = proc_listallpids(nil, 0)
        guard expected > 0 else {
            reply(nil)
            return
        }
        // Slack, because processes can start between the two calls.
        var pids = [pid_t](repeating: 0, count: Int(expected) + 64)
        let filled = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.stride))
        guard filled > 0 else {
            reply(nil)
            return
        }

        var samples: [ProcessSample] = []
        for pid in pids.prefix(min(Int(filled), pids.count)) where pid > 0 {
            if let sample = sample(pid: pid, timebase: timebase) { samples.append(sample) }
        }
        reply(try? JSONEncoder().encode(samples))
    }

    @objc func terminateProcess(pid: Int32, force: Bool, with reply: @escaping (Bool) -> Void) {
        // Never pid 0/1, the helper itself, or anything that is not the user's own process.
        guard pid > 1, pid != getpid(), let info = bsdInfo(pid), info.pbi_uid == getuid() else {
            reply(false)
            return
        }
        reply(kill(pid, force ? SIGKILL : SIGTERM) == 0)
    }

    // MARK: - Helpers

    private func bsdInfo(_ pid: pid_t) -> proc_bsdinfo? {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.stride)
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size else { return nil }
        return info
    }

    private func sample(pid: pid_t, timebase: mach_timebase_info_data_t) -> ProcessSample? {
        // Processes we are not allowed to inspect (other users', system ones) are skipped.
        var usage = rusage_info_v4()
        let status = withUnsafeMutablePointer(to: &usage) {
            $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                proc_pid_rusage(pid, RUSAGE_INFO_V4, $0)
            }
        }
        guard status == 0, let info = bsdInfo(pid) else { return nil }

        var name = ""
        var pathBuffer = [CChar](repeating: 0, count: 4096)
        if proc_pidpath(pid, &pathBuffer, UInt32(pathBuffer.count)) > 0 {
            name = (String(cString: pathBuffer) as NSString).lastPathComponent
        }
        if name.isEmpty {
            var nameBuffer = [CChar](repeating: 0, count: 256)
            _ = proc_name(pid, &nameBuffer, UInt32(nameBuffer.count))
            name = String(cString: nameBuffer)
        }

        // CPU times are in mach ticks, which are not nanoseconds on Apple Silicon.
        let ticks = usage.ri_user_time + usage.ri_system_time
        let nanoseconds = ticks * UInt64(timebase.numer) / UInt64(max(timebase.denom, 1))

        return ProcessSample(
            pid: pid, ppid: Int32(info.pbi_ppid), uid: info.pbi_uid, name: name,
            footprint: usage.ri_phys_footprint, cpuNanoseconds: nanoseconds
        )
    }
}
