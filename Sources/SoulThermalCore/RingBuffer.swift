import Foundation

/// 固定容量环形缓冲：只存内存，App 退出即丢；不写盘、不建 IPC。
public final class RingBuffer {
    public struct Sample: Equatable {
        public let date: Date
        public let dieMaxC: Double

        public init(date: Date, dieMaxC: Double) {
            self.date = date
            self.dieMaxC = dieMaxC
        }

        public var point: CurvePoint {
            CurvePoint(at: Clock.iso.string(from: date), dieMaxC: dieMaxC)
        }
    }

    public let capacity: Int
    private var storage: [Sample] = []

    public init(capacity: Int = 301) {
        self.capacity = max(1, capacity)
    }

    public var count: Int { storage.count }
    public var samples: [Sample] { storage }
    public var points: [CurvePoint] { storage.map(\.point) }

    public func append(_ sample: Sample) {
        if storage.count == capacity { storage.removeFirst() }
        storage.append(sample)
    }

    public func append(dieMaxC: Double, at date: Date = Date()) {
        append(Sample(date: date, dieMaxC: dieMaxC))
    }

    public var peak: Double? { storage.map(\.dieMaxC).max() }

    /// 只保留 `window` 秒内的样本；用于 10 分钟窗口。
    public func trim(before cutoff: Date) {
        storage.removeAll { $0.date < cutoff }
    }

    public func trim(olderThan window: TimeInterval, now: Date = Date()) {
        trim(before: now.addingTimeInterval(-window))
    }
}
