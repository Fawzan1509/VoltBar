# VoltBar — Features & Settings Guide (v2.3.0)

**VoltBar** (`v2.3.0`, build `16`, bundle ID `local.voltbar.app`) is a native macOS menu bar battery, power, and peripheral monitoring utility built with Swift, SwiftUI, AppKit, Charts, IOKit, EventKit, CoreAudio, CoreMediaIO, CoreImage, CoreBluetooth, IOBluetooth, Network, Sparkle 2, UserNotifications, ServiceManagement, AppIntents, WidgetKit, Carbon, and Darwin `libproc`. Localized via `Localizable.xcstrings` (`en`, `ar` RTL, `es`, `fr`, `de`, `ja`, `zh-Hans`).

- **Minimum OS:** macOS 14.0 (native Liquid Glass via `NSGlassEffectView` on macOS 26+, interactive glass on macOS 27+)
- **Architecture:** `arm64` menu bar agent (`LSUIElement = true`) + shared `VoltBarCore` library + bundled `voltbar` CLI + `VoltBarWidgets` extension
- **APIs:** Public Apple frameworks + safe, read-only `AppleSMC` telemetry (no root helper, sudoers rules, or private frameworks — never links `MobileDevice.framework`)
- **App Bundle:** `VoltBar/VoltBar.app` (CLI bundled at `VoltBar.app/Contents/MacOS/voltbar-cli`)

---

## 1. Menu Bar, Right-Click Menu & Keyboard Shortcuts

- **Status Bar Display:** Custom crisp `18 × 18 pt` Retina template vector icons (`voltRing`, `voltBolt`, `powerGauge`, `sparkline`, and **`prismBolt`**) with 9 display modes: `Icon`, `%`, `Icon + %`, `Watts`, `Time`, `Clock` (`→ 2:45 AM`), `Temp`, `% + W`, and `Custom`.
  - **`prismBolt` (Prism Bolt):** Faceted crystalline lightning bolt (6 star-convex triangular facets with stepped opacities and `0.55 pt` specular creases) with **Facet Level Fill** (bottom-to-top charge `%` fill + frosted upper wireframe), **Side Load Arc** (`1.25 pt` live wattage arc along lower-right contour: charging `0–100 W`, battery/on-hold total system `0–60 W`), and **State Spark Dot** (hidden on battery, solid emerald dot charging, hollow amber ring on hold, solid coral-red dot critical). Supports both **Semantic Color** (`vb.prismBoltSemanticColor`, default `true`) and **Monochrome Template** (`isTemplate = true`), cached by quantized `(percent, powerArcBucket, state, useColor, isDarkMenuBar)`.
  - **`sparkline`:** 6 rounded vertical bars (`1.75 pt` wide, `0.9 pt` spacing, centered in `15 × 15 pt`) representing the last 15 minutes of wattage magnitude normalized dynamically (with a `15 W` floor), plus a subtle dot above the newest bar when actively charging.
  - **Smart Auto-Expand (`vb.menuBarAutoExpand`):** Optional mode that stays minimal (**Icon only**) when plugged in, cool (`< heatThreshold − 3°C`), not in Power Deficit, and above the low-battery threshold; automatically expands to the user's configured detailed readout otherwise.
  - **`voltRing` (default):** Circular ring gauge (`14.5 pt` outer diameter, 28% opacity track, clockwise progress arc) with solid bolt (charging), fine outline bolt (on battery), or `!` glyph (`≤ 15%` low battery).
  - **`voltBolt`:** Minimalist standalone V-shaped lightning bolt (filled charging, `1.4 pt` outline on battery, tiny indicator dot when plugged in idle).
  - **`powerGauge`:** `240°` open-bottom tachometer arc (`210°` → `-30°`) tracking charge (or normalized power draw in `watts` mode) with a small bolt nested at the bottom opening.
- **Left-Click:** Toggles the borderless floating popover panel (`356 × 532 pt`, `isOpaque = false`, `backgroundColor = .clear`). Auto-dismisses on outside click or `Esc`.
- **Right-Click / Control-Click Quick Menu:** Native `NSMenu` with:
  - Live one-line battery status summary header (disabled, e.g., `43% · −9.4W · 31.3°C`)
  - **Keep Awake** submenu (`Off`, `Mac · 1h`, `Mac · 2h`, `Display · 1h`, `Indefinite`)
  - **Pin Popover** toggle (`⌘P`)
  - **Copy One-Line Status** (copies text summary to `NSPasteboard`)
  - **Check for Updates…** (Sparkle 2)
  - **Quit VoltBar** (`⌘Q`)
- **Keyboard Shortcuts (popover open):**
  - `⌘1`–`⌘5`: switch between `Overview`, `History`, `Devices`, `Power`, `Settings`
  - `⌘R`: force telemetry refresh
  - `⌘P`: toggle Pin / Tear-Off mode
  - `⌘K`: cycle Keep Awake (`Off → Mac → Display → Off`)
  - `Esc`: close popover (only when unpinned)
- **Configurable Global Hotkey (`vb.globalHotkey`):** Optional Carbon `RegisterEventHotKey` shortcut (`Off`, `⌥⌘V`, `⌃⌥V`, `⌥⇧V`; default `Off`, requires **zero** Accessibility permissions).
- **`voltbar://` URL Scheme:** Registered under `CFBundleURLTypes` in `Info.plist`:
  - `voltbar://open/overview`, `voltbar://open/history`, `voltbar://open/devices`, `voltbar://open/power`, `voltbar://open/settings`
  - `voltbar://keep-awake/toggle`, `voltbar://keep-awake/off`, `voltbar://keep-awake/mac?minutes=60`, `voltbar://keep-awake/display?minutes=60`
  - `voltbar://pin/toggle`
