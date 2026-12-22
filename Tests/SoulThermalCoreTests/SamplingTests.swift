import XCTest
@testable import SoulThermalCore

final class SamplingTests: XCTestCase {
    private struct FixtureReading: Decodable {
        let name: String
        let value: Double
    }

    private func fixtureReadings() throws -> [(name: String, celsius: Double)] {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures/hid-sensors.json")
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode([FixtureReading].self, from: data)
            .map { ($0.name, $0.value) }
    }

    func testHIDFiltersDieSensorsAndRange() throws {
        let readings = try fixtureReadings()
        let summary = HIDTemperature.evaluate(readings: readings, services: 54)
        XCTAssertTrue(summary.available)
        XCTAssertNil(summary.reason)
        XCTAssertEqual(summary.services, 54)
        XCTAssertEqual(summary.dieSensors, 7)
        XCTAssertEqual(summary.invalid, 2)
        XCTAssertEqual(summary.validReadings, 10)
        XCTAssertEqual(summary.dieMaxC ?? 0, 43.0, accuracy: 0.001)
        XCTAssertEqual(summary.dieMinC ?? 0, 36.4, accuracy: 0.001)
        XCTAssertEqual(summary.dieAvgC ?? 0, 40.1, accuracy: 0.11)
        XCTAssertTrue(summary.excluded.contains { $0.hasPrefix("PMU2 tdie2=") })

        XCTAssertTrue(HIDTemperature.isDieSensor("PMU tdie14"))
        XCTAssertTrue(HIDTemperature.isDieSensor("PMU2 tdie10"))
        XCTAssertFalse(HIDTemperature.isDieSensor("PMU tcal"))
        XCTAssertFalse(HIDTemperature.isDieSensor("PMU2 tdev1"))
        XCTAssertFalse(HIDTemperature.isDieSensor("gas gauge battery"))
    }

    func testHIDUnavailableDegradesWithoutValues() {
        let summary = HIDTemperature.evaluate(readings: [], services: 0, errorMessage: "symbols unavailable")
        XCTAssertFalse(summary.available)
        XCTAssertEqual(summary.reason, "hid_unavailable")
        XCTAssertNil(summary.dieMaxC)
        XCTAssertNil(summary.dieAvgC)
    }

    func testHIDNoValidDieSensorIsExplicit() {
        let summary = HIDTemperature.evaluate(readings: [("PMU tdie1", -20)], services: 1)
        XCTAssertTrue(summary.available)
        XCTAssertEqual(summary.reason, "hid_no_valid_sensors")
        XCTAssertNil(summary.dieMaxC)
        XCTAssertEqual(summary.invalid, 1)
    }

    func testTickDeltaWrapsAt32Bit() {
        let previous = TickSample(user: 0xFFFF_FF00, system: 10, idle: 0, nice: 0)
        let current = TickSample(user: 0x0000_0100, system: 10, idle: 0, nice: 0)
        let usage = CPULoad.usage(from: previous, to: current)
        XCTAssertEqual(usage?.usage ?? 0, 100.0, accuracy: 0.001)
        XCTAssertEqual(usage?.user ?? 0, 100.0, accuracy: 0.001)
    }

    func testZeroDeltaIsInsufficient() {
        let tick = TickSample(user: 1, system: 2, idle: 3, nice: 4)
        XCTAssertNil(CPULoad.usage(from: tick, to: tick))
    }

    func testRusageRankUsesDeltaAndTakesTop3() {
        let previous = [
            ProcTick(pid: 1, name: "a", cpuTime: 24_000_000),
            ProcTick(pid: 2, name: "b", cpuTime: 24_000_000),
            ProcTick(pid: 3, name: "c", cpuTime: 24_000_000),
            ProcTick(pid: 4, name: "d", cpuTime: 24_000_000),
        ]
        let current = [
            ProcTick(pid: 1, name: "a", cpuTime: 26_400_000),
            ProcTick(pid: 2, name: "b", cpuTime: 31_200_000),
            ProcTick(pid: 3, name: "c", cpuTime: 28_800_000),
            ProcTick(pid: 4, name: "d", cpuTime: 25_200_000),
        ]
        let top = ProcessSampler.rank(previous: previous, current: current, windowSeconds: 1)
        XCTAssertEqual(top.count, 3)
        XCTAssertEqual(top.map(\.pid), [2, 3, 1])
        XCTAssertGreaterThan(top[0].cpuPercent, top[1].cpuPercent)
    }
}
