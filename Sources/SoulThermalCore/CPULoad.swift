import SoulThermalSys
import Darwin
import Foundation

public struct TickSample: Equatable {
    public var user: UInt32
    public var system: UInt32
    public var idle: UInt32
    public var nice: UInt32
}

public struct CPUUsage: Equatable {
    public var usage: Double
    public var user: Double
    public var system: Double
}

public struct CPULoadResult {
    public var usage: CPUUsage?
    public var ticksAdvanced: Bool
    public var reason: String?
    public var windowMs: Int
}

/// host_statistics 的 32 位 tick 差值：用 &- 处理回绕，总和为 0 就是 insufficient_delta。
public enum CPULoad {
    public static func sample() -> (sample: TickSample?, reason: String?) {
        var user: UInt64 = 0, system: UInt64 = 0, idle: UInt64 = 0, nice: UInt64 = 0
        var errorBuffer = [CChar](repeating: 0, count: 192)
        let status = errorBuffer.withUnsafeMutableBufferPointer { pointer in
            st_cpu_ticks(&user, &system, &idle, &nice, pointer.baseAddress, 192)
        }
        guard status == 0 else {
            let message = errorBuffer.withUnsafeBufferPointer { pointer in
                pointer.baseAddress.map { String(cString: $0) } ?? "host_statistics failed"
            }
            return (nil, message)
        }
        return (TickSample(user: UInt32(truncatingIfNeeded: user),
                           system: UInt32(truncatingIfNeeded: system),
                           idle: UInt32(truncatingIfNeeded: idle),
                           nice: UInt32(truncatingIfNeeded: nice)), nil)
    }

    public static func usage(from: TickSample, to: TickSample) -> CPUUsage? {
        let user = Double(to.user &- from.user)
        let system = Double(to.system &- from.system)
        let idle = Double(to.idle &- from.idle)
        let nice = Double(to.nice &- from.nice)
        let total = user + system + idle + nice
        guard total > 0 else { return nil }
        func percent(_ value: Double) -> Double { (value / total * 1000).rounded() / 10 }
        return CPUUsage(usage: percent(user + system), user: percent(user), system: percent(system))
    }

    public static func measure(windowMs: Int = 250, sleep: (Int) -> Void = { Thread.sleep(forTimeInterval: Double($0) / 1000) }) -> CPULoadResult {
        guard let first = sample().sample else {
            return CPULoadResult(usage: nil, ticksAdvanced: false, reason: "host_statistics_failed", windowMs: windowMs)
        }
        sleep(windowMs)
        guard let second = sample().sample else {
            return CPULoadResult(usage: nil, ticksAdvanced: false, reason: "host_statistics_failed", windowMs: windowMs)
        }
        if let usage = usage(from: first, to: second) {
            return CPULoadResult(usage: usage, ticksAdvanced: true, reason: nil, windowMs: windowMs)
        }
        // 本机 tick 粒度接近 1s：零差值最多再等三个窗口，仍为零才置 null。
        var previous = second
        for _ in 0..<3 {
            sleep(windowMs)
            guard let next = sample().sample else { break }
            if let retried = usage(from: previous, to: next) {
                return CPULoadResult(usage: retried, ticksAdvanced: true, reason: nil, windowMs: windowMs)
            }
            previous = next
        }
        return CPULoadResult(usage: nil, ticksAdvanced: false, reason: "insufficient_delta", windowMs: windowMs)
    }
}
