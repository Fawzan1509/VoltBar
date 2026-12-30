# VoltBar

A lightweight, native macOS menu bar battery, power, and peripheral monitor built with Swift, SwiftUI, AppKit, Charts, IOKit, CoreBluetooth, AppIntents, Carbon, and read-only AppleSMC telemetry.

- **Zero root helpers, sudoers rules, or private frameworks**
- **Native Apple Liquid Glass** (`NSGlassEffectView` on macOS 26+/27+, `NSVisualEffectView` vibrancy fallback on macOS 14–25) with a one-click **Glass / Solid** toggle
- **Custom Retina vector menu bar icons** (`voltRing`, `voltBolt`, `powerGauge`, `sparkline`, **`prismBolt`**) — no battery-box duplication alongside macOS's native battery icon
- **Low idle overhead** via event-driven `IOPSNotificationCreateRunLoopSource` push updates, relaxed background polling (`2 s` open / `18 s` AC / `25 s` battery / `45 s` Low Power Mode), 25% coalesced timer tolerances, and persistent thread-safe `IOKit` & read-only `AppleSMC` handles
- **First-Party Aesthetic Polish & Long-Term Performance:** Control Center–style detached `NSPanel` (lazily instantiated on first click, top-anchored `0.97 → 1.0` spring open/close, outside-click & deactivation dismissal with lifecycle-scoped global monitor), concentric `VoltBarRadius` tokens (`20 pt` shell / `12 pt` cards / `8 pt` inner), whisper-subtle Overview ambient state wash, hierarchical SF Symbols, `VoltBarTactileButtonStyle` hover/press feel, calm empty states, full Light/Dark Mode + `Reduce Transparency` / `Increase Contrast` / `Reduce Motion` compliance, bounded 24-hour in-memory history ring buffer, atomic daily `history.jsonl` compaction (7 days verbatim, >7 days in 15-minute `avg`/`min`/`max` buckets), and hidden-HUD Metal VRAM detachment.
- **UI Craft, Efficiency & Native Shortcuts:** Macro-free `Observation.Observable` telemetry pausing UI publishing when closed, decluttered monochrome header & borderless `⋯` footer menu, soft top/bottom scroll-edge fades, leaf-scoped rolling numbers (popover only), merged **Calibration** row, 1-click **Hide macOS stock battery icon →** helper link, **Copy Anonymized Diagnostics** (Markdown), smart **Shell Cache** diff-skipping, `4s` battery throttling on floating overlays, `15m` idle auto-pause on the Companion Server, and 5 Spotlight/Shortcuts **`AppIntents`** (`GetVoltBarStatusIntent`, `GetBatteryHealthIntent`, `StartKeepAwakeIntent`, `StopKeepAwakeIntent`, `ToggleBurnRatePillIntent`).
- **Workspace Modes, Predictive Tools & Localization (v2.3.0):** **Simple vs. Pro** workspace switcher (`vb.interfaceMode`, fresh default `Simple`, upgraders `Pro`) with collapsible per-module toggles (`vb.module.*`), **"Leave By"** CC→CV charge calculator, opt-in **Calendar Meeting Nudge** (`EventKit`, OFF by default), **Day-of-Week Pattern Forecast**, **Battery Wear vs. Apple Design Curve**, **CPU Performance Ceiling / Thermal Throttling** (`IOPMCopyCPUPowerStatus` w/ Apple Silicon `thermalState` fallback), **60s A/B Power Benchmark**, **USB-HID UPS Backup** support (`kIOPSUPSType`), **50% Storage Mode Helper**, **24-Hour Activity & Wake Timeline Strip**, zero-latency **Shell Prompt Cache** (`~/Library/Caches/VoltBar/prompt.txt`, `0600`), **Secret-Stripping Config Presets**, defensive **iCloud Settings Sync** (`NSUbiquitousKeyValueStore`), and **String Catalog** (`Localizable.xcstrings`: `en`, `ar` RTL, `es`, `fr`, `de`, `ja`, `zh-Hans`).
- **Intelligence, Diagnostics & Cross-Device Companion (v2.2.0):** Zero-timer **Per-App Average Wattage Leaderboard** (`app_wattage.json`), zero-permission **Live Spike Explainer** (`CoreAudio` mic / `CoreMediaIO` camera / `NSScreen` HDR), **Display & ProMotion Impact Badges**, interactive **"What-If" Runtime Simulator** (`5W–45W`), **CC → CV Charging Curve Overlay** (2-session comparison + `80%` taper line), **Charger Stability Grades (`A+`–`F`)**, **Guided 4-Step Battery Calibration Assistant**, **One-Click Battery Saver Audit**, opt-in **Local iPhone Companion Dashboard** (`Network.framework` + QR code + 4-digit PIN, OFF by default), **1-Click iPhone Push Presets** (`ntfy.sh`, Telegram, Discord, Pushover), **3-Step First-Run Liquid Glass Onboarding**, **1-Page Printable PDF Hardware Report**, **Live Menu Bar Width Meter (`Notch-Safe` / `Medium` / `Wide`)**, and session-only **Privacy Demo Mode (`⌘⇧D`)**.
- **Power-user diagnostics & automations (v2.1.0):** Live **Power Flow** (`Wall Input → System Load + Battery`), **Hybrid Drain (Drain-on-AC)** alerts, **USB-PD PDO rail chips** (60W/100W cable-cap detection), pure public-API **Sleep Blocker Inspector** (`IOPMCopyAssertionsByProcess`), **Overnight Sleep Drain Autopsy** (`IOPMrootDomain`), **Fans & Apple Silicon Thermal Sensors** map, **Smart Plug Charge Limiter** (Home Assistant / Shelly / HomeKit Shortcut), **Auto Keep Awake Apps** (`NSWorkspace`), **Charging Rules Engine**, **Zen Menu Bar Mode**, **Trip/Flight Wattage Budget**, **Charging Session Journal** & **Electricity Cost Tracker**, **Peripheral Days-Remaining Forecast**, **Pinned Micro-Activity Pill**, draggable **Floating Burn-Rate Mini Pill (`⌘B`)**, macOS 26+ **`LivePowerControlWidget`**, **Custom Sound Cues**, and enriched **`voltbar status --json` / `devices --json`** CLI integrations (SketchyBar, Raycast, Stream Deck).

