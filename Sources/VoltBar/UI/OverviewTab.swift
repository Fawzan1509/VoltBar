import SwiftUI

struct OverviewTab: View {
    @EnvironmentObject private var monitor: BatteryMonitor
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var uiState: UIState
    @EnvironmentObject private var sleepTracker: SleepDrainTracker
    @EnvironmentObject private var keepAwake: KeepAwakeManager
    @Environment(\.colorScheme) private var colorScheme

    private var snap: BatterySnapshot { monitor.snapshot }
    private var accent: Color { VoltPalette.batteryAccent(for: snap) }

    var body: some View {
        VStack(spacing: 12) {
            heroCard
            metricsGrid
            if !snap.isPluggedIn && snap.hasBattery {
                powerBudgetCard
            }
            if let lastSleep = sleepTracker.lastSession {
                lastSleepCard(lastSleep)
            }
            unplugTargetCard
            keepAwakeCard
        }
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
                                colors: [accent.opacity(0.75), accent],
                                center: .center
                            ),
                            style: StrokeStyle(lineWidth: 9, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .animation(.easeOut(duration: 0.45), value: snap.percent)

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
                        if snap.hasBattery {
                            Text("%")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(.secondary)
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
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                            if settings.showClockTimeEstimate,
                               let clk = snap.projectedClockLabel(mode: settings.timeEstimateMode) {
                                Text(clk)
                                    .font(.system(size: 10.5, weight: .medium))
                                    .foregroundStyle(.tertiary)
                                    .monospacedDigit()
                            }
                        }
                    } else if snap.isPluggedIn && snap.isFullyCharged {
                        Text("Running on adapter")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.secondary)
                    }

                    HStack(spacing: 6) {
                        let power = snap.smcSystemPowerW ?? abs(snap.batteryPowerW)
                        pillStat(
                            icon: snap.isCharging ? "bolt.fill" : "waveform.path.ecg",
                            text: String(format: "%.1f W", power),
                            color: snap.isCharging ? .green : .secondary
                        )
                        if snap.isPowerDeficit {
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

    private func pillStat(icon: String, text: String, color: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 9.5, weight: .semibold))
            Text(text)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .monospacedDigit()
        }
        .foregroundStyle(color)
        .padding(.horizontal, 7)
        .padding(.vertical, 3.5)
        .background(color.opacity(0.14), in: Capsule())
    }

    private var metricsGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            metricTile(
                title: "Health",
                icon: "heart.fill",
                iconColor: snap.headlineHealthPercent.map(VoltPalette.healthColor) ?? .secondary,
                value: snap.headlineHealthPercent.map { "\($0)%" } ?? "—",
                detail: snap.appleHealthPercent != nil ? "macOS reported" : "Raw estimate"
            )
            metricTile(
                title: "Cycles",
                icon: "arrow.triangle.2.circlepath",
                iconColor: .blue,
                value: "\(snap.cycleCount)",
                detail: "of \(snap.designCycleCount) rated"
            )
            metricTile(
                title: "Temperature",
                icon: "thermometer.medium",
                iconColor: snap.effectiveTemperatureC.map(VoltPalette.temperatureColor) ?? .secondary,
                value: snap.effectiveTemperatureC.map { settings.tempUnit.format($0) } ?? "—",
                detail: snap.smcTemperatureC != nil ? "SMC thermistors" : "Battery gauge"
            )
            metricTile(
                title: "Capacity",
                icon: "battery.75percent",
                iconColor: .teal,
                value: snap.currentChargemAh > 0 ? "\(snap.currentChargemAh)" : "—",
                detail: snap.rawMaxCapacitymAh > 0 ? "of \(snap.rawMaxCapacitymAh) mAh" : "mAh"
            )
        }
    }

    private func metricTile(title: String, icon: String, iconColor: Color, value: String, detail: String) -> some View {
        VoltCard(cornerRadius: 13, padding: 11) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    Image(systemName: icon)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(iconColor)
                    Text(title)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                Text(value)
                    .font(.system(size: 19, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                Text(detail)
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
                    .monospacedDigit()
            }
        }
    }

    private var powerBudgetCard: some View {
        let remainingWh = (Double(snap.currentChargemAh) * snap.effectiveVoltageV) / 1000.0
        let targetW = uiState.powerBudgetHours > 0 ? remainingWh / Double(uiState.powerBudgetHours) : 0
        let currentW = max(0.0, snap.smcSystemPowerW ?? abs(snap.batteryPowerW))
        let onTrack = currentW <= targetW

        return VoltCard(cornerRadius: 13, padding: 11) {
            VStack(alignment: .leading, spacing: 8) {
                Button {
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                        uiState.powerBudgetExpanded.toggle()
                    }
                } label: {
                    let hovered = uiState.hoveredControl == "budget.toggle"
                    HStack(spacing: 6) {
                        Image(systemName: uiState.powerBudgetExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 12)
                        Label("Power Budget", systemImage: "gauge.with.dots.needle.33percent")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.primary)
                        Spacer()
                        Text(onTrack ? "On Track" : "Over Budget")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(onTrack ? Color.green : Color.orange)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2.5)
                            .background((onTrack ? Color.green : Color.orange).opacity(0.14), in: Capsule())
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
                                uiState.powerBudgetHours = hrs
                            } label: {
                                Text("\(hrs)h")
                                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                                    .monospacedDigit()
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 5)
                                    .foregroundStyle(selected ? .white : .primary)
                                    .background(
                                        selected ? Color.accentColor : Color.primary.opacity(hovered ? 0.12 : 0.06),
                                        in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    )
                                    .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .onHover { uiState.hoveredControl = $0 ? key : (uiState.hoveredControl == key ? nil : uiState.hoveredControl) }
                        }
                    }

                    Text(String(format: "Target ≤ %.1fW · Now %.1fW (%.1f Wh left)", targetW, currentW, remainingWh))
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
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
                        Text(String(format: "−%d mAh · %.1f%%/hr", session.mAhLost, session.drainRatePerHour))
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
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
                        withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                            uiState.sleepReasonsExpanded.toggle()
                        }
                    } label: {
                        let hovered = uiState.hoveredControl == "sleep.reasons"
                        HStack(spacing: 5) {
                            if hasReasons {
                                Image(systemName: uiState.sleepReasonsExpanded ? "chevron.down" : "chevron.right")
                                    .font(.system(size: 8.5, weight: .semibold))
                                    .foregroundStyle(.tertiary)
                                    .frame(width: 10)
                            }
                            Text(summary)
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(.secondary)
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
                                        .foregroundStyle(.secondary)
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
                                settings.unplugTargetPercent = level
                            } label: {
                                Text("\(level)%")
                                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                                    .monospacedDigit()
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 6)
                                    .foregroundStyle(selected ? .white : .primary)
                                    .background(
                                        selected
                                            ? Color.accentColor
                                            : Color.primary.opacity(hovered ? 0.12 : 0.06),
                                        in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    )
                                    .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .onHover { uiState.hoveredControl = $0 ? key : (uiState.hoveredControl == key ? nil : uiState.hoveredControl) }
                        }
                    }
                    Text("Notifies when plugged in above target. Uses public APIs only.")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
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
                    // Custom full-hit-area segmented pills for reliable click targeting
                    HStack(spacing: 2) {
                        ForEach(AwakeMode.allCases) { m in
                            let selected = keepAwake.mode == m
                            let key = "awake.\(m.rawValue)"
                            let hovered = uiState.hoveredControl == key
                            Button {
                                withAnimation(.spring(response: 0.24, dampingFraction: 0.85)) {
                                    keepAwake.setMode(m)
                                }
                            } label: {
                                Text(m.title)
                                    .font(.system(size: 10.5, weight: selected ? .semibold : .medium))
                                    .foregroundStyle(selected ? Color.primary : Color.secondary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 5)
                                    .background {
                                        if selected {
                                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                                .fill(colorScheme == .dark ? Color.white.opacity(0.18) : Color.white)
                                                .shadow(color: .black.opacity(colorScheme == .dark ? 0.22 : 0.08), radius: 2, y: 1)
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
                            .foregroundStyle(.secondary)
                        ForEach(AwakeDuration.allCases) { d in
                            let selected = keepAwake.duration == d
                            let key = "dur.\(d.rawValue)"
                            let hovered = uiState.hoveredControl == key
                            Button {
                                keepAwake.setDuration(d)
                            } label: {
                                Text(d.title)
                                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                                    .monospacedDigit()
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 4)
                                    .foregroundStyle(selected ? .white : .primary)
                                    .background(
                                        selected ? Color.orange : Color.primary.opacity(hovered ? 0.12 : 0.06),
                                        in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    )
                                    .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .onHover { uiState.hoveredControl = $0 ? key : (uiState.hoveredControl == key ? nil : uiState.hoveredControl) }
                        }
                    }
                }

                Divider().opacity(0.35)

                // Collapsible Active Sleep Blockers
                Button {
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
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
                            .foregroundStyle(.secondary)
                            .frame(width: 12)
                        Text("Active Sleep Blockers")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(hovered ? Color.primary : Color.secondary)
                        Spacer()
                        if keepAwake.isLoadingBlockers {
                            ProgressView().controlSize(.mini)
                        } else if uiState.sleepBlockersExpanded {
                            Text("\(keepAwake.sleepBlockers.count)")
                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                                .foregroundStyle(.secondary)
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
                            .foregroundStyle(.tertiary)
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
                                        .foregroundStyle(.secondary)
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
