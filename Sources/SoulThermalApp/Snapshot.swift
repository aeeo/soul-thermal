import AppKit
import Foundation
import SoulThermalCore
import SwiftUI

/// `--snapshot <png> [--snapshot-samples N] [--snapshot-interval S]`：真实采样后离屏渲染。
enum Snapshot {
    @MainActor
    static func render(path: String, arguments: [String]) {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.accessory)

        let samples = max(1, intValue(arguments, flag: "--snapshot-samples", fallback: 8))
        let interval = max(0, doubleValue(arguments, flag: "--snapshot-interval", fallback: 0.5))
        let model = PanelModel()
        for index in 0..<samples {
            model.apply(Monitor.status())
            if index < samples - 1 { Thread.sleep(forTimeInterval: interval) }
        }

        let view = PanelView(model: model).frame(width: 320, height: 360)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        guard let image = renderer.nsImage,
              let tiff = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiff),
              let png = bitmap.representation(using: .png, properties: [:]) else {
            FileHandle.standardError.write(Data("[soul-thermal] 面板渲染失败\n".utf8))
            exit(1)
        }
        let url = URL(fileURLWithPath: path)
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            try png.write(to: url)
        } catch {
            FileHandle.standardError.write(Data("[soul-thermal] 写入 \(path) 失败：\(error.localizedDescription)\n".utf8))
            exit(1)
        }
        print("snapshot \(path) points=\(model.curve.count)")
    }

    private static func intValue(_ arguments: [String], flag: String, fallback: Int) -> Int {
        guard let index = arguments.firstIndex(of: flag), index + 1 < arguments.count,
              let value = Int(arguments[index + 1]) else { return fallback }
        return value
    }

    private static func doubleValue(_ arguments: [String], flag: String, fallback: Double) -> Double {
        guard let index = arguments.firstIndex(of: flag), index + 1 < arguments.count,
              let value = Double(arguments[index + 1]) else { return fallback }
        return value
    }
}