## Features

- **Overview:** Semantic circular charge gauge (`On Hold` amber accent), **Charge Phase** pill, **80% vs. 100% split CC/CV charge ETA**, zero-jitter clickable signed wattage pill, wall-clock projections (`Empty ~2:45 AM` / `Full ~11:20 PM`), EWMA smoothed time remaining, **Power Deficit** warning, customizable/reorderable cards (**Power Budget**, **Last Sleep** with wake diagnostics, **Unplug Reminder** `75–95%`, timed **Keep Awake** with **Active Sleep Blockers**), and clickable 2 × 2 drill-down tiles (`mAh`/`Wh` toggle).
- **History:** Interactive Swift Charts (`1h` / `6h` / `24h` / `7d` / `Unplug`) with plain-English 7-day baseline **Drain Insight** banner, **Since Last Unplug** active/sleep/Wh summary strip, continuous plugged-in shading, state-colored Power segments (**Charging** green, **On Hold** amber, **Battery** blue, **Deficit** red), metric-isolated hover/drag scrubbing (`⌥ Option` expands all metrics), and CSV export.
- **Devices:** On-demand peripheral discovery (AirPods Proximity Pairing BLE, BLE GATT `180F`/`2A19`, IOKit Bluetooth HID, optional USB iOS/iPadOS via `libimobiledevice`), **AirPods Instant-Connect Liquid Glass HUD** (passive connect observer + single bounded 6 s read, zero background BLE scan), and opt-in **Local Network Sync** (`_voltbar._tcp` Bonjour via `Network.framework`, **Nearby Macs** discovery strictly while tab is open).
- **Power:** Live **Power Flow** bar, **Top Energy Consumers** (Power-tab-only Darwin `libproc`, top 5, hover Quit + Activity Monitor button), **Last Charge** summary, **Thermal State** badge, fan RPMs (`F0Ac`/`F1Ac`), negotiated USB-PD input + **cable bottleneck hint**, collapsible **Saved Chargers** (`adapter_profiles.json`), **Cell Voltages**, **Battery Lifetime**, **7-Day Care Score**, **80% Service Horizon** linear forecast, **Calibration Tracker**, **Battery Age**, append-only **Health Trend** sparkline, and **Copy Report** Markdown export.
- **Dynamic Island Notch HUD & Liquid Glass Polish:** Borderless above-menu-bar notch HUD (`vb.hudStyle`: `notch` / `glassPill`) with Compact Wing & Expanded Island layouts, hover-to-pause, and `Preview Notch HUD`. On macOS 26+/27+, uses inline `.glassEffect(.identity)` toggling, `GlassEffectContainer` + `.glassEffectID` morphing header controls, native `.scrollEdgeEffectStyle(.soft, for: .vertical)`, and native `SliderTick` marks (with clean macOS 14–25 fallbacks).
- **External Monitor Dynamic Island & Smart Suppression:** Public `CGDisplayIsBuiltin` routing renders the hardware-notch-fused `NotchShape` on built-in displays and a purpose-built pure-black floating Dynamic Island pill on external displays (`vb.hudExternalMonitorsEnabled`, no fake camera gap), plus `VoltBarFocusFilterIntent` (`SetFocusFilterIntent`), mirroring suppression (`vb.suppressHudWhenMirroring`), and screen-capture hiding (`vb.hideHudFromScreenCapture`).
- **Dual-Line Stacked & Custom Menu Bar:** Optional `2×` Retina vertically stacked 2-line menu bar readout (`vb.menuBarStackedLayout`), custom token formatter (`{percent} · {watts}`, `{temp}`, `{time}`, `{cycles}`, `{health}`), decimal precision, and auto-hide `{time}` on AC.
- **Shareable Battery Passport, NVMe SSD Health & Stress Test:** Privacy-safe offscreen PNG/Markdown **Battery Passport** export (zero serials/UUIDs/hostnames), on-demand zero-root `IONVMeSMARTInterface` **SSD Health** (`TBW`, life used %, power-on hours, temp), `TimeAtHighSoc` / `BatteryCellDisconnectCount` / `GasGaugeFirmwareVersion`, and a 3-minute **Charger & Cable Stress Test**.
- **Passive Focus, Quick-Filter & Maintenance:** Non-activating popover (activates only on text-field click or `⌘F`), live **Settings Quick-Filter (`⌘F`)**, native `.contextMenu` copy/PNG/CSV actions across tiles/charts/chargers, thicker transparent menu bar template strokes, targeted `.widgetAccentable()`, and confirmation-gated **Reset Settings** / **Clear History** tools.
- **Automation, Alerts & Portability:** **Clamshell Heat Guard** (`vb.clamshellHeatGuardEnabled`), opt-in local **Webhooks & Scripts** (`hooks.json`, 5 s timeout), **Unusual Drain Alert** (`1.5×`–`2.5×`), **Critical Battery Escalation** (`3%`–`5%`), **Backup & Restore** (`.json`), **Pin / Tear-Off** floating mode, toggleable Force Touch haptics (`vb.hapticsEnabled`), **Sparkle 2 EdDSA-signed auto-updates**, bundled **`voltbar` CLI**, **`voltbar://` URL scheme**, `AppIntents` (`SetKeepAwakeDurationIntent`), `VoltBarWidgets`, configurable global hotkey (`vb.globalHotkey`), and `--render-screenshots <dir>` Retina PNG generator.

