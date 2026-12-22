# SoulThermal · 温度监视器

风扇突然变响时，点开菜单栏，对照芯片温度、系统热压力和 CPU 占用最高的三个进程。

**macOS 14+** · [AGPL-3.0-only](LICENSE) · [灵魂软件工厂](https://soul.wamodel.com/)

[下载预览版](https://github.com/aeeo/soul-thermal/releases/latest) · [在线体验](https://soul.wamodel.com/thermal/) · [从源码构建](#从源码构建) · [提交需求](mailto:hearhear@foxmail.com)

[![SoulThermal 网页交互演示（示例数据）](docs/demo.gif)](https://soul.wamodel.com/thermal/)

*网页交互演示，使用示例数据。点击图片可以亲自试用。*

## 能做什么

- **菜单栏看温度**：显示芯片温度与系统热压力，点开看当前值、峰值和近 10 分钟曲线。
- **热压力档位**：macOS 报告的系统热状态，适合和温度趋势一起读。
- **CPU 占用前三**：通过连续采样估算进程占用，对照正在运行的任务。
- **只读监测**：无需 root，不控制风扇，不改系统设置；温度读不到时标明不可用，不伪造读数。

## 安装

到 [Releases](https://github.com/aeeo/soul-thermal/releases/latest) 下载 `SoulThermal-<版本>.zip` 或 `.dmg`（arm64 + x86_64），解压或打开后把应用拖进「应用程序」。要求 macOS 14 或更高版本。

预览包是 ad-hoc 签名、未公证的：首次打开会被 Gatekeeper 拦下，需要到「系统设置 → 隐私与安全性」点「仍要打开」，或在 Finder 里右键 App →「打开」→「仍要打开」。升级后可能需要重新授权。

发布页同时提供 `SHA256SUMS`；下载后可在文件所在目录运行 `shasum -a 256 -c SHA256SUMS --ignore-missing` 校验。

## 怎样读面板

| 读数 | 含义 |
| --- | --- |
| 热压力 | macOS 报告的系统状态，可与温度趋势一起看 |
| 芯片温度 | 从可用的芯片传感器读取，展示当前值和近 10 分钟的变化 |
| CPU 排行 | 通过连续采样估算进程占用，首个采样周期需要等待 |
| 限频 | 缺少可靠的当前频率来源时显示不可用 |

安装后从菜单栏点开 SoulThermal 就能看到这些读数：

```bash
build/SoulThermal.app/Contents/MacOS/soul-thermal-cli status --json
build/SoulThermal.app/Contents/MacOS/soul-thermal-cli doctor
```

## 兼容性与隐私

- 温度依赖系统私有 IOHID 接口。硬件或系统版本不支持时，相关读数会标为不可用。
- 应用只读采样，无需 root；不需要辅助功能或屏幕录制权限。
- 曲线和采样只保存在内存中，退出即清空；不联网、不收集遥测。

## 从源码构建

需要 macOS 14 或更高版本、支持 Swift 6 的 Xcode 或 Command Line Tools、Node.js 24。以下命令从克隆仓库开始，在 Mac 上生成本机架构的应用。

```bash
git clone https://github.com/aeeo/soul-thermal.git
cd soul-thermal
swift test
bash scripts/build-app.sh
open build/SoulThermal.app
```

构建脚本会在本机签名。找不到本地签名身份时使用 ad-hoc 签名，重新构建后可能需要重新授权。

## 命令行与 MCP

`soul-thermal-cli` 提供一次快照与连续采样：

```bash
build/SoulThermal.app/Contents/MacOS/soul-thermal-cli status --json
build/SoulThermal.app/Contents/MacOS/soul-thermal-cli doctor --json
build/SoulThermal.app/Contents/MacOS/soul-thermal-cli watch --interval 2 --count 5
```

同一个 `soul-thermal-cli` 还带 MCP：`--mcp-stdio` 启动 stdio 服务，`--mcp-list` 列出三个只读工具：`soulthermal_status`、`soulthermal_history`、`soulthermal_doctor`。不带参数运行会打印全部用法。

## 反馈与许可

欢迎把使用场景和想要的功能发到 [hearhear@foxmail.com](mailto:hearhear@foxmail.com)，我们会在当天答复。提交问题时请注明 macOS 版本，并移除日志中的个人信息。

本项目以 [GNU AGPL v3.0 only](LICENSE)（`AGPL-3.0-only`）发布。Copyright © 2026 aeeo。
