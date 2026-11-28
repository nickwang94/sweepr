import AppKit
import Darwin

struct ProcessSample: Identifiable, Hashable {
    let pid: Int32
    let name: String
    let cpu: Double
    let memory: UInt64
    var id: Int32 { pid }
}

/// Samples per-process CPU time and resident memory through libproc.
/// Processes owned by other users (for example root daemons) are not readable without privileges and are skipped.
final class ProcessProbe {
    private var lastCPUTime: [Int32: UInt64] = [:]
    private var lastSampleTime: UInt64 = 0
    private let timebase: (numer: UInt64, denom: UInt64) = {
        var info = mach_timebase_info_data_t()
        mach_timebase_info(&info)
        return (UInt64(info.numer), UInt64(max(info.denom, 1)))
    }()

    func sample() -> [ProcessSample] {
        let capacity = Int(proc_listallpids(nil, 0)) + 64
        guard capacity > 64 else { return [] }
        var pids = [Int32](repeating: 0, count: capacity)
        let count = Int(proc_listallpids(&pids, Int32(capacity * MemoryLayout<Int32>.size)))
        guard count > 0 else { return [] }

        let now = mach_absolute_time()
        let elapsed = lastSampleTime == 0 ? 0 : toNanoseconds(now - lastSampleTime)
        var nextCPUTime: [Int32: UInt64] = [:]
        var samples: [ProcessSample] = []
        samples.reserveCapacity(count)

        for pid in pids.prefix(count) where pid > 0 {
            var info = proc_taskinfo()
            let size = Int32(MemoryLayout<proc_taskinfo>.size)
            guard proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &info, size) == size else { continue }
            let cpuTime = toNanoseconds(info.pti_total_user + info.pti_total_system)
            nextCPUTime[pid] = cpuTime
            var cpu = 0.0
            if elapsed > 0, let previous = lastCPUTime[pid], cpuTime >= previous {
                cpu = Double(cpuTime - previous) / Double(elapsed)
            }
            samples.append(ProcessSample(pid: pid, name: Self.name(of: pid), cpu: cpu, memory: info.pti_resident_size))
        }

        lastCPUTime = nextCPUTime
        lastSampleTime = now
        return samples
    }

    private func toNanoseconds(_ ticks: UInt64) -> UInt64 {
        ticks.multipliedReportingOverflow(by: timebase.numer).overflow
            ? ticks / timebase.denom * timebase.numer
            : ticks * timebase.numer / timebase.denom
    }

    private static func name(of pid: Int32) -> String {
        if let app = NSRunningApplication(processIdentifier: pid), let name = app.localizedName {
            return name
        }
        var buffer = [CChar](repeating: 0, count: 1024)
        if proc_name(pid, &buffer, UInt32(buffer.count)) > 0 {
            return String(cString: buffer)
        }
        return "\(pid)"
    }
}
