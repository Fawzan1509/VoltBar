import AppKit
import ServiceManagement
import SwiftUI

struct SettingsTab: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var monitor: BatteryMonitor
    @EnvironmentObject private var uiState: UIState
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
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
                                    menuBarMode: settings.menuBarMode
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
                        Slider(value: Binding(
                            get: { Double(settings.lowBatteryThreshold) },
                            set: { settings.lowBatteryThreshold = Int($0.rounded()) }
                        ), in: 10...40, step: 5)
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
                        Slider(value: $settings.heatThresholdC, in: 35...50, step: 1)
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
                        Slider(value: Binding(
                            get: { Double(settings.lowTimeThresholdMinutes) },
                            set: { settings.lowTimeThresholdMinutes = Int($0.rounded()) }
                        ), in: 10...45, step: 5)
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
                        Slider(value: Binding(
                            get: { Double(settings.peripheralLowBatteryThreshold) },
                            set: { settings.peripheralLowBatteryThreshold = Int($0.rounded()) }
                        ), in: 10...30, step: 5)
                    }

                    Divider().opacity(0.4)
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Floating HUD Alerts")
                                .font(.system(size: 11.5))
                            Text("Show Glass alert pill below menu bar")
                                .font(.system(size: 9.5))
                                .foregroundStyle(.tertiary)
                        }
                        Spacer()
                        Toggle("", isOn: $settings.floatingHudAlertsEnabled)
                            .toggleStyle(.switch)
                            .labelsHidden()
                            .controlSize(.mini)
                    }
                }
            }

            SectionLabel(text: "Overview Layout")
            overviewLayoutCard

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
                            Text("Global Shortcut (⌥⌘V)")
                                .font(.system(size: 11.5))
                            Text("Toggle popover from anywhere")
                                .font(.system(size: 9.5))
                                .foregroundStyle(.tertiary)
                        }
                        Spacer()
                        Toggle("", isOn: $settings.globalShortcutEnabled)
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

                    Divider().opacity(0.4)
                    cliInstallRow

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
                        Text(note)
                            .font(.system(size: 10))
                            .foregroundStyle(.orange)
                    }
                }
            }

            Text("VoltBar uses public Apple frameworks and read-only SMC telemetry—no root helper, sudoers rules, or private frameworks.")
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
                .padding(.horizontal, 4)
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
        let localVersion = UpdateChecker.currentVersion()
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Updates (v\(localVersion))")
                        .font(.system(size: 11.5))
                    updateStatusCaption
                }
                Spacer()
                Button {
                    guard uiState.updateCheckState != .checking else { return }
                    Haptics.alignment()
                    uiState.updateCheckState = .checking
                    UpdateChecker.checkNow { state in
                        uiState.updateCheckState = state
                    }
                } label: {
                    let hovered = uiState.hoveredControl == "set.update"
                    Group {
                        if uiState.updateCheckState == .checking {
                            ProgressView().controlSize(.mini)
                        } else {
                            Text("Check for Updates")
                                .font(.system(size: 9.5, weight: .semibold))
                        }
                    }
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.primary.opacity(hovered ? 0.14 : 0.08), in: Capsule())
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .onHover { uiState.hoveredControl = $0 ? "set.update" : (uiState.hoveredControl == "set.update" ? nil : uiState.hoveredControl) }
            }

            if case .available(_, let url) = uiState.updateCheckState {
                Button {
                    NSWorkspace.shared.open(url)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.down.circle.fill")
                            .font(.system(size: 10))
                        Text("Download Release")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundStyle(Color.accentColor)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(VoltPalette.selectedChipFill(colorScheme: colorScheme), in: Capsule())
                    .overlay(Capsule().strokeBorder(VoltPalette.selectedChipStroke(), lineWidth: 1))
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder
    private var updateStatusCaption: some View {
        switch uiState.updateCheckState {
        case .idle:
            Text("Manual check only — zero background requests")
                .font(.system(size: 9.5))
                .foregroundStyle(.tertiary)
        case .checking:
            Text("Checking GitHub releases…")
                .font(.system(size: 9.5))
                .foregroundStyle(.secondary)
        case .upToDate(let v):
            Text("You're up to date (v\(v))")
                .font(.system(size: 9.5))
                .foregroundStyle(.green)
        case .available(let v, _):
            Text("\(v) available")
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(Color.accentColor)
        case .error(let msg):
            Text(msg)
                .font(.system(size: 9.5))
                .foregroundStyle(.orange)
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

    private var glassAvailabilityNote: String {
        if #available(macOS 26.0, *) {
            return "Native NSGlassEffectView active"
        }
        return "Vibrancy material fallback (macOS < 26)"
    }
}
