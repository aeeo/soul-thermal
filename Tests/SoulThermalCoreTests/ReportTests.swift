import XCTest
@testable import SoulThermalCore

final class ReportTests: XCTestCase {
    private func status() -> StatusReport {
        var report = StatusReport(
            generatedAt: Clock.now(),
            sampledOverMs: 300,
            thermal: ThermalSection(
                pressure: .measured("nominal", source: "processinfo.thermalState"),
                dieMaxC: .measured(41.6, source: "iohid.temperature"),
                dieAvgC: .measured(36.4, source: "iohid.temperature", confidence: .medium),
                dieSensorCount: .measured(24, source: "iohid.temperature"),
                throttlePercent: .unavailable("no_current_frequency_source")
            ),
            cpu: CPUSection(
                usagePercent: .measured(13.2, source: "host_statistics.cpu"),
                userPercent: .measured(9.1, source: "host_statistics.cpu"),
                systemPercent: .measured(4.1, source: "host_statistics.cpu")
            ),
            top: .measured([TopProcess(pid: 42, name: "java", cpuPercent: 37.4)],
                           source: "libproc.rusage", confidence: .medium),
            session: .cli(),
            degraded: []
        )
        report.degraded = report.degradedPaths()
        return report
    }

    func testEveryLeafHasFourKeysAndNullReason() throws {
        let data = try Report.encoder().encode(status())
        let object = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let root = try XCTUnwrap(object)
        XCTAssertEqual(root["version"] as? Int, 1)

        let thermal = try XCTUnwrap(root["thermal"] as? [String: Any])
        let pressure = try XCTUnwrap(thermal["pressure"] as? [String: Any])
        XCTAssertEqual(Set(pressure.keys), Set(["value", "source", "confidence", "unavailable"]))
        XCTAssertEqual(pressure["value"] as? String, "nominal")
        XCTAssertTrue(pressure["unavailable"] is NSNull)

        let throttle = try XCTUnwrap(thermal["throttlePercent"] as? [String: Any])
        XCTAssertEqual(Set(throttle.keys), Set(["value", "source", "confidence", "unavailable"]))
        XCTAssertTrue(throttle["value"] is NSNull)
        XCTAssertEqual(throttle["confidence"] as? String, "none")
        XCTAssertEqual(throttle["unavailable"] as? String, "no_current_frequency_source")
    }

    func testDegradedListsEveryNullPath() {
        let report = status()
        XCTAssertTrue(report.degraded.contains("thermal.throttlePercent"))
        XCTAssertTrue(report.degraded.contains("session.peakDieMaxC"))
        XCTAssertTrue(report.degraded.contains("session.curve"))
        XCTAssertFalse(report.degraded.contains("thermal.pressure"))
        XCTAssertEqual(report.degraded, report.degraded.sorted())
    }

    func testDoctorSourceKeepsErrorKeyWhenNull() throws {
        let source = DoctorSource(
            id: "sysctl.machine", available: true, confidence: .high, unavailable: nil,
            latencyMs: 0.1, detail: "Apple M4 / Mac16,12",
            experiment: ["keys": .array([.string("hw.model")])], error: nil
        )
        let data = try Report.encoder().encode(source)
        let object = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let root = try XCTUnwrap(object)
        XCTAssertTrue(root["error"] is NSNull)
        XCTAssertTrue(root["unavailable"] is NSNull)
        XCTAssertEqual(root["experiment"] as? [String: Any] != nil, true)
    }

    func testDoctorThermalStateExperimentMatchesObserved() {
        let report = Doctor.run()
        let source = report.sources.first { $0.id == "processinfo.thermalState" }
        XCTAssertNotNil(source)
        guard let source else { return }
        guard case .int(let readings)? = source.experiment["readings"],
              case .array(let observed)? = source.experiment["observed"] else {
            return XCTFail("experiment 缺 readings/observed")
        }
        XCTAssertEqual(readings, observed.count, "readings 必须是实际观察次数")
        XCTAssertEqual(source.experiment["notification"], .string("not-tested"))
    }

    func testDoctorUnavailableHIDIsNeverHighConfidence() {
        let report = Doctor.run()
        let source = report.sources.first { $0.id == "iohid.temperature" }
        XCTAssertNotNil(source)
        if let source, !source.available {
            XCTAssertEqual(source.confidence, .none, "不可用的源不能是高置信")
        }
    }

    func testUnavailableFactoryNeverCarriesValue() {
        let reading: Reading<Int> = .unavailable("hid_unavailable", source: "iohid.temperature")
        XCTAssertNil(reading.value)
        XCTAssertEqual(reading.confidence, .none)
        XCTAssertEqual(reading.unavailable, "hid_unavailable")
    }
}
