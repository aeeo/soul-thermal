本文档由 UI/UX 整改评审产生，是只读代码分析后的书面建议，未在本机验证编译效果，实施前需要在 macOS 环境里构建确认。

## soul-thermal

定位建议继续保持**轻量、克制、非玻璃拟态**，只增加少量暖色产品语言和卡片层级。

### 1. 增加本地视觉 token

在 `Sources/SoulThermalApp/PanelView.swift` 顶部加入类似：

```swift
private enum ThermalStyle {
    static let accent = Color(red: 0.85, green: 0.38, blue: 0.21) // #D96136
    static let accentSoft = accent.opacity(0.12)
    static let card = Color.primary.opacity(0.045)
    static let line = Color.primary.opacity(0.09)

    static let normal = Color(red: 0.25, green: 0.57, blue: 0.40)   // #409166
    static let warm = Color(red: 0.79, green: 0.47, blue: 0.18)     // #C9782E
    static let critical = Color(red: 0.78, green: 0.28, blue: 0.22) // #C64738
}
```

这样可以把温度、强调色和卡片色从系统默认色中分离出来，同时不使用任何材质或玻璃效果。

### 2. 给曲线和 Top3 加轻量卡片

在 `PanelView.swift` 增加一个 `ViewModifier`：

```swift
private struct ThermalCard: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(12)
            .background(
                ThermalStyle.card,
                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(ThermalStyle.line, lineWidth: 1)
            )
    }
}
```

建议应用位置：

- `PanelView.curveSection`：加 `.thermalCard()`
- `PanelView.topSection`：加 `.thermalCard()`
- `PanelView.body` 中两处 `Divider()` 可以改为普通间距，根 `VStack` 从 `spacing: 10` 改成 `spacing: 12`。

保留 `320×360` 和 14pt 页边距即可，无需更多外框。

### 3. 重做曲线图配色

在 `PanelView.swift:72-95` 的 `Canvas` 中：

- 数据线：`ThermalStyle.accent`，线宽从 `1.5` 提高到 `2`
- 空状态基线：`Color.secondary.opacity(0.18)`，`dash: [2, 4]`
- 在数据线下面增加面积渐变：

```swift
var area = line
area.addLine(to: CGPoint(x: size.width, y: size.height))
area.addLine(to: CGPoint(x: 0, y: size.height))
area.closeSubpath()
context.fill(
    area,
    with: .linearGradient(
        Gradient(colors: [
            ThermalStyle.accent.opacity(0.20),
            ThermalStyle.accent.opacity(0.02),
        ]),
        startPoint: .top,
        endPoint: .bottom
    )
)
```

### 4. 替换系统红绿灯式状态色

`PanelView.swift:52-59` 的 `pressureColor` 当前直接使用 `.green / .orange / .red`。建议改成：

- `"正常"` → `ThermalStyle.normal`
- `"偏热"` → `ThermalStyle.warm`
- `"严重"` / `"危急"` → `ThermalStyle.critical`
- 其它 → `.secondary`

颜色仍保留语义，但会与暖色主强调色更接近。

### 5. 强化温度头部

`PanelView.swift:24-49`：

- 把温度计图标放进 `30×30` 的圆角底：

```swift
Image(systemName: "thermometer.medium")
    .font(.system(size: 14, weight: .semibold))
    .foregroundStyle(ThermalStyle.accent)
    .frame(width: 30, height: 30)
    .background(
        ThermalStyle.accentSoft,
        in: RoundedRectangle(cornerRadius: 8, style: .continuous)
    )
```

- 当前温度保持 20pt rounded，不再放大。
- 热压力标签继续靠右，使用 `ThermalStyle` 的语义色。

### 6. Top3 行增加统一底纹

`PanelView.swift:100-124` 中每个进程行可改成：

```swift
.padding(.horizontal, 8)
.frame(height: 26)
.background(
    Color.primary.opacity(0.035),
    in: RoundedRectangle(cornerRadius: 8, style: .continuous)
)
```

这样比增加新的外框更轻，也能让 Top3 和曲线卡片形成清晰层级。

### 7. 处理永久显示的“限频不可用”

`PanelView.swift:126-130` 的 `throttleRow` 目前始终占一行独立主内容位置。若该功能长期没有频率源，建议把它移到 footer 的三级说明文字中，字号保持 10pt，不单独占据主内容区。
