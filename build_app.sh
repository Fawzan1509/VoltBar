#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
APP_DIR="$ROOT/VoltBar.app"
CONTENTS="$APP_DIR/Contents"

echo "==> Building VoltBar, voltbar CLI, and VoltBarWidgets (release)..."
cd "$ROOT"
swift build --disable-sandbox -c release

BIN_DIR="$(swift build --disable-sandbox -c release --show-bin-path)"
BIN="$BIN_DIR/VoltBar"
CLI_BIN="$BIN_DIR/VoltBarCLI"
WIDGET_BIN="$BIN_DIR/VoltBarWidgets"

echo "==> Assembling VoltBar.app..."
rm -rf "$APP_DIR"
mkdir -p "$CONTENTS/MacOS" "$CONTENTS/Resources"
cp "$BIN" "$CONTENTS/MacOS/VoltBar"
# Note: default macOS APFS is case-insensitive, so `VoltBar` and `voltbar` cannot coexist
# in Contents/MacOS/. Store the CLI as `voltbar-cli` and symlink it to /usr/local/bin/voltbar.
cp "$CLI_BIN" "$CONTENTS/MacOS/voltbar-cli"
chmod +x "$CONTENTS/MacOS/VoltBar" "$CONTENTS/MacOS/voltbar-cli"

cat > "$CONTENTS/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleDisplayName</key>
    <string>VoltBar</string>
    <key>CFBundleExecutable</key>
    <string>VoltBar</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>local.voltbar.app</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>VoltBar</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>2.3.0</string>
    <key>CFBundleVersion</key>
    <string>16</string>
    <key>CFBundleURLTypes</key>
    <array>
        <dict>
            <key>CFBundleURLName</key>
            <string>local.voltbar.app</string>
            <key>CFBundleURLSchemes</key>
            <array>
                <string>voltbar</string>
            </array>
        </dict>
    </array>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSBluetoothAlwaysUsageDescription</key>
    <string>VoltBar passively listens for Bluetooth battery broadcasts from AirPods and accessories to display their levels in the Devices tab.</string>
    <key>NSLocalNetworkUsageDescription</key>
    <string>VoltBar uses your local network to sync battery telemetry with nearby Macs and serve the optional local Companion Dashboard.</string>
    <key>NSCalendarsFullAccessUsageDescription</key>
    <string>VoltBar optionally checks upcoming meetings to remind you to plug in before a call when your battery is low.</string>
    <key>NSCalendarsUsageDescription</key>
    <string>VoltBar optionally checks upcoming meetings to remind you to plug in before a call when your battery is low.</string>
    <key>NSBonjourServices</key>
    <array>
        <string>_voltbar._tcp</string>
    </array>
    <key>NSUserNotificationAlertStyle</key>
    <string>banner</string>
    <key>SUFeedURL</key>
    <string>https://github.com/Fawzan1509/VoltBar/releases/latest/download/appcast.xml</string>
    <key>SUPublicEDKey</key>
    <string>RU/HBQgMGtxZEr99mOcIC9S4+JjD/DW0Ul83oC/uX5o=</string>
    <key>SUEnableAutomaticChecks</key>
    <false/>
</dict>
</plist>
PLIST

SPARKLE_SRC="$ROOT/.build/artifacts/sparkle/Sparkle/Sparkle.xcframework/macos-arm64_x86_64/Sparkle.framework"
if [ -d "$SPARKLE_SRC" ]; then
    echo "==> Embedding Sparkle.framework..."
    mkdir -p "$CONTENTS/Frameworks"
    cp -R "$SPARKLE_SRC" "$CONTENTS/Frameworks/Sparkle.framework"
fi

