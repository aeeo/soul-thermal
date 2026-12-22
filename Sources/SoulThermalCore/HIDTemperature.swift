import SoulThermalSys
import Foundation

/// IOHID 温度读数汇总。C 层只负责取原始名字/温度，过滤与统计在 Swift，便于单测。
public struct HIDSummary: Equatable {
    public var available: Bool = false
    public var reason: String?
    public var errorMessage: String?
    public var services: Int = 0
    public var readings: Int = 0
    public var validReadings: Int = 0
    public var invalid: Int = 0
    public var dieSensors: Int = 0
    public var dieMinC: Double?
    public var dieMaxC: Double?
    public var dieAvgC: Double?
    public var excluded: [String] = []
}

public enum HIDTemperature {
    public static let nameSlot = 128
    public static let maxSensors = 256

    /// 只认 PMU / PMU2 的 tdie 通道；tcal、tdev、电池、NAND 不进入统计。
    public static func isDieSensor(_ name: String) -> Bool {
        name.hasPrefix("PMU tdie") || name.hasPrefix("PMU2 tdie")
    }

    public static func evaluate(readings: [(name: String, celsius: Double)],
                                services: Int,
                                errorMessage: String? = nil) -> HIDSummary {
        var summary = HIDSummary()
        summary.services = services
        summary.readings = readings.count
        summary.errorMessage = errorMessage
        guard errorMessage == nil else {
            summary.reason = "hid_unavailable"
            return summary
        }
        var valid: [Double] = []
        var die: [Double] = []
        for reading in readings {
            let inRange = reading.celsius > 0 && reading.celsius < 125
            if inRange {
                summary.validReadings += 1
                valid.append(reading.celsius)
            } else {
                summary.invalid += 1
            }
            guard isDieSensor(reading.name) else { continue }
            summary.dieSensors += 1
            guard inRange else {
                summary.excluded.append(String(format: "%@=%.1f", reading.name, reading.celsius))
                continue
            }
            die.append(reading.celsius)
        }
        summary.available = true
        guard !die.isEmpty else {
            summary.reason = "hid_no_valid_sensors"
            return summary
        }
        let maxValue = die.max() ?? 0
        let avgValue = die.reduce(0, +) / Double(die.count)
        summary.dieMaxC = (maxValue * 10).rounded() / 10
        summary.dieAvgC = (avgValue * 10).rounded() / 10
        summary.dieMinC = ((die.min() ?? 0) * 10).rounded() / 10
        summary.reason = nil
        return summary
    }

    public static func read() -> HIDSummary {
        var nameBuffer = [CChar](repeating: 0, count: maxSensors * nameSlot)
        var values = [Double](repeating: 0, count: maxSensors)
        var services: Int32 = 0
        var count: Int32 = 0
        var errorBuffer = [CChar](repeating: 0, count: 192)
        let status = nameBuffer.withUnsafeMutableBufferPointer { namePtr in
            values.withUnsafeMutableBufferPointer { valuePtr in
                errorBuffer.withUnsafeMutableBufferPointer { errorPtr in
                    st_hid_temperatures(namePtr.baseAddress, valuePtr.baseAddress, Int32(maxSensors),
                                        &services, &count, errorPtr.baseAddress, 192)
                }
            }
        }
        if status != 0 {
            let message = errorBuffer.withUnsafeBufferPointer { pointer in
                pointer.baseAddress.map { String(cString: $0) } ?? "IOHID unavailable"
            }
            return evaluate(readings: [], services: Int(services), errorMessage: message)
        }
        var readings: [(name: String, celsius: Double)] = []
        for index in 0..<Int(count) {
            let name = nameBuffer.withUnsafeBufferPointer { pointer -> String in
                guard let base = pointer.baseAddress else { return "-" }
                return String(cString: base + index * nameSlot)
            }
            readings.append((name, values[index]))
        }
        return evaluate(readings: readings, services: Int(services))
    }
}
