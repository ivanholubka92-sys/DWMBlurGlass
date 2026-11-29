#!/bin/bash
# Збирає TempMonitor.app з Sources/main.swift (потрібні Command Line Tools).
set -euo pipefail
cd "$(dirname "$0")"
APP="TempMonitor.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp Info.plist "$APP/Contents/Info.plist"
swiftc -O -o "$APP/Contents/MacOS/TempMonitor" Sources/main.swift \
  -framework Cocoa -framework IOKit -framework UserNotifications
codesign --force --sign - "$APP" >/dev/null 2>&1 || echo "Попередження: codesign не вдався (сповіщення підуть через osascript)."
echo "Зібрано: $(pwd)/$APP"
