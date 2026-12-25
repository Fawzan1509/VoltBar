import AppKit
import SwiftUI

struct PopoverRootView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var uiState: UIState
    @EnvironmentObject private var monitor: BatteryMonitor
    @EnvironmentObject private var peripherals: PeripheralMonitor
    @EnvironmentObject private var keepAwake: KeepAwakeManager
    @Environment(\.colorScheme) private var colorScheme

    @Namespace private var tabNamespace

    var onRefresh: () -> Void
    var onClose: () -> Void

    private var accent: Color {
        VoltPalette.batteryAccent(for: monitor.snapshot)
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
                .padding(.vertical, 12)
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
            } else {
                peripherals.stop()
            }
        }
    }

    private var header: some View {
        HStack(spacing: 7) {
            HStack(spacing: 6) {
                Image(systemName: "bolt.fill")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 22, height: 22)
                    .background(accent.gradient, in: RoundedRectangle(cornerRadius: 6, style: .continuous))

                Text("VoltBar")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
            }

            if keepAwake.mode != .off {
                let countdown = keepAwake.remainingCompactText ?? "∞"
                HStack(spacing: 3) {
                    Image(systemName: keepAwake.mode.systemImage)
                        .font(.system(size: 9.5, weight: .semibold))
                    Text("\(keepAwake.mode.title) · \(countdown)")
                        .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                }
                .foregroundStyle(.orange)
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(Color.orange.opacity(0.16), in: Capsule())
            }

            Spacer(minLength: 4)

            // Quick Liquid Glass toggle pill
            Button {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.78)) {
                    settings.liquidGlassEnabled.toggle()
                }
            } label: {
                let hovered = uiState.hoveredControl == "hdr.glass"
                HStack(spacing: 4) {
                    Image(systemName: settings.liquidGlassEnabled ? "sparkles" : "square.fill")
                        .font(.system(size: 10.5, weight: .semibold))
                    Text(settings.liquidGlassEnabled ? "Glass" : "Solid")
                        .font(.system(size: 10.5, weight: .semibold))
                }
                .foregroundStyle(settings.liquidGlassEnabled ? Color.accentColor : Color.secondary)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(
                    settings.liquidGlassEnabled
                        ? Color.accentColor.opacity(hovered ? 0.22 : 0.14)
                        : (colorScheme == .dark ? Color.white.opacity(hovered ? 0.14 : 0.08) : Color.black.opacity(hovered ? 0.10 : 0.06)),
                    in: Capsule()
                )
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .onHover { uiState.hoveredControl = $0 ? "hdr.glass" : (uiState.hoveredControl == "hdr.glass" ? nil : uiState.hoveredControl) }
            .help("Toggle Liquid Glass theme")

            Button(action: onRefresh) {
                let hovered = uiState.hoveredControl == "hdr.refresh"
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(hovered ? Color.primary : Color.secondary)
                    .frame(width: 26, height: 26)
                    .background(
                        colorScheme == .dark ? Color.white.opacity(hovered ? 0.14 : 0.07) : Color.black.opacity(hovered ? 0.10 : 0.05),
                        in: Circle()
                    )
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .onHover { uiState.hoveredControl = $0 ? "hdr.refresh" : (uiState.hoveredControl == "hdr.refresh" ? nil : uiState.hoveredControl) }
            .help("Refresh readings")
        }
    }

    private var tabBar: some View {
        HStack(spacing: 2) {
            ForEach(AppTab.allCases) { tab in
                let isSelected = settings.selectedTab == tab
                let isHovered = uiState.hoveredTab == tab
                Button {
                    withAnimation(.spring(response: 0.26, dampingFraction: 0.84)) {
                        settings.selectedTab = tab
                    }
                } label: {
                    VStack(spacing: 2) {
                        Image(systemName: tab.systemImage)
                            .font(.system(size: 11.5, weight: isSelected ? .semibold : .regular))
                        Text(tab.title)
                            .font(.system(size: 9.5, weight: isSelected ? .semibold : .medium))
                    }
                    .foregroundStyle(isSelected || isHovered ? Color.primary : Color.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.vertical, 5)
                    .background {
                        if isSelected {
                            let fillColor: Color = settings.liquidGlassEnabled
                                ? (colorScheme == .dark ? Color.white.opacity(0.16) : Color.white.opacity(0.68))
                                : (colorScheme == .dark ? Color.white.opacity(0.13) : Color.white)
                            let shadowColor = Color.black.opacity(colorScheme == .dark ? 0.22 : 0.08)
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(fillColor)
                                .shadow(color: shadowColor, radius: 3, y: 1)
                                .matchedGeometryEffect(id: "activeTab", in: tabNamespace)
                        } else if isHovered {
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(colorScheme == .dark ? Color.white.opacity(0.07) : Color.black.opacity(0.05))
                        }
                    }
                    .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                }
                .buttonStyle(.plain)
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
        .padding(3)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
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
        if let adapter = s.adapter, s.isPluggedIn, adapter.watts > 0 {
            return "\(adapter.watts)W adapter"
        }
        if let est = s.effectiveTimeEstimateText(mode: settings.timeEstimateMode) {
            if settings.showClockTimeEstimate, let clk = s.projectedClockLabel(mode: settings.timeEstimateMode) {
                return "\(est) · \(clk)"
            }
            return est
        }
        return s.statusLabel
    }
}