- **Built-In Deterministic Screenshot Generator:** Run `VoltBar.app/Contents/MacOS/VoltBar --render-screenshots <output-directory>` to render `2×` Retina PNGs (`overview.png`, `history.png`, `devices.png`, `power.png`, `settings.png`, `notch-hud-compact.png`, `notch-hud-expanded.png`) from isolated mock telemetry without touching real user `history.jsonl` or `UserDefaults`.
- **Header Controls:** Keep Awake pill (when active), **Glass / Solid** toggle, **Pin / Tear-Off** floating window button (`pin` / `pin.fill` — detaches as a draggable `.floating` HUD disabling outside-click & `Esc` dismissal; unpinning smoothly re-docks beneath the status item), and **Refresh**.
- **Footer Status Line (no hero duplication):** Plugged in shows `Adapter Watts · Charge Phase` (e.g., `96W Adapter · Charging`); on battery shows `AppleSMC · X.XW System` (or polling cadence).
- **Liquid Glass HIG ("No Glass on Glass") & Accessibility:** `NSGlassEffectView` lives strictly on the outer popover shell (`20 pt` radius) and optional floating HUD pills; interior cards (`12 pt` radius) use crisp flat translucent fills + top-lit specular strokes with concentric `8 pt` inner pills (`VoltBarMetrics`). Live-observes `Reduce Transparency` (solid opaque `windowBackgroundColor`), `Increase Contrast` (`1 pt` crisp borders & stronger contrast), and `Reduce Motion`.
- **Single-Instance Guard & Multi-Monitor Resilience:** Duplicate launches notify the running instance (`local.voltbar.app.openPopover`) and exit before creating a second `NSStatusItem`. Re-clamps popover coordinates inside `screen.visibleFrame` (`8 pt` margin) on `didChangeScreenParametersNotification` and Large Menu Bar changes.
- **First-Launch Welcome Strip (`vb.hasCompletedWelcome`):** Dismissible inline card at the top of **Overview** with Launch at Login, Menu Bar Icon Style, and Smart Alerts toggles.
- **Full-Area Hit Testing:** All custom tabs, pills, icon buttons, chips, and footer controls apply `.padding(...)` / `.frame(...)` / `.contentShape(...)` inside each `Button`'s `label:` closure, with `.onHover` highlights and harmonized translucent Liquid Glass selected-chip fills/strokes.

---

## 2. Tabs & Features

### Overview
- **Hero Battery Card:** Semantic progress ring (green charging, amber On Hold, soft teal full on AC, cool silver/white dark or slate light on battery, orange low, red critical), percentage, charging/hold icon, status label, **Charge Phase** pill when plugged in (`Fast Charge`, `Charging`, `Tapering`, `Trickle`, `On Hold`, `Full`, `Power Deficit`), **80% vs. 100% split CC/CV charge ETA** when charging below 80% (`80% in 22m · Full in 56m`, reverting to `Full in Xm` at `≥ 80%`), EWMA time remaining when discharging, optional wall-clock projection (`Empty ~2:45 AM` / `Full ~11:20 PM` via `vb.showClockTimeEstimate`), and zero-jitter clickable live **signed wattage pill** (`−10.4 W` discharging / `+24.5 W` charging → opens **History → Power (W)**).
- **Clickable 2 × 2 Metrics Grid:** Locale-grouped counts (`2,077`, `5,048`, `1,000`), dynamic thermal icon tint (`< 33°C` cyan, `33–39.9°C` amber, `≥ 40°C` coral red), crisp secondary caption contrast, and drill-downs: **Health / Cycles** → **Power → Battery Wear**, **Temperature** → **History → Temp**, and **Capacity** → toggles **`mAh` / `Wh`** (`vb.capacityUnit`).
- **"Make It Last" Power Budget Advisor:** Collapsible card shown only when unplugged (reorderable/toggleable via **Settings → Overview Layout**). Uses positive discharge magnitude (`abs(batteryPowerW)` → EWMA → `systemPowerW`) and guards `< 0.2 W` with **`Measuring…`** instead of falsely showing `On Track`. Horizon pills (`2h`, `4h`, `6h`, `8h`) use translucent Glass styling with gliding highlights.
- **Last Sleep Card:** Shown once at least one unplugged sleep session (`≥ 5 min`) is logged via `NSWorkspace.willSleepNotification` / `didWakeNotification`. Stored in `~/Library/Application Support/VoltBar/sleep_sessions.jsonl` (rolling 50 sessions). Also parses `pmset -g log` off the main thread inside `[sleep, wake]` to report total `DarkWake` / maintenance wakes and top friendly wake reasons (`Bluetooth`, `Network / Power Nap`, `RTC Alarm`, `USB / Lid`, `User Activity`) with an expandable detail list.
- **Unplug Reminder Card:** Toggle switch + full-hit-area target chips (`75%`, `80%`, `85%`, `90%`, `95%`).
- **Keep Awake Card:**
  - Custom full-hit-area segmented pills (`Off` / `Mac` / `Display`) backed by `IOPMAssertionCreateWithName`.
  - Duration timer chips (`30m`, `1h`, `2h`, `∞`) with live countdown in the header pill and auto-release on completion.
  - Battery safety cutoff (`vb.keepAwakeMinBatteryEnabled` / `vb.keepAwakeMinBatteryPercent`).
  - Collapsible **Active Sleep Blockers** list via read-only `/usr/bin/pmset -g assertions` parsed off the main thread (excludes VoltBar).

### History
- **Interactive Timeline Chart:** Swift Charts (`AreaMark` + `LineMark`) with **`1h` / `6h` / `24h` / `7d` / `Unplug`** range switcher (default `24h`) and `Charge %`, `Power (W)`, `Temp` metric picker.
- **Plain-English Drain Insight Banner:** Computes rolling 7-day median unplugged discharge wattage (`baselineW`, requiring `≥ 2 hours` of unplugged data) vs. last 15-minute draw, displaying high/normal/efficient takeaways (e.g., `"Draining 1.8× faster than your usual 9.2W average"`).
- **Since Last Unplug View (`Unplug`):** Scopes the X-axis from the most recent `plugged_in: true → false` transition to now (or labels `"Last Unplugged Session"` when currently plugged in) with a compact strip showing `Active / Sleep` split, total `Wh` consumed, and average `W` draw.
- **Hour & Minute Time Precision:** Intraday ranges (`1h`, `6h`, `24h`) label the X-axis with `.dateTime.hour().minute()` (`desiredCount: 4`, monospaced digits, respecting 12h/24h system locale); `7d` uses concise weekday + day axis labels to prevent overlap.
- **Plugged-In Shading:** Subtle green `RectangleMark` vertical bands driven strictly by `sample.isPluggedIn == true` so shading stays continuous across both active charging and **On Hold** (e.g., 80% limit) periods.
- **State-Colored Power (W) Segments:** Consecutive Power samples are split into contiguous state segments sharing transition boundary points so the line changes color smoothly without gaps:
  - **Charging** (`pluggedIn && charging && power_w > 0.15`): Green (`+X.XW (Charging)`)
  - **On Hold / AC Idle** (`pluggedIn && !charging && power_w >= -0.15`): Warm Amber (`#F59E0B`, no `(Charging)` suffix)
  - **Discharging** (`!pluggedIn`): Blue (`−X.XW`)
  - **Power Deficit** (`pluggedIn && power_w < -0.15`): Red (`−X.XW (Deficit)`)
  - Includes a compact legend row (`Charging`, `On Hold`, `Battery`, plus `Deficit` when present) and matches the scrub `PointMark` dot color to the selected sample's state.
