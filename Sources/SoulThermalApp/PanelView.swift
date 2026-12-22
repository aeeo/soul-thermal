import SwiftUI
import SoulThermalCore

/// 320×360 菜单栏面板：当前/峰值、10 分钟曲线、Top3、限频不可用行。
struct PanelView: View {
    @ObservedObject var model: PanelModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            Divider()
            curveSection
            Divider()
            topSection
            Spacer(minLength: 0)
            throttleRow
            footer
        }
        .padding(14)
        .frame(width: 320, height: 360)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Image(systemName: "thermometer.medium")
                    .foregroundStyle(.tint)
                Text("SoulThermal")
                    .font(.system(size: 15, weight: .semibold))
                Spacer()
                Text(model.pressureLabel)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(pressureColor)
            }
            HStack(spacing: 10) {
                Text(model.dieMaxC.map { String(format: "当前 %.1f°C", $0) } ?? "当前 --°")
                    .font(.system(size: 20, weight: .medium, design: .rounded))
                    .monospacedDigit()
                Spacer()
                Text(model.peakDieMaxC.map { String(format: "峰值 %.1f°C", $0) } ?? "峰值 --°")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                Text("档位 \(model.peakPressureLabel)")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var pressureColor: Color {
        switch model.pressureLabel {
        case "偏热": return .orange
        case "严重", "危急": return .red
        case "正常": return .green
        default: return .secondary
        }
    }

    private var curveSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("近 10 分钟温度")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(model.curve.count) 点")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.tertiary)
            }
            Canvas { context, size in
                guard model.curve.count > 1, let low = model.curve.map(\.dieMaxC).min(),
                      let high = model.curve.map(\.dieMaxC).max() else {
                    let baseline = Path { path in
                        path.move(to: CGPoint(x: 0, y: size.height / 2))
                        path.addLine(to: CGPoint(x: size.width, y: size.height / 2))
                    }
                    context.stroke(baseline, with: .color(.secondary.opacity(0.3)),
                                   style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    context.draw(Text(PanelText.curveEmptyLabel(unavailable: model.unavailable))
                                    .font(.system(size: 10)).foregroundStyle(.tertiary),
                                 at: CGPoint(x: size.width / 2, y: size.height / 2))
                    return
                }
                let span = max(high - low, 1)
                var line = Path()
                for (index, point) in model.curve.enumerated() {
                    let x = size.width * CGFloat(index) / CGFloat(max(1, model.curve.count - 1))
                    let y = size.height * (1 - CGFloat((point.dieMaxC - low) / span))
                    if index == 0 { line.move(to: CGPoint(x: x, y: y)) }
                    else { line.addLine(to: CGPoint(x: x, y: y)) }
                }
                context.stroke(line, with: .color(.accentColor), lineWidth: 1.5)
            }
            .frame(height: 70)
        }
    }

    private var topSection: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("Top3 CPU 进程")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
            if model.top.isEmpty {
                Text("没有可读的进程差值")
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
            } else {
                ForEach(Array(model.top.enumerated()), id: \.offset) { _, item in
                    HStack(spacing: 6) {
                        Text(item.name)
                            .font(.system(size: 11))
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer(minLength: 4)
                        Text(String(format: "%.1f%%", item.cpuPercent))
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private var throttleRow: some View {
        Text("限频不可用 · 没有当前频率源")
            .font(.system(size: 10))
            .foregroundStyle(.tertiary)
    }

    @ViewBuilder
    private var footer: some View {
        if let code = model.unavailable {
            VStack(alignment: .leading, spacing: 2) {
                Text("温度不可用 · \(reasonLabel(code))")
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
                Text(PanelText.unavailableNextStep)
                    .font(.system(size: 9))
                    .foregroundStyle(.tertiary)
                    .textSelection(.enabled)
            }
        } else {
            Text("来源 IOHIDEventSystemClient · 置信度高 · 每 2 秒 · 仅内存")
                .font(.system(size: 9))
                .foregroundStyle(.tertiary)
        }
    }
}
