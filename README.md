# VoltBar

A lightweight, native macOS menu bar battery, power, and peripheral monitor built with Swift, SwiftUI, AppKit, Charts, IOKit, CoreBluetooth, AppIntents, Carbon, and read-only AppleSMC telemetry.

- **Zero root helpers, sudoers rules, or private frameworks**
- **Native Apple Liquid Glass** (`NSGlassEffectView` on macOS 26+/27+, `NSVisualEffectView` vibrancy fallback on macOS 14–25) with a one-click **Glass / Solid** toggle
- **Custom Retina vector menu bar icons** (`voltRing`, `voltBolt`, `powerGauge`, `sparkline`) — no battery-box duplication alongside macOS's native battery icon
- **Low idle overhead** via adaptive polling (`3 s` open / `30 s` background / `45 s` Low Power Mode) and coalesced timer tolerances

## Features

- **Overview:** Semantic circular charge gauge (`On Hold` amber accent), **Charge Phase** pill, clickable signed wattage pill, wall-clock projections (`Empty ~2:45 AM` / `Full ~11:20 PM`), EWMA smoothed time remaining, **Power Deficit** warning, customizable/reorderable cards (**Power Budget**, **Last Sleep** with wake diagnostics, **Unplug Reminder** `75–95%`, timed **Keep Awake** with **Active Sleep Blockers**), and clickable 2 × 2 drill-down tiles (`mAh`/`Wh` toggle).
- **History:** Interactive Swift Charts (`1h` / `6h` / `24h` / `7d` / `Unplug`) with plain-English 7-day baseline **Drain Insight** banner, **Since Last Unplug** active/sleep/Wh summary strip, continuous plugged-in shading, state-colored Power segments (**Charging** green, **On Hold** amber, **Battery** blue, **Deficit** red), metric-isolated hover/drag scrubbing (`⌥ Option` expands all metrics), and CSV export.
- **Devices:** On-demand peripheral discovery (AirPods Proximity Pairing BLE, BLE GATT `180F`/`2A19`, IOKit Bluetooth HID, optional USB iOS/iPadOS via `libimobiledevice`), **AirPods Instant-Connect Liquid Glass HUD** (passive connect observer + single bounded 6 s read, zero background BLE scan), and opt-in **Local Network Sync** (`_voltbar._tcp` Bonjour via `Network.framework`, **Nearby Macs** discovery strictly while tab is open).
- **Power:** Live **Power Flow** bar, **Top Energy Consumers** (popover-only Darwin `libproc`, zero root), **Last Charge** summary, **Thermal State** badge, fan RPMs (`F0Ac`/`F1Ac`), negotiated USB-PD input + **cable bottleneck hint**, collapsible **Saved Chargers** (`adapter_profiles.json`), **Cell Voltages**, **Battery Lifetime**, **Calibration Tracker**, **Battery Age**, append-only **Health Trend** sparkline, and **Copy Report** Markdown export.
- **Automation, Alerts & Portability:** Opt-in local **Webhooks & Scripts** (`hooks.json`, 5 s timeout, placeholders `{{percent}}`, `{{power_w}}`, `{{temp_c}}`, `{{event}}`), **Unusual Drain Alert** (`1.5×`–`2.5×` with `libproc` culprit hint), **Critical Battery Escalation** (`3%`–`5%` with `Sosumi` sound + non-activating floating banner), **Backup & Restore** (`.json`), **Pin / Tear-Off** floating mode, toggleable Force Touch haptics (`vb.hapticsEnabled`), **Sparkle 2 EdDSA-signed auto-updates** (auto-checks off by default; defers to `brew upgrade --cask voltbar` on Homebrew installs), bundled **`voltbar` CLI**, native `AppIntents`, `VoltBarWidgets`, and optional `⌥⌘V` hotkey.

See [FEATURES_AND_SETTINGS.md](FEATURES_AND_SETTINGS.md) for the complete reference of every feature, `UserDefaults` key, and optional integration note.

## `voltbar` CLI

VoltBar bundles a read-only CLI inside `VoltBar.app/Contents/MacOS/voltbar-cli` (named `voltbar-cli` to avoid colliding with `VoltBar` on case-insensitive APFS):

```bash
ln -sf "/Applications/VoltBar.app/Contents/MacOS/voltbar-cli" /usr/local/bin/voltbar
voltbar status --json
voltbar health --json
voltbar power --json
voltbar cells --json
```

## Optional Notes

- **USB iOS/iPadOS Battery Health:** Install open-source `libimobiledevice` (`brew install libimobiledevice`). VoltBar uses public IOKit USB detection only and never links private frameworks.
- **WidgetKit & Control Center Registration:** `build_app.sh` builds and embeds `VoltBarWidgets.appex` with ad-hoc signing; macOS requires a signed Development Team + App Group (`group.local.voltbar.app`) via Xcode to register desktop widgets and Control Center controls in the system gallery.

## Requirements

- macOS 14.0 or later (`arm64`)
- Swift 6 / Xcode Command Line Tools

## Install

### Option 1: Prebuilt DMG (Recommended)
1. Download `VoltBar-v1.6.0-arm64.dmg` (or latest `.dmg`) from [GitHub Releases](https://github.com/Fawzan1509/VoltBar/releases).
2. Open it and drag **VoltBar.app** into **Applications**.
3. Because community builds are ad-hoc signed, right-click **VoltBar.app** → **Open** on first launch, or run:
   ```bash
   xattr -cr /Applications/VoltBar.app
   ```

### Option 2: Homebrew Cask (Template Included)
```bash
brew install --cask fawzan1509/tap/voltbar
```
*(Cask template located at [packaging/homebrew/voltbar.rb](packaging/homebrew/voltbar.rb); release DMG builder at [scripts/build_dmg.sh](scripts/build_dmg.sh).)*

### Option 3: Build & Run from Source

```bash
git clone https://github.com/Fawzan1509/VoltBar.git
cd VoltBar
./build_app.sh
open VoltBar.app
```

`build_app.sh` compiles `VoltBar`, `voltbar-cli`, and `VoltBarWidgets` in release mode with SwiftPM, generates the minimalist `AppIcon.icns`, writes `Info.plist`, and ad-hoc signs `VoltBar.app`. Layered SVG icon sources live in [Resources/AppIconLayers/](Resources/AppIconLayers/) for macOS 26+ Dark / Clear / Tinted modes.

## Privacy & Architecture

- **Zero root helpers, sudoers rules, or private Apple frameworks**
- **Zero telemetry:** Zero launch or background network requests; optional Bonjour local sync (`_voltbar._tcp`) and webhooks are off by default
- **Redacted diagnostics:** `Export Diagnostics…` strips all serial numbers, UUIDs, device names, and webhook URLs

## License

MIT License — see [LICENSE](LICENSE).
