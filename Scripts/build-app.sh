#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="$ROOT/build/Focus Dial.app"
BIN_NAME="FocusDial"

echo "==> Building universal release binary (arm64 + x86_64)"
ARCHS=(--arch arm64 --arch x86_64)
swift build -c release --package-path "$ROOT" "${ARCHS[@]}"
BIN_PATH="$(swift build -c release --package-path "$ROOT" "${ARCHS[@]}" --show-bin-path)/$BIN_NAME"

echo "==> Assembling app bundle at $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
mkdir -p "$APP/Contents/Resources"
cp "$BIN_PATH" "$APP/Contents/MacOS/$BIN_NAME"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
cp "$ROOT/Resources/FocusDial.icns" "$APP/Contents/Resources/FocusDial.icns"

echo "==> Ad-hoc code signing"
codesign --force --deep --sign - "$APP"

echo "==> Done: $APP"
echo "    Install with: cp -R \"$APP\" /Applications/"
