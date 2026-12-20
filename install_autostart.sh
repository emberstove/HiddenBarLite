#!/bin/zsh
# 安装 HiddenBarLite 并注册登录自启：
#   - 复制应用包到 ~/Applications/HiddenBarLite.app（不依赖工作区目录长期存在）
# 写入 ~/Library/LaunchAgents/com.jing.hbl.lite.plist
#     RunAtLoad：登录后自动启动；KeepAlive { SuccessfulExit=false }：异常退出/崩溃后自动拉起。
#   - 立即在本次登录会话中启动（无需注销）
set -e

HERE="$(cd "$(dirname "$0")" && pwd)"
SRC="$HERE/HiddenBarLite.app"
DST="$HOME/Applications/HiddenBarLite.app"
LABEL="com.jing.hbl.lite"
UID_NUM="$(id -u)"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"

if [ ! -x "$SRC/Contents/MacOS/HiddenBarLite" ]; then
  echo "未找到可用的 $SRC，请先运行 ./build.sh" >&2
  exit 1
fi

mkdir -p "$HOME/Applications" "$HOME/Library/LaunchAgents"

# 先卸掉旧的登录任务与正在运行的实例（含从工作区直接打开的实例）
launchctl bootout "gui/$UID_NUM/$LABEL" 2>/dev/null || true
pkill -x HiddenBarLite 2>/dev/null || true
sleep 0.4

rm -rf "$DST"
cp -R "$SRC" "$DST"

cat > "$PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>Label</key>
	<string>$LABEL</string>
	<key>ProgramArguments</key>
	<array>
		<string>$DST/Contents/MacOS/HiddenBarLite</string>
	</array>
	<key>LimitLoadToSessionType</key>
	<string>Aqua</string>
	<key>RunAtLoad</key>
	<true/>
	<key>KeepAlive</key>
	<dict>
		<key>SuccessfulExit</key>
		<false/>
	</dict>
	<key>ThrottleInterval</key>
	<integer>5</integer>
</dict>
</plist>
EOF

plutil -lint "$PLIST" >/dev/null
launchctl bootstrap "gui/$UID_NUM" "$PLIST"
launchctl enable "gui/$UID_NUM/$LABEL" 2>/dev/null || true

echo "已安装：$DST"
echo "已注册登录自启：$PLIST"