See [FEATURES_AND_SETTINGS.md](FEATURES_AND_SETTINGS.md) for the complete reference of every feature, `UserDefaults` key, and optional integration note.

## `voltbar` CLI

VoltBar bundles a read-only CLI inside `VoltBar.app/Contents/MacOS/voltbar-cli` (named `voltbar-cli` to avoid colliding with `VoltBar` on case-insensitive APFS):

```bash
ln -sf "/Applications/VoltBar.app/Contents/MacOS/voltbar-cli" /usr/local/bin/voltbar
voltbar status --json
voltbar health --json
voltbar power --json
voltbar cells --json
voltbar devices --json
```

## Optional Notes

- **USB iOS/iPadOS Battery Health:** Install open-source `libimobiledevice` (`brew install libimobiledevice`). VoltBar uses public IOKit USB detection only and never links private frameworks.
- **WidgetKit & Control Center Registration:** `build_app.sh` builds and embeds `VoltBarWidgets.appex` with ad-hoc signing; macOS requires a signed Development Team + App Group (`group.local.voltbar.app`) via Xcode to register desktop widgets and Control Center controls in the system gallery.

## Requirements

- macOS 14.0 or later (`arm64`)
- Swift 6 / Xcode Command Line Tools

## Install

### Option 1: Prebuilt DMG (Recommended)
1. Download `VoltBar-v2.4.0-arm64.dmg` (or latest `.dmg`) from [GitHub Releases](https://github.com/Fawzan1509/VoltBar/releases).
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
