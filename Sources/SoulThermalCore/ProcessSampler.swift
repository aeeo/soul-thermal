import SoulThermalSys
import Darwin
import Foundation

public struct ProcTick: Equatable {
    public var pid: Int32
    public var name: String
    public var cpuTime: UInt64
}

public struct ProcessSnapshot {
    public var total: Int
    public var readable: Int
    public var failed: Int
    public var entries: [ProcTick]
}

/// 进程 CPU：两次 proc_pid_rusage 的 user+system 差值；读不到的 pid 跳过并计数，不按 0 算。
public enum ProcessSampler {
    public static let nameCap = 128

    public static let timebase: (numer: UInt64, denom: UInt64) = {
        var info = mach_timebase_info_data_t()
        mach_timebase_info(&info)
        return (UInt64(info.numer), UInt64(info.denom))
    }()

    public static func snapshot(maxPids: Int = 8192) -> ProcessSnapshot {
        var pids = [Int32](repeating: 0, count: maxPids)
        let count = Int(st_list_pids(&pids, Int32(maxPids)))
        guard count > 0 else {
            return ProcessSnapshot(total: 0, readable: 0, failed: 0, entries: [])
        }
        var entries: [ProcTick] = []
        var failed = 0
        var total = 0
        for index in 0..<min(count, maxPids) {
            let pid = pids[index]
            guard pid > 0 else { continue }
            total += 1
            var name = [CChar](repeating: 0, count: nameCap)
            var cpuTime: UInt64 = 0
            let status = name.withUnsafeMutableBufferPointer { pointer in
                st_process_times(pid, pointer.baseAddress, Int32(nameCap), &cpuTime)
            }
            if status != 0 {
                failed += 1
                continue
            }
            let label = name.withUnsafeBufferPointer { pointer in
                pointer.baseAddress.map { String(cString: $0) } ?? "pid \(pid)"
            }
            entries.append(ProcTick(pid: pid, name: label, cpuTime: cpuTime))
        }
        return ProcessSnapshot(total: total, readable: entries.count, failed: failed, entries: entries)
    }

    public static func cpuPercent(delta: UInt64, windowSeconds: Double) -> Double {
        guard delta > 0, windowSeconds > 0 else { return 0 }
        let nanoseconds = Double(delta) * Double(timebase.numer) / Double(timebase.denom)
        let percent = nanoseconds / 1_000_000_000 / windowSeconds * 100
        return (percent * 10).rounded() / 10
    }

    public static func rank(previous: [ProcTick], current: [ProcTick], windowSeconds: Double) -> [TopProcess] {
        var before: [Int32: UInt64] = [:]
        for tick in previous { before[tick.pid] = tick.cpuTime }
        var items: [TopProcess] = []
        for tick in current {
            guard let old = before[tick.pid], tick.cpuTime > old else { continue }
            let percent = cpuPercent(delta: tick.cpuTime - old, windowSeconds: windowSeconds)
            guard percent > 0 else { continue }
            items.append(TopProcess(pid: tick.pid, name: tick.name, cpuPercent: percent))
        }
        items.sort { lhs, rhs in
            if lhs.cpuPercent != rhs.cpuPercent { return lhs.cpuPercent > rhs.cpuPercent }
            return lhs.pid < rhs.pid
        }
        return Array(items.prefix(3))
    }

    public struct Measure {
        public var total: Int
        public var readable: Int
        public var failed: Int
        public var top: [TopProcess]
        public var reason: String?
    }

    public static func measure(windowMs: Int = 250,
                               sleep: (Int) -> Void = { Thread.sleep(forTimeInterval: Double($0) / 1000) }) -> Measure {
        let first = snapshot()
        sleep(windowMs)
        let second = snapshot()
        guard second.readable > 0 else {
            return Measure(total: second.total, readable: second.readable, failed: second.failed, top: [], reason: "libproc_unavailable")
        }
        let top = rank(previous: first.entries, current: second.entries, windowSeconds: Double(windowMs) / 1000)
        return Measure(total: second.total, readable: second.readable, failed: second.failed, top: top, reason: nil)
    }
}
