#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VERSION="${1:-$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$ROOT/VoltBar.app/Contents/Info.plist" 2>/dev/null || echo "1.6.0")}"
OUT_DIR="$ROOT/dist"
STAGE="$(mktemp -d)"
DMG_NAME="VoltBar-v${VERSION}-arm64.dmg"
DMG_PATH="$OUT_DIR/$DMG_NAME"

trap 'rm -rf "$STAGE"' EXIT

echo "==> Building VoltBar v${VERSION} (arm64 release)..."
bash "$ROOT/build_app.sh"

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$ROOT/VoltBar.app/Contents/Info.plist")"
DMG_NAME="VoltBar-v${VERSION}-arm64.dmg"
DMG_PATH="$OUT_DIR/$DMG_NAME"

echo "==> Staging DMG..."
mkdir -p "$OUT_DIR"
rm -f "$DMG_PATH"
cp -R "$ROOT/VoltBar.app" "$STAGE/VoltBar.app"
ln -s /Applications "$STAGE/Applications"

echo "==> Creating $DMG_NAME..."
hdiutil create -volname "VoltBar ${VERSION}" -srcfolder "$STAGE" -ov -format UDZO "$DMG_PATH"

echo "==> SHA-256:"
shasum -a 256 "$DMG_PATH"
echo "==> Done: $DMG_PATH"
