import Foundation

/// 编排一次采样：CPU 与进程共用同一个 250ms 窗口，热压力与温度各取一次。
public enum Monitor {
    public static func status(session: SessionSection = .cli()) -> StatusReport {
        let started = Date()

        let hid = HIDTemperature.read()
        let pressure = ThermalSampler.sample()
        let cpuFirst = CPULoad.sample().sample
        let procFirst = ProcessSampler.snapshot()
        Thread.sleep(forTimeInterval: 0.25)
        let cpuSecond = CPULoad.sample().sample
        let procSecond = ProcessSampler.snapshot()

        var cpuUsage: CPUUsage?
        var cpuReason: String?
        if cpuFirst == nil || cpuSecond == nil {
            cpuReason = "host_statistics_failed"
        } else if let first = cpuFirst, let second = cpuSecond {
            cpuUsage = CPULoad.usage(from: first, to: second)
            if cpuUsage == nil {
                // 本机 tick 粒度接近 1s：零差值最多再等三个窗口。
                var previous = second
                for _ in 0..<3 where cpuUsage == nil {
                    Thread.sleep(forTimeInterval: 0.25)
                    guard let next = CPULoad.sample().sample else { break }
                    cpuUsage = CPULoad.usage(from: previous, to: next)
                    previous = next
                }
                if cpuUsage == nil { cpuReason = "insufficient_delta" }
            }
        }

        var topReading: Reading<[TopProcess]>
        if procSecond.readable == 0 {
            topReading = .unavailable("libproc_unavailable", source: "libproc.rusage")
        } else {
            let top = ProcessSampler.rank(previous: procFirst.entries,
                                          current: procSecond.entries,
                                          windowSeconds: 0.25)
            topReading = .measured(top, source: "libproc.rusage", confidence: .medium)
        }

        let thermal = ThermalSection(
            pressure: pressure,
            dieMaxC: hid.dieMaxC.map {
                .measured($0, source: "iohid.temperature", confidence: .high)
            } ?? .unavailable(hid.reason ?? "hid_unavailable", source: "iohid.temperature"),
            dieAvgC: hid.dieAvgC.map {
                .measured($0, source: "iohid.temperature", confidence: .medium)
            } ?? .unavailable(hid.reason ?? "hid_unavailable", source: "iohid.temperature"),
            dieSensorCount: hid.dieMaxC.map { _ in
                .measured(hid.dieSensors, source: "iohid.temperature", confidence: .high)
            } ?? .unavailable(hid.reason ?? "hid_unavailable", source: "iohid.temperature"),
            throttlePercent: .unavailable("no_current_frequency_source")
        )

        let cpu = CPUSection(
            usagePercent: cpuUsage.map { .measured($0.usage, source: "host_statistics.cpu") }
                ?? .unavailable(cpuReason ?? "host_statistics_failed", source: "host_statistics.cpu"),
            userPercent: cpuUsage.map { .measured($0.user, source: "host_statistics.cpu") }
                ?? .unavailable(cpuReason ?? "host_statistics_failed", source: "host_statistics.cpu"),
            systemPercent: cpuUsage.map { .measured($0.system, source: "host_statistics.cpu") }
                ?? .unavailable(cpuReason ?? "host_statistics_failed", source: "host_statistics.cpu")
        )

        let elapsed = Int((Date().timeIntervalSince(started) * 1000).rounded())
        var report = StatusReport(
            generatedAt: Clock.now(),
            sampledOverMs: elapsed,
            thermal: thermal,
            cpu: cpu,
            top: topReading,
            session: session,
            degraded: []
        )
        report.degraded = report.degradedPaths()
        return report
    }

    /// App 面板的会话字段：峰值与曲线只来自内存环。
    public static func session(ring: RingBuffer, peakPressure: String?) -> SessionSection {
        let peak = ring.peak
        return SessionSection(
            peakDieMaxC: peak.map { .measured($0, source: "SoulThermalApp") }
                ?? .unavailable("no_session_history", source: "SoulThermalApp"),
            peakPressure: peakPressure.map { .measured($0, source: "SoulThermalApp") }
                ?? .unavailable("no_session_history", source: "SoulThermalApp"),
            curve: .measured(ring.points, source: "SoulThermalApp", confidence: .high),
            windowSeconds: .measured(600, source: "SoulThermalApp"),
            sampleIntervalSeconds: .measured(2, source: "SoulThermalApp")
        )
    }
}
