#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT_DIR="$ROOT/dist"
STAGE_ZIP="$(mktemp -d)"
APPCAST_DIR="$(mktemp -d)"
trap 'rm -rf "$STAGE_ZIP" "$APPCAST_DIR"' EXIT

echo "==> Building VoltBar.app..."
bash "$ROOT/build_app.sh"

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$ROOT/VoltBar.app/Contents/Info.plist")"
BUILD="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$ROOT/VoltBar.app/Contents/Info.plist")"
ZIP_NAME="VoltBar-v${VERSION}-arm64.zip"
DMG_NAME="VoltBar-v${VERSION}-arm64.dmg"
ZIP_PATH="$OUT_DIR/$ZIP_NAME"
DMG_PATH="$OUT_DIR/$DMG_NAME"
DOWNLOAD_PREFIX="https://github.com/Fawzan1509/VoltBar/releases/download/v${VERSION}/"

mkdir -p "$OUT_DIR"
rm -f "$ZIP_PATH" "$DMG_PATH" "$OUT_DIR/appcast.xml"

echo "==> Creating $ZIP_NAME (preserving symlinks & code signatures)..."
ditto -c -k --keepParent "$ROOT/VoltBar.app" "$ZIP_PATH"

echo "==> Generating appcast.xml with Sparkle (full archive only, no deltas)..."
GEN_APPCAST="$ROOT/.build/artifacts/sparkle/Sparkle/bin/generate_appcast"
if [ ! -x "$GEN_APPCAST" ]; then
    echo "ERROR: generate_appcast not found at $GEN_APPCAST" >&2
    exit 1
fi
cp "$ZIP_PATH" "$APPCAST_DIR/$ZIP_NAME"
"$GEN_APPCAST" --account voltbar --download-url-prefix "$DOWNLOAD_PREFIX" --maximum-versions 1 "$APPCAST_DIR"
cp "$APPCAST_DIR/appcast.xml" "$OUT_DIR/appcast.xml"

echo "==> Creating $DMG_NAME..."
mkdir -p "$STAGE_ZIP/dmg"
cp -R "$ROOT/VoltBar.app" "$STAGE_ZIP/dmg/VoltBar.app"
ln -s /Applications "$STAGE_ZIP/dmg/Applications"
hdiutil create -volname "VoltBar ${VERSION}" -srcfolder "$STAGE_ZIP/dmg" -ov -format UDZO "$DMG_PATH"

echo "==> Release artifacts (v${VERSION}, build ${BUILD}):"
ls -lh "$ZIP_PATH" "$DMG_PATH" "$OUT_DIR/appcast.xml"
shasum -a 256 "$ZIP_PATH" "$DMG_PATH"
