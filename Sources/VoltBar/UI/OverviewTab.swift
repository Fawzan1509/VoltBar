import ServiceManagement
import SwiftUI
import VoltBarCore

struct OverviewTab: View {
    @EnvironmentObject private var monitor: BatteryMonitor
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var uiState: UIState
    @EnvironmentObject private var accessibility: AccessibilityMonitor
    @EnvironmentObject private var sleepTracker: SleepDrainTracker
    @EnvironmentObject private var history: HistoryStore
    @EnvironmentObject private var spikeExplainer: SpikeExplainer
    @EnvironmentObject private var keepAwake: KeepAwakeManager
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Namespace private var budgetNamespace
    @Namespace private var awakeNamespace
    @Namespace private var durationNamespace
    @Namespace private var unplugNamespace

    private var snap: BatterySnapshot { monitor.snapshot }
    private var accent: Color { VoltPalette.batteryAccent(for: snap, colorScheme: colorScheme) }
    private var captionColor: Color { VoltPalette.secondaryCaption(colorScheme: colorScheme, increaseContrast: accessibility.increaseContrast) }
    private var chipAnimation: Animation? {
        (reduceMotion || accessibility.reduceMotion) ? nil : .snappy(duration: 0.24, extraBounce: 0.04)
    }

    var body: some View {
        VStack(spacing: 12) {
            if !settings.hasCompletedWelcome {
                welcomeStrip
            }
            heroCard
            if let spike = spikeExplainer.activeExplanation {
                spikeBanner(spike)
            }
            if snap.isPluggedIn && snap.isCharging && snap.percent < 100 {
                leaveByCard
            }
            if let forecast = weekdayPatternForecast {
                HStack(spacing: 5) {
                    Image(systemName: "calendar.day.timeline.left")
                        .font(.system(size: 9.5))
                        .foregroundStyle(.secondary)
                    Text(forecast)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(captionColor)
                        .monospacedDigit()
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 4)
            }
            if (!snap.isPluggedIn || snap.isHybridDrain) && !spikeExplainer.displayBadges.isEmpty {
                displayImpactRow
            }
            metricsGrid
            ForEach(settings.visibleOrderedOverviewCards) { card in
                overviewLowerCard(card)
            }
        }
    }

    private var welcomeStrip: some View {
        VoltCard(cornerRadius: VoltBarMetrics.cardRadius, padding: 11, tint: .accentColor) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label("Welcome to VoltBar", systemImage: "sparkles")
                        .font(.system(size: 12, weight: .semibold))
                    Spacer()
                    Button {
                        Haptics.alignment()
                        settings.hasCompletedWelcome = true
                    } label: {
                        Text("Done")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(Color.accentColor)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 3.5)
                            .background(VoltPalette.selectedChipFill(colorScheme: colorScheme), in: Capsule())
                            .overlay(Capsule().strokeBorder(VoltPalette.selectedChipStroke(), lineWidth: 1))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Dismiss welcome card")
                }

                HStack {
                    Text("Launch at Login")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Toggle("", isOn: Binding(
                        get: { settings.launchAtLogin },
                        set: { enabled in
                            do {
                                if enabled { try SMAppService.mainApp.register() }
                                else { try SMAppService.mainApp.unregister() }
                                settings.launchAtLogin = enabled
                            } catch {
                                settings.loginStatusNote = "Move VoltBar.app to /Applications to enable."
                            }
                        }
                    ))
                    .toggleStyle(.switch)
                    .labelsHidden()
                    .controlSize(.mini)
                }

                HStack {
                    Text("Smart Alerts")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Toggle("", isOn: Binding(
                        get: { settings.unplugReminderEnabled && settings.lowBatteryAlertEnabled && settings.heatAlertEnabled },
                        set: { on in
                            settings.unplugReminderEnabled = on
                            settings.lowBatteryAlertEnabled = on
                            settings.heatAlertEnabled = on
                        }
                    ))
                    .toggleStyle(.switch)
                    .labelsHidden()
                    .controlSize(.mini)
                }

