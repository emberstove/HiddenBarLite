#!/bin/zsh
# 构建 HiddenBarLite.app（原生架构，极致精简）
set -e
cd "$(dirname "$0")"

APP="HiddenBarLite.app"
ARCH="$(uname -m)"

# 图标不纳入版本库：若缺失则由 make_icon.m 现场生成 AppIcon.icns
if [ ! -f AppIcon.icns ]; then
  ICON_TMP="$(mktemp -d)"
  clang -fobjc-arc -Os -framework Cocoa -framework ImageIO -o "$ICON_TMP/make_icon" make_icon.m
  "$ICON_TMP/make_icon" "$ICON_TMP" >/dev/null
  iconutil -c icns "$ICON_TMP/AppIcon.iconset" -o AppIcon.icns
  rm -rf "$ICON_TMP"
fi

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

clang -fobjc-arc -Os -flto -dead_strip \
      -mmacosx-version-min=11.0 \
      -arch "$ARCH" \
      -framework Cocoa \
      -framework ApplicationServices \
      -o "$APP/Contents/MacOS/HiddenBarLite" main.m

strip -x "$APP/Contents/MacOS/HiddenBarLite" 2>/dev/null || true
cp Info.plist "$APP/Contents/Info.plist"
cp AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
codesign --force --sign - "$APP"

echo "built: $(pwd)/$APP ($(du -sh "$APP" | cut -f1))"