- **Hover & Drag Scrubbing (Metric-Isolated):** Vertical `RuleMark` + `PointMark` with live callout showing **only** timestamp + the active metric (`Charge %`: `10:29 PM · 74%`, `Power`: `10:29 PM · −4.2W` or `1:56 AM · 0.0W` in amber when On Hold, `Temp`: `10:29 PM · 33.1°C`). Hold **`⌥ Option`** while scrubbing to temporarily reveal all metrics together.
- **Dynamic Summary Chips & Axis Polish:** Chips update to match the selected metric (`Min/Max/Avg Power` for Charge %, `Min/Max/Avg W` for Power, `Min/Max/Avg Temp` with 1 decimal place for Temp). Temperature Y-axis includes active unit (`30°C` / `86°F`), and chart adds `8 pt` trailing plot padding so rightmost timestamps never clip.
- **Plugged-In vs. On-Battery Split Bar:** Sleek proportional bar beneath summary chips showing total time on battery vs AC for the selected range (`Battery 4h 35m · AC 19h 25m`), ignoring sleep gaps `> 15 min`.

### Devices
- **On-Demand Scanning:** Active only while the **Devices** tab is open; stops immediately on tab switch or popover close.
- **AirPods Instant-Connect Liquid Glass HUD (`vb.airpodsConnectHudEnabled`):** Passively observes Bluetooth connections via `IOBluetoothDevice.register(forConnectNotifications:...)` and triggers a **single bounded 6-second** `CBCentralManager` proximity read only when an AirPods/Beats device connects (30 s per-device cooldown, zero background scanning). Displays a non-activating Liquid Glass pill with `L`, `R`, and `Case` mini-rings for 3.5 s (or click to dismiss).
- **Local Mac-to-Mac Battery Sync (`vb.localSyncEnabled`):** Opt-in Bonjour (`_voltbar._tcp`) advertising via `Network.framework` (updates TXT record only on `%` or plug/charging changes; zero cloud, zero periodic chatter). `NWBrowser` starts strictly while the **Devices** tab is open to show **Nearby Macs**. Requires `NSLocalNetworkUsageDescription` and `NSBonjourServices` in `Info.plist`.
- **Backends:** AirPods Proximity Pairing BLE (`0x004C` type `0x07`, coarse 10% + extended 1% L/R/Case), BLE GATT Battery Service (`180F`/`2A19`), IOKit Bluetooth HID (`AppleDeviceManagementHIDEventService`, `AppleHSBluetoothDevice`), and optional **USB iOS/iPadOS** inspection (`IOUSBDevice` with `idVendor == 0x05AC` + optional Homebrew `libimobiledevice` / `ideviceinfo`, strictly zero private frameworks).
- **Optional USB iOS/iPadOS Health (`vb.usbIosDeviceCheckEnabled`):** When the Devices tab is open and an iPhone/iPad is connected via USB, queries `ideviceinfo` (if installed at `/opt/homebrew/bin/ideviceinfo` or `/usr/local/bin/ideviceinfo`) off the main thread for device name, charge %, charging state, cycle count, and health %. Shows a clean prompt if untrusted or if `libimobiledevice` is not installed.
- **Pin & Hide Context Menu:** Right-click any device to **Pin to Top** (`vb.pinnedDeviceIDs`) or **Hide Device** (`vb.hiddenDeviceIDs`).
- **Hidden Devices Toggle:** Bottom **Show X Hidden** button appears automatically when at least one device is hidden.

### Power
- **Copy Report Button:** Copies a formatted Markdown diagnostic report (`sysctlbyname("hw.model")`, macOS version, charge %, macOS & raw health %, cycles, design vs raw capacity, battery age, temperature, thermal state, adapter specs) to `NSPasteboard.general` with `"Copied"` feedback.
- **Live Power Flow Bar:** Stacked `Input → System + Charge` bar when plugged in; `Battery → System` bar on battery.
- **Last Charge Summary:** Compact single-line summary of the most recent completed charging session (`+48% in 34m · avg 41W · peak 35.8°C`), persisted in `vb.lastChargeSession`.
- **Top Energy Consumers (Power-Tab-Only, Zero-Root):** Lightweight Darwin `libproc` sampler (`proc_listallpids`, `PROC_PIDTASKINFO`, `PROC_PIDTBSDINFO`) grouping helper/renderer children under their owning GUI app via `NSWorkspace.runningApplications`. Lists top 5 apps `≥ 2%` CPU (or `"System is idle"`) with borderless hover highlight, hover-revealed polite **Quit** button for GUI apps (`NSRunningApplication.terminate()`, never self/system daemons), and an **Activity Monitor** shortcut button. Starts strictly while the **Power** tab is actively visible and stops/clears immediately on tab switch or popover close.
- **Live Power & Thermals:** System/Battery watts, voltage, amperage, temperature, **Thermal State** badge (`Nominal`, `Fair`, `Serious`, `Critical`), conditional read-only **Fan Speed** (`F0Ac` / `F1Ac`, hidden on fanless or stopped-fan Macs), and SMC status.
- **Power Adapter & Saved Chargers:** Adapter name, rated watts, rail voltage, live negotiated USB-PD input (`PowerTelemetryData`: `SystemVoltageIn × SystemCurrentIn = W`), subtle **Cable Bottleneck Hint** (`"Input capped at 60W — check USB-C cable rating"` when rated `≥ 90W` and capped near `60W` under load/charging below 80%), **Charger cannot keep up with system load** warning during a Power Deficit, and collapsible **Saved Chargers** (`~/Library/Application Support/VoltBar/adapter_profiles.json`) tracking peak observed watts, average charge temperature, session count, and last used date with right-click **Rename…** / **Remove Profile**.
- **Battery Wear & Long-Term Health Log:**
  - macOS & Raw Health %, Design/Raw/Nominal Capacity (`mAh`), Cycle Count.
  - **Battery Age:** Decoded from `ManufactureDate` (SBS 16-bit packed integer, `Date`, or `String`; omitted safely if missing/invalid).
  - **Cell Voltages (collapsible):** Reads `BatteryData.CellVoltage` (`mV`), shows `C1`, `C2`, `C3`… to 3 decimal places plus spread `Δ mV` and semantic badge (`< 20 mV` Balanced / `20–50 mV` Slight Spread / `> 50 mV` Imbalanced). Hidden cleanly if unavailable.
  - **Battery Lifetime (collapsible):** Reads `BatteryData.LifetimeData` (total operating hours/days, peak/lowest temperature with safe decicelsius vs. `°C` decoding, peak charge/discharge current in `A`). Omits unavailable keys cleanly.
  - **Charge-Limit & Thermal Hold Awareness:** Distinguishes **`Paused (Warm Battery)`** (`≥ 40°C`) from **`On Hold (Charge Limit)`** (`< 99%` normal temp) with a direct **`Battery Settings…`** shortcut button.
