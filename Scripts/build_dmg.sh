#!/bin/bash
# 把 build/7-Zip Mac.app 打成一个 DMG（拖进「应用程序」即可安装）
# 用法：bash Scripts/build_dmg.sh [版本号]   版本号缺省取 Info.plist 里的 CFBundleShortVersionString
set -euo pipefail

cd "$(dirname "$0")/.."
APP="build/7-Zip Mac.app"
[ -d "$APP" ] || { echo "先跑 Scripts/build_app.sh：找不到 $APP"; exit 1; }

VERSION="${1:-$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")}"
OUT="build/SevenZipMac-${VERSION}-macos.dmg"
STAGE="build/dmg-stage"

rm -rf "$STAGE" "$OUT"
mkdir -p "$STAGE"
# 只放 app 和指向 /Applications 的快捷方式，Windows 用户熟悉的那套拖动安装
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"

hdiutil create \
  -volname "7-Zip Mac" \
  -srcfolder "$STAGE" \
  -fs HFS+ \
  -format UDZO \
  -ov \
  "$OUT" >/dev/null

rm -rf "$STAGE"

echo "==> 完成：$OUT"
ls -lh "$OUT" | awk '{print $5, $9}'
shasum -a 256 "$OUT"