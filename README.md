# VoltBar

A lightweight, native macOS menu bar battery, power, and peripheral monitor built with Swift, SwiftUI, AppKit, Charts, IOKit, CoreBluetooth, AppIntents, Carbon, and read-only AppleSMC telemetry.

- **Zero root helpers, sudoers rules, or private frameworks**
- **Native Apple Liquid Glass** (`NSGlassEffectView` on macOS 26+/27+, `NSVisualEffectView` vibrancy fallback on macOS 14–25) with a one-click **Glass / Solid** toggle
- **Custom Retina vector menu bar icons** (`voltRing`, `voltBolt`, `powerGauge`) — no battery-box duplication alongside macOS's native battery icon
- **Low idle overhead** via adaptive polling (`3 s` open / `30 s` background / `45 s` Low Power Mode) and coalesced timer tolerances

## Features

- **Overview:** Circular charge gauge, live wattage, wall-clock projections (`Empty ~2:45 AM` / `Full ~11:20 PM`), EWMA smoothed time remaining, **Power Deficit** warning, collapsible **"Make It Last" Power Budget** advisor, **Last Sleep** drain card, **Unplug Reminder** target chips (`75–95%`), and timed **Keep Awake** (`Off` / `Mac` / `Display`, `30m` / `1h` / `2h` / `∞`, battery safety cutoff, collapsible **Active Sleep Blockers**).
- **History:** Interactive Swift Charts (`1h` / `6h` / `24h` / `7d`) for `Charge %`, `Power (W)`, and `Temp`, plugged-in background shading, metric-isolated hover/drag scrubbing (`⌥ Option` expands all metrics), dynamic summary chips, AC vs. Battery split bar, and CSV export.
- **Devices:** On-demand peripheral discovery (active only while tab is open) for AirPods Proximity Pairing BLE broadcasts, BLE GATT Battery Service (`180F`/`2A19`), and IOKit Bluetooth HID accessories, with right-click **Pin to Top** and **Hide Device**.
- **Power:** Live **Power Flow** bar, **Top Energy Consumers** (popover-only Darwin `libproc`, zero root), **Last Charge** summary, **Thermal State** badge, conditional read-only fan RPM readout (`F0Ac`/`F1Ac`), **Battery Age**, append-only daily **Health Trend** sparkline, and **Copy Report** Markdown export.
- **Shortcuts & Controls:** Native `AppIntents` (`GetBatteryStatusIntent`, `GetBatteryHealthIntent`, `SetKeepAwakeIntent`), right-click quick menu, optional floating Liquid Glass HUD alerts, `⌘1`–`⌘5` tab shortcuts, `⌘R` refresh, and optional global hotkey (`⌥⌘V`, no Accessibility permission required).

See [FEATURES_AND_SETTINGS.md](FEATURES_AND_SETTINGS.md) for the complete reference of every feature and `UserDefaults` key.

## Requirements

- macOS 14.0 or later (`arm64`)
- Swift 6 / Xcode Command Line Tools

## Build & Run from Source

```bash
git clone https://github.com/Fawzan1509/VoltBar.git
cd VoltBar
./build_app.sh
open VoltBar.app
```

`build_app.sh` compiles the release `arm64` binary with SwiftPM, generates the minimalist `AppIcon.icns`, writes `Info.plist`, and ad-hoc signs `VoltBar.app`.

## License

MIT License — see [LICENSE](LICENSE).
