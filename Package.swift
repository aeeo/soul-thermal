// swift-tools-version: 6.0
// soul-thermal：菜单栏热压力与芯片温度，10 分钟内存曲线 + Top3 CPU 进程。
//
// 五个 target：
// - SoulThermalSys：项目内 C shim，包住 mach / libproc / 私有 IOHID / IOKit。
//   私有符号只在运行时 dlsym 解析，缺失时返回错误而不是崩溃。
// - SoulThermalCore：纯逻辑 + 采样编排，GUI 与 CLI 共用，可单测。
// - SoulThermalApp：菜单栏 App（LSUIElement）。
// - SoulThermalCLI：status / doctor / watch / --mcp-list / --mcp-stdio。
// - SoulThermalCoreTests：环形缓冲、降级、报告形状。
import PackageDescription

let package = Package(
    name: "soul-thermal",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "SoulThermal", targets: ["SoulThermalApp"]),
        .executable(name: "soul-thermal-cli", targets: ["SoulThermalCLI"]),
        .library(name: "SoulThermalCore", targets: ["SoulThermalCore"]),
    ],
    targets: [
        .target(name: "SoulThermalSys", path: "Sources/SoulThermalSys"),
        .target(
            name: "SoulThermalCore",
            dependencies: ["SoulThermalSys"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .executableTarget(
            name: "SoulThermalApp",
            dependencies: ["SoulThermalCore"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .executableTarget(
            name: "SoulThermalCLI",
            dependencies: ["SoulThermalCore"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(
            name: "SoulThermalCoreTests",
            dependencies: ["SoulThermalCore", "SoulThermalSys"],
            path: "Tests/SoulThermalCoreTests",
            exclude: ["Fixtures"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
