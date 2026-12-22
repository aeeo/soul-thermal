import Foundation

public enum Confidence: String, Codable, Equatable {
    case high, medium, low, none
}

/// 所有测量叶子的统一信封：恰好四个键，不可用时 value 必为 null 且有原因码。
public struct Reading<T: Codable & Equatable>: Codable, Equatable {
    public let value: T?
    public let source: String
    public let confidence: Confidence
    public let unavailable: String?

    private init(value: T?, source: String, confidence: Confidence, unavailable: String?) {
        self.value = value
        self.source = source
        self.confidence = confidence
        self.unavailable = unavailable
    }

    public static func measured(_ value: T, source: String, confidence: Confidence = .high) -> Reading {
        Reading(value: value, source: source, confidence: confidence, unavailable: nil)
    }

    public static func unavailable(_ code: String, source: String = "none") -> Reading {
        Reading(value: nil, source: source, confidence: .none, unavailable: code)
    }

    public var isAvailable: Bool { value != nil && unavailable == nil }

    private enum CodingKeys: String, CodingKey { case value, source, confidence, unavailable }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(value, forKey: .value)
        try container.encode(source, forKey: .source)
        try container.encode(confidence, forKey: .confidence)
        try container.encode(unavailable, forKey: .unavailable)
    }
}

public enum ThermalPressure: String, Codable, Equatable {
    case nominal, fair, serious, critical

    public var label: String {
        switch self {
        case .nominal: return "正常"
        case .fair: return "偏热"
        case .serious: return "严重"
        case .critical: return "危急"
        }
    }

    public init?(_ state: ProcessInfo.ThermalState) {
        switch state {
        case .nominal: self = .nominal
        case .fair: self = .fair
        case .serious: self = .serious
        case .critical: self = .critical
        @unknown default: return nil
        }
    }
}

public struct TopProcess: Codable, Equatable {
    public let pid: Int32
    public let name: String
    public let cpuPercent: Double

    public init(pid: Int32, name: String, cpuPercent: Double) {
        self.pid = pid
        self.name = name
        self.cpuPercent = cpuPercent
    }
}

public struct CurvePoint: Codable, Equatable {
    public let at: String
    public let dieMaxC: Double
}

/// 小 JSON 值：doctor 的 experiment 每个源形状不同，用它保留任意嵌套对象。
public enum JSONValue: Codable, Equatable {
    case string(String)
    case number(Double)
    case int(Int)
    case bool(Bool)
    case null
    case array([JSONValue])
    case object([String: JSONValue])

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() { self = .null }
        else if let value = try? container.decode(Bool.self) { self = .bool(value) }
        else if let value = try? container.decode(Int.self) { self = .int(value) }
        else if let value = try? container.decode(Double.self) { self = .number(value) }
        else if let value = try? container.decode(String.self) { self = .string(value) }
        else if let value = try? container.decode([JSONValue].self) { self = .array(value) }
        else if let value = try? container.decode([String: JSONValue].self) { self = .object(value) }
        else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "unsupported JSON value")
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .string(let value): try container.encode(value)
        case .number(let value): try container.encode(value)
        case .int(let value): try container.encode(value)
        case .bool(let value): try container.encode(value)
        case .null: try container.encodeNil()
        case .array(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        }
    }

    public var anyValue: Any {
        switch self {
        case .string(let value): return value
        case .number(let value): return value
        case .int(let value): return value
        case .bool(let value): return value
        case .null: return NSNull()
        case .array(let value): return value.map(\.anyValue)
        case .object(let value): return value.mapValues(\.anyValue)
        }
    }
}

public struct ThermalSection: Codable, Equatable {
    public var pressure: Reading<String>
    public var dieMaxC: Reading<Double>
    public var dieAvgC: Reading<Double>
    public var dieSensorCount: Reading<Int>
    public var throttlePercent: Reading<Double>
}

public struct CPUSection: Codable, Equatable {
    public var usagePercent: Reading<Double>
    public var userPercent: Reading<Double>
    public var systemPercent: Reading<Double>
}

public struct SessionSection: Codable, Equatable {
    public var peakDieMaxC: Reading<Double>
    public var peakPressure: Reading<String>
    public var curve: Reading<[CurvePoint]>
    public var windowSeconds: Reading<Int>
    public var sampleIntervalSeconds: Reading<Int>

