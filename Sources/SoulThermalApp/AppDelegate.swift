import AppKit
import Foundation
import SoulThermalCore
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem?
    private var popover: NSPopover?
    private var timer: Timer?
    private var lastTitle = ""
    let model = PanelModel()

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let image = Bundle.main.image(forResource: "StatusTemplate") {
            image.isTemplate = true
            image.size = NSSize(width: 18, height: 18)
            item.button?.image = image
            item.button?.imagePosition = .imageLeading
        }
        item.button?.target = self
        item.button?.action = #selector(togglePopover)
        item.button?.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        item.button?.title = "--°"
        statusItem = item

        sample()
        let timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            self?.sample()
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    /// HID 读取约 45ms：放后台队列，主线程只应用快照。
    private func sample() {
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let self else { return }
            let report = Monitor.status()
            DispatchQueue.main.async { self.apply(report) }
        }
    }

    private func apply(_ report: StatusReport) {
        model.apply(report)
        let title = report.thermal.dieMaxC.value.map { String(format: "%3.0f°", $0) } ?? "--°"
        if title != lastTitle {
            statusItem?.button?.title = title
            lastTitle = title
        }
        statusItem?.button?.toolTip = PanelText.statusTooltip(
            pressure: report.thermal.pressure.value,
            dieUnavailable: report.thermal.dieMaxC.unavailable
        )
    }

    @objc private func togglePopover() {
        guard let button = statusItem?.button else { return }
        if popover == nil {
            let popover = NSPopover()
            popover.behavior = .transient
            popover.animates = false
            popover.contentSize = NSSize(width: 320, height: 360)
            popover.contentViewController = NSHostingController(rootView: PanelView(model: model))
            self.popover = popover
        }
        if popover?.isShown == true {
            popover?.performClose(nil)
        } else {
            NSApp.activate(ignoringOtherApps: true)
            popover?.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        }
    }
}
