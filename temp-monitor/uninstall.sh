#!/bin/bash
# Видалення: зупиняє програму та прибирає LaunchAgent.
# З параметром --all також видаляє всю папку ~/agent/temp-monitor (разом із логами).
set -uo pipefail
DIR="$HOME/agent/temp-monitor"
LABEL="ua.agent.tempmonitor"
launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
pkill -f "TempMonitor.app/Contents/MacOS/TempMonitor" 2>/dev/null || true
rm -f "$HOME/Library/LaunchAgents/$LABEL.plist"
echo "Автозапуск вимкнено, програму зупинено."
if [ "${1:-}" = "--all" ]; then
  rm -rf "$DIR"
  echo "Папку $DIR видалено."
else
  echo "Файли й логи залишилися в $DIR (для повного видалення: ./uninstall.sh --all)."
fi
