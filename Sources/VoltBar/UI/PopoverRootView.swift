import AppKit
import SwiftUI

struct PopoverRootView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var uiState: UIState
    @EnvironmentObject private var accessibility: AccessibilityMonitor
    @EnvironmentObject private var monitor: BatteryMonitor
    @EnvironmentObject private var peripherals: PeripheralMonitor
    @EnvironmentObject private var hardwareContext: HardwareContextMonitor
    @EnvironmentObject private var sleepBlockers: SleepBlockerInspector
    @EnvironmentObject private var nvmeReader: NVMeSMARTReader
    @EnvironmentObject private var processEnergy: ProcessEnergyMonitor
    @EnvironmentObject private var localSync: LocalSyncManager
    @EnvironmentObject private var keepAwake: KeepAwakeManager
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Namespace private var tabNamespace
    @Namespace private var headerNamespace

    var onRefresh: () -> Void
    var onClose: () -> Void
    var onTogglePin: () -> Void

    private var accent: Color {
        VoltPalette.batteryAccent(for: monitor.snapshot, colorScheme: colorScheme)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
                .padding(.horizontal, 14)
                .padding(.top, 12)
                .padding(.bottom, 8)

            tabBar
                .padding(.horizontal, 12)
                .padding(.bottom, 10)

            Divider()
                .opacity(settings.liquidGlassEnabled ? 0.25 : 0.6)

            ScrollViewReader { scrollProxy in
                ScrollView(.vertical, showsIndicators: false) {
                    Group {
                        switch settings.selectedTab {
                        case .overview:
                            OverviewTab()
                        case .history:
                            HistoryTab()
                        case .devices:
                            DevicesTab()
                        case .power:
                            PowerTab()
                        case .settings:
                            SettingsTab()
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, 12)
                    .padding(.bottom, 20)
                }
                .modifier(BottomScrollFadeMask(fadeHeight: 14))
                .onChange(of: uiState.scrollToBatteryWear) { _, shouldScroll in
                    guard shouldScroll, settings.selectedTab == .power else { return }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                        if reduceMotion {
                            scrollProxy.scrollTo("batteryWearSection", anchor: .top)
                        } else {
                            withAnimation(.snappy(duration: 0.28)) {
                                scrollProxy.scrollTo("batteryWearSection", anchor: .top)
                            }
                        }
                        uiState.scrollToBatteryWear = false
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider()
                .opacity(settings.liquidGlassEnabled ? 0.25 : 0.6)

            footer
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
        }
        .frame(width: 356, height: 532)
        .background(PanelShellBackground(accentTint: accent))
        .preferredColorScheme(settings.appearanceMode.colorScheme)
        .onChange(of: settings.selectedTab) { _, newTab in
            if newTab == .devices {
                peripherals.start()
                localSync.startBrowsing()
            } else {
                peripherals.stop()
                localSync.stopBrowsing()
            }
            if newTab == .power {
                if settings.modUsbPower {
                    hardwareContext.refresh()
                }
                if settings.modSleepBlockers {
                    sleepBlockers.refresh()
                }
                if settings.showSsdHealth && settings.modSsdSmart {
                    nvmeReader.refreshIfNeeded(force: false)
                }
                if uiState.popoverVisible {
                    processEnergy.start()
                }
            } else {
                processEnergy.stop()
            }
        }
    }

    private var header: some View {
        HStack(spacing: 7) {
            HStack(spacing: 6) {
                Image(systemName: "bolt.fill")
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 24, height: 24)
                    .background(accent.gradient, in: RoundedRectangle(cornerRadius: 7, style: .continuous))

                Text("VoltBar")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
            }
            .frame(height: 26, alignment: .center)

            Spacer(minLength: 4)

            if #available(macOS 26.0, *) {
                GlassEffectContainer(spacing: 8) {
                    headerChromeButtons
                }
            } else {
                headerChromeButtons
            }
        }
        .frame(height: 26)
    }

    @ViewBuilder
    private var headerChromeButtons: some View {
        let useGlass = settings.liquidGlassEnabled && !accessibility.reduceTransparency

        HStack(spacing: 6) {
            if keepAwake.mode != .off {
                let countdown = keepAwake.remainingCompactText ?? "∞"
                let badge = HStack(spacing: 3) {
                    Image(systemName: keepAwake.mode.systemImage)
                        .font(.system(size: 9.5, weight: .semibold))
                    Text("\(keepAwake.mode.title) · \(countdown)")
                        .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                }
                .foregroundStyle(.orange)
                .frame(minWidth: 58, minHeight: 26, maxHeight: 26, alignment: .center)
                .padding(.horizontal, 8)

                if #available(macOS 26.0, *) {
                    badge
                        .background(Color.orange.opacity(0.14), in: Capsule())
                        .glassEffect(useGlass ? .regular.interactive() : .identity, in: .capsule)
                        .glassEffectID("hdr.awake", in: headerNamespace)
                } else {
                    badge
                        .background(Color.orange.opacity(0.16), in: Capsule())
                }
            }

            // Quick Liquid Glass toggle pill
            Button {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.78)) {
                    settings.liquidGlassEnabled.toggle()
                }
            } label: {
                let hovered = uiState.hoveredControl == "hdr.glass"
                let inner = HStack(spacing: 4) {
                    Image(systemName: settings.liquidGlassEnabled ? "sparkles" : "square.fill")
                        .font(.system(size: 12, weight: .medium))
                    Text(settings.liquidGlassEnabled ? "Glass" : "Solid")
                        .font(.system(size: 10.5, weight: .semibold))
                }
                .foregroundStyle(settings.liquidGlassEnabled ? Color.accentColor : Color.secondary)
                .frame(minWidth: 56, minHeight: 26, maxHeight: 26, alignment: .center)
                .padding(.horizontal, 8)
                .background(
                    settings.liquidGlassEnabled
                        ? Color.accentColor.opacity(hovered ? 0.22 : 0.14)
                        : (colorScheme == .dark ? Color.white.opacity(hovered ? 0.14 : 0.08) : Color.black.opacity(hovered ? 0.10 : 0.06)),
                    in: Capsule()
                )
                .contentShape(Capsule())

                if #available(macOS 26.0, *) {
                    inner
                        .glassEffect(useGlass ? .regular.interactive() : .identity, in: .capsule)
                        .glassEffectID("hdr.glass", in: headerNamespace)
                } else {
                    inner
                }
            }
            .buttonStyle(.plain)
            .onHover { uiState.hoveredControl = $0 ? "hdr.glass" : (uiState.hoveredControl == "hdr.glass" ? nil : uiState.hoveredControl) }
            .help(settings.liquidGlassEnabled ? "Switch to Solid Theme" : "Switch to Liquid Glass Theme")
            .accessibilityLabel("Theme Style")
            .accessibilityValue(settings.liquidGlassEnabled ? "Liquid Glass" : "Solid")

            Button(action: onTogglePin) {
                let hovered = uiState.hoveredControl == "hdr.pin"
                let inner = Image(systemName: uiState.isPinned ? "pin.fill" : "pin")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(uiState.isPinned ? Color.accentColor : (hovered ? Color.primary : Color.secondary))
                    .frame(width: 26, height: 26)
                    .background(
                        uiState.isPinned
                            ? VoltPalette.selectedChipFill(colorScheme: colorScheme)
                            : (colorScheme == .dark ? Color.white.opacity(hovered ? 0.14 : 0.07) : Color.black.opacity(hovered ? 0.10 : 0.05)),
                        in: Circle()
                    )
                    .overlay {
                        if uiState.isPinned {
                            Circle().strokeBorder(VoltPalette.selectedChipStroke(), lineWidth: 1)
                        }
                    }
                    .contentShape(Circle())

                if #available(macOS 26.0, *) {
                    inner
                        .glassEffect(useGlass ? .regular.interactive() : .identity, in: .circle)
                        .glassEffectID("hdr.pin", in: headerNamespace)
                } else {
                    inner
                }
            }
            .buttonStyle(.plain)
            .onHover { uiState.hoveredControl = $0 ? "hdr.pin" : (uiState.hoveredControl == "hdr.pin" ? nil : uiState.hoveredControl) }
            .help(uiState.isPinned ? "Unpin and re-dock window (⌘P)" : "Pin window floating on screen (⌘P)")
            .accessibilityLabel(uiState.isPinned ? "Unpin Window" : "Pin Window")

            Button(action: onRefresh) {
                let hovered = uiState.hoveredControl == "hdr.refresh"
                let inner = Image(systemName: "arrow.clockwise")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(hovered ? Color.primary : Color.secondary)
                    .frame(width: 26, height: 26)
                    .background(
                        colorScheme == .dark ? Color.white.opacity(hovered ? 0.14 : 0.07) : Color.black.opacity(hovered ? 0.10 : 0.05),
                        in: Circle()
                    )
                    .contentShape(Circle())

                if #available(macOS 26.0, *) {
                    inner
                        .glassEffect(useGlass ? .regular.interactive() : .identity, in: .circle)
                        .glassEffectID("hdr.refresh", in: headerNamespace)
                } else {
                    inner
                }
            }
            .buttonStyle(.plain)
            .onHover { uiState.hoveredControl = $0 ? "hdr.refresh" : (uiState.hoveredControl == "hdr.refresh" ? nil : uiState.hoveredControl) }
            .help("Refresh Telemetry (⌘R)")
            .accessibilityLabel("Refresh Telemetry")
        }
    }

    private var tabBar: some View {
        HStack(spacing: 2) {
            ForEach(AppTab.allCases) { tab in
                let isSelected = settings.selectedTab == tab
                let isHovered = uiState.hoveredTab == tab
                Button {
                    guard settings.selectedTab != tab else { return }
                    Haptics.alignment()
                    if reduceMotion {
                        settings.selectedTab = tab
                    } else {
                        withAnimation(.snappy(duration: 0.24, extraBounce: 0.04)) {
                            settings.selectedTab = tab
                        }
                    }
                } label: {
                    VStack(spacing: 2) {
                        Image(systemName: tab.systemImage)
                            .font(.system(size: 11.5, weight: isSelected ? .semibold : .regular))
                        Text(tab.title)
                            .font(.system(size: 9.5, weight: isSelected ? .semibold : .medium))
                    }
                    .foregroundStyle(isSelected || isHovered ? Color.primary : VoltPalette.secondaryCaption(colorScheme: colorScheme))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.vertical, 5)
                    .background {
                        if isSelected {
                            let fillColor: Color = settings.liquidGlassEnabled
                                ? (colorScheme == .dark ? Color.white.opacity(0.16) : Color.white.opacity(0.68))
                                : (colorScheme == .dark ? Color.white.opacity(0.13) : Color.white)
                            let shadowColor = Color.black.opacity(colorScheme == .dark ? 0.22 : 0.08)
                            let shape = RoundedRectangle(cornerRadius: VoltBarMetrics.innerRadius, style: .continuous)
                            if reduceMotion || accessibility.reduceMotion {
                                shape.fill(fillColor)
                                    .shadow(color: shadowColor, radius: 3, y: 1)
                            } else {
                                shape.fill(fillColor)
                                    .shadow(color: shadowColor, radius: 3, y: 1)
                                    .matchedGeometryEffect(id: "activeTab", in: tabNamespace)
                            }
                        } else if isHovered {
                            RoundedRectangle(cornerRadius: VoltBarMetrics.innerRadius, style: .continuous)
                                .fill(colorScheme == .dark ? Color.white.opacity(0.07) : Color.black.opacity(0.05))
                        }
                    }
                    .contentShape(RoundedRectangle(cornerRadius: VoltBarMetrics.innerRadius, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.title)
                .onHover { hovering in
                    if hovering {
                        uiState.hoveredTab = tab
                    } else if uiState.hoveredTab == tab {
                        uiState.hoveredTab = nil
                    }
                }
            }
        }
        .frame(height: 42)
        .padding(VoltBarMetrics.tabBarInset)
        .background(
            RoundedRectangle(cornerRadius: VoltBarMetrics.cardRadius, style: .continuous)
                .fill(colorScheme == .dark ? Color.white.opacity(0.06) : Color.black.opacity(0.055))
        )
    }

    private var footer: some View {
        HStack {
            HStack(spacing: 5) {
                Circle()
                    .fill(monitor.snapshot.isPluggedIn ? Color.green : Color.secondary.opacity(0.6))
                    .frame(width: 6, height: 6)
                Text(footerStatusText)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                if settings.demoModeEnabled {
                    Text("DEMO")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(.orange)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(Color.orange.opacity(0.16), in: Capsule())
                }
            }

            Spacer()

            Button {
                NSApplication.shared.terminate(nil)
            } label: {
                let hovered = uiState.hoveredControl == "ftr.quit"
                Text("Quit")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(hovered ? Color.primary : Color.secondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(
                        colorScheme == .dark ? Color.white.opacity(hovered ? 0.14 : 0.07) : Color.black.opacity(hovered ? 0.10 : 0.05),
                        in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
            .buttonStyle(.plain)
            .onHover { uiState.hoveredControl = $0 ? "ftr.quit" : (uiState.hoveredControl == "ftr.quit" ? nil : uiState.hoveredControl) }
        }
    }

    private var footerStatusText: String {
        let s = monitor.snapshot
        if s.isPluggedIn {
            let phaseText = s.chargePhase?.rawValue ?? s.statusLabel
            if let adapter = s.adapter, adapter.watts > 0 {
                return "\(adapter.watts)W Adapter · \(phaseText)"
            }
            return "AC Power · \(phaseText)"
        }
        let source = s.smcAvailable ? "AppleSMC" : "IORegistry"
        if let sysW = s.smcSystemPowerW, sysW >= 0.15 {
            return String(format: "%@ · %.1fW System", source, sysW)
        }
        let cadence = settings.menuBarMode.requiresFastPolling ? "3s" : (s.isLowPowerMode ? "45s" : "30s")
        return "\(source) · \(cadence)"
    }
}
