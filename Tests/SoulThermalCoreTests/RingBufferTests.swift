import XCTest
@testable import SoulThermalCore

final class RingBufferTests: XCTestCase {
    func testCapacityEvictsOldest() {
        let ring = RingBuffer(capacity: 301)
        for index in 0..<400 { ring.append(dieMaxC: Double(index)) }
        XCTAssertEqual(ring.count, 301)
        XCTAssertEqual(ring.samples.first?.dieMaxC, 99)
        XCTAssertEqual(ring.samples.last?.dieMaxC, 399)
    }

    func testPeakKeepsMaximumOfRemainingSamples() {
        let ring = RingBuffer(capacity: 3)
        ring.append(dieMaxC: 40)
        ring.append(dieMaxC: 52.5)
        ring.append(dieMaxC: 44)
        XCTAssertEqual(ring.peak, 52.5)
        ring.append(dieMaxC: 41)
        XCTAssertEqual(ring.peak, 52.5)
        ring.append(dieMaxC: 39)
        XCTAssertEqual(ring.peak, 44)
    }

    func testTrimDropsSamplesOutsideWindow() {
        let now = Date()
        let ring = RingBuffer()
        ring.append(dieMaxC: 50, at: now.addingTimeInterval(-700))
        ring.append(dieMaxC: 42, at: now.addingTimeInterval(-10))
        ring.trim(olderThan: 600, now: now)
        XCTAssertEqual(ring.count, 1)
        XCTAssertEqual(ring.samples.first?.dieMaxC, 42)
    }
}
