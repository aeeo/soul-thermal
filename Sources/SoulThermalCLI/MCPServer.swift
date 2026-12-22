import Foundation
import SoulThermalCore

/// 内置 stdio JSON-RPC：newline-delimited；stdout 只走协议，日志走 stderr。
enum MCPServer {
    static func run() -> Never {
        while let line = readLine(strippingNewline: true) {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty { continue }
            guard let data = trimmed.data(using: .utf8),
                  let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
                continue
            }
            if let response = handle(object) { send(response) }
        }
        exit(0)
    }

    private static func send(_ object: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]) else { return }
        FileHandle.standardOutput.write(data)
        FileHandle.standardOutput.write(Data("\n".utf8))
    }

    private static func handle(_ request: [String: Any]) -> [String: Any]? {
        let method = request["method"] as? String ?? ""
        let id = request["id"]
        let params = request["params"] as? [String: Any] ?? [:]

        func reply(_ result: Any) -> [String: Any] {
            var response: [String: Any] = ["jsonrpc": "2.0", "result": result]
            if let id { response["id"] = id }
            return response
        }

        func failure(_ code: Int, _ message: String) -> [String: Any] {
            var response: [String: Any] = [
                "jsonrpc": "2.0",
                "error": ["code": code, "message": message],
            ]
            if let id { response["id"] = id }
            return response
        }

        switch method {
        case "initialize":
            return reply([
                "protocolVersion": params["protocolVersion"] as? String ?? "2025-06-18",
                "capabilities": ["tools": [String: Any]()],
                "serverInfo": ["name": "soul-thermal", "version": AppVersion.value],
            ])
        case "notifications/initialized":
            return nil
        case "ping":
            return reply([String: Any]())
        case "tools/list":
            return reply(["tools": MCPTools.definitionsJSON()])
        case "tools/call":
            let name = params["name"] as? String ?? ""
            let arguments = params["arguments"] as? [String: Any] ?? [:]
            let outcome = MCPTools.call(name: name, arguments: arguments)
            return reply([
                "content": [["type": "text", "text": outcome.text]],
                "isError": outcome.isError,
            ])
        default:
            return failure(-32601, "未知方法：\(method)")
        }
    }
}
