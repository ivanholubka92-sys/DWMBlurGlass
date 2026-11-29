#!/bin/bash
# Встановлення: копіює файли в ~/agent/temp-monitor, збирає, реєструє LaunchAgent і запускає.
# sudo НЕ використовується.
set -euo pipefail
DIR="$HOME/agent/temp-monitor"
LABEL="ua.agent.tempmonitor"
SRC="$(cd "$(dirname "$0")" && pwd)"

if [ "$SRC" != "$DIR" ]; then
  mkdir -p "$DIR"
  cp -R "$SRC"/Sources "$SRC"/*.sh "$SRC"/*.plist "$SRC"/README.md "$DIR"/
fi
cd "$DIR"
mkdir -p logs

if ! xcrun --find swiftc >/dev/null 2>&1; then
  echo "Не знайдено компілятор Swift. Зараз відкриється вікно встановлення Command Line Tools."
  echo "Після встановлення запустіть ./install.sh ще раз."
  xcode-select --install || true
  exit 1
fi

./build.sh

sed "s|__DIR__|$DIR|g" LaunchAgent.template.plist > "$LABEL.plist"
mkdir -p "$HOME/Library/LaunchAgents"
cp "$LABEL.plist" "$HOME/Library/LaunchAgents/$LABEL.plist"

launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
sleep 1
launchctl bootstrap "gui/$(id -u)" "$HOME/Library/LaunchAgents/$LABEL.plist"

echo
echo "Готово. Програма запущена і стартуватиме при кожному вході в систему."
echo "Поточні показники:"
"$DIR/TempMonitor.app/Contents/MacOS/TempMonitor" --once
