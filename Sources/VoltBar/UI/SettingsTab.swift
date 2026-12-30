import AppKit
import ServiceManagement
import SwiftUI

struct SettingsTab: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var sparkleUpdater: SparkleUpdater
    @EnvironmentObject private var notchHUD: NotchHUDController
    @EnvironmentObject private var monitor: BatteryMonitor
    @EnvironmentObject private var history: HistoryStore
    @EnvironmentObject private var healthLog: HealthLogStore
    @EnvironmentObject private var adapterProfiles: AdapterProfileStore
    @EnvironmentObject private var sleepTracker: SleepDrainTracker
    @EnvironmentObject private var sessionApps: SessionAppTracker
    @EnvironmentObject private var webhooks: WebhookManager
    @EnvironmentObject private var uiState: UIState
    @Environment(\.colorScheme) private var colorScheme
    @FocusState private var searchFocused: Bool

    private func matches(_ keywords: String) -> Bool {
        let q = uiState.settingsSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return true }
        return keywords.lowercased().contains(q)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            settingsSearchBar

            if matches("appearance liquid glass theme tint dark light") {
            SectionLabel(text: "Appearance & Liquid Glass")
            VoltCard(cornerRadius: 14, padding: 12, tint: .accentColor, interactive: true) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Label("Liquid Glass", systemImage: "sparkles")
                                .font(.system(size: 12.5, weight: .semibold))
                            Text(glassAvailabilityNote)
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Toggle("", isOn: $settings.liquidGlassEnabled.animation(.spring(response: 0.3, dampingFraction: 0.8)))
                            .toggleStyle(.switch)
                            .labelsHidden()
                            .controlSize(.small)
                    }

                    if settings.liquidGlassEnabled {
                        Divider().opacity(0.4)
                        HStack {
                            Text("Glass Style")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Picker("", selection: $settings.liquidGlassVariant) {
                                ForEach(LiquidGlassVariant.allCases) { v in
                                    Text(v.title).tag(v)
                                }
                            }
                            .pickerStyle(.segmented)
                            .labelsHidden()
                            .frame(width: 140)
                        }

                        HStack {
                            Text("Adaptive Battery Tint")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Toggle("", isOn: $settings.dynamicGlassTint)
                                .toggleStyle(.switch)
                                .labelsHidden()
                                .controlSize(.mini)
                        }
                    }

                    Divider().opacity(0.4)
                    HStack {
                        Text("Theme")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Picker("", selection: $settings.appearanceMode) {
                            ForEach(AppearanceMode.allCases) { m in
                                Text(m.title).tag(m)
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(width: 170)
                    }
                }
            }
            }

            if matches("menu bar icon style ring bolt gauge spark stacked custom format token decimal percent watts temp time") {
            SectionLabel(text: "Menu Bar")
            VoltCard(cornerRadius: 14, padding: 12) {
                VStack(alignment: .leading, spacing: 10) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Display Style")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                        LazyVGrid(columns: [
                            GridItem(.flexible(), spacing: 6),
                            GridItem(.flexible(), spacing: 6),
                            GridItem(.flexible(), spacing: 6)
                        ], spacing: 6) {
                            ForEach(MenuBarDisplayMode.allCases) { mode in
                                let selected = settings.menuBarMode == mode
                                let key = "mb.\(mode.rawValue)"
                                let hovered = uiState.hoveredControl == key
                                Button {
                                    Haptics.alignment()
                                    settings.menuBarMode = mode
                                } label: {
                                    Text(mode.title)
                                        .font(.system(size: 10, weight: selected ? .semibold : .medium))
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.85)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 5)
                                        .foregroundStyle(selected ? Color.accentColor : Color.primary)
                                        .background(
                                            selected ? VoltPalette.selectedChipFill(colorScheme: colorScheme) : Color.primary.opacity(hovered ? 0.12 : 0.06),
                                            in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        )
                                        .overlay {
                                            if selected {
                                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                                    .strokeBorder(VoltPalette.selectedChipStroke(), lineWidth: 1)
                                            }
                                        }
                                        .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                                }
                                .buttonStyle(.plain)
                                .onHover { uiState.hoveredControl = $0 ? key : (uiState.hoveredControl == key ? nil : uiState.hoveredControl) }
                            }
                        }
                    }
                    Divider().opacity(0.4)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Icon Style")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                        HStack(spacing: 6) {
                            ForEach(MenuBarIconStyle.allCases) { style in
                                let selected = settings.menuBarIconStyle == style
                                let key = "mbicon.\(style.rawValue)"
                                let hovered = uiState.hoveredControl == key
                                let preview = MenuBarIconRenderer.render(
                                    style: style,
                                    snapshot: monitor.snapshot,
                                    menuBarMode: settings.menuBarMode,
                                    sparklineWatts: style == .sparkline
                                        ? history.recentSparklineWatts(currentW: monitor.snapshot.smcSystemPowerW ?? abs(monitor.snapshot.batteryPowerW))
                                        : []
                                )
                                Button {
                                    Haptics.alignment()
                                    settings.menuBarIconStyle = style
                                } label: {
                                    HStack(spacing: 5) {
                                        Image(nsImage: preview)
                                            .renderingMode(.template)
                                            .resizable()
                                            .interpolation(.high)
                                            .frame(width: 15, height: 15)
                                        Text(style.title)
                                            .font(.system(size: 10.5, weight: selected ? .semibold : .medium))
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 6)
                                    .foregroundStyle(selected ? Color.accentColor : Color.primary)
                                    .background(
                                        selected ? VoltPalette.selectedChipFill(colorScheme: colorScheme) : Color.primary.opacity(hovered ? 0.12 : 0.06),
                                        in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    )
                                    .overlay {
                                        if selected {
                                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                                .strokeBorder(VoltPalette.selectedChipStroke(), lineWidth: 1)
                                        }
                                    }
                                    .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                                }
                                .buttonStyle(.plain)
                                .onHover { uiState.hoveredControl = $0 ? key : (uiState.hoveredControl == key ? nil : uiState.hoveredControl) }
                            }
                        }
                    }
                    Divider().opacity(0.4)
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Auto-Expand Menu Bar")
                                .font(.system(size: 11.5))
                            Text("Icon only when calm on AC; expands on alert or battery")
                                .font(.system(size: 9.5))
                                .foregroundStyle(.tertiary)
                        }
                        Spacer()
                        Toggle("", isOn: $settings.menuBarAutoExpand)
                            .toggleStyle(.switch)
                            .labelsHidden()
                            .controlSize(.mini)
                    }
                    Divider().opacity(0.4)
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Stacked Two-Line Layout")
                                .font(.system(size: 11.5))
                            Text("Compact dual-row readout for notched displays")
                                .font(.system(size: 9.5))
                                .foregroundStyle(.tertiary)
                        }
                        Spacer()
                        Toggle("", isOn: $settings.menuBarStackedLayout)
                            .toggleStyle(.switch)
                            .labelsHidden()
                            .controlSize(.mini)
                    }
                    if settings.menuBarStackedLayout {
                        HStack(spacing: 8) {
                            Picker("Top", selection: $settings.menuBarTopMetric) {
                                ForEach(MenuBarTokenMetric.allCases) { m in
                                    Text(m.title).tag(m)
                                }
                            }
                            .font(.system(size: 10))
                            Picker("Bottom", selection: $settings.menuBarBottomMetric) {
                                ForEach(MenuBarTokenMetric.allCases) { m in
                                    Text(m.title).tag(m)
                                }
                            }
                            .font(.system(size: 10))
                        }
                    }
                    if settings.menuBarMode == .custom {
                        Divider().opacity(0.4)
                        VStack(alignment: .leading, spacing: 5) {
                            Text("Custom Token Format")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                            TextField("{percent} · {watts}", text: $settings.menuBarCustomFormat)
                                .textFieldStyle(.roundedBorder)
                                .font(.system(size: 10.5, design: .monospaced))
                            Text("Preview: \(MenuBarTokenFormatter.format(template: settings.menuBarCustomFormat, snapshot: monitor.snapshot, settings: settings))")
                                .font(.system(size: 9.5, weight: .medium))
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                            Text("Tokens: {percent} {watts} {temp} {time} {cycles} {health}")
                                .font(.system(size: 8.5))
                                .foregroundStyle(.tertiary)
                        }
                    }
                    Divider().opacity(0.4)
                    HStack {
                        Text("Decimal Precision")
                            .font(.system(size: 11.5))
                        Spacer()
                        Toggle("", isOn: $settings.menuBarDecimalPrecision)
                            .toggleStyle(.switch)
                            .labelsHidden()
                            .controlSize(.mini)
                    }
                    HStack {
                        Text("Hide Time on AC / Hold")
                            .font(.system(size: 11.5))
                        Spacer()
                        Toggle("", isOn: $settings.menuBarHideTimeOnAC)
                            .toggleStyle(.switch)
                            .labelsHidden()
                            .controlSize(.mini)
                    }
                    Divider().opacity(0.4)
                    HStack {
                        Text("Temperature Unit")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Picker("", selection: $settings.tempUnit) {
                            ForEach(TempUnit.allCases) { u in
                                Text(u.title).tag(u)
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(width: 96)
                    }
                }
            }
            }

            if matches("alerts safety low battery high temp clamshell heat sleep drain keep awake critical notch hud external monitor mirroring screen capture") {
            SectionLabel(text: "Alerts & Safety")
            VoltCard(cornerRadius: 14, padding: 12) {
                VStack(alignment: .leading, spacing: 9) {
                    HStack {
                        Text("Low Battery (\(settings.lowBatteryThreshold)%)")
                            .font(.system(size: 11.5))
                        Spacer()
                        Toggle("", isOn: $settings.lowBatteryAlertEnabled)
                            .toggleStyle(.switch)
                            .labelsHidden()
                            .controlSize(.mini)
                    }
                    if settings.lowBatteryAlertEnabled {
                        SteppedAlertSlider(
                            value: Binding(
                                get: { Double(settings.lowBatteryThreshold) },
                                set: { settings.lowBatteryThreshold = Int($0.rounded()) }
                            ),
                            bounds: 10...40,
                            step: 5
                        )
                    }

                    Divider().opacity(0.4)
                    HStack {
                        Text("High Temp (\(settings.tempUnit.format(settings.heatThresholdC, decimals: 0)))")
                            .font(.system(size: 11.5))
                        Spacer()
                        Toggle("", isOn: $settings.heatAlertEnabled)
                            .toggleStyle(.switch)
                            .labelsHidden()
                            .controlSize(.mini)
                    }
                    if settings.heatAlertEnabled {
                        SteppedAlertSlider(value: $settings.heatThresholdC, bounds: 35...50, step: 1)
                    }

                    Divider().opacity(0.4)
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Clamshell Heat Guard")
                                .font(.system(size: 11.5))
                            Text("Alerts at ≥39°C or serious thermal while lid closed on AC")
                                .font(.system(size: 9.5))
                                .foregroundStyle(.tertiary)
                        }
                        Spacer()
                        Toggle("", isOn: $settings.clamshellHeatGuardEnabled)
                            .toggleStyle(.switch)
                            .labelsHidden()
                            .controlSize(.mini)
                    }

                    Divider().opacity(0.4)
                    HStack {
                        Text("Sleep Drain Alert (\(settings.sleepDrainThreshold)%)")
                            .font(.system(size: 11.5))
                        Spacer()
                        Toggle("", isOn: $settings.sleepDrainAlertEnabled)
                            .toggleStyle(.switch)
                            .labelsHidden()
                            .controlSize(.mini)
                    }
                    if settings.sleepDrainAlertEnabled {
                        Slider(value: Binding(
                            get: { Double(settings.sleepDrainThreshold) },
                            set: { settings.sleepDrainThreshold = Int($0.rounded()) }
                        ), in: 3...15, step: 1)
                    }

                    Divider().opacity(0.4)
                    HStack {
                        Text("Keep Awake Cutoff (\(settings.keepAwakeMinBatteryPercent)%)")
                            .font(.system(size: 11.5))
                        Spacer()
                        Toggle("", isOn: $settings.keepAwakeMinBatteryEnabled)
                            .toggleStyle(.switch)
                            .labelsHidden()
                            .controlSize(.mini)
                    }
                    if settings.keepAwakeMinBatteryEnabled {
                        Slider(value: Binding(
                            get: { Double(settings.keepAwakeMinBatteryPercent) },
                            set: { settings.keepAwakeMinBatteryPercent = Int($0.rounded()) }
                        ), in: 10...40, step: 5)
                    }
                    Divider().opacity(0.4)
                    HStack {
                        Text("Low Time Alert (\(settings.lowTimeThresholdMinutes) min)")
                            .font(.system(size: 11.5))
                        Spacer()
                        Toggle("", isOn: $settings.lowTimeAlertEnabled)
                            .toggleStyle(.switch)
                            .labelsHidden()
                            .controlSize(.mini)
                    }
                    if settings.lowTimeAlertEnabled {
                        SteppedAlertSlider(
                            value: Binding(
                                get: { Double(settings.lowTimeThresholdMinutes) },
                                set: { settings.lowTimeThresholdMinutes = Int($0.rounded()) }
                            ),
                            bounds: 10...45,
                            step: 5
                        )
                    }

                    Divider().opacity(0.4)
                    HStack {
                        Text("Peripheral Low Battery (\(settings.peripheralLowBatteryThreshold)%)")
                            .font(.system(size: 11.5))
                        Spacer()
                        Toggle("", isOn: $settings.peripheralLowBatteryAlertEnabled)
                            .toggleStyle(.switch)
                            .labelsHidden()
                            .controlSize(.mini)
                    }
                    if settings.peripheralLowBatteryAlertEnabled {
                        SteppedAlertSlider(
                            value: Binding(
                                get: { Double(settings.peripheralLowBatteryThreshold) },
                                set: { settings.peripheralLowBatteryThreshold = Int($0.rounded()) }
                            ),
                            bounds: 10...30,
                            step: 5
                        )
                    }

                    Divider().opacity(0.4)
                    HStack {
                        Text("Unusual Drain Alert (\(String(format: "%.1f×", settings.unusualDrainMultiplier)))")
                            .font(.system(size: 11.5))
                        Spacer()
                        Toggle("", isOn: $settings.unusualDrainAlertEnabled)
                            .toggleStyle(.switch)
                            .labelsHidden()
                            .controlSize(.mini)
                    }
                    if settings.unusualDrainAlertEnabled {
                        HStack(spacing: 6) {
                            ForEach([1.5, 2.0, 2.5], id: \.self) { mult in
                                let sel = abs(settings.unusualDrainMultiplier - mult) < 0.05
                                Button {
                                    Haptics.alignment()
                                    settings.unusualDrainMultiplier = mult
                                } label: {
                                    Text(String(format: "%.1f×", mult))
                                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                                        .monospacedDigit()
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 4)
                                        .foregroundStyle(sel ? Color.accentColor : Color.primary)
                                        .background(
                                            sel ? VoltPalette.selectedChipFill(colorScheme: colorScheme) : Color.primary.opacity(0.06),
                                            in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        )
                                        .overlay {
                                            if sel {
                                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                                    .strokeBorder(VoltPalette.selectedChipStroke(), lineWidth: 1)
                                            }
                                        }
                                        .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    Divider().opacity(0.4)
                    HStack {
                        Text("Critical Alert (\(settings.criticalAlertThreshold)%)")
                            .font(.system(size: 11.5))
                        Spacer()
                        Toggle("", isOn: $settings.criticalAlertEnabled)
                            .toggleStyle(.switch)
                            .labelsHidden()
                            .controlSize(.mini)
                    }
                    if settings.criticalAlertEnabled {
                        HStack(spacing: 6) {
                            ForEach([3, 4, 5], id: \.self) { level in
                                let sel = settings.criticalAlertThreshold == level
                                Button {
                                    Haptics.alignment()
                                    settings.criticalAlertThreshold = level
                                } label: {
                                    Text("\(level)%")
                                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                                        .monospacedDigit()
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 4)
                                        .foregroundStyle(sel ? Color.red : Color.primary)
                                        .background(
                                            sel ? Color.red.opacity(colorScheme == .dark ? 0.22 : 0.14) : Color.primary.opacity(0.06),
                                            in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        )
                                        .overlay {
                                            if sel {
                                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                                    .strokeBorder(Color.red.opacity(0.45), lineWidth: 1)
                                            }
                                        }
                                        .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    Divider().opacity(0.4)
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Plug-In / Unplug HUD")
                                .font(.system(size: 11.5))
                            Text(settings.hudStyle == .notch ? "Expands from notch on cable change" : "Brief Glass pill below menu bar")
                                .font(.system(size: 9.5))
                                .foregroundStyle(.tertiary)
                        }
                        Spacer()
                        Toggle("", isOn: $settings.plugHudEnabled)
                            .toggleStyle(.switch)
                            .labelsHidden()
                            .controlSize(.mini)
                    }

                    Divider().opacity(0.4)
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Floating HUD Alerts")
                                .font(.system(size: 11.5))
                            Text(settings.hudStyle == .notch ? "Show alerts inside Dynamic Island notch" : "Show Glass alert pill below menu bar")
                                .font(.system(size: 9.5))
                                .foregroundStyle(.tertiary)
                        }
                        Spacer()
                        Toggle("", isOn: $settings.floatingHudAlertsEnabled)
                            .toggleStyle(.switch)
                            .labelsHidden()
                            .controlSize(.mini)
                    }

                    Divider().opacity(0.4)
                    VStack(alignment: .leading, spacing: 7) {
                        HStack {
                            Text("HUD Style")
                                .font(.system(size: 11.5))
                            Spacer()
                            HStack(spacing: 5) {
                                ForEach(HUDStyle.allCases) { style in
                                    let sel = settings.hudStyle == style
                                    let key = "hud.style.\(style.rawValue)"
                                    let hovered = uiState.hoveredControl == key
                                    Button {
                                        Haptics.alignment()
                                        settings.hudStyle = style
                                    } label: {
                                        Text(style.title)
                                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                                            .padding(.horizontal, 9)
                                            .padding(.vertical, 4)
                                            .foregroundStyle(sel ? Color.primary : Color.secondary)
                                            .background(
                                                Color.primary.opacity(sel ? 0.14 : (hovered ? 0.10 : 0.05)),
                                                in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                                            )
                                            .overlay {
                                                if sel {
                                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                                        .strokeBorder(Color.white.opacity(colorScheme == .dark ? 0.22 : 0.18), lineWidth: 0.75)
                                                }
                                            }
                                            .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                    }
                                    .buttonStyle(.plain)
                                    .onHover { uiState.hoveredControl = $0 ? key : (uiState.hoveredControl == key ? nil : uiState.hoveredControl) }
                                    .help("Use \(style.title) for transient battery and peripheral HUD overlays")
                                    .accessibilityLabel("HUD Style: \(style.title)")
                                    .accessibilityValue(sel ? "Selected" : "")
                                }
                            }
                        }

                        if settings.hudStyle == .notch {
                            Button {
                                Haptics.alignment()
                                uiState.externalHudNote = notchHUD.previewCycle()
                            } label: {
                                let hovered = uiState.hoveredControl == "hud.preview"
                                HStack(spacing: 6) {
                                    Image(systemName: "macbook.gen2")
                                        .font(.system(size: 11, weight: .semibold))
                                    Text("Preview Notch HUD")
                                        .font(.system(size: 10.5, weight: .semibold))
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                                .foregroundStyle(.primary)
                                .background(
                                    Color.primary.opacity(hovered ? 0.14 : 0.09),
                                    in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                                )
                                .overlay {
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .strokeBorder(Color.white.opacity(colorScheme == .dark ? 0.14 : 0.10), lineWidth: 0.75)
                                }
                                .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .onHover { uiState.hoveredControl = $0 ? "hud.preview" : (uiState.hoveredControl == "hud.preview" ? nil : uiState.hoveredControl) }
                            .help("Cycles through Compact Wing, AirPods, and Alert notch HUD previews")
                            .accessibilityLabel("Preview Notch HUD")

                            if let note = uiState.externalHudNote {
                                Text(note)
                                    .font(.system(size: 9.5))
                                    .foregroundStyle(VoltPalette.onHoldAmber)
                            }
                        }

                        HStack {
                            VStack(alignment: .leading, spacing: 1) {
                                Text("Show on External Monitors")
                                    .font(.system(size: 11.5))
                                Text("Show a floating Dynamic Island pill on external displays")
                                    .font(.system(size: 9.5))
                                    .foregroundStyle(.tertiary)
                            }
                            Spacer()
                            Toggle("", isOn: $settings.hudExternalMonitorsEnabled)
                                .toggleStyle(.switch)
                                .labelsHidden()
                                .controlSize(.mini)
                        }
                        HStack {
                            VStack(alignment: .leading, spacing: 1) {
                                Text("Suppress When Mirroring")
                                    .font(.system(size: 11.5))
                                Text("Mute non-critical HUD popups during presentations")
                                    .font(.system(size: 9.5))
                                    .foregroundStyle(.tertiary)
                            }
                            Spacer()
                            Toggle("", isOn: $settings.suppressHudWhenMirroring)
                                .toggleStyle(.switch)
                                .labelsHidden()
                                .controlSize(.mini)
                        }
                        HStack {
                            VStack(alignment: .leading, spacing: 1) {
                                Text("Hide from Screen Capture")
                                    .font(.system(size: 11.5))
                                Text("Sets sharingType = .none on HUD overlays")
                                    .font(.system(size: 9.5))
                                    .foregroundStyle(.tertiary)
                            }
                            Spacer()
                            Toggle("", isOn: $settings.hideHudFromScreenCapture)
                                .toggleStyle(.switch)
                                .labelsHidden()
                                .controlSize(.mini)
                        }
                    }
                }
            }
            }

            if matches("devices sync airpods bonjour local network usb ios") {
            SectionLabel(text: "Devices & Sync")
            VoltCard(cornerRadius: 14, padding: 12) {
                VStack(alignment: .leading, spacing: 9) {
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("AirPods Connect HUD")
                                .font(.system(size: 11.5))
                            Text("One-shot 6s proximity read on connect")
                                .font(.system(size: 9.5))
                                .foregroundStyle(.tertiary)
                        }
                        Spacer()
                        Toggle("", isOn: $settings.airpodsConnectHudEnabled)
                            .toggleStyle(.switch)
                            .labelsHidden()
                            .controlSize(.mini)
                    }

                    Divider().opacity(0.4)
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Local Network Sync")
                                .font(.system(size: 11.5))
                            Text("Share battery with nearby Macs via Bonjour")
                                .font(.system(size: 9.5))
                                .foregroundStyle(.tertiary)
                        }
                        Spacer()
                        Toggle("", isOn: $settings.localSyncEnabled)
                            .toggleStyle(.switch)
                            .labelsHidden()
                            .controlSize(.mini)
                    }

                    Divider().opacity(0.4)
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("USB iOS Battery Check")
                                .font(.system(size: 11.5))
                            Text("Uses optional libimobiledevice when Devices tab is open")
                                .font(.system(size: 9.5))
                                .foregroundStyle(.tertiary)
                        }
                        Spacer()
                        Toggle("", isOn: $settings.usbIosDeviceCheckEnabled)
                            .toggleStyle(.switch)
                            .labelsHidden()
                            .controlSize(.mini)
                    }
                }
            }
            }

            if matches("automation webhooks scripts smart plug home assistant") {
                SectionLabel(text: "Automation & Webhooks")
                webhooksCard
            }

            if matches("overview layout reorder hide cards power budget last sleep unplug keep awake") {
                SectionLabel(text: "Overview Layout")
                overviewLayoutCard
            }

            if matches("general capacity unit time estimate clock haptics hotkey cli sparkle update backup diagnostics launch login ssd reset clear maintenance") {
            SectionLabel(text: "General")
            VoltCard(cornerRadius: 14, padding: 12) {
                VStack(alignment: .leading, spacing: 9) {
                    HStack {
                        Text("Capacity Unit")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Picker("", selection: $settings.capacityUnit) {
                            ForEach(CapacityUnit.allCases) { u in
                                Text(u.title).tag(u)
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(width: 110)
                    }

                    Divider().opacity(0.4)
                    HStack {
                        Text("Time Estimate")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Picker("", selection: $settings.timeEstimateMode) {
                            ForEach(TimeEstimateMode.allCases) { m in
                                Text(m.title).tag(m)
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(width: 170)
                    }

                    Divider().opacity(0.4)
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Wall-Clock Estimate")
                                .font(.system(size: 11.5))
                            Text("Show Empty ~2:45 AM / Full ~11:20 PM")
                                .font(.system(size: 9.5))
                                .foregroundStyle(.tertiary)
                        }
                        Spacer()
                        Toggle("", isOn: $settings.showClockTimeEstimate)
                            .toggleStyle(.switch)
                            .labelsHidden()
                            .controlSize(.mini)
                    }

                    Divider().opacity(0.4)
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Haptic Feedback")
                                .font(.system(size: 11.5))
                            Text("Trackpad clicks on tabs, chips, and chart scrub")
                                .font(.system(size: 9.5))
                                .foregroundStyle(.tertiary)
                        }
                        Spacer()
                        Toggle("", isOn: Binding(
                            get: { settings.hapticsEnabled },
                            set: { enabled in
                                settings.hapticsEnabled = enabled
                                if enabled { Haptics.alignment() }
                            }
                        ))
                        .toggleStyle(.switch)
                        .labelsHidden()
                        .controlSize(.mini)
                    }

                    Divider().opacity(0.4)
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Global Hotkey")
                                .font(.system(size: 11.5))
                            Text("Toggle popover from anywhere (zero permissions)")
                                .font(.system(size: 9.5))
                                .foregroundStyle(.tertiary)
                        }
                        Spacer()
                        Picker("", selection: $settings.globalHotkey) {
                            ForEach(GlobalHotkeyOption.allCases) { opt in
                                Text(opt.title).tag(opt)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 90)
                    }

                    Divider().opacity(0.4)
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Show SSD Health")
                                .font(.system(size: 11.5))
                            Text("On-demand NVMe SMART wear & TBW on Power tab")
                                .font(.system(size: 9.5))
                                .foregroundStyle(.tertiary)
                        }
                        Spacer()
                        Toggle("", isOn: $settings.showSsdHealth)
                            .toggleStyle(.switch)
                            .labelsHidden()
                            .controlSize(.mini)
                    }

                    Divider().opacity(0.4)
                    cliInstallRow

                    Divider().opacity(0.4)
                    backupRestoreRow

                    Divider().opacity(0.4)
                    diagnosticsExportRow

                    Divider().opacity(0.4)
                    updateCheckRow

                    Divider().opacity(0.4)
                    HStack {
                        Text("Launch at Login")
                            .font(.system(size: 11.5))
                        Spacer()
                        Toggle("", isOn: Binding(
                            get: { settings.launchAtLogin },
                            set: { enabled in
                                do {
                                    if enabled {
                                        try SMAppService.mainApp.register()
                                    } else {
                                        try SMAppService.mainApp.unregister()
                                    }
                                    settings.launchAtLogin = enabled
                                    settings.loginStatusNote = nil
                                } catch {
                                    settings.loginStatusNote = "Move VoltBar.app to /Applications to enable."
                                }
                            }
                        ))
                        .toggleStyle(.switch)
                        .labelsHidden()
                        .controlSize(.mini)
                    }
                    if let note = settings.loginStatusNote {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(note)
                                .font(.system(size: 10))
                                .foregroundStyle(.orange)
                            Text("Current: \(Bundle.main.bundleURL.path)")
                                .font(.system(size: 9))
                                .foregroundStyle(.tertiary)
                                .lineLimit(2)
                            Button {
                                NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
                            } label: {
                                Text("Reveal in Finder")
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .foregroundStyle(Color.accentColor)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3.5)
                                    .background(VoltPalette.selectedChipFill(colorScheme: colorScheme), in: Capsule())
                                    .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                            .help("Reveal VoltBar.app so you can drag it into /Applications")
                        }
                    }
                }
            }
            }

            if matches("maintenance reset defaults clear history logs") {
                SectionLabel(text: "Maintenance / Reset")
                maintenanceCard
            }

            if matches("custom milestones") {
                SectionLabel(text: "Custom Milestones")
                customMilestonesCard
            }

            Text("VoltBar uses public Apple frameworks and read-only SMC telemetry—no root helper, sudoers rules, or private frameworks.")
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
                .padding(.horizontal, 4)
        }
    }

    private var customMilestonesCard: some View {
        VoltCard(cornerRadius: VoltBarMetrics.cardRadius, padding: 12) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 5) {
                    milestonePreset("100% Full", percent: 100, direction: .rising)
                    milestonePreset("50% Half", percent: 50, direction: .falling)
                    milestonePreset("10% Urgent", percent: 10, direction: .falling)
                }

                if settings.customMilestones.isEmpty {
                    Text("No custom milestones yet (up to 6).")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(settings.customMilestones) { ms in
                        Divider().opacity(0.35)
                        HStack(spacing: 6) {
                            Toggle("", isOn: Binding(
                                get: { ms.enabled },
                                set: { val in
                                    if let idx = settings.customMilestones.firstIndex(where: { $0.id == ms.id }) {
                                        settings.customMilestones[idx].enabled = val
                                    }
                                }
                            ))
                            .toggleStyle(.switch)
                            .labelsHidden()
                            .controlSize(.mini)

                            Text("\(ms.percent)% · \(ms.direction.title)")
                                .font(.system(size: 11, weight: .medium))
                                .monospacedDigit()

                            Spacer()

                            Button {
                                if let idx = settings.customMilestones.firstIndex(where: { $0.id == ms.id }) {
                                    settings.customMilestones[idx].playSound.toggle()
                                }
                            } label: {
                                Image(systemName: ms.playSound ? "speaker.wave.2.fill" : "speaker.slash")
                                    .font(.system(size: 10))
                                    .foregroundStyle(ms.playSound ? Color.accentColor : .secondary)
                                    .frame(width: 22, height: 22)
                                    .background(Color.primary.opacity(0.05), in: Circle())
                                    .contentShape(Circle())
                            }
                            .buttonStyle(.plain)
                            .help("Toggle milestone sound")
                            .accessibilityLabel(ms.playSound ? "Disable sound" : "Enable sound")

                            Button {
                                settings.customMilestones.removeAll { $0.id == ms.id }
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 10))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 22, height: 22)
                                    .background(Color.primary.opacity(0.05), in: Circle())
                                    .contentShape(Circle())
                            }
                            .buttonStyle(.plain)
                            .help("Delete milestone")
                            .accessibilityLabel("Delete \(ms.percent)% milestone")
                        }
                    }
                }
            }
        }
    }

    private func milestonePreset(_ title: String, percent: Int, direction: CustomMilestone.Direction) -> some View {
        let alreadyExists = settings.customMilestones.contains { $0.percent == percent && $0.direction == direction }
        let atLimit = settings.customMilestones.count >= 6
        return Button {
            guard !alreadyExists && !atLimit else { return }
            Haptics.alignment()
            settings.customMilestones.append(CustomMilestone(percent: percent, direction: direction, enabled: true, playSound: false))
        } label: {
            Text(title)
                .font(.system(size: 9.5, weight: .semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
                .foregroundStyle(alreadyExists ? Color.secondary.opacity(0.6) : Color.accentColor)
                .background(VoltPalette.selectedChipFill(colorScheme: colorScheme).opacity(alreadyExists ? 0.3 : 1.0), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(alreadyExists || atLimit)
        .help("Add \(percent)% \(direction.title.lowercased()) milestone")
    }

    private var diagnosticsExportRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Diagnostics")
                        .font(.system(size: 11.5))
                    Text("Redacts serial numbers, UUIDs, and webhooks")
                        .font(.system(size: 9.5))
                        .foregroundStyle(.tertiary)
                }
                Spacer()
                Button {
                    Haptics.alignment()
                    DiagnosticsExporter.exportInteractive(snapshot: monitor.snapshot) { msg in
                        uiState.diagnosticsStatusMessage = msg
                    }
                } label: {
                    Text("Export Diagnostics…")
                        .font(.system(size: 9.5, weight: .semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.primary.opacity(0.08), in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .help("Export privacy-redacted telemetry diagnostics")
            }
            if let msg = uiState.diagnosticsStatusMessage {
                Text(msg)
                    .font(.system(size: 9.5))
                    .foregroundStyle(.green)
            }
        }
    }

    private var webhooksCard: some View {
        VoltCard(cornerRadius: 14, padding: 12) {
            VStack(alignment: .leading, spacing: 9) {
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Local Webhooks & Scripts")
                            .font(.system(size: 11.5, weight: .semibold))
                        Text("Trigger smart plugs on battery events (5s timeout)")
                            .font(.system(size: 9.5))
                            .foregroundStyle(.tertiary)
                    }
                    Spacer()
                    Toggle("", isOn: $settings.webhooksEnabled)
                        .toggleStyle(.switch)
                        .labelsHidden()
                        .controlSize(.mini)
                }

                if settings.webhooksEnabled {
                    ForEach(WebhookEvent.allCases) { event in
                        let rule = webhooks.rule(for: event)
                        let expanded = uiState.expandedWebhookEvent == event.rawValue
                        Divider().opacity(0.35)
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 6) {
                                Button {
                                    Haptics.alignment()
                                    uiState.expandedWebhookEvent = expanded ? nil : event.rawValue
                                } label: {
                                    HStack(spacing: 5) {
                                        Image(systemName: expanded ? "chevron.down" : "chevron.right")
                                            .font(.system(size: 8.5, weight: .semibold))
                                            .foregroundStyle(.secondary)
                                            .frame(width: 10)
                                        Text(event.title)
                                            .font(.system(size: 11, weight: .medium))
                                            .foregroundStyle(.primary)
                                        Spacer()
                                    }
                                    .padding(.vertical, 2)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)

                                Toggle("", isOn: Binding(
                                    get: { rule.enabled },
                                    set: { val in
                                        var copy = rule
                                        copy.enabled = val
                                        webhooks.update(copy)
                                    }
                                ))
                                .toggleStyle(.switch)
                                .labelsHidden()
                                .controlSize(.mini)
                            }

                            if expanded {
                                HStack(spacing: 6) {
                                    Picker("", selection: Binding(
                                        get: { rule.method },
                                        set: { val in var c = rule; c.method = val; webhooks.update(c) }
                                    )) {
                                        Text("POST").tag("POST")
                                        Text("GET").tag("GET")
                                    }
                                    .labelsHidden()
                                    .frame(width: 68)

                                    TextField("http://homeassistant.local:8123/api/webhook/...", text: Binding(
                                        get: { rule.url },
                                        set: { val in var c = rule; c.url = val; webhooks.update(c) }
                                    ))
                                    .textFieldStyle(.roundedBorder)
                                    .font(.system(size: 10))
                                }

                                if rule.method.uppercased() == "POST" {
                                    TextField("JSON body ({{percent}}, {{power_w}}, {{temp_c}}, {{event}})", text: Binding(
                                        get: { rule.bodyTemplate },
                                        set: { val in var c = rule; c.bodyTemplate = val; webhooks.update(c) }
                                    ))
                                    .textFieldStyle(.roundedBorder)
                                    .font(.system(size: 9.5))
                                }

                                TextField("Optional script path (e.g. ~/.local/bin/plug.sh)", text: Binding(
                                    get: { rule.scriptPath },
                                    set: { val in var c = rule; c.scriptPath = val; webhooks.update(c) }
                                ))
                                .textFieldStyle(.roundedBorder)
                                .font(.system(size: 9.5))

                                HStack {
                                    if let status = uiState.webhookTestStatuses[event.rawValue] {
                                        Text(status)
                                            .font(.system(size: 9.5))
                                            .foregroundStyle(status.hasPrefix("OK") || status.contains("exit 0") ? .green : .orange)
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                    Button {
                                        Haptics.alignment()
                                        uiState.webhookTestStatuses[event.rawValue] = "Testing…"
                                        webhooks.testRule(rule, snapshot: monitor.snapshot) { msg in
                                            uiState.webhookTestStatuses[event.rawValue] = msg
                                        }
                                    } label: {
                                        Text("Test Hook")
                                            .font(.system(size: 9.5, weight: .semibold))
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 3.5)
                                            .background(Color.primary.opacity(0.08), in: Capsule())
                                            .contentShape(Capsule())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private var backupRestoreRow: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Text("Backup & Restore")
                    .font(.system(size: 11.5))
                Spacer()
                Button {
                    Haptics.alignment()
                    BackupManager.exportBackup(
                        healthLog: healthLog,
                        adapterProfiles: adapterProfiles,
                        webhooks: webhooks
                    ) { msg in
                        uiState.backupStatusMessage = msg
                    }
                } label: {
                    Text("Export…")
                        .font(.system(size: 9.5, weight: .semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.primary.opacity(0.08), in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)

                Button {
                    Haptics.alignment()
                    BackupManager.importBackup(
                        settings: settings,
                        healthLog: healthLog,
                        adapterProfiles: adapterProfiles,
                        webhooks: webhooks
                    ) { msg in
                        uiState.backupStatusMessage = msg
                    }
                } label: {
                    Text("Import…")
                        .font(.system(size: 9.5, weight: .semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.primary.opacity(0.08), in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
            if let msg = uiState.backupStatusMessage {
                Text(msg)
                    .font(.system(size: 9.5))
                    .foregroundStyle(msg.contains("Invalid") || msg.contains("failed") || msg.contains("Unsupported") ? .orange : .green)
            }
        }
    }

    private var overviewLayoutCard: some View {
        let ordered = settings.orderedOverviewCardIDs
        return VoltCard(cornerRadius: 14, padding: 12) {
            VStack(spacing: 7) {
                ForEach(Array(ordered.enumerated()), id: \.element.id) { idx, card in
                    let visible = settings.isOverviewCardVisible(card)
                    HStack(spacing: 7) {
                        Button {
                            Haptics.alignment()
                            settings.toggleOverviewCardVisibility(card)
                        } label: {
                            Image(systemName: visible ? "eye.fill" : "eye.slash")
                                .font(.system(size: 10.5))
                                .foregroundStyle(visible ? Color.accentColor : Color.secondary)
                                .frame(width: 22, height: 22)
                                .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                                .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        }
                        .buttonStyle(.plain)

                        Label(card.title, systemImage: card.systemImage)
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(visible ? Color.primary : Color.secondary)

                        Spacer()

                        Button {
                            Haptics.alignment()
                            settings.moveOverviewCard(card, offset: -1)
                        } label: {
                            Image(systemName: "chevron.up")
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(idx > 0 ? Color.primary : Color.secondary.opacity(0.3))
                                .frame(width: 22, height: 22)
                                .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                                .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .disabled(idx == 0)

                        Button {
                            Haptics.alignment()
                            settings.moveOverviewCard(card, offset: 1)
                        } label: {
                            Image(systemName: "chevron.down")
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(idx < ordered.count - 1 ? Color.primary : Color.secondary.opacity(0.3))
                                .frame(width: 22, height: 22)
                                .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                                .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .disabled(idx == ordered.count - 1)
                    }
                    if idx < ordered.count - 1 {
                        Divider().opacity(0.3)
                    }
                }
            }
        }
    }

    private var updateCheckRow: some View {
        let ver = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.9.0"
        let build = (Bundle.main.infoDictionary?["CFBundleVersion"] as? String) ?? "12"
        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Updates (v\(ver) · build \(build))")
                        .font(.system(size: 11.5))
                    if sparkleUpdater.isHomebrewInstall {
                        Text("Managed by Homebrew — use brew upgrade --cask voltbar")
                            .font(.system(size: 9.5))
                            .foregroundStyle(VoltPalette.onHoldAmber)
                    } else if let notice = sparkleUpdater.homebrewNotice {
                        Text(notice)
                            .font(.system(size: 9.5))
                            .foregroundStyle(.secondary)
                    } else {
                        Text("Powered by Sparkle 2 (EdDSA verified)")
                            .font(.system(size: 9.5))
                            .foregroundStyle(.tertiary)
                    }
                }
                Spacer()
                Button {
                    Haptics.alignment()
                    sparkleUpdater.checkForUpdates()
                } label: {
                    let hovered = uiState.hoveredControl == "set.update"
                    Text("Check for Updates…")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(.primary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.primary.opacity(hovered ? 0.14 : 0.08), in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .onHover { uiState.hoveredControl = $0 ? "set.update" : (uiState.hoveredControl == "set.update" ? nil : uiState.hoveredControl) }
                .help("Check for updates via Sparkle")
                .accessibilityLabel("Check for Updates")
            }

            if !sparkleUpdater.isHomebrewInstall {
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Automatically check for updates")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                        Text("Off by default for zero background network traffic")
                            .font(.system(size: 9))
                            .foregroundStyle(.tertiary)
                    }
                    Spacer()
                    Toggle("", isOn: $sparkleUpdater.automaticallyChecksForUpdates)
                        .toggleStyle(.switch)
                        .labelsHidden()
                        .controlSize(.mini)
                }
            }
        }
    }

    private var cliInstallRow: some View {
        let linked = FileManager.default.fileExists(atPath: "/usr/local/bin/voltbar")
        return HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text("Command-Line Tool (voltbar)")
                    .font(.system(size: 11.5))
                Text(linked ? "Linked at /usr/local/bin/voltbar" : "Not linked in /usr/local/bin")
                    .font(.system(size: 9.5))
                    .foregroundStyle(linked ? AnyShapeStyle(Color.green) : AnyShapeStyle(.tertiary))
            }
            Spacer()
            Button {
                let cmd = "ln -sf \"/Applications/VoltBar.app/Contents/MacOS/voltbar-cli\" /usr/local/bin/voltbar"
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(cmd, forType: .string)
                uiState.cliInstallCopied = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                    uiState.cliInstallCopied = false
                }
            } label: {
                let hovered = uiState.hoveredControl == "set.cli"
                Text(uiState.cliInstallCopied ? "Copied" : "Copy Install Command")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(uiState.cliInstallCopied ? Color.green : Color.primary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        Color.primary.opacity(hovered ? 0.14 : 0.08),
                        in: Capsule()
                    )
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .onHover { uiState.hoveredControl = $0 ? "set.cli" : (uiState.hoveredControl == "set.cli" ? nil : uiState.hoveredControl) }
        }
    }

    private var settingsSearchBar: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
            TextField("Filter settings (⌘F)", text: $uiState.settingsSearchQuery)
                .textFieldStyle(.plain)
                .font(.system(size: 11.5))
                .focused($searchFocused)
            if !uiState.settingsSearchQuery.isEmpty {
                Button {
                    uiState.settingsSearchQuery = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.05), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Color.white.opacity(colorScheme == .dark ? 0.14 : 0.10), lineWidth: 0.75))
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("local.voltbar.focusSettingsSearch"))) { _ in
            searchFocused = true
        }
    }

    private var maintenanceCard: some View {
        VoltCard(cornerRadius: 14, padding: 12) {
            HStack(spacing: 8) {
                Button {
                    let alert = NSAlert()
                    alert.messageText = "Reset Settings to Defaults?"
                    alert.informativeText = "Resets all VoltBar preferences (vb.*) to defaults. Historical logs and Sparkle preferences are preserved."
                    alert.alertStyle = .warning
                    alert.addButton(withTitle: "Reset Settings")
                    alert.addButton(withTitle: "Cancel")
                    if alert.runModal() == .alertFirstButtonReturn {
                        settings.resetAllToDefaults()
                    }
                } label: {
                    Text("Reset Settings")
                        .font(.system(size: 10.5, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Color.white.opacity(0.12), lineWidth: 0.75))
                        .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                }
                .buttonStyle(.plain)

                Button {
                    let alert = NSAlert()
                    alert.messageText = "Clear History & Logs?"
                    alert.informativeText = "Deletes rolling history, sleep sessions, app leaderboard, and saved chargers. Daily health log (health_log.jsonl) is preserved."
                    alert.alertStyle = .warning
                    alert.addButton(withTitle: "Clear Logs")
                    alert.addButton(withTitle: "Cancel")
                    if alert.runModal() == .alertFirstButtonReturn {
                        history.clearAll()
                        sleepTracker.clearAll()
                        sessionApps.clearAll()
                        adapterProfiles.clearAll()
                    }
                } label: {
                    Text("Clear History")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.red)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(Color.red.opacity(0.12), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Color.red.opacity(0.24), lineWidth: 0.75))
                        .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var glassAvailabilityNote: String {
        if #available(macOS 26.0, *) {
            return "Native NSGlassEffectView active"
        }
        return "Vibrancy material fallback (macOS < 26)"
    }
}

/// Stepped alert threshold slider using native tick marks on macOS 26+ with plain Slider fallback on macOS 14–25.
struct SteppedAlertSlider: View {
    @Binding var value: Double
    var bounds: ClosedRange<Double>
    var step: Double

    var body: some View {
        if #available(macOS 26.0, *) {
            Slider(
                value: $value,
                in: bounds,
                step: step,
                label: { EmptyView() },
                tick: { tickValue in
                    SliderTick("", tickValue)
                }
            )
            .labelsHidden()
        } else {
            Slider(value: $value, in: bounds, step: step)
        }
    }
}
