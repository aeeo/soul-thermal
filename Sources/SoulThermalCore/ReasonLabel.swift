import Foundation

/// 内部原因码 → 界面文案。内部代号只进日志与 `doctor`，界面不出现。
public func reasonLabel(_ code: String) -> String {
    switch code {
    case "hid_unavailable":
        return "这台 Mac 读不到芯片温度传感器"
    case "hid_no_valid_sensors":
        return "传感器暂无有效读数"
    default:
        return "未知原因（\(code)）"
    }
}

/// 面板与菜单栏共用的展示文案，纯字符串拼接，便于单测。
public enum PanelText {
    /// 面板底部：温度读不到时还能看什么、下一步去哪查。
    public static let unavailableNextStep = "档位与 Top3 仍可用；运行 `soul-thermal-cli doctor` 查看详情"

    /// 曲线空态：读不到温度与「还没采到两个点」必须分开说。
    public static func curveEmptyLabel(unavailable: String?) -> String {
        unavailable == nil ? "采样中" : "温度不可用"
    }

    /// 菜单栏 tooltip：档位始终显示；温度读不到时补中文原因。
    public static func statusTooltip(pressure: String?, dieUnavailable: String?) -> String {
        let label = ThermalSampler.label(pressure)
        guard let dieUnavailable else { return "SoulThermal：\(label)" }
        return "SoulThermal：\(label) · \(reasonLabel(dieUnavailable))"
    }
}