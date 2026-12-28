#!/bin/bash
# 构建 SwiftUI 界面并打包为 .app（内嵌 7zz）
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

ARCH="$(uname -m)"
case "$ARCH" in
  arm64) SEVENZIP="$ROOT/7zip/CPP/7zip/Bundles/Alone2/b/m_arm64/7zz" ;;
  x86_64) SEVENZIP="$ROOT/7zip/CPP/7zip/Bundles/Alone2/b/m_x64/7zz" ;;
esac

if [ ! -x "$SEVENZIP" ]; then
  echo "==> 编译 7zz"
  bash "$ROOT/Scripts/build_7zz.sh"
fi

echo "==> 编译 Swift 界面（release）"
swift build -c release

APP="$ROOT/build/7-Zip Mac.app"
echo "==> 组装 $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

cp ".build/release/SevenZipMac" "$APP/Contents/MacOS/SevenZipMac"
cp "$SEVENZIP" "$APP/Contents/Resources/7zz"
chmod +x "$APP/Contents/MacOS/SevenZipMac" "$APP/Contents/Resources/7zz"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"

if [ -f "$ROOT/Resources/AppIcon.icns" ]; then
  cp "$ROOT/Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
fi

echo "==> 签名（ad-hoc）"
codesign --force --sign - "$APP/Contents/Resources/7zz"
codesign --force --deep --sign - "$APP"

echo "==> 完成：$APP"
"$APP/Contents/Resources/7zz" | head -1