    public static func cli() -> SessionSection {
        SessionSection(
            peakDieMaxC: .unavailable("no_session_history"),
            peakPressure: .unavailable("no_session_history"),
            curve: .unavailable("no_session_history"),
            windowSeconds: .measured(600, source: "SoulThermalApp", confidence: .high),
            sampleIntervalSeconds: .measured(2, source: "SoulThermalApp", confidence: .high)
        )
    }
}

public struct StatusReport: Codable, Equatable {
    public var version: Int = AppVersion.reportVersion
    public var generatedAt: String
    public var sampledOverMs: Int
    public var thermal: ThermalSection
    public var cpu: CPUSection
    public var top: Reading<[TopProcess]>
    public var session: SessionSection
    public var degraded: [String]

    /// 所有 value 为 null 的字段路径，点号、稳定排序。
    public func degradedPaths() -> [String] {
        var paths: [String] = []
        if thermal.pressure.value == nil { paths.append("thermal.pressure") }
        if thermal.dieMaxC.value == nil { paths.append("thermal.dieMaxC") }
        if thermal.dieAvgC.value == nil { paths.append("thermal.dieAvgC") }
        if thermal.dieSensorCount.value == nil { paths.append("thermal.dieSensorCount") }
        if thermal.throttlePercent.value == nil { paths.append("thermal.throttlePercent") }
        if cpu.usagePercent.value == nil { paths.append("cpu.usagePercent") }
        if cpu.userPercent.value == nil { paths.append("cpu.userPercent") }
        if cpu.systemPercent.value == nil { paths.append("cpu.systemPercent") }
        if top.value == nil { paths.append("top") }
        if session.peakDieMaxC.value == nil { paths.append("session.peakDieMaxC") }
        if session.peakPressure.value == nil { paths.append("session.peakPressure") }
        if session.curve.value == nil { paths.append("session.curve") }
        if session.windowSeconds.value == nil { paths.append("session.windowSeconds") }
        if session.sampleIntervalSeconds.value == nil { paths.append("session.sampleIntervalSeconds") }
        return paths.sorted()
    }
}

public struct Cores: Codable, Equatable {
    public var total: Int
    public var performance: Int
    public var efficiency: Int
}

public struct DoctorMachine: Codable, Equatable {
    public var model: String?
    public var chip: String?
    public var osVersion: String?
    public var cores: Cores?
    public var source: String = "sysctl.machine"
    public var confidence: Confidence
    public var unavailable: String?

    private enum CodingKeys: String, CodingKey { case model, chip, osVersion, cores, source, confidence, unavailable }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(model, forKey: .model)
        try container.encode(chip, forKey: .chip)
        try container.encode(osVersion, forKey: .osVersion)
        try container.encode(cores, forKey: .cores)
        try container.encode(source, forKey: .source)
        try container.encode(confidence, forKey: .confidence)
        try container.encode(unavailable, forKey: .unavailable)
    }
}

public struct DoctorSource: Codable, Equatable {
    public var id: String
    public var available: Bool
    public var confidence: Confidence
    public var unavailable: String?
    public var latencyMs: Double
    public var detail: String
    public var experiment: [String: JSONValue]
    public var error: String?

    private enum CodingKeys: String, CodingKey {
        case id, available, confidence, unavailable, latencyMs, detail, experiment, error
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(available, forKey: .available)
        try container.encode(confidence, forKey: .confidence)
        try container.encode(unavailable, forKey: .unavailable)
        try container.encode(latencyMs, forKey: .latencyMs)
        try container.encode(detail, forKey: .detail)
        try container.encode(experiment, forKey: .experiment)
        try container.encode(error, forKey: .error)
    }
}

public struct DoctorVerdict: Codable, Equatable {
    public var pressure: Bool
    public var temperature: Bool
    public var throttle: Bool
    public var cpu: Bool
    public var top: Bool
}

public struct DegradedEntry: Codable, Equatable {
    public var field: String
    public var reason: String
}

public struct DoctorReport: Codable, Equatable {
    public var version: Int = AppVersion.reportVersion
    public var generatedAt: String
    public var machine: DoctorMachine
    public var sources: [DoctorSource]
    public var verdict: DoctorVerdict
    public var degraded: [DegradedEntry]
    public var notes: [String]
}

public enum Report {
    public static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return encoder
    }

    public static func text<T: Encodable>(_ value: T) throws -> String {
        let data = try encoder().encode(value)
        return String(decoding: data, as: UTF8.self)
    }
}
