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
    @EnvironmentObject private var automationEngine: AutomationEngine
    @EnvironmentObject private var companionServer: CompanionServer
    @EnvironmentObject private var calendarNudge: CalendarNudgeManager
    @EnvironmentObject private var cloudSync: CloudSettingsSync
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
                    HStack {
                        Text("Display Style")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                        Spacer()
                        menuBarWidthBadge
                    }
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
                        LazyVGrid(columns: [
                            GridItem(.flexible(), spacing: 6),
                            GridItem(.flexible(), spacing: 6),
                            GridItem(.flexible(), spacing: 6)
                        ], spacing: 6) {
                            ForEach(MenuBarIconStyle.allCases) { style in
                                let selected = settings.menuBarIconStyle == style
                                let key = "mbicon.\(style.rawValue)"
                                let hovered = uiState.hoveredControl == key
                                let useSemantic = style == .prismBolt && settings.prismBoltSemanticColor
                                let preview = MenuBarIconRenderer.render(
                                    style: style,
                                    snapshot: monitor.snapshot,
                                    menuBarMode: settings.menuBarMode,
                                    sparklineWatts: style == .sparkline
                                        ? history.recentSparklineWatts(currentW: monitor.snapshot.smcSystemPowerW ?? abs(monitor.snapshot.batteryPowerW))
                                        : [],
                                    prismSemanticColor: settings.prismBoltSemanticColor,
                                    criticalThreshold: settings.criticalAlertThreshold,
                                    isDarkMenuBar: colorScheme == .dark
                                )
                                Button {
                                    Haptics.alignment()
                                    settings.menuBarIconStyle = style
                                } label: {
                                    HStack(spacing: 5) {
                                        Image(nsImage: preview)
                                            .renderingMode(useSemantic ? .original : .template)
                                            .resizable()
                                            .interpolation(.high)
                                            .frame(width: 16, height: 16)
                                        Text(style.title)
                                            .font(.system(size: 10, weight: selected ? .semibold : .medium))
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.85)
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

                        if settings.menuBarIconStyle == .prismBolt {
                            HStack {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text("Semantic Color")
                                        .font(.system(size: 11))
                                    Text("Emerald charging · Amber hold · Red critical")
                                        .font(.system(size: 9))
                                        .foregroundStyle(.tertiary)
                                }
                                Spacer()
                                Toggle("", isOn: $settings.prismBoltSemanticColor)
                                    .toggleStyle(.switch)
                                    .labelsHidden()
                                    .controlSize(.mini)
                            }
                            .padding(.top, 2)
                        }
                    }
                    Divider().opacity(0.4)
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Zen Menu Bar Mode")
                                .font(.system(size: 11.5))
                            Text("Icon-only in healthy comfort state; expands on demand")
                                .font(.system(size: 9.5))
                                .foregroundStyle(.tertiary)
                        }
                        Spacer()
                        Toggle("", isOn: $settings.zenMenuBarEnabled)
                            .toggleStyle(.switch)
                            .labelsHidden()
                            .controlSize(.mini)
                    }
                    if settings.zenMenuBarEnabled {
                        HStack(spacing: 8) {
                            Stepper("Low \(settings.zenLowPercent)%", value: $settings.zenLowPercent, in: 10...60, step: 5)
                                .font(.system(size: 9.5))
                                .monospacedDigit()
                            Stepper("High \(settings.zenHighPercent)%", value: $settings.zenHighPercent, in: 60...100, step: 5)
                                .font(.system(size: 9.5))
                                .monospacedDigit()
                        }
                        HStack {
                            Text("Expand above \(Int(settings.zenWattThreshold))W")
                                .font(.system(size: 9.5))
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                            Spacer()
                            Slider(value: $settings.zenWattThreshold, in: 10...80, step: 5)
                                .frame(width: 120)
                        }
                    }
                    Divider().opacity(0.4)
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Pinned Micro-Activity Pill")
                                .font(.system(size: 11.5))
                            Text("Keep Awake, Stress Test, or ≥45W fast charging")
                                .font(.system(size: 9.5))
                                .foregroundStyle(.tertiary)
                        }
                        Spacer()
                        Toggle("", isOn: $settings.pinnedActivityPillEnabled)
                            .toggleStyle(.switch)
                            .labelsHidden()
                            .controlSize(.mini)
                    }
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Floating Burn-Rate Pill (⌘B)")
                                .font(.system(size: 11.5))
                            Text("Draggable compact watts, temp & time capsule")
                                .font(.system(size: 9.5))
                                .foregroundStyle(.tertiary)
                        }
                        Spacer()
                        Toggle("", isOn: $settings.burnRateOverlayVisible)
                            .toggleStyle(.switch)
                            .labelsHidden()
                            .controlSize(.mini)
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
                    Divider().opacity(0.4)
                    Button {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.ControlCenter-Settings.extension") {
                            if !NSWorkspace.shared.open(url) {
                                NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/System Settings.app"))
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text("Hide macOS stock battery icon →")
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(Color.accentColor)
                            Spacer()
                        }
                        .padding(.vertical, 2)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Control Center → Battery → turn off Show in Menu Bar")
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
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Hybrid Drain Alert (AC)")
                                .font(.system(size: 11.5))
                            Text("Warns if draining ≥2W while plugged in for 45s+")
                                .font(.system(size: 9.5))
                                .foregroundStyle(.tertiary)
                        }
                        Spacer()
                        Toggle("", isOn: $settings.hybridDrainAlertEnabled)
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
                        HStack {
                            Stepper("Min \(settings.sleepAutopsyMinHours)h", value: $settings.sleepAutopsyMinHours, in: 1...12)
                                .font(.system(size: 9.5))
                                .monospacedDigit()
                            Spacer()
                            Stepper(String(format: "%.1f%%/hr", settings.sleepDrainAlertPercentPerHour), value: $settings.sleepDrainAlertPercentPerHour, in: 0.5...5.0, step: 0.5)
                                .font(.system(size: 9.5))
                                .monospacedDigit()
                        }
                    }

                    Divider().opacity(0.4)
                    HStack {
                        Text("Peripheral Low-Days Alert (≤1d)")
                            .font(.system(size: 11.5))
                        Spacer()
                        Toggle("", isOn: $settings.peripheralLowDaysAlertEnabled)
                            .toggleStyle(.switch)
                            .labelsHidden()
                            .controlSize(.mini)
                    }

                    HStack {
                        Text("Thermal Throttling Alert")
                            .font(.system(size: 11.5))
                        Spacer()
                        Toggle("", isOn: $settings.thermalThrottleAlertEnabled)
                            .toggleStyle(.switch)
                            .labelsHidden()
                            .controlSize(.mini)
                    }

                    Divider().opacity(0.4)
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Calendar Meeting Nudge")
                                .font(.system(size: 11.5))
                            Text("Reminds before events when ≤\(settings.calendarNudgeBatteryThreshold)%")
                                .font(.system(size: 9.5))
                                .foregroundStyle(.tertiary)
                        }
                        Spacer()
                        Toggle("", isOn: Binding(
                            get: { settings.calendarNudgeEnabled },
                            set: { on in
                                if on {
                                    calendarNudge.requestAccessAndEnable { granted in
                                        settings.calendarNudgeEnabled = granted
                                    }
                                } else {
                                    settings.calendarNudgeEnabled = false
                                }
                            }
                        ))
                        .toggleStyle(.switch)
                        .labelsHidden()
                        .controlSize(.mini)
                    }

                    Divider().opacity(0.4)
                    HStack {
                        Text("Nearby Mac Alerts (≥95% / <15%)")
                            .font(.system(size: 11.5))
                        Spacer()
                        Toggle("", isOn: $settings.nearbyMacAlertsEnabled)
                            .toggleStyle(.switch)
                            .labelsHidden()
                            .controlSize(.mini)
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

            if matches("devices sync airpods bonjour local network usb ios companion iphone qr pin icloud") {
            SectionLabel(text: "Devices & Sync")
            if settings.modCompanionServer {
                companionDashboardCard
            }
            iCloudSyncCard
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

            if settings.modRulesEngine && matches("automation webhooks scripts smart plug home assistant shelly homekit keep awake apps rules shortcuts push ntfy telegram discord pushover") {
                SectionLabel(text: "Automations")
                pushNotificationsCard
                smartPlugCard
                autoKeepAwakeAppsCard
                chargingRulesCard
                webhooksCard
            }

            if matches("sound cues audio glass tink pop hero submarine funk") {
                SectionLabel(text: "Sound Cues")
                soundCuesCard
            }

            if matches("electricity cost kwh currency rate trip budget reserve") {
                SectionLabel(text: "Energy & Trip Budget")
                energySettingsCard
            }

            if settings.modCliAndShellCache && matches("integrations cli json sketchybar raycast stream deck shell prompt starship fish zsh tmux cache") {
                SectionLabel(text: "Integrations & CLI")
                shellPromptCacheCard
                integrationsCard
            }

            if matches("overview layout reorder hide cards power budget last sleep unplug keep awake") {
                SectionLabel(text: "Overview Layout")
                overviewLayoutCard
            }

            if matches("general workspace simple pro modules capacity unit time estimate clock haptics hotkey cli sparkle update backup diagnostics launch login ssd reset clear maintenance") {
            SectionLabel(text: "General")
            workspaceModeCard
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
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Privacy Demo Mode (⌘⇧D)")
                                .font(.system(size: 11.5))
                            Text("Masks nearby Mac, device, charger & IP names")
                                .font(.system(size: 9.5))
                                .foregroundStyle(.tertiary)
                        }
                        Spacer()
                        Toggle("", isOn: $settings.demoModeEnabled)
                            .toggleStyle(.switch)
                            .labelsHidden()
                            .controlSize(.mini)
                    }

                    HStack {
                        Text("Welcome Guide")
                            .font(.system(size: 11.5))
                        Spacer()
                        Button {
                            Haptics.alignment()
                            uiState.showOnboardingRequested = true
                        } label: {
                            Text("Replay Guide")
                                .font(.system(size: 9.5, weight: .semibold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3.5)
                                .background(Color.primary.opacity(0.08), in: Capsule())
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }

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
                        DiagnosticsExporter.copyAnonymizedMarkdown(
                            snapshot: monitor.latestSnapshot,
                            settings: settings,
                            nvmeReadable: false
                        )
                        uiState.diagnosticsStatusMessage = "Copied!"
                    } label: {
                        Text("Copy Anonymized Diagnostics")
                            .font(.system(size: 9.5, weight: .semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.primary.opacity(0.08), in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .help("Copy privacy-stripped Markdown block for GitHub bug reports")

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

    private var workspaceModeCard: some View {
        VoltCard(cornerRadius: 14, padding: 12) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Workspace Mode")
                        .font(.system(size: 11.5, weight: .semibold))
                    Spacer()
                    Picker("", selection: Binding(
                        get: { settings.interfaceMode },
                        set: { settings.applyWorkspacePreset($0) }
                    )) {
                        ForEach(InterfaceMode.allCases) { m in
                            Text(m.title).tag(m)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 136)
                }

                Button {
                    Haptics.alignment()
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                        uiState.modulesExpanded.toggle()
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: uiState.modulesExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(.secondary)
                        Text("Modules")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if uiState.modulesExpanded {
                    VStack(spacing: 5) {
                        moduleToggle("SSD Health (NVMe SMART)", isOn: $settings.modSsdSmart)
                        moduleToggle("USB-PD Rails & Stress Test", isOn: $settings.modPdoRails)
                        moduleToggle("Sleep Blocker Inspector", isOn: $settings.modSleepBlockers)
                        moduleToggle("Connected USB Power", isOn: $settings.modUsbPower)
                        moduleToggle("Fans, Thermals & CPU Ceiling", isOn: $settings.modFansThermals)
                        moduleToggle("60s A/B Power Benchmark", isOn: $settings.modAbBenchmark)
                        moduleToggle("Automation Rules & Push", isOn: $settings.modRulesEngine)
                        moduleToggle("Local Companion Server", isOn: $settings.modCompanionServer)
                        moduleToggle("CLI & Shell Prompt Cache", isOn: $settings.modCliAndShellCache)
                    }
                }
            }
        }
    }

    private func moduleToggle(_ title: String, isOn: Binding<Bool>) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 10.5))
                .foregroundStyle(.primary)
            Spacer()
            Toggle("", isOn: isOn)
                .toggleStyle(.switch)
                .labelsHidden()
                .controlSize(.mini)
        }
    }

    private var iCloudSyncCard: some View {
        VoltCard(cornerRadius: 14, padding: 12) {
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text("iCloud Settings Sync")
                        .font(.system(size: 11.5, weight: .semibold))
                    Spacer()
                    Toggle("", isOn: $settings.iCloudSyncEnabled)
                        .toggleStyle(.switch)
                        .labelsHidden()
                        .controlSize(.mini)
                        .disabled(!cloudSync.isEntitlementAvailable)
                }
                if !cloudSync.isEntitlementAvailable {
                    Text("Requires signed Apple Development build with iCloud Key-Value entitlement — use Config Preset Export/Import meanwhile.")
                        .font(.system(size: 9))
                        .foregroundStyle(.tertiary)
                }
            }
        }
    }

    private var shellPromptCacheCard: some View {
        let snippets: [(String, String, String)] = [
            ("Starship", "starship", "command = \"cat ~/Library/Caches/VoltBar/prompt.txt 2>/dev/null\""),
            ("Oh-My-Zsh", "zsh", "RPROMPT='$(cat ~/Library/Caches/VoltBar/prompt.txt 2>/dev/null)'"),
            ("Fish", "fish", "cat ~/Library/Caches/VoltBar/prompt.txt 2>/dev/null"),
            ("tmux", "tmux", "set -g status-right '#(cat ~/Library/Caches/VoltBar/prompt.txt 2>/dev/null)'")
        ]
        return VoltCard(cornerRadius: 14, padding: 12) {
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Shell Prompt Cache")
                            .font(.system(size: 11.5, weight: .semibold))
                        Text("Atomic 0600 write to ~/Library/Caches/VoltBar/")
                            .font(.system(size: 9))
                            .foregroundStyle(.tertiary)
                    }
                    Spacer()
                    Toggle("", isOn: $settings.shellCacheEnabled)
                        .toggleStyle(.switch)
                        .labelsHidden()
                        .controlSize(.mini)
                }
                if settings.shellCacheEnabled {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 5) {
                        ForEach(snippets, id: \.1) { title, key, code in
                            Button {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(code, forType: .string)
                                uiState.copiedShellSnippet = key
                            } label: {
                                Text(uiState.copiedShellSnippet == key ? "Copied \(title)" : title)
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 4)
                                    .background(Color.primary.opacity(0.07), in: Capsule())
                                    .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    private var menuBarWidthBadge: some View {
        let w = Int(uiState.menuBarMeasuredWidthPt.rounded())
        let text: String
        let color: Color
        if w <= 0 {
            return AnyView(EmptyView())
        } else if w <= 55 {
            text = "\(w) pt · Notch-Safe"
            color = .green
        } else if w <= 95 {
            text = "\(w) pt · Medium"
            color = VoltPalette.onHoldAmber
        } else {
            text = "\(w) pt · Wide"
            color = VoltPalette.coralRed
        }
        return AnyView(
            Text(text)
                .font(.system(size: 9, weight: .semibold, design: .rounded))
                .foregroundStyle(color)
                .monospacedDigit()
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(color.opacity(0.14), in: Capsule())
                .help(w > 95 ? "Wide readout may hide behind a 14\" MacBook notch" : "Measured width of your live menu bar item")
        )
    }

    private var companionDashboardCard: some View {
        VoltCard(cornerRadius: 14, padding: 12) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Local Companion Dashboard")
                            .font(.system(size: 11.5, weight: .semibold))
                        Text("Read-only iPhone Safari dashboard on LAN")
                            .font(.system(size: 9.5))
                            .foregroundStyle(.tertiary)
                    }
                    Spacer()
                    Toggle("", isOn: $settings.companionServerEnabled)
                        .toggleStyle(.switch)
                        .labelsHidden()
                        .controlSize(.mini)
                }

                if settings.companionServerEnabled {
                    HStack(spacing: 8) {
                        Text("Port")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                        TextField("8472", value: $settings.companionServerPort, format: .number)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 66)
                            .font(.system(size: 10))
                        Spacer()
                        Toggle("4-digit PIN", isOn: $settings.companionServerPinEnabled)
                            .toggleStyle(.switch)
                            .font(.system(size: 10))
                            .controlSize(.mini)
                    }

                    if settings.companionServerPinEnabled {
                        HStack {
                            Text("PIN: \(settings.companionServerPin)")
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                            Spacer()
                            Button {
                                settings.companionServerPin = String(format: "%04d", Int.random(in: 1000...9999))
                            } label: {
                                Text("Regenerate")
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Color.primary.opacity(0.08), in: Capsule())
                                    .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    HStack(alignment: .center, spacing: 10) {
                        if let qr = companionServer.qrCodeImage() {
                            Image(nsImage: qr)
                                .interpolation(.none)
                                .resizable()
                                .frame(width: 68, height: 68)
                                .padding(4)
                                .background(Color.white, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text(companionServer.ipURLString)
                                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                .lineLimit(1)
                            Text(companionServer.hostnameURLString)
                                .font(.system(size: 9.5, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            Button {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(companionServer.ipURLString, forType: .string)
                            } label: {
                                Text("Copy URL")
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Color.primary.opacity(0.08), in: Capsule())
                                    .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    HStack {
                        Text("Auto-pause on battery (15m idle)")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Toggle("", isOn: $settings.companionAutoPauseOnBattery)
                            .toggleStyle(.switch)
                            .labelsHidden()
                            .controlSize(.mini)
                    }
                    if companionServer.isAutoPaused {
                        Text("Paused to save battery — resumes on AC.")
                            .font(.system(size: 9))
                            .foregroundStyle(VoltPalette.onHoldAmber)
                    }
                    if let err = companionServer.lastError {
                        Text(err)
                            .font(.system(size: 9.5))
                            .foregroundStyle(.orange)
                    }
                }
            }
        }
    }

    private var pushNotificationsCard: some View {
        VoltCard(cornerRadius: 14, padding: 12) {
            VStack(alignment: .leading, spacing: 8) {
                Text("iPhone Push Presets")
                    .font(.system(size: 11.5, weight: .semibold))

                Picker("Provider", selection: $settings.pushPreset) {
                    ForEach(PushProviderPreset.allCases) { p in
                        Text(p.title).tag(p)
                    }
                }
                .font(.system(size: 10.5))

                if settings.pushPreset == .ntfy || settings.pushPreset == .discord {
                    TextField(settings.pushPreset == .ntfy ? "ntfy topic or https://ntfy.sh/topic" : "Discord Webhook URL", text: $settings.pushEndpointOrTopic)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 9.5))
                } else {
                    TextField(settings.pushPreset == .telegram ? "Bot Token" : "App Token", text: $settings.pushToken)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 9.5))
                    TextField(settings.pushPreset == .telegram ? "Chat ID" : "User Key", text: $settings.pushChatOrUserID)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 9.5))
                }

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 4) {
                    ForEach(PushEventKey.allCases) { ev in
                        let on = settings.pushEnabledEvents.contains(ev.rawValue)
                        Toggle(ev.title, isOn: Binding(
                            get: { on },
                            set: { val in
                                if val && !settings.pushEnabledEvents.contains(ev.rawValue) {
                                    settings.pushEnabledEvents.append(ev.rawValue)
                                } else if !val {
                                    settings.pushEnabledEvents.removeAll { $0 == ev.rawValue }
                                }
                            }
                        ))
                        .toggleStyle(.checkbox)
                        .font(.system(size: 9.5))
                    }
                }

                HStack {
                    Button {
                        Haptics.alignment()
                        uiState.pushTestStatus = "Sending…"
                        webhooks.sendPush(
                            preset: settings.pushPreset,
                            endpointOrTopic: settings.pushEndpointOrTopic,
                            token: settings.pushToken,
                            chatOrUserID: settings.pushChatOrUserID,
                            title: "VoltBar Test",
                            message: "Push notifications are connected (\(monitor.snapshot.percent)%)."
                        ) { msg in
                            uiState.pushTestStatus = msg
                        }
                    } label: {
                        Text("Send Test Notification")
                            .font(.system(size: 9.5, weight: .semibold))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(Color.primary.opacity(0.08), in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)

                    Spacer()
                    if let st = uiState.pushTestStatus {
                        Text(st)
                            .font(.system(size: 9))
                            .foregroundStyle(st.hasPrefix("OK") ? .green : .secondary)
                            .lineLimit(1)
                    }
                }
            }
        }
    }

    private var smartPlugCard: some View {
        VoltCard(cornerRadius: 14, padding: 12) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Smart Plug Charge Limiter")
                            .font(.system(size: 11.5, weight: .semibold))
                        Text("Auto-off at \(settings.smartPlugHighPercent)% · Auto-on at \(settings.smartPlugLowPercent)%")
                            .font(.system(size: 9.5))
                            .foregroundStyle(.tertiary)
                    }
                    Spacer()
                    Toggle("", isOn: $settings.smartPlugEnabled)
                        .toggleStyle(.switch)
                        .labelsHidden()
                        .controlSize(.mini)
                }

                if settings.smartPlugEnabled {
                    HStack(spacing: 5) {
                        ForEach(SmartPlugPreset.allCases) { preset in
                            Button {
                                Haptics.alignment()
                                settings.smartPlugActionType = preset.actionType
                                if settings.smartPlugOffTarget.isEmpty { settings.smartPlugOffTarget = preset.offPlaceholder }
                                if settings.smartPlugOnTarget.isEmpty { settings.smartPlugOnTarget = preset.onPlaceholder }
                            } label: {
                                Text(preset.title)
                                    .font(.system(size: 9, weight: .semibold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 3.5)
                                    .background(Color.primary.opacity(0.07), in: Capsule())
                                    .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    HStack(spacing: 8) {
                        Stepper("Off \(settings.smartPlugHighPercent)%", value: $settings.smartPlugHighPercent, in: 50...100, step: 5)
                            .font(.system(size: 9.5))
                            .monospacedDigit()
                        Stepper("On \(settings.smartPlugLowPercent)%", value: $settings.smartPlugLowPercent, in: 10...70, step: 5)
                            .font(.system(size: 9.5))
                            .monospacedDigit()
                    }

                    Picker("Action", selection: $settings.smartPlugActionType) {
                        ForEach(SmartPlugActionType.allCases) { t in
                            Text(t.title).tag(t)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()

                    TextField("Off URL or Shortcut name", text: $settings.smartPlugOffTarget)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 9.5))
                    TextField("On URL or Shortcut name", text: $settings.smartPlugOnTarget)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 9.5))

                    HStack(spacing: 6) {
                        Button {
                            Haptics.alignment()
                            automationEngine.fireSmartPlug(turnOn: false)
                        } label: {
                            Text("Test Off")
                                .font(.system(size: 9.5, weight: .semibold))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 3.5)
                                .background(Color.primary.opacity(0.08), in: Capsule())
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)

                        Button {
                            Haptics.alignment()
                            automationEngine.fireSmartPlug(turnOn: true)
                        } label: {
                            Text("Test On")
                                .font(.system(size: 9.5, weight: .semibold))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 3.5)
                                .background(Color.primary.opacity(0.08), in: Capsule())
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)

                        Spacer()
                        if let st = automationEngine.smartPlugLastStatus {
                            Text(st)
                                .font(.system(size: 9))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                }
            }
        }
    }

    private var autoKeepAwakeAppsCard: some View {
        VoltCard(cornerRadius: 14, padding: 12) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Auto Keep Awake Apps")
                            .font(.system(size: 11.5, weight: .semibold))
                        Text("Zero-polling NSWorkspace launch/exit observers")
                            .font(.system(size: 9.5))
                            .foregroundStyle(.tertiary)
                    }
                    Spacer()
                    Button {
                        Haptics.alignment()
                        automationEngine.pickApplicationToWatch()
                    } label: {
                        Text("Add App…")
                            .font(.system(size: 9.5, weight: .semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3.5)
                            .background(Color.primary.opacity(0.08), in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }

                HStack {
                    Text("Mode")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Picker("", selection: $settings.autoKeepAwakeMode) {
                        Text("Mac").tag(AwakeMode.mac)
                        Text("Display").tag(AwakeMode.display)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 120)
                }

                HStack {
                    Text("Battery Floor (\(settings.autoKeepAwakeMinBattery)%)")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                    Spacer()
                    Slider(value: Binding(
                        get: { Double(settings.autoKeepAwakeMinBattery) },
                        set: { settings.autoKeepAwakeMinBattery = Int($0.rounded()) }
                    ), in: 5...50, step: 5)
                    .frame(width: 120)
                }

                if settings.autoKeepAwakeBundleIDs.isEmpty {
                    Text("No watched apps added yet.")
                        .font(.system(size: 9.5))
                        .foregroundStyle(.tertiary)
                } else {
                    ForEach(settings.autoKeepAwakeBundleIDs, id: \.self) { bid in
                        let item = AutomationEngine.resolveAppItem(bundleID: bid)
                        HStack(spacing: 7) {
                            if let icon = item.icon {
                                Image(nsImage: icon).resizable().frame(width: 16, height: 16)
                            }
                            Text(item.name)
                                .font(.system(size: 10.5, weight: .medium))
                                .lineLimit(1)
                            Spacer()
                            Button {
                                settings.autoKeepAwakeBundleIDs.removeAll { $0 == bid }
                                automationEngine.refreshRunningWatchedApps()
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 9.5))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 20, height: 20)
                                    .contentShape(Circle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    private var chargingRulesCard: some View {
        VoltCard(cornerRadius: 14, padding: 12) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Charging Rules")
                            .font(.system(size: 11.5, weight: .semibold))
                        Text("Edge-triggered rules with hysteresis")
                            .font(.system(size: 9.5))
                            .foregroundStyle(.tertiary)
                    }
                    Spacer()
                    Button {
                        Haptics.alignment()
                        settings.automationRules.append(AutomationRule())
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.system(size: 14))
                            .foregroundStyle(Color.accentColor)
                            .frame(width: 24, height: 24)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .help("Add Charging Rule")
                }

                if settings.automationRules.isEmpty {
                    Text("Tip: Pair a rule with an Apple Shortcut \"Set Low Power Mode\" for zero-root power switching.")
                        .font(.system(size: 9.5))
                        .foregroundStyle(.tertiary)
                } else {
                    ForEach(settings.automationRules.indices, id: \.self) { idx in
                        let rule = settings.automationRules[idx]
                        Divider().opacity(0.35)
                        VStack(alignment: .leading, spacing: 5) {
                            HStack(spacing: 6) {
                                Toggle("", isOn: Binding(
                                    get: { settings.automationRules[idx].enabled },
                                    set: { settings.automationRules[idx].enabled = $0 }
                                ))
                                .toggleStyle(.switch)
                                .labelsHidden()
                                .controlSize(.mini)

                                Picker("", selection: Binding(
                                    get: { settings.automationRules[idx].trigger },
                                    set: { settings.automationRules[idx].trigger = $0 }
                                )) {
                                    ForEach(AutomationTrigger.allCases) { t in
                                        Text(t.title).tag(t)
                                    }
                                }
                                .labelsHidden()

                                Button {
                                    settings.automationRules.remove(at: idx)
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.system(size: 9.5))
                                        .foregroundStyle(.secondary)
                                        .frame(width: 20, height: 20)
                                        .contentShape(Circle())
                                }
                                .buttonStyle(.plain)
                            }

                            if rule.trigger.needsThreshold {
                                Stepper(
                                    rule.trigger == .tempAbove ? "Threshold: \(Int(rule.threshold))°C" : "Threshold: \(Int(rule.threshold))%",
                                    value: Binding(
                                        get: { settings.automationRules[idx].threshold },
                                        set: { settings.automationRules[idx].threshold = $0 }
                                    ),
                                    in: 5...99,
                                    step: rule.trigger == .tempAbove ? 1 : 5
                                )
                                .font(.system(size: 9.5))
                                .monospacedDigit()
                            }

                            Picker("Action", selection: Binding(
                                get: { settings.automationRules[idx].actionType },
                                set: { settings.automationRules[idx].actionType = $0 }
                            )) {
                                ForEach(AutomationActionType.allCases) { a in
                                    Text(a.title).tag(a)
                                }
                            }
                            .font(.system(size: 9.5))

                            if rule.actionType != .keepAwake {
                                TextField("Shortcut name, URL, sound, or notice", text: Binding(
                                    get: { settings.automationRules[idx].actionPayload },
                                    set: { settings.automationRules[idx].actionPayload = $0 }
                                ))
                                .textFieldStyle(.roundedBorder)
                                .font(.system(size: 9.5))
                            }

                            if let ts = rule.lastTriggeredAt {
                                Text("Last fired: \(ts.formatted(.dateTime.month(.abbreviated).day().hour().minute()))")
                                    .font(.system(size: 8.5))
                                    .foregroundStyle(.tertiary)
                            }
                        }
                    }
                }
            }
        }
    }

    private var soundCuesCard: some View {
        VoltCard(cornerRadius: 14, padding: 12) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Custom Sound Cues")
                        .font(.system(size: 11.5, weight: .semibold))
                    Spacer()
                    Toggle("", isOn: $settings.soundCuesEnabled)
                        .toggleStyle(.switch)
                        .labelsHidden()
                        .controlSize(.mini)
                }
                if settings.soundCuesEnabled {
                    soundCueRow("Plug-In", selection: $settings.soundCuePlugIn)
                    soundCueRow("Unplug Target", selection: $settings.soundCueUnplugTarget)
                    soundCueRow("Critical Battery", selection: $settings.soundCueCritical)
                    soundCueRow("Rule Triggered", selection: $settings.soundCueRuleTriggered)
                }
            }
        }
    }

    private func soundCueRow(_ label: String, selection: Binding<SoundCueOption>) -> some View {
        HStack(spacing: 6) {
            Text(label)
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
            Spacer()
            Picker("", selection: selection) {
                ForEach(SoundCueOption.allCases) { opt in
                    Text(opt.title).tag(opt)
                }
            }
            .labelsHidden()
            .frame(width: 96)
            Button {
                SoundCuePlayer.playPreview(selection.wrappedValue)
            } label: {
                Image(systemName: "speaker.wave.2")
                    .font(.system(size: 10))
                    .frame(width: 22, height: 22)
                    .background(Color.primary.opacity(0.06), in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help("Preview sound")
        }
    }

    private var energySettingsCard: some View {
        VoltCard(cornerRadius: 14, padding: 12) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Text("Currency")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    TextField("$", text: $settings.energyCurrency)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 48)
                        .font(.system(size: 10.5))
                    Spacer()
                    Text("Rate / kWh")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    TextField("0.15", value: $settings.energyRatePerKWh, format: .number)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 60)
                        .font(.system(size: 10.5))
                }
                Divider().opacity(0.35)
                HStack {
                    Text("Trip Budget Reserve Floor (\(settings.tripBudgetReservePercent)%)")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                    Spacer()
                    Stepper("", value: $settings.tripBudgetReservePercent, in: 0...30, step: 5)
                        .labelsHidden()
                }
            }
        }
    }

    private var integrationsCard: some View {
        let snippets: [(String, String, String)] = [
            ("SketchyBar", "sketchybar", "voltbar status --json | jq -r '\"\\(.chargePercent)% \\(.systemWatts)W\"'"),
            ("Raycast", "raycast", "#!/bin/bash\n# @raycast.title VoltBar Status\nvoltbar status --json"),
            ("Stream Deck", "streamdeck", "voltbar status --json | jq -r '.batteryWatts'")
        ]
        return VoltCard(cornerRadius: 14, padding: 12) {
            VStack(alignment: .leading, spacing: 7) {
                Text("Copyable snippets powered by `voltbar status --json`:")
                    .font(.system(size: 9.5))
                    .foregroundStyle(.secondary)
                ForEach(snippets, id: \.1) { title, key, code in
                    HStack {
                        Text(title)
                            .font(.system(size: 10.5, weight: .semibold))
                        Spacer()
                        Button {
                            Haptics.alignment()
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(code, forType: .string)
                            uiState.copiedIntegrationSnippet = key
                            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                                if uiState.copiedIntegrationSnippet == key {
                                    uiState.copiedIntegrationSnippet = nil
                                }
                            }
                        } label: {
                            let copied = uiState.copiedIntegrationSnippet == key
                            Text(copied ? "Copied" : "Copy Snippet")
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(copied ? Color.green : Color.primary)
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
        let ver = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "2.4.0"
        let build = (Bundle.main.infoDictionary?["CFBundleVersion"] as? String) ?? "17"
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
