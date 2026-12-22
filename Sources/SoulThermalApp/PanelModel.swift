import Foundation
import SoulThermalCore

@MainActor
final class PanelModel: ObservableObject {
    @Published private(set) var status: StatusReport?
    @Published private(set) var dieMaxC: Double?
    @Published private(set) var peakDieMaxC: Double?
    @Published private(set) var pressureLabel = "采样中"
    @Published private(set) var peakPressureLabel = "—"
    @Published private(set) var curve: [CurvePoint] = []
    @Published private(set) var top: [TopProcess] = []
    @Published private(set) var unavailable: String?

    let ring = RingBuffer()
    private var peakPressure: ThermalPressure?

    func apply(_ report: StatusReport) {
        status = report
        dieMaxC = report.thermal.dieMaxC.value
        top = report.top.value ?? []
        pressureLabel = ThermalSampler.label(report.thermal.pressure.value)
        unavailable = report.thermal.dieMaxC.unavailable

        if let raw = report.thermal.pressure.value,
           let pressure = ThermalPressure(rawValue: raw) {
            if let current = peakPressure {
                if rank(pressure) > rank(current) { peakPressure = pressure }
            } else {
                peakPressure = pressure
            }
            peakPressureLabel = peakPressure?.label ?? "—"
        }

        if let value = report.thermal.dieMaxC.value {
            ring.append(dieMaxC: value)
            ring.trim(olderThan: 600)
        }
        curve = ring.points
        peakDieMaxC = ring.peak
    }

    private func rank(_ pressure: ThermalPressure) -> Int {
        switch pressure {
        case .nominal: return 0
        case .fair: return 1
        case .serious: return 2
        case .critical: return 3
        }
    }
}
