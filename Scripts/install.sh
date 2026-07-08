#!/usr/bin/env bash
# Build Focus Dial, install it to /Applications, and remove the local build
# copy so it doesn't show up a second time in Spotlight.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BUILT="$ROOT/build/Focus Dial.app"
DEST="/Applications/Focus Dial.app"

"$ROOT/Scripts/build-app.sh"

echo "==> Installing to $DEST"
rm -rf "$DEST"
cp -R "$BUILT" "$DEST"

echo "==> Removing local build copy"
rm -rf "$BUILT"

echo "==> Refreshing icon cache"
killall Dock Finder 2>/dev/null || true

echo "==> Installed: $DEST"