                HStack(spacing: 4) {
                    ForEach(MenuBarIconStyle.allCases) { style in
                        let sel = settings.menuBarIconStyle == style
                        Button {
                            Haptics.alignment()
                            settings.menuBarIconStyle = style
                        } label: {
                            Text(style.title)
                                .font(.system(size: 9.5, weight: sel ? .semibold : .medium))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 4)
                                .foregroundStyle(sel ? Color.accentColor : Color.primary)
                                .background(
                                    sel ? VoltPalette.selectedChipFill(colorScheme: colorScheme) : Color.primary.opacity(0.06),
                                    in: RoundedRectangle(cornerRadius: VoltBarRadius.inner, style: .continuous)
                                )
                                .overlay {
                                    if sel {
                                        RoundedRectangle(cornerRadius: VoltBarRadius.inner, style: .continuous)
                                            .strokeBorder(VoltPalette.selectedChipStroke(), lineWidth: 1)
                                    }
                                }
                                .contentShape(RoundedRectangle(cornerRadius: VoltBarRadius.inner, style: .continuous))
                        }
                        .buttonStyle(VoltBarTactileButtonStyle(shape: RoundedRectangle(cornerRadius: VoltBarRadius.inner, style: .continuous)))
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func overviewLowerCard(_ card: OverviewCardID) -> some View {
        switch card {
        case .powerBudget:
            if !snap.isPluggedIn && snap.hasBattery {
                powerBudgetCard
            }
        case .lastSleep:
            if let lastSleep = sleepTracker.lastSession {
                lastSleepCard(lastSleep)
            }
        case .unplugReminder:
            unplugTargetCard
        case .keepAwake:
            keepAwakeCard
        }
    }

    private var leaveByCard: some View {
        let proj = snap.leaveByProjection(minutes: uiState.leaveByMinutes)
        return VoltCard(cornerRadius: VoltBarMetrics.cardRadius, padding: 10) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Label("Leave By", systemImage: "figure.walk.departure")
                        .font(.system(size: 11.5, weight: .semibold))
                    Spacer()
                    if let proj {
                        Text("By \(proj.targetClock) → ~\(proj.targetPercent)%")
                            .font(.system(size: 10.5, weight: .bold, design: .rounded))
                            .foregroundStyle(proj.targetPercent >= 80 ? Color.green : Color.primary)
                            .monospacedDigit()
                    }
                }
                HStack(spacing: 5) {
                    ForEach([15, 30, 45, 60], id: \.self) { m in
                        let sel = uiState.leaveByMinutes == m
                        Button {
                            Haptics.alignment()
                            uiState.leaveByMinutes = m
                        } label: {
                            Text(m == 60 ? "1h" : "\(m)m")
                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 4)
                                .foregroundStyle(sel ? Color.accentColor : Color.primary)
                                .background(sel ? VoltPalette.selectedChipFill(colorScheme: colorScheme) : Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: VoltBarRadius.inner, style: .continuous))
                                .contentShape(RoundedRectangle(cornerRadius: VoltBarRadius.inner, style: .continuous))
                        }
                        .buttonStyle(VoltBarTactileButtonStyle(shape: RoundedRectangle(cornerRadius: VoltBarRadius.inner, style: .continuous)))
                    }
                }
                if let proj, proj.needsFasterCharger {
                    Text("Swap to a 65W+ charger to reach 80% in time.")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(VoltPalette.onHoldAmber)
                }
            }
        }
    }

    private var weekdayPatternForecast: String? {
        guard !snap.isPluggedIn, snap.hasBattery, snap.currentChargemAh > 0 else { return nil }
        let cal = Calendar.current
        let today = cal.component(.weekday, from: Date())
        let unpluggedSamples = history.samples.filter { !$0.isPluggedIn && abs($0.powerW) >= 0.5 && cal.component(.weekday, from: $0.timestamp) == today }
        let uniqueDays = Set(unpluggedSamples.map { cal.startOfDay(for: $0.timestamp) })
        guard uniqueDays.count >= 3, unpluggedSamples.count >= 12 else { return nil }
        let avgDraw = unpluggedSamples.map { abs($0.powerW) }.reduce(0, +) / Double(unpluggedSamples.count)
        guard avgDraw >= 1.5 else { return nil }
        let curWh = Double(snap.currentChargemAh) * snap.effectiveVoltageV / 1000.0
        let maxWh = max(10.0, Double(max(1, snap.rawMaxCapacitymAh > 0 ? snap.rawMaxCapacitymAh : snap.designCapacitymAh)) * snap.effectiveVoltageV / 1000.0)
        let targetWh = maxWh * 0.20
        guard curWh > targetWh + 2.0 else { return nil }
        let hrsTo20 = (curWh - targetWh) / avgDraw
        guard hrsTo20 >= 0.3 && hrsTo20 <= 24.0 else { return nil }
        let targetTime = Date().addingTimeInterval(hrsTo20 * 3600.0).formatted(.dateTime.hour().minute())
        let weekdayName = Date().formatted(.dateTime.weekday(.wide))
        return "Typical \(weekdayName) pattern: ~20% by \(targetTime)"
    }

    private func spikeBanner(_ spike: SpikeExplanation) -> some View {
        HStack(spacing: 7) {
            Image(systemName: "flame.fill")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(.orange)
            Text(spike.label)
                .font(.system(size: 10.5, weight: .medium))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 4)
            Button {
                spikeExplainer.dismissCurrent()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .help("Dismiss spike explanation")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color.orange.opacity(colorScheme == .dark ? 0.16 : 0.11), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.orange.opacity(0.32), lineWidth: 0.75))
    }

    private var displayImpactRow: some View {
        HStack(spacing: 5) {
            ForEach(spikeExplainer.displayBadges) { badge in
                HStack(spacing: 3.5) {
                    Image(systemName: badge.systemImage)
                        .font(.system(size: 8.5, weight: .semibold))
                    Text(badge.label)
                        .font(.system(size: 9.5, weight: .semibold))
                        .lineLimit(1)
                }
                .foregroundStyle(badge.isWarning ? VoltPalette.onHoldAmber : Color.secondary)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background((badge.isWarning ? VoltPalette.onHoldAmber : Color.primary).opacity(badge.isWarning ? 0.14 : 0.06), in: Capsule())
                .help(badge.tooltip)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 2)
    }

    private var heroCard: some View {
        VoltCard(cornerRadius: 16, padding: 14, tint: accent, interactive: true) {
            HStack(spacing: 16) {
                ZStack {
                    Circle()
                        .stroke(accent.opacity(0.18), lineWidth: 9)
                    Circle()
                        .trim(from: 0, to: snap.hasBattery ? CGFloat(max(0, min(100, snap.percent))) / 100.0 : 1.0)
                        .stroke(
                            AngularGradient(
                                colors: [accent.opacity(0.68), accent, accent.opacity(0.88)],
                                center: .center
                            ),
                            style: StrokeStyle(lineWidth: 9, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .animation(uiState.popoverVisible && !reduceMotion ? .easeOut(duration: 0.45) : nil, value: snap.percent)

                    VStack(spacing: 1) {
                        if snap.isCharging && snap.batteryPowerW > 0.15 {
                            Image(systemName: "bolt.fill")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(accent)
                        } else if snap.isOnHold {
                            Image(systemName: "pause.fill")
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundStyle(accent)
                        }
                        Text(snap.hasBattery ? "\(snap.percent)" : "AC")
                            .font(.system(size: 26, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .contentTransition((uiState.popoverVisible && !reduceMotion && !accessibility.reduceMotion) ? .numericText() : .identity)
                            .animation((reduceMotion || accessibility.reduceMotion) ? nil : .snappy(duration: 0.22), value: snap.percent)
                        if snap.hasBattery {
                            Text("%")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(captionColor)
                        }
                    }
                }
                .frame(width: 84, height: 84)

                VStack(alignment: .leading, spacing: 5) {
                    Text(snap.statusLabel)
                        .font(.system(size: 16, weight: .semibold, design: .rounded))

                    if let est = snap.effectiveTimeEstimateText(mode: settings.timeEstimateMode) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(est)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(captionColor)
                                .monospacedDigit()
                                .contentTransition((uiState.popoverVisible && !reduceMotion && !accessibility.reduceMotion) ? .numericText() : .identity)
                            if settings.showClockTimeEstimate,
                               let clk = snap.projectedClockLabel(mode: settings.timeEstimateMode) {
                                Text(clk)
                                    .font(.system(size: 10.5, weight: .medium))
                                    .foregroundStyle(captionColor.opacity(0.88))
                                    .monospacedDigit()
                            }
                        }
                    } else if snap.isPluggedIn && snap.isFullyCharged {
                        Text("Running on adapter")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(captionColor)
                    } else if snap.holdReason == .chargeLimit {
                        Button {
                            if let url = URL(string: "x-apple.systempreferences:com.apple.Battery-Settings.extension") {
                                NSWorkspace.shared.open(url)
                            }
                        } label: {
                            HStack(spacing: 3) {
                                Text("Battery Settings…")
                                    .font(.system(size: 10.5, weight: .medium))
                                Image(systemName: "arrow.up.forward")
                                    .font(.system(size: 8.5, weight: .semibold))
                            }
                            .foregroundStyle(Color.accentColor)
                            .padding(.vertical, 1)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help("Open macOS Battery Settings")
                        .accessibilityLabel("Open macOS Battery Settings")
                    }

                    HStack(spacing: 5) {
                        heroWattagePill
                        if let phase = snap.chargePhase, phase != .deficit {
                            phasePill(phase)
                        } else if snap.isPowerDeficit {
                            pillStat(icon: "exclamationmark.triangle.fill", text: "Power Deficit", color: .orange)
                        } else if snap.isLowPowerMode {
                            pillStat(icon: "leaf.fill", text: "Low Power", color: .orange)
                        }
                    }
                    .padding(.top, 2)
                }
                Spacer(minLength: 0)
            }
        }
    }

    private var heroWattagePill: some View {
        let battW = snap.batteryPowerW
        let displayW: Double = {
            if !snap.isPluggedIn {
                return battW < -0.15 ? battW : -(snap.smcSystemPowerW ?? 0.0)
            }
            return abs(battW) >= 0.15 ? battW : (snap.smcSystemPowerW ?? 0.0)
        }()
        let text: String = {
            if abs(displayW) < 0.15 { return "0.0 W" }
            if !snap.isPluggedIn { return String(format: "−%.1f W", abs(displayW)) }
            if battW > 0.15 { return String(format: "+%.1f W", battW) }
            if battW < -0.15 { return String(format: "−%.1f W", abs(battW)) }
            return String(format: "%.1f W", displayW)
        }()
        let color: Color = {
            if snap.isCharging && battW > 0.15 { return .green }
            if snap.isPluggedIn && battW < -0.15 { return .orange }
            if snap.isOnHold { return VoltPalette.onHoldAmber }
            return .secondary
        }()
        let hovered = uiState.hoveredControl == "hero.watts"

        return Button {
            Haptics.alignment()
            uiState.historyMetric = .power
            if let anim = chipAnimation {
                withAnimation(anim) { settings.selectedTab = .history }
            } else {
                settings.selectedTab = .history
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: snap.isCharging && battW > 0.15 ? "bolt.fill" : "waveform.path.ecg")
                    .font(.system(size: 9.5, weight: .semibold))
                Text(text)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition((uiState.popoverVisible && !reduceMotion && !accessibility.reduceMotion) ? .numericText() : .identity)
                    .animation((reduceMotion || accessibility.reduceMotion) ? nil : .snappy(duration: 0.22), value: text)
            }
            .foregroundStyle(color)
            .frame(minWidth: 62, alignment: .center)
            .padding(.horizontal, 7)
            .padding(.vertical, 3.5)
            .background(color.opacity(hovered ? 0.24 : 0.14), in: Capsule())
            .overlay {
                if hovered {
                    Capsule().strokeBorder(color.opacity(0.45), lineWidth: 0.75)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { uiState.hoveredControl = $0 ? "hero.watts" : (uiState.hoveredControl == "hero.watts" ? nil : uiState.hoveredControl) }
        .help("View Power (W) history")
        .contextMenu {
            Button("Copy Value") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(text, forType: .string)
            }
            Button("Copy Label & Value") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString("Battery Power: \(text)", forType: .string)
            }
        }
    }

    private func phasePill(_ phase: ChargePhase) -> some View {
        let color: Color = {
            switch phase {
            case .fastCharge: return .green
            case .charging: return .green
            case .tapering: return VoltPalette.fullTeal
            case .trickle: return .secondary
            case .onHold: return VoltPalette.onHoldAmber
            case .full: return VoltPalette.fullTeal
            case .deficit: return .orange
            }
        }()
        let icon: String = {
            switch phase {
            case .fastCharge: return "bolt.fill"
            case .charging: return "bolt"
            case .tapering: return "chart.line.downtrend.xyaxis"
            case .trickle: return "drop.fill"
            case .onHold: return "pause.fill"
            case .full: return "checkmark.circle.fill"
            case .deficit: return "exclamationmark.triangle.fill"
            }
        }()
        return pillStat(icon: icon, text: phase.rawValue, color: color)
    }

    private func pillStat(icon: String, text: String, color: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 9.0, weight: .semibold))
            Text(text)
                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
        }
        .foregroundStyle(color)
        .padding(.horizontal, 7)
        .padding(.vertical, 3.5)
        .background(color.opacity(0.14), in: Capsule())
    }

    private var metricsGrid: some View {
        let voltage = snap.effectiveVoltageV > 5.0 ? snap.effectiveVoltageV : 11.4
        let capacityValue: String = {
            guard snap.currentChargemAh > 0 else { return "—" }
            if settings.capacityUnit == .wh {
                return String(format: "%.1f", (Double(snap.currentChargemAh) * voltage) / 1000.0)
            }
            return snap.currentChargemAh.formatted()
        }()
        let capacityDetail: String = {
            guard snap.rawMaxCapacitymAh > 0 else { return settings.capacityUnit.title }
            if settings.capacityUnit == .wh {
                let maxWh = (Double(snap.rawMaxCapacitymAh) * voltage) / 1000.0
                return String(format: "of %.1f Wh", maxWh)
            }
            return "of \(snap.rawMaxCapacitymAh.formatted()) mAh"
        }()

        return LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            clickableMetricTile(
                id: "tile.health",
                title: "Health",
                icon: "heart.fill",
                iconColor: snap.headlineHealthPercent.map(VoltPalette.healthColor) ?? .secondary,
                value: snap.headlineHealthPercent.map { "\($0)%" } ?? "—",
                detail: snap.appleHealthPercent != nil ? "macOS reported" : "Raw estimate",
                helpText: "Open Battery Wear in Power"
            ) {
                Haptics.alignment()
                if let anim = chipAnimation {
                    withAnimation(anim) { settings.selectedTab = .power }
                } else {
                    settings.selectedTab = .power
                }
                uiState.scrollToBatteryWear = true
            }

            clickableMetricTile(
                id: "tile.cycles",
                title: "Cycles",
                icon: "arrow.triangle.2.circlepath",
                iconColor: .blue,
                value: snap.cycleCount.formatted(),
                detail: "of \(snap.designCycleCount.formatted()) rated",
                helpText: "Open Battery Wear in Power"
            ) {
                Haptics.alignment()
                if let anim = chipAnimation {
                    withAnimation(anim) { settings.selectedTab = .power }
                } else {
                    settings.selectedTab = .power
                }
                uiState.scrollToBatteryWear = true
            }

            clickableMetricTile(
                id: "tile.temp",
                title: "Temperature",
                icon: "thermometer.medium",
                iconColor: snap.effectiveTemperatureC.map(VoltPalette.temperatureColor) ?? VoltPalette.coolCyan,
                value: snap.effectiveTemperatureC.map { settings.tempUnit.format($0) } ?? "—",
                detail: snap.smcTemperatureC != nil ? "SMC thermistors" : "Battery gauge",
                helpText: "View Temperature history"
            ) {
                Haptics.alignment()
                uiState.historyMetric = .temp
                if let anim = chipAnimation {
                    withAnimation(anim) { settings.selectedTab = .history }
                } else {
                    settings.selectedTab = .history
                }
            }

            clickableMetricTile(
                id: "tile.capacity",
                title: "Capacity",
                icon: "battery.75percent",
                iconColor: .teal,
                value: capacityValue,
                detail: capacityDetail,
                helpText: "Click to toggle mAh / Wh"
            ) {
                Haptics.alignment()
                settings.capacityUnit = settings.capacityUnit.toggled
            }
        }
    }

    private func clickableMetricTile(
        id: String,
        title: String,
        icon: String,
        iconColor: Color,
        value: String,
        detail: String,
        helpText: String,
        action: @escaping () -> Void
    ) -> some View {
        let hovered = uiState.hoveredControl == id
        return Button(action: action) {
            VoltCard(cornerRadius: 13, padding: 11) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 5) {
                        Image(systemName: icon)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(iconColor)
                        Text(title)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(captionColor)
                        Spacer(minLength: 0)
                        if hovered {
                            Image(systemName: id == "tile.capacity" ? "arrow.left.arrow.right" : "chevron.right")
                                .font(.system(size: 8.5, weight: .semibold))
                                .foregroundStyle(captionColor.opacity(0.75))
                        }
                    }
                    Text(value)
                        .font(.system(size: 19, weight: .semibold, design: .rounded))
                        .foregroundStyle(.primary)
                        .monospacedDigit()
                        .contentTransition((uiState.popoverVisible && !reduceMotion && !accessibility.reduceMotion) ? .numericText() : .identity)
                    Text(detail)
                        .font(.system(size: 10))
                        .foregroundStyle(captionColor.opacity(0.9))
                        .monospacedDigit()
                }
            }
            .overlay {
                if hovered {
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .strokeBorder(Color.white.opacity(colorScheme == .dark ? 0.25 : 0.65), lineWidth: 1)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { uiState.hoveredControl = $0 ? id : (uiState.hoveredControl == id ? nil : uiState.hoveredControl) }
        .help(helpText)
        .accessibilityLabel(title)
        .accessibilityValue("\(value), \(detail)")
        .contextMenu {
            Button("Copy Value") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(value, forType: .string)
            }
            Button("Copy Label & Value") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString("\(title): \(value) (\(detail))", forType: .string)
            }
        }
    }

    private var powerBudgetCard: some View {
        let remainingWh = (Double(snap.currentChargemAh) * snap.effectiveVoltageV) / 1000.0
        let targetW = uiState.powerBudgetHours > 0 ? remainingWh / Double(uiState.powerBudgetHours) : 0
        let currentDrawW = snap.powerBudgetCurrentDrawW
        let isMeasuring = currentDrawW < 0.2
        let onTrack = !isMeasuring && currentDrawW <= targetW
        let badgeText = isMeasuring ? "Measuring…" : (onTrack ? "On Track" : "Over Budget")
        let badgeColor: Color = isMeasuring ? .secondary : (onTrack ? .green : VoltPalette.onHoldAmber)

        return VoltCard(cornerRadius: 13, padding: 11) {
            VStack(alignment: .leading, spacing: 8) {
                Button {
                    Haptics.alignment()
                    withAnimation(reduceMotion ? nil : .spring(response: 0.25, dampingFraction: 0.85)) {
                        uiState.powerBudgetExpanded.toggle()
                    }
                } label: {
                    let hovered = uiState.hoveredControl == "budget.toggle"
                    HStack(spacing: 6) {
                        Image(systemName: uiState.powerBudgetExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(captionColor)
                            .frame(width: 12)
                        Label("Power Budget", systemImage: "gauge.with.dots.needle.33percent")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.primary)
                        Spacer()
                        Text(badgeText)
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(badgeColor)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2.5)
                            .background(badgeColor.opacity(0.14), in: Capsule())
                    }
                    .padding(.vertical, 2)
                    .background(hovered ? Color.primary.opacity(0.04) : Color.clear, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .buttonStyle(.plain)
                .onHover { uiState.hoveredControl = $0 ? "budget.toggle" : (uiState.hoveredControl == "budget.toggle" ? nil : uiState.hoveredControl) }

                if uiState.powerBudgetExpanded {
                    HStack(spacing: 6) {
                        ForEach([2, 4, 6, 8], id: \.self) { hrs in
                            let selected = uiState.powerBudgetHours == hrs
                            let key = "budget.\(hrs)"
                            let hovered = uiState.hoveredControl == key
                            Button {
                                guard uiState.powerBudgetHours != hrs else { return }
                                Haptics.alignment()
                                if let anim = chipAnimation {
                                    withAnimation(anim) { uiState.powerBudgetHours = hrs }
                                } else {
                                    uiState.powerBudgetHours = hrs
                                }
                            } label: {
                                Text("\(hrs)h")
                                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                                    .monospacedDigit()
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 5)
                                    .foregroundStyle(selected ? Color.accentColor : Color.primary)
                                    .background {
                                        if selected {
                                            let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
                                            if reduceMotion {
                                                shape.fill(VoltPalette.selectedChipFill(colorScheme: colorScheme))
                                                    .overlay(shape.strokeBorder(VoltPalette.selectedChipStroke(), lineWidth: 1))
                                            } else {
                                                shape.fill(VoltPalette.selectedChipFill(colorScheme: colorScheme))
                                                    .overlay(shape.strokeBorder(VoltPalette.selectedChipStroke(), lineWidth: 1))
                                                    .matchedGeometryEffect(id: "budgetChip", in: budgetNamespace)
                                            }
                                        } else {
                                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                                .fill(Color.primary.opacity(hovered ? 0.12 : 0.06))
                                        }
                                    }
                                    .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .onHover { uiState.hoveredControl = $0 ? key : (uiState.hoveredControl == key ? nil : uiState.hoveredControl) }
                        }
                    }

                    Text(
                        isMeasuring
                            ? String(format: "Target ≤ %.1fW · Measuring draw (%.1f Wh left)", targetW, remainingWh)
                            : String(format: "Target ≤ %.1fW · Now %.1fW (%.1f Wh left)", targetW, currentDrawW, remainingWh)
                    )
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(captionColor)
                    .monospacedDigit()
                    .padding(.top, 1)

                    if remainingWh > 1.0 {
                        Divider().opacity(0.3)
                        let baseW = max(5.0, min(45.0, currentDrawW >= 1.0 ? currentDrawW : 12.0))
                        let simW = uiState.whatIfCustomized ? uiState.whatIfWatts : baseW
                        let curMins = Int(((remainingWh / baseW) * 60.0).rounded())
                        let simMins = Int(((remainingWh / max(1.0, simW)) * 60.0).rounded())
                        let diffMins = simMins - curMins
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("What-If Draw: \(Int(simW.rounded())) W")
                                    .font(.system(size: 10, weight: .semibold))
                                    .monospacedDigit()
                                Spacer()
                                if uiState.whatIfCustomized {
                                    Button {
                                        Haptics.alignment()
                                        uiState.whatIfCustomized = false
                                    } label: {
                                        Text("Reset")
                                            .font(.system(size: 9, weight: .semibold))
                                            .foregroundStyle(Color.accentColor)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(Color.accentColor.opacity(0.14), in: Capsule())
                                            .contentShape(Capsule())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            Slider(
                                value: Binding(
                                    get: { simW },
                                    set: { val in
                                        let snapped = val.rounded()
                                        if snapped != uiState.whatIfWatts {
                                            Haptics.throttledAlignment(minInterval: 0.08)
                                        }
                                        uiState.whatIfWatts = snapped
                                        uiState.whatIfCustomized = true
                                    }
                                ),
                                in: 5...45,
                                step: 1
                            )
                            let curStr = String(format: "%dh %02dm", curMins / 60, curMins % 60)
                            let simStr = String(format: "%dh %02dm", simMins / 60, simMins % 60)
                            let deltaStr = diffMins == 0 ? "" : String(format: " (%@%dh %02dm)", diffMins > 0 ? "+" : "−", abs(diffMins) / 60, abs(diffMins) % 60)
                            Text("Now \(Int(baseW.rounded()))W → \(curStr) · At \(Int(simW.rounded()))W → \(simStr)\(deltaStr)")
                                .font(.system(size: 9.5, weight: .medium))
                                .foregroundStyle(diffMins > 0 ? Color.green : captionColor)
                                .monospacedDigit()
                        }
                    }
                }
            }
        }
    }

    private func lastSleepCard(_ session: SleepSession) -> some View {
        let isHigh = session.percentLost >= settings.sleepDrainThreshold
        let hasReasons = (session.wakeReasons?.isEmpty == false)
        return VoltCard(cornerRadius: 13, padding: 11) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 10) {
                    Image(systemName: "bed.double.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(isHigh ? .orange : .indigo)
                        .frame(width: 22)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Last Sleep · \(session.formattedDuration)")
                            .font(.system(size: 11.5, weight: .semibold))
                        Text(String(format: "−%@ mAh · %.1f%%/hr", session.mAhLost.formatted(), session.drainRatePerHour))
                            .font(.system(size: 10))
                            .foregroundStyle(captionColor)
                            .monospacedDigit()
                    }
                    Spacer()
                    Text("−\(session.percentLost)%")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(isHigh ? .orange : .primary)
                }

                if let summary = session.wakeSummaryText {
                    Button {
                        guard hasReasons else { return }
                        Haptics.alignment()
                        withAnimation(reduceMotion ? nil : .spring(response: 0.25, dampingFraction: 0.85)) {
                            uiState.sleepReasonsExpanded.toggle()
                        }
                    } label: {
                        let hovered = uiState.hoveredControl == "sleep.reasons"
                        HStack(spacing: 5) {
                            if hasReasons {
                                Image(systemName: uiState.sleepReasonsExpanded ? "chevron.down" : "chevron.right")
                                    .font(.system(size: 8.5, weight: .semibold))
                                    .foregroundStyle(captionColor)
                                    .frame(width: 10)
                            }
                            Text(summary)
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(captionColor)
                                .lineLimit(1)
                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, 2)
                        .padding(.horizontal, 4)
                        .background(hovered && hasReasons ? Color.primary.opacity(0.05) : Color.clear, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .onHover { uiState.hoveredControl = $0 ? "sleep.reasons" : (uiState.hoveredControl == "sleep.reasons" ? nil : uiState.hoveredControl) }

                    if uiState.sleepReasonsExpanded, let reasons = session.wakeReasons {
                        VStack(alignment: .leading, spacing: 3) {
                            ForEach(reasons, id: \.self) { r in
                                HStack(spacing: 5) {
                                    Circle()
                                        .fill(Color.indigo.opacity(0.7))
                                        .frame(width: 4, height: 4)
                                    Text(r)
                                        .font(.system(size: 9.5))
                                        .foregroundStyle(captionColor)
                                }
                                .padding(.leading, 18)
                            }
                        }
                    }
                }
            }
        }
    }

    private var unplugTargetCard: some View {
        VoltCard(cornerRadius: 13, padding: 11) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label("Unplug Reminder", systemImage: "bell.badge.fill")
                        .font(.system(size: 12, weight: .semibold))
                    Spacer()
                    Toggle("", isOn: $settings.unplugReminderEnabled)
                        .toggleStyle(.switch)
                        .labelsHidden()
                        .controlSize(.mini)
                }

                if settings.unplugReminderEnabled {
                    HStack(spacing: 6) {
                        ForEach([75, 80, 85, 90, 95], id: \.self) { level in
                            let selected = settings.unplugTargetPercent == level
                            let key = "unplug.\(level)"
                            let hovered = uiState.hoveredControl == key
                            Button {
                                guard settings.unplugTargetPercent != level else { return }
                                Haptics.alignment()
                                if let anim = chipAnimation {
                                    withAnimation(anim) { settings.unplugTargetPercent = level }
                                } else {
                                    settings.unplugTargetPercent = level
                                }
                            } label: {
                                Text("\(level)%")
                                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                                    .monospacedDigit()
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 6)
                                    .foregroundStyle(selected ? Color.accentColor : Color.primary)
                                    .background {
                                        if selected {
                                            let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            if reduceMotion {
                                                shape.fill(VoltPalette.selectedChipFill(colorScheme: colorScheme))
                                                    .overlay(shape.strokeBorder(VoltPalette.selectedChipStroke(), lineWidth: 1))
                                            } else {
                                                shape.fill(VoltPalette.selectedChipFill(colorScheme: colorScheme))
                                                    .overlay(shape.strokeBorder(VoltPalette.selectedChipStroke(), lineWidth: 1))
                                                    .matchedGeometryEffect(id: "unplugChip", in: unplugNamespace)
                                            }
                                        } else {
                                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                .fill(Color.primary.opacity(hovered ? 0.12 : 0.06))
                                        }
                                    }
                                    .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .onHover { uiState.hoveredControl = $0 ? key : (uiState.hoveredControl == key ? nil : uiState.hoveredControl) }
                        }
                    }
                    Text("Notifies when plugged in above target. Uses public APIs only.")
                        .font(.system(size: 10))
                        .foregroundStyle(captionColor)
                }
            }
        }
    }

    private var keepAwakeCard: some View {
        VoltCard(cornerRadius: 13, padding: 11) {
            VStack(alignment: .leading, spacing: 9) {
                HStack {
                    Label("Keep Awake", systemImage: keepAwake.mode == .off ? "moon.zzz" : keepAwake.mode.systemImage)
                        .font(.system(size: 12, weight: .semibold))
                    Spacer()
                    HStack(spacing: 2) {
                        ForEach(AwakeMode.allCases) { m in
                            let selected = keepAwake.mode == m
                            let key = "awake.\(m.rawValue)"
                            let hovered = uiState.hoveredControl == key
                            Button {
                                guard keepAwake.mode != m else { return }
                                Haptics.levelChange()
                                if let anim = chipAnimation {
                                    withAnimation(anim) { keepAwake.setMode(m) }
                                } else {
                                    keepAwake.setMode(m)
                                }
                            } label: {
                                Text(m.title)
                                    .font(.system(size: 10.5, weight: selected ? .semibold : .medium))
                                    .foregroundStyle(selected ? Color.primary : captionColor)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 5)
                                    .background {
                                        if selected {
                                            let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
                                            let fill = colorScheme == .dark ? Color.white.opacity(0.18) : Color.white
                                            if reduceMotion {
                                                shape.fill(fill)
                                                    .overlay(shape.strokeBorder(Color.white.opacity(colorScheme == .dark ? 0.24 : 0.7), lineWidth: 0.75))
                                            } else {
                                                shape.fill(fill)
                                                    .overlay(shape.strokeBorder(Color.white.opacity(colorScheme == .dark ? 0.24 : 0.7), lineWidth: 0.75))
                                                    .matchedGeometryEffect(id: "awakeSeg", in: awakeNamespace)
                                            }
                                        } else if hovered {
                                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                                .fill(Color.primary.opacity(0.06))
                                        }
                                    }
                                    .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .onHover { uiState.hoveredControl = $0 ? key : (uiState.hoveredControl == key ? nil : uiState.hoveredControl) }
                        }
                    }
                    .padding(2)
                    .frame(width: 168)
                    .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }

                if keepAwake.mode != .off {
                    HStack(spacing: 6) {
                        Text("Timer")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(captionColor)
                        ForEach(AwakeDuration.allCases) { d in
                            let selected = keepAwake.duration == d
                            let key = "dur.\(d.rawValue)"
                            let hovered = uiState.hoveredControl == key
                            Button {
                                guard keepAwake.duration != d else { return }
                                Haptics.alignment()
                                if let anim = chipAnimation {
                                    withAnimation(anim) { keepAwake.setDuration(d) }
                                } else {
                                    keepAwake.setDuration(d)
                                }
                            } label: {
                                Text(d.title)
                                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                                    .monospacedDigit()
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 4)
                                    .foregroundStyle(selected ? VoltPalette.onHoldAmber : Color.primary)
                                    .background {
                                        if selected {
                                            let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
                                            if reduceMotion {
                                                shape.fill(VoltPalette.onHoldAmber.opacity(colorScheme == .dark ? 0.22 : 0.16))
                                                    .overlay(shape.strokeBorder(VoltPalette.onHoldAmber.opacity(0.45), lineWidth: 1))
                                            } else {
                                                shape.fill(VoltPalette.onHoldAmber.opacity(colorScheme == .dark ? 0.22 : 0.16))
                                                    .overlay(shape.strokeBorder(VoltPalette.onHoldAmber.opacity(0.45), lineWidth: 1))
                                                    .matchedGeometryEffect(id: "awakeDur", in: durationNamespace)
                                            }
                                        } else {
                                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                                .fill(Color.primary.opacity(hovered ? 0.12 : 0.06))
                                        }
                                    }
                                    .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .onHover { uiState.hoveredControl = $0 ? key : (uiState.hoveredControl == key ? nil : uiState.hoveredControl) }
                        }
                    }
                }

                Divider().opacity(0.35)

                Button {
                    Haptics.alignment()
                    withAnimation(reduceMotion ? nil : .spring(response: 0.25, dampingFraction: 0.85)) {
                        uiState.sleepBlockersExpanded.toggle()
                    }
                    if uiState.sleepBlockersExpanded {
                        keepAwake.refreshSleepBlockers()
                    }
                } label: {
                    let hovered = uiState.hoveredControl == "blockers.toggle"
                    HStack(spacing: 6) {
                        Image(systemName: uiState.sleepBlockersExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(captionColor)
                            .frame(width: 12)
                        Text("Active Sleep Blockers")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(hovered ? Color.primary : captionColor)
                        Spacer()
                        if keepAwake.isLoadingBlockers {
                            ProgressView().controlSize(.mini)
                        } else if uiState.sleepBlockersExpanded {
                            Text("\(keepAwake.sleepBlockers.count)")
                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                                .foregroundStyle(captionColor)
                                .monospacedDigit()
                        }
                    }
                    .padding(.vertical, 3)
                    .padding(.horizontal, 4)
                    .background(hovered ? Color.primary.opacity(0.05) : Color.clear, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .buttonStyle(.plain)
                .onHover { uiState.hoveredControl = $0 ? "blockers.toggle" : (uiState.hoveredControl == "blockers.toggle" ? nil : uiState.hoveredControl) }

                if uiState.sleepBlockersExpanded {
                    if keepAwake.sleepBlockers.isEmpty && !keepAwake.isLoadingBlockers {
                        Text("No other apps are preventing sleep.")
                            .font(.system(size: 10.5))
                            .foregroundStyle(captionColor.opacity(0.85))
                            .padding(.leading, 18)
                    } else {
                        VStack(alignment: .leading, spacing: 5) {
                            ForEach(keepAwake.sleepBlockers.prefix(6)) { blocker in
                                HStack(spacing: 6) {
                                    Circle()
                                        .fill(Color.orange.opacity(0.8))
                                        .frame(width: 5, height: 5)
                                    Text(blocker.processName)
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .lineLimit(1)
                                    Spacer()
                                    Text(blocker.assertion)
                                        .font(.system(size: 9.5))
                                        .foregroundStyle(captionColor)
                                }
                                .padding(.leading, 16)
                            }
                        }
                    }
                }
            }
        }
    }
}
