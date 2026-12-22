import Foundation

public struct MCPToolDefinition: Equatable {
    public var name: String
    public var description: String
    public var inputSchema: JSONValue
}

public struct HistoryReport: Codable, Equatable {
    public var version: Int = AppVersion.reportVersion
    public var generatedAt: String
    public var windowSeconds: Int
    public var intervalSeconds: Int
    public var samples: [StatusReport]
}

/// 三个只读工具：status / history / doctor。纯逻辑，stdio 协议在 CLI 里。
public enum MCPTools {
    public static let statusName = "soulthermal_status"
    public static let historyName = "soulthermal_history"
    public static let doctorName = "soulthermal_doctor"

    private static let emptySchema = JSONValue.object([
        "type": .string("object"),
        "properties": .object([:]),
        "additionalProperties": .bool(false),
    ])

    public static let definitions: [MCPToolDefinition] = [
        MCPToolDefinition(
            name: statusName,
            description: "一次热压力、芯片温度、CPU 与 Top3 进程快照；每个字段带 source/confidence/unavailable。",
            inputSchema: emptySchema
        ),
        MCPToolDefinition(
            name: historyName,
            description: "调用期间现采的短窗口（10–60 秒，不落盘、不读 App 的 10 分钟内存环）。",
            inputSchema: .object([
                "type": .string("object"),
                "properties": .object([
                    "seconds": .object([
                        "type": .string("integer"), "minimum": .int(10),
                        "maximum": .int(60), "default": .int(30),
                    ]),
                    "intervalSeconds": .object([
                        "type": .string("integer"), "minimum": .int(1),
                        "maximum": .int(5), "default": .int(2),
                    ]),
                ]),
                "additionalProperties": .bool(false),
            ])
        ),
        MCPToolDefinition(
            name: doctorName,
            description: "六源可用性探测：每源给出 available、实验记录与原始错误，不伪造可用。",
            inputSchema: emptySchema
        ),
    ]

    public static func definitionsJSON() -> [[String: Any]] {
        definitions.map { definition in
            [
                "name": definition.name,
                "description": definition.description,
                "inputSchema": definition.inputSchema.anyValue,
            ]
        }
    }

    public static func call(name: String, arguments: [String: Any]) -> (text: String, isError: Bool) {
        do {
            switch name {
            case statusName:
                return (try Report.text(Monitor.status()), false)
            case doctorName:
                return (try Report.text(Doctor.run()), false)
            case historyName:
                let seconds = integer(arguments["seconds"], fallback: 30)
                let interval = integer(arguments["intervalSeconds"], fallback: 2)
                guard (10...60).contains(seconds) else {
                    return ("seconds 必须在 10–60 之间", true)
                }
                guard (1...5).contains(interval) else {
                    return ("intervalSeconds 必须在 1–5 之间", true)
                }
                let expected = min(60, seconds / interval + 1)
                var samples: [StatusReport] = []
                for index in 0..<expected {
                    samples.append(Monitor.status())
                    if index < expected - 1 { Thread.sleep(forTimeInterval: Double(interval)) }
                }
                let report = HistoryReport(generatedAt: Clock.now(), windowSeconds: seconds,
                                           intervalSeconds: interval, samples: samples)
                return (try Report.text(report), false)
            default:
                return ("未知工具：\(name)", true)
            }
        } catch {
            return ("工具执行失败：\(error.localizedDescription)", true)
        }
    }

    private static func integer(_ value: Any?, fallback: Int) -> Int {
        if let number = value as? NSNumber { return number.intValue }
        if let text = value as? String, let number = Int(text) { return number }
        return fallback
    }
}