if [ -f "$WIDGET_BIN" ]; then
    echo "==> Embedding VoltBarWidgets.appex..."
    APPEX="$CONTENTS/PlugIns/VoltBarWidgets.appex/Contents"
    mkdir -p "$APPEX/MacOS"
    cp "$WIDGET_BIN" "$APPEX/MacOS/VoltBarWidgets"
    cat > "$APPEX/Info.plist" <<'WPLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleDisplayName</key>
    <string>VoltBar Widgets</string>
    <key>CFBundleExecutable</key>
    <string>VoltBarWidgets</string>
    <key>CFBundleIdentifier</key>
    <string>local.voltbar.app.widgets</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>VoltBarWidgets</string>
    <key>CFBundlePackageType</key>
    <string>XPC!</string>
    <key>CFBundleShortVersionString</key>
    <string>2.3.0</string>
    <key>CFBundleVersion</key>
    <string>16</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSExtension</key>
    <dict>
        <key>NSExtensionPointIdentifier</key>
        <string>com.apple.widgetkit-extension</string>
    </dict>
</dict>
</plist>
WPLIST
fi

if [ -d "$BIN_DIR/VoltBar_VoltBar.bundle" ]; then
    cp -R "$BIN_DIR/VoltBar_VoltBar.bundle" "$CONTENTS/Resources/VoltBar_VoltBar.bundle"
fi

echo "==> Generating minimalist AppIcon.icns..."
ICNS_OUT="$CONTENTS/Resources/AppIcon.icns"
swift - "$ICNS_OUT" <<'SWIFT'
import AppKit

let outPath = CommandLine.arguments[1]
let entries: [(String, CGFloat)] = [
    ("icp4", 16),
    ("icp5", 32),
    ("icp6", 64),
    ("ic07", 128),
    ("ic08", 256),
    ("ic09", 512),
    ("ic10", 1024),
    ("ic11", 32),
    ("ic12", 64),
    ("ic13", 256),
    ("ic14", 512),
]

func renderPNG(size: CGFloat) -> Data {
    let px = Int(size)
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: px,
        pixelsHigh: px,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    rep.size = NSSize(width: size, height: size)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

    let rect = NSRect(x: size * 0.08, y: size * 0.08, width: size * 0.84, height: size * 0.84)
    let path = NSBezierPath(roundedRect: rect, xRadius: size * 0.2, yRadius: size * 0.2)
    let grad = NSGradient(colors: [
        NSColor(calibratedRed: 0.11, green: 0.78, blue: 0.45, alpha: 1.0),
        NSColor(calibratedRed: 0.04, green: 0.56, blue: 0.42, alpha: 1.0)
    ])!
    grad.draw(in: path, angle: -90)

    NSColor.white.withAlphaComponent(0.28).setStroke()
    path.lineWidth = max(1, size * 0.018)
    path.stroke()

    if let sym = NSImage(systemSymbolName: "bolt.fill", accessibilityDescription: nil) {
        let cfg = NSImage.SymbolConfiguration(pointSize: size * 0.46, weight: .bold)
            .applying(NSImage.SymbolConfiguration(paletteColors: [.white]))
        if let colored = sym.withSymbolConfiguration(cfg) {
            let s = colored.size
            let drawRect = NSRect(x: (size - s.width) / 2, y: (size - s.height) / 2, width: s.width, height: s.height)
            colored.draw(in: drawRect)
        }
    }

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

var body = Data()
for (tag, size) in entries {
    let png = renderPNG(size: size)
    body.append(contentsOf: tag.utf8)
    var chunkLen = UInt32(8 + png.count).bigEndian
    withUnsafeBytes(of: &chunkLen) { body.append(contentsOf: $0) }
    body.append(png)
}

var icns = Data("icns".utf8)
var totalLen = UInt32(8 + body.count).bigEndian
withUnsafeBytes(of: &totalLen) { icns.append(contentsOf: $0) }
icns.append(body)
try! icns.write(to: URL(fileURLWithPath: outPath))
SWIFT

echo "==> Ad-hoc code signing..."
if [ -d "$CONTENTS/Frameworks/Sparkle.framework" ]; then
    # Re-sign Sparkle.framework and all nested helpers/XPC services with matching ad-hoc signature.
    codesign --force --deep --sign - "$CONTENTS/Frameworks/Sparkle.framework"
fi
codesign --force --sign - "$CONTENTS/MacOS/voltbar-cli"
if [ -d "$CONTENTS/PlugIns/VoltBarWidgets.appex" ]; then
    codesign --force --sign - "$CONTENTS/PlugIns/VoltBarWidgets.appex"
fi
codesign --force --sign - "$APP_DIR"

echo "==> Done: $APP_DIR"
