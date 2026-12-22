import SoulThermalSys
import Foundation

/// 六源逐个探测：每个源必须有 available / experiment / error，失败也保留试过的证据。
public enum Doctor {
    public struct MachineProbe {
        public var model: String?
        public var chip: String?
        public var osVersion: String?
        public var cores: Cores?
        public var error: String?
    }

    public static func machine() -> MachineProbe {
        var model = [CChar](repeating: 0, count: 64)
        var chip = [CChar](repeating: 0, count: 128)
        var osVersion = [CChar](repeating: 0, count: 32)
        var total: Int32 = 0, performance: Int32 = 0, efficiency: Int32 = 0
        var memory: UInt64 = 0
        var errorBuffer = [CChar](repeating: 0, count: 192)
        let status = model.withUnsafeMutableBufferPointer { modelPtr in
            chip.withUnsafeMutableBufferPointer { chipPtr in
                osVersion.withUnsafeMutableBufferPointer { osPtr in
                    errorBuffer.withUnsafeMutableBufferPointer { errorPtr in
                        st_machine_info(modelPtr.baseAddress, 64, chipPtr.baseAddress, 128,
                                        osPtr.baseAddress, 32, &total, &performance, &efficiency,
                                        &memory, errorPtr.baseAddress, 192)
                    }
                }
            }
        }
        func text(_ buffer: [CChar]) -> String? {
            buffer.withUnsafeBufferPointer { pointer in
                guard let base = pointer.baseAddress, base.pointee != 0 else { return nil }
                return String(cString: base)
            }
        }
        if status != 0 {
            let message = errorBuffer.withUnsafeBufferPointer { pointer in
                pointer.baseAddress.map { String(cString: $0) } ?? "sysctl failed"
            }
            return MachineProbe(model: nil, chip: nil, osVersion: nil, cores: nil, error: message)
        }
        return MachineProbe(model: text(model), chip: text(chip), osVersion: text(osVersion),
                            cores: Cores(total: Int(total), performance: Int(performance), efficiency: Int(efficiency)),
                            error: nil)
    }

