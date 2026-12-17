#!/bin/bash
# 构建 SnapPlain.app：swift build -> 组装 .app -> ad-hoc 签名 -> 打 zip
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Resources/Info.plist)"
APP="$ROOT/dist/SnapPlain.app"
ZIP="$ROOT/dist/SnapPlain-$VERSION.zip"

echo "==> swift build -c release"
swift build -c release

BIN="$(swift build -c release --show-bin-path)/SnapPlain"
if [[ ! -f "$BIN" ]]; then
  echo "找不到构建产物：$BIN" >&2
  exit 1
fi

echo "==> 组装 $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/SnapPlain"
cp Resources/Info.plist "$APP/Contents/Info.plist"
if [[ -f Resources/AppIcon.icns ]]; then
  cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
fi

echo "==> ad-hoc 签名"
codesign --force --deep --sign - "$APP"

echo "==> 打包 $ZIP"
rm -f "$ZIP"
ditto -c -k --keepParent "$APP" "$ZIP"

echo "完成：$APP"
echo "安装包：$ZIP"
echo "提示：首次打开未签名应用，请右键 App → 打开；截图需在系统设置里授予「屏幕录制」权限。"