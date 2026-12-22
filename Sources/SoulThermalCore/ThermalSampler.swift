import Foundation

/// 热压力：ProcessInfo 的四档枚举，是置信度最高的来源。
public enum ThermalSampler {
    public static func sample() -> Reading<String> {
        let state = ProcessInfo.processInfo.thermalState
        guard let pressure = ThermalPressure(state) else {
            return .unavailable("thermal_state_unavailable", source: "processinfo.thermalState")
        }
        return .measured(pressure.rawValue, source: "processinfo.thermalState", confidence: .high)
    }

    public static func label(_ value: String?) -> String {
        guard let value, let pressure = ThermalPressure(rawValue: value) else { return "不可用" }
        return pressure.label
    }
}