- **Plug-In / Unplug Liquid Glass Pill (`vb.plugHudEnabled`):** Debounced `0.8 s` notch-anchored non-activating pill showing adapter wattage/phase or projected battery runtime, auto-dismissing after `2.5 s` (or click). Respects Reduce Motion & Reduce Transparency.
- **Custom Battery Milestones (`vb.customMilestones`):** Up to 6 configurable rising/falling percentage checkpoints (`5%–100%`, optional `Tink` sound, `±5%` or plug-reversal hysteresis) with quick presets (`100% Full`, `50% Half`, `10% Urgent`).
- **Live Drain Context Strip & USB Power Draw (Power Tab):** One-line display brightness (`IODisplayGetFloatParameter` if readable), refresh rate (`NSScreen.main?.maximumFramesPerSecond`), and external USB device count. Collapsible **USB Power Draw** queries `IOUSBHostDevice` strictly when **Power** tab is open (filtering internal controllers/root hubs) and estimates total 5V bus allocation.
- **Unplugged App Leaderboard (`session_apps.json`):** Zero-polling foreground app tracker via `NSWorkspace.didActivateApplicationNotification` (paused during sleep/charging), shown as `Most active:` top-3 summary in **History → Since Unplug**.
- **Privacy-Safe Diagnostics (`Export Diagnostics…`):** Plain-text bundle containing version/hardware, non-secret `vb.*` prefs, SMC key availability, redacted `AppleSmartBattery` dump (strips all serial numbers, UUIDs, device names, and webhook URLs), and last 30 warnings/errors.
  - **Daily Health Log, Care Score & 80% Service Horizon:** Append-only `~/Library/Application Support/VoltBar/health_log.jsonl` (max 1 entry per calendar day, never auto-pruned) with compact **Health Trend** sparkline (2+ entries), projected wear rate (`%/100 cycles`), cached daily **7-Day Battery Care Score** (`0–100`, deducting heat `≥ 38°C`, deep drops `< 15%`, and `99–100%` AC float hours), **`1,000`-cycle design rating bar**, and **80% Service Horizon** linear regression forecast (`≥ 30 days` of data; clamps flat/positive slopes cleanly to `"Stable — minimal wear detected"`).

### Settings
- **Appearance & Liquid Glass:** Liquid Glass toggle, Glass Style (`Regular` / `Clear`), **Adaptive Battery Tint** (default `false` — neutral glass), Theme (`System` / `Light` / `Dark`).
- **Menu Bar:** 8-mode Display Style grid (`Icon`, `%`, `Icon + %`, `Watts`, `Time`, `Clock`, `Temp`, `% + W`), 3-style **Icon Style** selector (`Ring`, `Bolt`, `Gauge` with live previews), **Auto-Expand Menu Bar** (`vb.menuBarAutoExpand`), and Temperature Unit (`°C` / `°F`).
- **Dynamic Island Notch HUD (`vb.hudStyle`, default `notch`):** Borderless above-menu-bar `NSPanel` (`NotchHUDController`) fusing seamlessly with the MacBook hardware notch via strictly public `NSScreen` APIs (`NotchGeometry`: `safeAreaInsets.top`, `auxiliaryTopLeftArea`, `auxiliaryTopRightArea`, fallback `185 pt`; non-notched external fallback floats `6 pt` below the menu bar). Uses an `InsettableShape` concave-shoulder pure-black `NotchShape` with smooth spring physics, bottom-curve specular edge (high-contrast red border on Critical Battery), camera-safe layout reservation, in-place morphing, hover-to-pause (`1.2 s` grace period on exit), click-to-dismiss with haptics, Reduce Motion cross-fade, and complete `orderOut(nil)` zero-idle teardown when collapsed.
  - **Mode A — Compact Wing:** Plug-In/Unplug, Unplug Target Reached, Custom Milestones, Keep Awake toggled. Expands horizontally out of both sides of the notch with an SF Symbol left wing, reserved camera spacer, and crisp monospaced right wing.
  - **Mode B — Expanded Island:** AirPods Instant-Connect (`L`/`R`/`Case` mini-rings), High Temp / Unusual Drain (with top culprit process & CPU %), Low Battery, and persistent Critical Battery (`3%–5%`, red edge, `Dismiss` pill, auto-collapses instantly on plug-in).
  - **Classic Fallback (`glassPill`):** Preserves the Liquid Glass floating pill overlays below the menu bar/notch.
