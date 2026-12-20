#!/bin/zsh
# 构建 HiddenBarLite.app（原生架构，极致精简）
set -e
cd "$(dirname "$0")"

APP="HiddenBarLite.app"
ARCH="$(uname -m)"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

clang -fobjc-arc -Os -flto -dead_strip \
      -mmacosx-version-min=11.0 \
      -arch "$ARCH" \
      -framework Cocoa \
      -o "$APP/Contents/MacOS/HiddenBarLite" main.m

strip -x "$APP/Contents/MacOS/HiddenBarLite" 2>/dev/null || true
cp Info.plist "$APP/Contents/Info.plist"
cp AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
codesign --force --sign - "$APP"

echo "built: $(pwd)/$APP ($(du -sh "$APP" | cut -f1))"
