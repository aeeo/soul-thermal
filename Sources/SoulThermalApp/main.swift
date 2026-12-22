import AppKit
import Foundation
import SoulThermalCore

// 菜单栏 App：无 Dock 图标（Info.plist LSUIElement + .accessory）。
// --snapshot 在建 NSApplication 之前分流，用真实采样离屏渲染面板。
let arguments = Array(CommandLine.arguments.dropFirst())

if arguments.first == "--snapshot" {
    let path = arguments.count > 1 ? arguments[1] : "build/thermal-panel.png"
    MainActor.assumeIsolated {
        Snapshot.render(path: path, arguments: arguments)
    }
    exit(0)
}

MainActor.assumeIsolated {
    let application = NSApplication.shared
    let delegate = AppDelegate()
    application.delegate = delegate
    application.setActivationPolicy(.accessory)
    application.run()
}