- **Settings → Alerts & Safety:** Low Battery (`10–40%`), High Temp (`35–50°C`, includes a one-shot ~1s two-tick `libproc` overheating culprit process & CPU % when `> 15%`), **Clamshell Heat Guard** (`vb.clamshellHeatGuardEnabled`, default `true`, reads public `AppleClamshellState` from `IOPMrootDomain` and alerts at `≥ 39°C` or serious/critical thermal state while closed on AC with `< 36°C` / lid-open hysteresis), Sleep Drain (`3–15%`), Keep Awake Cutoff (`10–40%`), **Low Time Alert** (`10–45 min`, step `5`, re-arms at `+10 min` or plugged in), **Peripheral Low Battery** (`10–30%`, step `5`, passive IOKit HID checks only — zero background BLE scanning), **Unusual Drain Alert** (`1.5×` / `2.0×` / `2.5×`, `≥ 15W` floor, one-shot `libproc` culprit hint, re-arms below `baseline × (multiplier − 0.4)`), **Critical Battery Escalation** (`3%` / `4%` / `5%`, `Sosumi` alert sound + persistent Dynamic Island / floating banner with `Dismiss`, auto-dismisses on plug-in), **Plug-In / Unplug HUD** (`vb.plugHudEnabled`), **Floating HUD Alerts** (`vb.floatingHudAlertsEnabled`), **HUD Style** (`Notch Island` / `Glass Pill`), and **Preview Notch HUD** button. Stepped alert sliders render native SwiftUI `SliderTick` marks on macOS 26+.
- **Automation & Webhooks (`vb.webhooksEnabled`):** Disabled by default. Triggers local HTTP `POST`/`GET` webhooks (e.g., Home Assistant / smart-plug bridge) or executable local scripts with a `5-second` timeout off the main thread on `unplug_target_reached`, `low_battery`, `high_temp`, and `unusual_drain` (respects alert hysteresis, includes **Test Hook** button). Stored in `~/Library/Application Support/VoltBar/hooks.json`. Placeholders: `{{percent}}`, `{{power_w}}`, `{{temp_c}}`, `{{event}}`.
- **Backup & Restore:** Exports/imports `VoltBar-Backup-YYYY-MM-DD.json` (`schema_version: 1`) bundling `vb.*` preferences, `health_log.jsonl` (merged by date without losing newer local days), `adapter_profiles.json`, and configured `hooks.json` rules via `NSSavePanel` / `NSOpenPanel`.
- **Overview Layout:** Toggle visibility (`eye`) and reorder lower Overview cards (`Power Budget`, `Last Sleep`, `Unplug Reminder`, `Keep Awake`) persisted in `vb.overviewCardOrder` / `vb.hiddenOverviewCards`.
- **General:** **Capacity Unit** (`mAh` / `Wh`), **Time Estimate** (`Smoothed` / `macOS Native`, default `Smoothed`), **Wall-Clock Estimate** (`vb.showClockTimeEstimate`, default `true`), **Haptic Feedback** (`vb.hapticsEnabled`, default `true`), **Global Shortcut (`⌥⌘V`)** (default `false`), **Command-Line Tool (`voltbar`)** symlink status + one-click **Copy Install Command** button, **Backup & Restore** (`.json`), **Export Diagnostics…** (privacy-redacted), **Sparkle 2 Updates** (**`Check for Updates…`** button activating the menu bar agent + **`Automatically check for updates`** toggle off by default; detects Homebrew Cask installs and defers to `brew upgrade --cask voltbar`), and **Launch at Login** (`SMAppService.mainApp`).
- **Apple Shortcuts & Spotlight (`AppIntents`):** Native read-only/control intents (`GetVoltBarStatusIntent`, `GetBatteryHealthIntent`, `StartKeepAwakeIntent`, `StopKeepAwakeIntent`, `ToggleBurnRatePillIntent`, plus legacy `GetBatteryStatusIntent` / `SetKeepAwakeDurationIntent`) registered via `VoltBarShortcutsProvider`, executable without opening a visible window.
- **Desktop Widgets & Control Center (`VoltBarWidgets`):** Shared read-only `widget_snapshot.json` (App Group `group.local.voltbar.app` with `~/Library/Application Support/VoltBar/widget_snapshot.json` fallback) powering Small & Medium desktop widgets (macOS 26+ Liquid Glass, macOS 14–25 material fallback) and a macOS 26+ `ControlWidgetToggle` for Keep Awake.

---

## 3. Complete `UserDefaults` Reference

