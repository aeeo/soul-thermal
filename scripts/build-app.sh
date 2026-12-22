#!/usr/bin/env bash
# 组装 SoulThermal.app：Swift 产物 + Info.plist + tools/mac-sign.mjs 签名。
set -euo pipefail
cd "$(dirname "$0")/.."

CONFIG=release
PRODUCT="SoulThermal"
APP="build/$PRODUCT.app"
EXE="SoulThermal"
CLI="soul-thermal-cli"

echo "==> swift build -c $CONFIG"
swift build -c "$CONFIG"

echo "==> assemble $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp ".build/$CONFIG/$EXE" "$APP/Contents/MacOS/$EXE"
cp ".build/$CONFIG/$CLI" "$APP/Contents/MacOS/$CLI"
cp Resources/Info.plist "$APP/Contents/Info.plist"

# 嵌套可执行文件先签，再签整个包 —— --nested 做的就是这件事。
node tools/icons/mac.mjs "$APP"
node tools/mac-sign.mjs "$APP" --nested

echo "built $APP"
echo "运行：open \"$APP\"    命令行：\"$APP/Contents/MacOS/$CLI\" status --json"
