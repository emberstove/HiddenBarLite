#!/bin/zsh
# 取消 HiddenBarLite 的登录自启并退出当前实例。
# 用法：./uninstall_autostart.sh            仅移除自启（保留 ~/Applications 下的应用）
#       ./uninstall_autostart.sh --remove-app  同时删除已安装的应用副本
set -e

LABEL="com.jing.hbl.lite"
UID_NUM="$(id -u)"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
DST="$HOME/Applications/HiddenBarLite.app"

launchctl bootout "gui/$UID_NUM/$LABEL" 2>/dev/null || true
rm -f "$PLIST"
pkill -x HiddenBarLite 2>/dev/null || true

if [ "$1" = "--remove-app" ]; then
  rm -rf "$DST"
  echo "已移除登录自启、退出进程并删除 $DST"
else
  echo "已移除登录自启并退出进程（应用仍保留在 $DST）"
fi