| Setting | Key | Type | Options / Range | Default |
| --- | --- | --- | --- | --- |
| Liquid Glass | `vb.liquidGlassEnabled` | `Bool` | `true` / `false` | `true` |
| Glass Style | `vb.liquidGlassVariant` | `String` | `regular`, `clear` | `regular` |
| Adaptive Battery Tint | `vb.dynamicGlassTint` | `Bool` | `true` / `false` | `false` |
| Theme / Appearance | `vb.appearanceMode` | `String` | `system`, `light`, `dark` | `system` |
| Menu Bar Display | `vb.menuBarMode` | `String` | `icon`, `percent`, `iconAndPercent`, `watts`, `timeRemaining`, `clockTime`, `temperature`, `iconPercentWatts` | `iconAndPercent` |
| Menu Bar Icon Style | `vb.menuBarIconStyle` | `String` | `voltRing`, `voltBolt`, `powerGauge`, `sparkline`, `prismBolt` | `voltRing` |
| Prism Bolt Semantic Color | `vb.prismBoltSemanticColor` | `Bool` | `true` / `false` | `true` |
| Time Estimate Mode | `vb.timeEstimateMode` | `String` | `smoothed`, `macosNative` | `smoothed` |
| Wall-Clock Time Estimate | `vb.showClockTimeEstimate` | `Bool` | `true` / `false` | `true` |
| Floating HUD Alerts | `vb.floatingHudAlertsEnabled` | `Bool` | `true` / `false` | `false` |
| HUD Style | `vb.hudStyle` | `String` | `notch`, `glassPill` | `notch` |
| Temperature Unit | `vb.tempUnit` | `String` | `celsius`, `fahrenheit` | `celsius` |
| Unplug Reminder | `vb.unplugReminderEnabled` | `Bool` | `true` / `false` | `true` |
| Unplug Target | `vb.unplugTargetPercent` | `Int` | `75`, `80`, `85`, `90`, `95` | `80` |
| Low Battery Alert | `vb.lowBatteryAlertEnabled` | `Bool` | `true` / `false` | `true` |
| Low Battery Threshold | `vb.lowBatteryThreshold` | `Int` | `10`–`40` (step `5`) | `20` |
| High Temp Alert | `vb.heatAlertEnabled` | `Bool` | `true` / `false` | `true` |
| High Temp Threshold | `vb.heatThresholdC` | `Double` | `35.0`–`50.0` (step `1.0`) | `42.0` |
| Sleep Drain Alert | `vb.sleepDrainAlertEnabled` | `Bool` | `true` / `false` | `true` |
| Sleep Drain Threshold | `vb.sleepDrainThreshold` | `Int` | `3`–`15` (step `1`) | `5` |
| Keep Awake Safety Cutoff | `vb.keepAwakeMinBatteryEnabled` | `Bool` | `true` / `false` | `true` |
| Keep Awake Cutoff Percent | `vb.keepAwakeMinBatteryPercent` | `Int` | `10`–`40` (step `5`) | `20` |
| Pinned Device IDs | `vb.pinnedDeviceIDs` | `[String]` | Array of device IDs | `[]` |
| Hidden Device IDs | `vb.hiddenDeviceIDs` | `[String]` | Array of device IDs | `[]` |
| Global Shortcut (legacy) | `vb.globalShortcutEnabled` | `Bool` | `true` / `false` | `false` |
| Global Hotkey | `vb.globalHotkey` | `String` | `off`, `optionCmdV`, `controlOptionV`, `optionShiftV` | `off` |
| Stacked Menu Bar Layout | `vb.menuBarStackedLayout` | `Bool` | `true` / `false` | `false` |
| Stacked Top Metric | `vb.menuBarTopMetric` | `String` | `percent`, `watts`, `temp`, `time`, `cycles`, `health` | `percent` |
| Stacked Bottom Metric | `vb.menuBarBottomMetric` | `String` | `percent`, `watts`, `temp`, `time`, `cycles`, `health` | `watts` |
| Custom Menu Bar Format | `vb.menuBarCustomFormat` | `String` | Token template | `"{percent} · {watts}"` |
| Decimal Precision | `vb.menuBarDecimalPrecision` | `Bool` | `true` / `false` | `false` |
| Hide Time on AC / Hold | `vb.menuBarHideTimeOnAC` | `Bool` | `true` / `false` | `true` |
| Show SSD Health | `vb.showSsdHealth` | `Bool` | `true` / `false` | `true` |
| External Monitor Island | `vb.hudExternalMonitorsEnabled` | `Bool` | `true` / `false` | `true` |
| Suppress When Mirroring | `vb.suppressHudWhenMirroring` | `Bool` | `true` / `false` | `true` |
| Hide from Screen Capture | `vb.hideHudFromScreenCapture` | `Bool` | `true` / `false` | `false` |
| Clamshell Heat Guard | `vb.clamshellHeatGuardEnabled` | `Bool` | `true` / `false` | `true` |
| Auto-Expand Menu Bar | `vb.menuBarAutoExpand` | `Bool` | `true` / `false` | `false` |
| Low Time Alert | `vb.lowTimeAlertEnabled` | `Bool` | `true` / `false` | `false` |
| Low Time Threshold | `vb.lowTimeThresholdMinutes` | `Int` | `10`–`45` (step `5`) | `15` |
| Peripheral Low Battery Alert | `vb.peripheralLowBatteryAlertEnabled` | `Bool` | `true` / `false` | `false` |
| Peripheral Low Threshold | `vb.peripheralLowBatteryThreshold` | `Int` | `10`–`30` (step `5`) | `20` |
| USB iOS Battery Check | `vb.usbIosDeviceCheckEnabled` | `Bool` | `true` / `false` | `true` |
| Capacity Unit | `vb.capacityUnit` | `String` | `mah`, `wh` | `mah` |
| Overview Card Order | `vb.overviewCardOrder` | `[String]` | `powerBudget`, `lastSleep`, `unplugReminder`, `keepAwake` | `["powerBudget", "lastSleep", "unplugReminder", "keepAwake"]` |
| Hidden Overview Cards | `vb.hiddenOverviewCards` | `[String]` | Subset of card IDs | `[]` |
| Haptic Feedback | `vb.hapticsEnabled` | `Bool` | `true` / `false` | `true` |
| Unusual Drain Alert | `vb.unusualDrainAlertEnabled` | `Bool` | `true` / `false` | `false` |
| Unusual Drain Multiplier | `vb.unusualDrainMultiplier` | `Double` | `1.5`, `2.0`, `2.5` | `2.0` |
| Last Calibration Timestamp | `vb.lastCalibrationTimestamp` | `Double` | Unix epoch seconds | *(none)* |
| Webhooks Enabled | `vb.webhooksEnabled` | `Bool` | `true` / `false` | `false` |
| AirPods Connect HUD | `vb.airpodsConnectHudEnabled` | `Bool` | `true` / `false` | `true` |
| Local Network Sync (Bonjour) | `vb.localSyncEnabled` | `Bool` | `true` / `false` | `false` |
| Critical Battery Escalation | `vb.criticalAlertEnabled` | `Bool` | `true` / `false` | `true` |
| Critical Alert Threshold | `vb.criticalAlertThreshold` | `Int` | `3`, `4`, `5` | `5` |
| Plug-In / Unplug Pill | `vb.plugHudEnabled` | `Bool` | `true` / `false` | `true` |
| Custom Battery Milestones | `vb.customMilestones` | `Data` | JSON array (max 6) | `[]` |
| Hybrid Drain Alert (AC) | `vb.hybridDrainAlertEnabled` | `Bool` | `true` / `false` | `true` |
| Sleep Autopsy Min Hours | `vb.sleepAutopsyMinHours` | `Int` | `1`–`12` | `2` |
| Sleep Drain Alert Rate | `vb.sleepDrainAlertPercentPerHour` | `Double` | `0.5`–`5.0` (%/hr) | `1.5` |
| Smart Plug Enabled | `vb.smartPlugEnabled` | `Bool` | `true` / `false` | `false` |
| Smart Plug High / Low | `vb.smartPlugHighPercent` / `vb.smartPlugLowPercent` | `Int` | `50–100` / `10–70` | `80` / `40` |
| Smart Plug Action Type | `vb.smartPlugActionType` | `String` | `Webhook`, `Shortcut` | `Webhook` |
| Smart Plug Targets | `vb.smartPlugOffTarget` / `vb.smartPlugOnTarget` | `String` | URL or Shortcut name | `""` |
| Auto Keep Awake Apps | `vb.autoKeepAwakeBundleIDs` | `[String]` | App bundle IDs | `[]` |
| Auto Keep Awake Mode | `vb.autoKeepAwakeMode` | `String` | `mac`, `display` | `mac` |
| Auto Keep Awake Floor | `vb.autoKeepAwakeMinBattery` | `Int` | `5`–`50` (%) | `20` |
| Charging Rules | `vb.automationRules` | `Data` | JSON array of rules | `[]` |
| Zen Menu Bar Mode | `vb.zenMenuBarEnabled` | `Bool` | `true` / `false` | `false` |
| Zen Comfort Range | `vb.zenLowPercent` / `vb.zenHighPercent` | `Int` | `10–60` / `60–100` | `30` / `80` |
| Zen Watt Threshold | `vb.zenWattThreshold` | `Double` | `10`–`80` (W) | `25.0` |
| Trip Budget Target End | `vb.tripBudgetTargetEnd` | `Double` | Unix epoch (`0` = off) | `0.0` |
| Trip Budget Reserve Floor | `vb.tripBudgetReservePercent` | `Int` | `0`–`30` (%) | `10` |
| Peripheral Low-Days Alert | `vb.peripheralLowDaysAlertEnabled` | `Bool` | `true` / `false` | `true` |
| Electricity Currency | `vb.energyCurrency` | `String` | Currency symbol | Locale default |
| Electricity Rate / kWh | `vb.energyRatePerKWh` | `Double` | `≥ 0` | `0.15` |
| Pinned Micro-Activity Pill | `vb.pinnedActivityPillEnabled` | `Bool` | `true` / `false` | `false` |
| Burn-Rate Mini Overlay | `vb.burnRateOverlayVisible` | `Bool` | `true` / `false` | `false` |
| Burn-Rate Overlay Origin | `vb.burnRateOverlayOrigin` | `String` | `"x,y"` | `""` |
| Nearby Mac Alerts | `vb.nearbyMacAlertsEnabled` | `Bool` | `true` / `false` | `true` |
| Custom Sound Cues | `vb.soundCuesEnabled` | `Bool` | `true` / `false` | `false` |
| Sound Cue Selections | `vb.soundCuePlugIn`, `vb.soundCueUnplugTarget`, `vb.soundCueCritical`, `vb.soundCueRuleTriggered` | `String` | `None`, `Glass`, `Tink`, `Pop`, `Hero`, `Submarine`, `Funk` | `Glass` / `Tink` / `Hero` / `Pop` |
| Local Companion Dashboard | `vb.companionServerEnabled` | `Bool` | `true` / `false` | `false` |
| Companion Port | `vb.companionServerPort` | `Int` | `1024`–`65535` | `8472` |
| Companion PIN Lock | `vb.companionServerPinEnabled` | `Bool` | `true` / `false` | `true` |
| Companion Auto-Pause on Battery | `vb.companionAutoPauseOnBattery` | `Bool` | `true` / `false` (pauses after 15m idle on battery) | `true` |
| Companion 4-Digit PIN | `vb.companionServerPin` | `String` | 4 digits (regenerable) | *(random)* |
| Onboarding Completed | `vb.hasCompletedOnboarding` | `Bool` | `true` / `false` (auto-skipped for upgraders) | `false` |
| Low Power Shortcut Name | `vb.lowPowerShortcutName` | `String` | Apple Shortcut name | `"Toggle Low Power Mode"` |
| Push Provider Preset | `vb.pushPreset` | `String` | `ntfy.sh`, `Telegram Bot`, `Discord Webhook`, `Pushover` | `"ntfy.sh"` |
| Push Endpoint / Topic | `vb.pushEndpointOrTopic` | `String` | Topic or webhook URL | `""` |
| Push Token | `vb.pushToken` | `String` | Bot / App token | `""` |
| Push Chat / User ID | `vb.pushChatOrUserID` | `String` | Chat ID or User Key | `""` |
| Push Enabled Events | `vb.pushEnabledEvents` | `[String]` | `Unplug Target`, `Clamshell Overheat`, `Critical Battery`, `Fully Charged`, `Drain on AC` | `Unplug Target`, `Clamshell Overheat`, `Critical Battery` |
| Calibration Progress | `vb.calibrationState` | `Data` | Internal JSON state across sleep/reboots | *(none)* |
| Workspace Mode | `vb.interfaceMode` | `String` | `simple` (fresh default), `pro` (upgrader default) | `simple` / `pro` |
| Module Toggles | `vb.module.ssdSmart`, `pdoRails`, `sleepBlockers`, `usbPower`, `fansThermals`, `abBenchmark`, `rulesEngine`, `companionServer`, `cliAndShellCache` | `Bool` | Independent per-module visibility & query gates | preset-driven |
| Calendar Meeting Nudge | `vb.calendarNudgeEnabled` | `Bool` | `true` / `false` (requests `EventKit` only when ON) | `false` |
| Calendar Lead Minutes | `vb.calendarNudgeLeadMinutes` | `Int` | Minutes before meeting | `35` |
| Calendar Battery Threshold | `vb.calendarNudgeBatteryThreshold` | `Int` | `%` | `35` |
| Thermal Throttling Alert | `vb.thermalThrottleAlertEnabled` | `Bool` | `true` / `false` | `true` |
| 50% Storage Mode Helper | `vb.storageHelperActive` | `Bool` | `true` / `false` | `false` |
| Shell Prompt Cache | `vb.shellCacheEnabled` | `Bool` | `true` / `false` (`~/Library/Caches/VoltBar/`, `0600`) | `false` |
| iCloud Settings Sync | `vb.iCloudSyncEnabled` | `Bool` | `true` / `false` (requires signed KVS entitlement) | `false` |
| Welcome Strip Completed | `vb.hasCompletedWelcome` | `Bool` | `true` / `false` | `false` |
| Pending Sleep Snapshot | `vb.pendingSleepSnapshot` | `Data` | Internal JSON (cleared on wake) | *(none)* |
| Last Charge Session | `vb.lastChargeSession` | `Data` | Internal JSON | *(none)* |
| Launch at Login | *(managed by `SMAppService.mainApp`)* | `Bool` | Registered / Unregistered | `false` |

