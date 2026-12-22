import Darwin
import Foundation
import SoulThermalCore

nonisolated(unsafe) var stopRequested: Int32 = 0

func fail(_ message: String, code: Int32 = 1) -> Never {
    FileHandle.standardError.write(Data("[soul-thermal-cli] \(message)\n".utf8))
    exit(code)
}

func printJSON<T: Encodable>(_ value: T) {
    do {
        print(try Report.text(value))
    } catch {
        fail("JSON 编码失败：\(error.localizedDescription)")
    }
}

func usage() -> Never {
    let text = """
    用法：
      soul-thermal-cli status [--json]
      soul-thermal-cli doctor [--json]
      soul-thermal-cli watch [--interval 1-10] [--count 1-3600] [--json]
      soul-thermal-cli --mcp-list
      soul-thermal-cli --mcp-stdio
      soul-thermal-cli --version

    退出码：0 成功 / 2 参数错误 / 3 无法产出报告（需要 macOS 14+）
    只读：不 root、不 powermetrics、不写 SMC、不改系统设置。
    """
    FileHandle.standardError.write(Data((text + "\n").utf8))
    exit(2)
}

let minimumSystem = OperatingSystemVersion(majorVersion: 14, minorVersion: 0, patchVersion: 0)
guard ProcessInfo.processInfo.isOperatingSystemAtLeast(minimumSystem) else {
    fail("需要 macOS 14 或更新", code: 3)
}

var arguments = Array(CommandLine.arguments.dropFirst())
let json = arguments.contains("--json")
arguments.removeAll { $0 == "--json" }
guard let command = arguments.first else { usage() }

func watchJSON(_ report: StatusReport, seq: Int, interval: Int) -> String {
    do {
        let data = try Report.encoder().encode(report)
        guard var object = (try JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            throw NSError(domain: "soul-thermal", code: 1)
        }
        object["seq"] = seq
        object["intervalSeconds"] = interval
        let output = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
        return String(decoding: output, as: UTF8.self)
    } catch {
        fail("watch JSON 编码失败：\(error.localizedDescription)")
    }
}

func humanStatus(_ report: StatusReport) {
    let temperature = report.thermal.dieMaxC.value.map { String(format: "%.1f°C", $0) } ?? "--"
    let pressure = report.thermal.pressure.value ?? "unavailable"
    let cpu = report.cpu.usagePercent.value.map { String(format: "%.1f%%", $0) } ?? "--"
    let firstTop = report.top.value?.first.map { "\($0.name) \(String(format: "%.1f%%", $0.cpuPercent))" } ?? "--"
    print("\(report.generatedAt) \(pressure) \(temperature) cpu \(cpu) top \(firstTop)")
}

func humanDoctor(_ report: DoctorReport) {
    for source in report.sources {
        let state = source.available ? "ok  " : "FAIL"
        print("\(state) \(source.id.padding(toLength: 28, withPad: " ", startingAt: 0)) \(source.detail)")
    }
    print("verdict pressure=\(report.verdict.pressure) temperature=\(report.verdict.temperature) throttle=\(report.verdict.throttle) cpu=\(report.verdict.cpu) top=\(report.verdict.top)")
    for entry in report.degraded {
        print("degraded \(entry.field)：\(entry.reason)")
    }
}

switch command {
case "--version":
    print(AppVersion.value)

case "--mcp-list":
    let data = try JSONSerialization.data(withJSONObject: MCPTools.definitionsJSON(), options: [.sortedKeys])
    print(String(decoding: data, as: UTF8.self))

case "--mcp-stdio":
    MCPServer.run()

case "status":
    let report = Monitor.status()
    if json { printJSON(report) } else { humanStatus(report) }

case "doctor":
    let report = Doctor.run()
    if json { printJSON(report) } else { humanDoctor(report) }

case "watch":
    var interval = 2
    var count = 5
    var index = 1
    while index < arguments.count {
        switch arguments[index] {
        case "--interval":
            guard index + 1 < arguments.count, let value = Int(arguments[index + 1]) else {
                fail("--interval 需要一个整数", code: 2)
            }
            interval = value
            index += 2
        case "--count":
            guard index + 1 < arguments.count, let value = Int(arguments[index + 1]) else {
                fail("--count 需要一个整数", code: 2)
            }
            count = value
            index += 2
        default:
            fail("未知参数 \(arguments[index])", code: 2)
        }
    }
    guard (1...10).contains(interval) else { fail("--interval 必须在 1–10 之间", code: 2) }
    guard (1...3600).contains(count) else { fail("--count 必须在 1–3600 之间", code: 2) }
    signal(SIGINT) { _ in stopRequested = 1 }
    var seq = 1
    while seq <= count && stopRequested == 0 {
        Thread.sleep(forTimeInterval: Double(interval))
        if stopRequested != 0 { break }
        let report = Monitor.status()
        if json { print(watchJSON(report, seq: seq, interval: interval)) } else { humanStatus(report) }
        fflush(stdout)
        seq += 1
    }

default:
    usage()
}