    public static func run() -> DoctorReport {
        let reportStart = Date()
        var sources: [DoctorSource] = []

        // 1. ProcessInfo.thermalState
        let thermalStart = Date()
        let pressure = ThermalSampler.sample()
        let thermalLatency = milliseconds(since: thermalStart)
        let observed = pressure.value.map { [$0] } ?? []
        sources.append(DoctorSource(
            id: "processinfo.thermalState",
            available: pressure.isAvailable,
            confidence: pressure.confidence,
            unavailable: pressure.unavailable,
            latencyMs: thermalLatency,
            detail: pressure.value ?? "unavailable",
            experiment: [
                // 真实记录：只读一次就写 1；通知本版没测，不冒充 supported。
                "readings": .int(observed.count),
                "observed": .array(observed.map(JSONValue.string)),
                "notification": .string("not-tested"),
            ],
            error: pressure.value == nil ? pressure.unavailable : nil
        ))

        // 2. IOHID 温度
        let hidStart = Date()
        let hid = HIDTemperature.read()
        let hidLatency = milliseconds(since: hidStart)
        let hidReason = hid.reason
        sources.append(DoctorSource(
            id: "iohid.temperature",
            available: hid.available && hid.dieMaxC != nil,
            // 不可用时 confidence 必须是 none，不能出现「不可用但高置信」。
            confidence: hid.dieMaxC != nil ? .high : .none,
            unavailable: hid.available && hid.dieMaxC != nil ? nil : hidReason,
            latencyMs: hidLatency,
            detail: "\(hid.services) services; \(hid.dieSensors) die sensors; \(hid.validReadings) valid readings; \(hid.invalid) invalid",
            experiment: [
                "services": .int(hid.services),
                "readings": .int(hid.readings),
                "dieSensors": .int(hid.dieSensors),
                "validReadings": .int(hid.validReadings),
                "invalid": .int(hid.invalid),
                "dieMinC": hid.dieMinC.map(JSONValue.number) ?? .null,
                "dieMaxC": hid.dieMaxC.map(JSONValue.number) ?? .null,
                "excluded": .array(hid.excluded.prefix(3).map(JSONValue.string)),
            ],
            error: hid.errorMessage
        ))

        // 3. IOKit voltage-states（静态表，仅记录）
        let voltageStart = Date()
        let voltage = VoltageStates.read()
        let voltageLatency = milliseconds(since: voltageStart)
        let tables: [JSONValue] = voltage.tables.map { table in
            .object([
                "name": .string(table.name),
                "pairs": .int(table.pairs),
                "minFirst": .int(Int(table.minFirst)),
                "maxFirst": .int(Int(table.maxFirst)),
            ])
        }
        sources.append(DoctorSource(
            id: "iokit.voltage-states",
            available: !voltage.tables.isEmpty,
            confidence: voltage.tables.isEmpty ? .none : .medium,
            unavailable: voltage.tables.isEmpty ? "voltage_states_unrecognized" : nil,
            latencyMs: voltageLatency,
            detail: "\(voltage.tables.count) tables under pmgr",
            experiment: [
                "tables": .array(tables),
                "interpretation": .string("static-dvfs-table; no current frequency or throttle state"),
            ],
            error: voltage.error
        ))

        // 4. sysctl 机器信息
        let machineStart = Date()
        let machine = machine()
        let machineLatency = milliseconds(since: machineStart)
        let machineSection = DoctorMachine(
            model: machine.model, chip: machine.chip, osVersion: machine.osVersion,
            cores: machine.cores, confidence: machine.cores == nil ? .none : .high,
            unavailable: machine.cores == nil ? "sysctl_failed" : nil
        )
        sources.append(DoctorSource(
            id: "sysctl.machine",
            available: machine.cores != nil,
            confidence: machine.cores == nil ? .none : .high,
            unavailable: machine.cores == nil ? "sysctl_failed" : nil,
            latencyMs: machineLatency,
            detail: "\(machine.chip ?? "?") / \(machine.model ?? "?")",
            experiment: [
                "keys": .array([
                    .string("hw.model"), .string("machdep.cpu.brand_string"),
                    .string("hw.perflevel0.physicalcpu"), .string("hw.perflevel1.physicalcpu"),
                    .string("hw.memsize"), .string("kern.osproductversion"),
                ]),
            ],
            error: machine.error
        ))

        // 5. host_statistics：250ms 差值
        let cpuResult = CPULoad.measure(windowMs: 250)
        let cpuAvailable = cpuResult.usage != nil
        sources.append(DoctorSource(
            id: "host_statistics.cpu",
            available: cpuAvailable,
            confidence: cpuAvailable ? .high : .none,
            unavailable: cpuAvailable ? nil : (cpuResult.reason ?? "host_statistics_failed"),
            latencyMs: Double(cpuResult.windowMs),
            detail: cpuResult.usage.map { String(format: "user %.1f%% / system %.1f%%", $0.user, $0.system) } ?? (cpuResult.reason ?? "unavailable"),
            experiment: [
                "windowMs": .int(cpuResult.windowMs),
                "ticksAdvanced": .bool(cpuResult.ticksAdvanced),
                "usagePercent": cpuResult.usage.map { JSONValue.number($0.usage) } ?? .null,
            ],
            error: cpuResult.reason
        ))

        // 6. libproc：一次快照，统计可读/失败
        let procStart = Date()
        let snapshot = ProcessSampler.snapshot()
        let procLatency = milliseconds(since: procStart)
        let procAvailable = snapshot.readable > 0
        let topSample = snapshot.entries
            .sorted { $0.cpuTime > $1.cpuTime }
            .prefix(3)
            .map { JSONValue.object(["pid": .int(Int($0.pid)), "name": .string($0.name)]) }
        sources.append(DoctorSource(
            id: "libproc.rusage",
            available: procAvailable,
            confidence: procAvailable ? .medium : .none,
            unavailable: procAvailable ? nil : "libproc_unavailable",
            latencyMs: procLatency,
            detail: "\(snapshot.total) pids; \(snapshot.readable) readable; \(snapshot.failed) failed",
            experiment: [
                "pids": .int(snapshot.total),
                "rusageOk": .int(snapshot.readable),
                "rusageFailed": .int(snapshot.failed),
                "topSample": .array(Array(topSample)),
            ],
            error: procAvailable ? nil : "libproc_unavailable"
        ))

        let verdict = DoctorVerdict(
            pressure: pressure.isAvailable,
            temperature: hid.available && hid.dieMaxC != nil,
            throttle: false,
            cpu: cpuAvailable,
            top: procAvailable
        )

        var degraded: [DegradedEntry] = []
        if !pressure.isAvailable {
            degraded.append(DegradedEntry(field: "thermal.pressure", reason: pressure.unavailable ?? "thermal_state_unavailable"))
        }
        if !verdict.temperature {
            degraded.append(DegradedEntry(field: "thermal.dieMaxC", reason: hidReason ?? "hid_unavailable"))
        }
        degraded.append(DegradedEntry(field: "thermal.throttlePercent", reason: "no_current_frequency_source"))
        if !cpuAvailable {
            degraded.append(DegradedEntry(field: "cpu.usagePercent", reason: cpuResult.reason ?? "host_statistics_failed"))
        }
        if !procAvailable {
            degraded.append(DegradedEntry(field: "top", reason: "libproc_unavailable"))
        }
        degraded.sort { $0.field < $1.field }

        let notes = [
            "voltage-states* 是静态 DVFS 表，不能推导当前限频；本版不接 powermetrics、不写 SMC。",
            "pmset -g therm 本机无记录，且不在 requirement 允许的源内。",
        ]

        _ = reportStart
        return DoctorReport(
            generatedAt: Clock.now(),
            machine: machineSection,
            sources: sources,
            verdict: verdict,
            degraded: degraded,
            notes: notes
        )
    }

    private static func milliseconds(since start: Date) -> Double {
        let value = Date().timeIntervalSince(start) * 1000
        return (value * 10).rounded() / 10
    }
}