---

## 4. Wakeup & Timer Coalescing Audit

| Timer | Interval | Tolerance / Leeway | Active Scope |
| --- | --- | --- | --- |
| `BatteryMonitor` (fast) | `3.0 s` | `0.6 s` (20%) | Popover open OR menu bar shows watts |
| `BatteryMonitor` (background) | `30.0 s` (`45.0 s` in Low Power Mode) | `6.0 s` (`9.0 s` in LPM, 20%) | Popover closed, non-watt readout |
| `ProcessEnergyMonitor` (`DispatchSourceTimer`) | `2.0 s` | `400 ms` (20%) | Popover open only (cancelled & cleared on close) |
| `PeripheralMonitor.hidTimer` | `15.0 s` | `3.0 s` (20%) | Devices tab open only (invalidated on tab switch/close) |
| `KeepAwakeManager.countdownTimer` | `1.0 s` | `0.2 s` (20%) | Timed Keep Awake active only |

---

## 5. Telemetry & EWMA Details

- **Smoothed Time Remaining (EWMA):** Tracks discharge power while unplugged using EWMA (`α = 0.15`), computing `remainingWh / ewmaW × 60` (`remainingWh = currentChargemAh × effectiveVoltageV / 1000`). Falls back gracefully to macOS native estimate during the first 2 minutes after unplugging or while charging/plugged in.
- **Read-Only AppleSMC Keys:** `B0AC` (`si16` mA), `B0AV` (`ui16` mV), `PSTR`/`PDTR`/`PD0R` (system power W), `TB0T`/`TB1T`/`TB2T` (thermistors °C), `F0Ac`/`F1Ac` (fan RPM).
- **Local Data Files (`~/Library/Application Support/VoltBar/`):**
  - `history.jsonl` (30-day telemetry with automatic daily atomic compaction: last 7 days verbatim, >7 days compacted into 15-minute `avg`/`min`/`max` buckets; tracked via `vb.lastHistoryCompactionDate`; last 24h served from an in-memory ring buffer with zero disk I/O)
