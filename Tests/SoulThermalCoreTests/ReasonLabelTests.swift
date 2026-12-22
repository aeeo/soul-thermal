import XCTest
@testable import SoulThermalCore

final class ReasonLabelTests: XCTestCase {
    func testHIDUnavailableIsHumanReadable() {
        XCTAssertEqual(reasonLabel("hid_unavailable"), "这台 Mac 读不到芯片温度传感器")
    }

    func testHIDNoValidSensorsIsHumanReadable() {
        XCTAssertEqual(reasonLabel("hid_no_valid_sensors"), "传感器暂无有效读数")
    }

    func testUnknownCodeKeepsCodeForLaterMapping() {
        let label = reasonLabel("some_future_code")
        XCTAssertTrue(label.contains("未知原因"))
        XCTAssertTrue(label.contains("some_future_code"))
    }

    func testCurveEmptyLabelIsNotSamplingWhenUnavailable() {
        let unavailable = PanelText.curveEmptyLabel(unavailable: "hid_unavailable")
        XCTAssertEqual(unavailable, "温度不可用")
        XCTAssertNotEqual(unavailable, "采样中")
        XCTAssertEqual(PanelText.curveEmptyLabel(unavailable: nil), "采样中")
    }
}