#!/bin/bash
# Builds SnowBuddy.app and installs it into ~/Applications.
#   ./build.sh           build + install
#   ./build.sh --run     build + install + launch
#   ./build.sh --swiftc  use plain swiftc instead of SwiftPM
set -euo pipefail
cd "$(dirname "$0")"

ARCH="$(uname -m)"            # x86_64 on an Intel MacBook Pro 2017
APP_NAME="SnowBuddy"
BUILD_DIR="build"
APP="$BUILD_DIR/$APP_NAME.app"
DEST="$HOME/Applications"
RUN=0
USE_SWIFTC=0
for a in "$@"; do
  case "$a" in
    --run) RUN=1 ;;
    --swiftc) USE_SWIFTC=1 ;;
  esac
done

if ! command -v swift >/dev/null 2>&1; then
  echo "Swift not found. Install the Command Line Tools first:  xcode-select --install" >&2
  exit 1
fi

mkdir -p "$BUILD_DIR"
if [ "$USE_SWIFTC" = 1 ]; then
  echo "==> Compiling with swiftc ($ARCH)..."
  swiftc -O -parse-as-library -swift-version 5 \
    -target "$ARCH-apple-macos14.0" \
    Sources/SnowBuddy/*.swift \
    -o "$BUILD_DIR/$APP_NAME"
  BIN="$BUILD_DIR/$APP_NAME"
else
  echo "==> swift build -c release ($ARCH)..."
  swift build -c release --arch "$ARCH"
  BIN="$(swift build -c release --arch "$ARCH" --show-bin-path)/$APP_NAME"
fi

echo "==> Assembling ${APP}..."
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/$APP_NAME"
cp Resources/Info.plist "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"

echo "==> Rendering the app icon..."
ICONSET="$BUILD_DIR/AppIcon.iconset"
rm -rf "$ICONSET"
if "$APP/Contents/MacOS/$APP_NAME" --export-iconset "$ICONSET" && command -v iconutil >/dev/null 2>&1; then
  iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns" || echo "   (iconutil failed, continuing without icon)"
fi

echo "==> Ad-hoc code signing..."
codesign --force --deep --sign - "$APP"

echo "==> Installing to ${DEST}..."
mkdir -p "$DEST"
if pgrep -x "$APP_NAME" >/dev/null 2>&1; then
  pkill -x "$APP_NAME" || true
  sleep 0.5
fi
rm -rf "$DEST/$APP_NAME.app"
cp -R "$APP" "$DEST/"
echo "Done: $DEST/$APP_NAME.app"

if [ "$RUN" = 1 ]; then
  open "$DEST/$APP_NAME.app"
fi