- **Control Center Panel, Accessibility & Hardware Hygiene:**
  - Borderless detached `MenuBarPanel` (`canBecomeKey = true`, `canBecomeMain = false`), lazily created on first status item click, anchored `6 pt` below the status item with `8 pt` multi-monitor clamping, crisp top-anchored `0.97 → 1.0` open/close animation, and lifecycle-scoped outside-click + deactivation monitors removed immediately on close.
  - Concentric corner geometry tokens (`VoltBarRadius`: `20 pt` shell, `12 pt` cards, `8 pt` nested rows/charts, `.capsule` chips), top-radial Overview ambient state wash, hierarchical SF Symbols, `VoltBarTactileButtonStyle`, and full `Reduce Transparency`, `Increase Contrast`, and `Reduce Motion` support across panel, cards, Onboarding, and Burn-Rate Pill.
  - Persistent `NSLock`-guarded `AppleSmartBattery`, `IOPMrootDomain`, and read-only `AppleSMC` handles with single-retry recovery on stale ports and deterministic teardown on quit. Background polling relaxes to `18 s` AC / `25 s` battery / `45 s` Low Power Mode (`2 s` open) alongside push-driven `IOPSNotificationCreateRunLoopSource` and 25% timer coalescing.
  - Hidden Dynamic Island HUD, Burn-Rate Pill, Pinned Activity Pill, and unpinned closed panel detach their `NSHostingView` after `orderOut(nil)` to release idle Metal VRAM.
  - `sleep_sessions.jsonl` (last 50 unplugged sleep sessions with dark-wake diagnostics)
  - `health_log.jsonl` (append-only daily health log, never pruned)
  - `adapter_profiles.json` (saved charger/cable profiles with peak watts & session history)
  - `hooks.json` (configured local webhook/script automation rules)
  - `widget_snapshot.json` (fallback when App Group container is unavailable under ad-hoc signing)

---

## 6. Bundled `voltbar` CLI

VoltBar bundles a read-only CLI executable at `VoltBar.app/Contents/MacOS/voltbar-cli` (avoiding a filename collision with `VoltBar` on case-insensitive APFS) powered by `VoltBarCore`. Symlink it to your `PATH` (or click **Copy Install Command** in **Settings → General**):

```bash
ln -sf "/Applications/VoltBar.app/Contents/MacOS/voltbar-cli" /usr/local/bin/voltbar
```

Supported commands:
- `voltbar status [--json]` — camelCase JSON (`chargePercent`, `isPluggedIn`, `isCharging`, `isOnHold`, `batteryWatts`, `systemWatts`, `adapterWatts`, `temperatureC`, `timeRemainingMinutes`, `healthPercent`, `cycleCount`, `keepAwakeActive`, `tripBudgetWatts`, `timestamp`) plus legacy snake_case aliases
- `voltbar health [--json]` — `macos_health`, `raw_health`, `cycles`, `design_mah`, `full_mah`, `battery_age`
- `voltbar power [--json]` — adapter specs, negotiated USB-PD V/A/W, `thermal_state`, fan RPMs
- `voltbar cells [--json]` — per-cell voltages (`mV`), `delta_mv`, balance status, and lifetime stats
- `voltbar devices [--json]` — cached connected/pinned peripheral battery snapshot from `WidgetSnapshotStore`
- `voltbar --help` / `voltbar --version`

---

## 7. Notes on Optional Integrations & Signing

- **WidgetKit & Control Center (`VoltBarWidgets.appex`):** `build_app.sh` compiles and embeds `VoltBarWidgets.appex` with ad-hoc signing. To have macOS register the desktop widgets and Control Center toggle in System Settings / Widget Gallery, open the project in Xcode and sign both `VoltBar` and `VoltBarWidgets` with a Development Team and the `group.local.voltbar.app` App Group entitlement.
- **USB iOS/iPadOS Battery Health:** Requires the open-source `libimobiledevice` CLI (`brew install libimobiledevice`). VoltBar never links Apple's private `MobileDevice.framework`.
