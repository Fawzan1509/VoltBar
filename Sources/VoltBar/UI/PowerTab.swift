import AppKit
import Charts
import SwiftUI
import VoltBarCore

struct PowerTab: View {
    @EnvironmentObject private var monitor: BatteryMonitor
    @EnvironmentObject private var history: HistoryStore
    @EnvironmentObject private var healthLog: HealthLogStore
    @EnvironmentObject private var adapterProfiles: AdapterProfileStore
    @EnvironmentObject private var hardwareContext: HardwareContextMonitor
    @EnvironmentObject private var nvmeReader: NVMeSMARTReader
    @EnvironmentObject private var stressTester: ChargerStressTester
    @EnvironmentObject private var processEnergy: ProcessEnergyMonitor
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var uiState: UIState
    @Environment(\.colorScheme) private var colorScheme

    private var snap: BatterySnapshot { monitor.snapshot }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                SectionLabel(text: "Power Flow")
                Spacer()
                Button {
                    copyBatteryReport()
                } label: {
                    let hovered = uiState.hoveredControl == "pwr.copy"
                    HStack(spacing: 4) {
                        Image(systemName: uiState.reportCopied ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 9.5, weight: .semibold))
                        Text(uiState.reportCopied ? "Copied" : "Copy Report")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundStyle(uiState.reportCopied ? Color.green : (hovered ? Color.primary : Color.secondary))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        colorScheme == .dark ? Color.white.opacity(hovered ? 0.14 : 0.07) : Color.black.opacity(hovered ? 0.10 : 0.05),
                        in: Capsule()
                    )
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .onHover { uiState.hoveredControl = $0 ? "pwr.copy" : (uiState.hoveredControl == "pwr.copy" ? nil : uiState.hoveredControl) }
                .help("Copy formatted Markdown battery report")
                .accessibilityLabel("Copy Battery Report")
            }

            powerFlowCard

            if contextStripText != nil {
                drainContextStrip
            }

            if !hardwareContext.usbDevices.isEmpty {
                usbPowerCard
            }

            if let chargeSession = monitor.lastChargeSession {
                HStack(spacing: 6) {
                    Image(systemName: "bolt.circle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(.green)
                    Text("Last charge: \(chargeSession.summaryText(tempUnit: settings.tempUnit))")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                        .lineLimit(1)
                }
                .padding(.horizontal, 4)
            }

            HStack {
                SectionLabel(text: "Top Energy Consumers")
                Spacer()
                Button {
                    let url = URL(fileURLWithPath: "/System/Applications/Utilities/Activity Monitor.app")
                    NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration(), completionHandler: nil)
                } label: {
                    let hovered = uiState.hoveredControl == "pwr.actmon"
                    HStack(spacing: 4) {
                        Image(systemName: "waveform.path.ecg")
                            .font(.system(size: 9, weight: .semibold))
                        Text("Activity Monitor")
                            .font(.system(size: 9.5, weight: .semibold))
                    }
                    .foregroundStyle(hovered ? Color.primary : Color.secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .hoverRowHighlight(hovered, cornerRadius: 6)
                    .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .buttonStyle(.plain)
                .onHover { uiState.hoveredControl = $0 ? "pwr.actmon" : (uiState.hoveredControl == "pwr.actmon" ? nil : uiState.hoveredControl) }
                .help("Open macOS Activity Monitor")
                .accessibilityLabel("Open Activity Monitor")
            }
            topEnergyCard

            SectionLabel(text: "Live Power & Thermals")
            VoltCard(cornerRadius: 14, padding: 12) {
                VStack(spacing: 8) {
                    statRow("System Power", snap.smcSystemPowerW.map { String(format: "%.2f W", $0) } ?? "Unavailable (SMC)")
                    Divider().opacity(0.4)
                    statRow("Battery Power", String(format: "%+.2f W", snap.batteryPowerW))
                    Divider().opacity(0.4)
                    statRow("Voltage", String(format: "%.2f V", snap.effectiveVoltageV))
                    Divider().opacity(0.4)
                    statRow("Amperage", String(format: "%+.2f A", snap.effectiveAmperageA))
                    Divider().opacity(0.4)
                    statRow("Temperature", snap.effectiveTemperatureC.map { settings.tempUnit.format($0) } ?? "—")
                    Divider().opacity(0.4)
                    HStack {
                        Text("Thermal State")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                        Spacer()
                        let tColor = VoltPalette.thermalStateColor(snap.thermalState)
                        Text(VoltPalette.thermalStateLabel(snap.thermalState))
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(tColor)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2.5)
                            .background(tColor.opacity(0.15), in: Capsule())
                    }
                    if !snap.fanRPMs.isEmpty {
                        ForEach(Array(snap.fanRPMs.enumerated()), id: \.offset) { idx, rpm in
                            Divider().opacity(0.4)
                            statRow(snap.fanRPMs.count == 1 ? "Fan Speed" : "Fan \(idx + 1)", "\(rpm.formatted()) RPM")
                        }
                    }
                    Divider().opacity(0.4)
                    statRow("SMC Telemetry", snap.smcAvailable ? "Active (read-only)" : "Fallback (IORegistry)")
                }
            }

            SectionLabel(text: "Power Adapter")
            VoltCard(cornerRadius: 14, padding: 12) {
                if let adapter = snap.adapter, snap.isPluggedIn {
                    VStack(alignment: .leading, spacing: 8) {
                        statRow("Adapter", adapter.name.isEmpty ? "Connected" : adapter.name)
                        Divider().opacity(0.4)
                        statRow("Rated Power", adapter.watts > 0 ? "\(adapter.watts) W" : "—")
                        if adapter.voltageV > 0 {
                            Divider().opacity(0.4)
                            statRow("Rail Voltage", String(format: "%.1f V", adapter.voltageV))
                        }
                        if let pt = snap.powerTelemetry,
                           let vIn = pt.systemVoltageInV,
                           let aIn = pt.systemCurrentInA,
                           let wIn = pt.negotiatedInputW {
                            Divider().opacity(0.4)
                            statRow("Input", String(format: "%.1fV × %.2fA (%.1fW)", vIn, aIn, wIn))
                        }
                        if snap.isCableBottlenecked {
                            Divider().opacity(0.4)
                            HStack(spacing: 6) {
                                Image(systemName: "cable.connector")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(VoltPalette.onHoldAmber)
                                Text("Input capped at 60W — check USB-C cable rating")
                                    .font(.system(size: 10.5, weight: .medium))
                                    .foregroundStyle(VoltPalette.onHoldAmber)
                            }
                        }
                        if snap.isPowerDeficit {
                            Divider().opacity(0.4)
                            HStack(spacing: 6) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.orange)
                                Text("Charger cannot keep up with system load")
                                    .font(.system(size: 10.5, weight: .medium))
                                    .foregroundStyle(.orange)
                            }
                        } else if snap.holdReason == .chargeLimit {
                            Divider().opacity(0.4)
                            HStack {
                                Text("On Hold (Charge Limit)")
                                    .font(.system(size: 10.5, weight: .medium))
                                    .foregroundStyle(VoltPalette.onHoldAmber)
                                Spacer()
                                Button {
                                    if let url = URL(string: "x-apple.systempreferences:com.apple.Battery-Settings.extension") {
                                        NSWorkspace.shared.open(url)
                                    }
                                } label: {
                                    Text("Battery Settings…")
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundStyle(Color.accentColor)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2.5)
                                        .background(VoltPalette.selectedChipFill(colorScheme: colorScheme), in: Capsule())
                                        .contentShape(Capsule())
                                }
                                .buttonStyle(.plain)
                                .help("Open macOS Battery Settings")
                            }
                        }
                    }
                } else {
                    Text("No power adapter connected.")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }

                if !adapterProfiles.profiles.isEmpty {
                    Divider().opacity(0.4).padding(.top, 6)
                    savedChargersSection
                }

                if snap.isPluggedIn || stressTester.lastResult != nil {
                    Divider().opacity(0.4).padding(.top, 6)
                    chargerStressSection
                }
            }

            HStack {
                SectionLabel(text: "Battery Wear")
                Spacer()
                Menu {
                    Button("Save PNG…") {
                        BatteryPassportExporter.savePNG(snapshot: snap, careScore: history.careScore)
                    }
                    Button("Copy Image") {
                        BatteryPassportExporter.copyImage(snapshot: snap, careScore: history.careScore)
                    }
                    Button("Copy Markdown") {
                        BatteryPassportExporter.copyMarkdown(snapshot: snap, careScore: history.careScore)
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "person.text.rectangle")
                            .font(.system(size: 9.5, weight: .semibold))
                        Text("Share Passport…")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundStyle(.primary.opacity(0.85))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(Color.primary.opacity(0.08), in: Capsule())
                    .contentShape(Capsule())
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help("Export privacy-safe Battery Passport PNG or Markdown")
            }
            .id("batteryWearSection")
            VoltCard(cornerRadius: 14, padding: 12) {
                VStack(alignment: .leading, spacing: 8) {
                    statRow("macOS Health", snap.appleHealthPercent.map { "\($0)%" } ?? "—")
                    Divider().opacity(0.4)
                    statRow("Raw Health", snap.rawHealthPercent.map { "\($0)%" } ?? "—")
                    if let age = snap.batteryAgeText {
                        Divider().opacity(0.4)
                        statRow("Battery Age", age)
                    }
                    Divider().opacity(0.4)
                    statRow("Design Capacity", snap.designCapacitymAh > 0 ? "\(snap.designCapacitymAh.formatted()) mAh" : "—")
                    Divider().opacity(0.4)
                    statRow("Full Charge (raw)", snap.rawMaxCapacitymAh > 0 ? "\(snap.rawMaxCapacitymAh.formatted()) mAh" : "—")
                    Divider().opacity(0.4)
                    statRow("Nominal Capacity", snap.nominalCapacitymAh > 0 ? "\(snap.nominalCapacitymAh.formatted()) mAh" : "—")
                    Divider().opacity(0.4)
                    statRow("Cycle Count", "\(snap.cycleCount.formatted()) / \(snap.designCycleCount.formatted())")
                    cycleRatingBar
                    Divider().opacity(0.4)
                    careScoreRow
                    Divider().opacity(0.4)
                    serviceHorizonRow
                    Divider().opacity(0.4)
                    calibrationRow

                    if healthLog.entries.count >= 2 {
                        Divider().opacity(0.4)
                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Text("Health Trend")
                                    .font(.system(size: 10.5, weight: .medium))
                                    .foregroundStyle(.secondary)
                                Spacer()
                                if let wear = healthLog.projectedWearPer100Cycles {
                                    Text(String(format: "~%.1f%% / 100 cycles", wear))
                                        .font(.system(size: 9.5, weight: .medium))
                                        .foregroundStyle(.tertiary)
                                        .monospacedDigit()
                                }
                            }
                            healthSparkline
                                .frame(height: 44)
                        }
                    }

                    if let cells = snap.cellVoltages, !cells.millivolts.isEmpty {
                        Divider().opacity(0.4)
                        cellVoltagesSection(cells)
                    }

                    if let lifetime = snap.lifetimeStats, lifetime.hasAnyValue {
                        Divider().opacity(0.4)
                        lifetimeStatsSection(lifetime)
                    }
                }
            }

            if settings.showSsdHealth, let ssd = nvmeReader.info {
                SectionLabel(text: "SSD Health")
                ssdHealthCard(ssd)
            }
        }
        .onAppear {
            history.computeCareScoreIfNeeded()
            if settings.showSsdHealth {
                nvmeReader.refreshIfNeeded(force: false)
            }
        }
    }

    private var chargerStressSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            if stressTester.isRunning {
                HStack {
                    Text("Stress Test · \(stressTester.elapsedSeconds)s / \(stressTester.totalSeconds)s")
                        .font(.system(size: 10.5, weight: .semibold))
                        .monospacedDigit()
                    Spacer()
                    Button {
                        stressTester.stop(savePartial: true)
                    } label: {
                        Text("Stop")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(.red)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Color.red.opacity(0.14), in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
                GeometryReader { geo in
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(Color.accentColor)
                        .frame(width: max(4, geo.size.width * CGFloat(stressTester.progress)))
                }
                .frame(height: 5)
                .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 3, style: .continuous))
                Text(String(format: "Peak so far: %.1f W", stressTester.livePeakWatts))
                    .font(.system(size: 9.5))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            } else {
                Button {
                    Haptics.alignment()
                    stressTester.start(
                        snapshotProvider: { monitor.snapshot },
                        onSavePeak: { s, peak in
                            if let adapter = s.adapter {
                                adapterProfiles.recordPeakWatts(for: adapter, peakWatts: peak)
                            }
                        }
                    )
                } label: {
                    let hovered = uiState.hoveredControl == "pwr.stress"
                    HStack(spacing: 6) {
                        Image(systemName: "bolt.badge.clock")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text("Test Charger & Cable (3m)")
                            .font(.system(size: 10.5, weight: .semibold))
                    }
                    .foregroundStyle(.primary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(Color.primary.opacity(hovered ? 0.13 : 0.08), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.white.opacity(0.12), lineWidth: 0.75))
                    .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(!snap.isPluggedIn)
                .onHover { uiState.hoveredControl = $0 ? "pwr.stress" : (uiState.hoveredControl == "pwr.stress" ? nil : uiState.hoveredControl) }

                if let res = stressTester.lastResult {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(String(format: "Peak %.1fW · Avg %.1fV (%.1f–%.1fV)%@", res.peakWatts, res.avgVoltageV, res.minVoltageV, res.maxVoltageV, res.tempRiseC.map { String(format: " · +%.1f°C", $0) } ?? ""))
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                        if let note = res.throttledNote {
                            Text(note)
                                .font(.system(size: 9.5, weight: .medium))
                                .foregroundStyle(VoltPalette.onHoldAmber)
                        }
                        if snap.adapter != nil {
                            Button {
                                stressTester.savePeakToProfiles()
                            } label: {
                                Text("Save Peak to Charger Profile")
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .foregroundStyle(Color.accentColor)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
            }
        }
    }

    private func ssdHealthCard(_ ssd: NVMeSMARTInfo) -> some View {
        let healthColor: Color = ssd.remainingHealthPercent >= 80 ? .green : (ssd.remainingHealthPercent >= 50 ? VoltPalette.onHoldAmber : VoltPalette.coralRed)
        return VoltCard(cornerRadius: VoltBarMetrics.cardRadius, padding: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Button {
                    Haptics.alignment()
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                        uiState.ssdExpanded.toggle()
                    }
                } label: {
                    let hovered = uiState.hoveredControl == "pwr.ssd"
                    HStack(spacing: 6) {
                        Image(systemName: uiState.ssdExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 12)
                        Text("Internal NVMe SSD")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(.primary)
                        Spacer()
                        Text("\(ssd.remainingHealthPercent)% left")
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                            .foregroundStyle(healthColor)
                            .monospacedDigit()
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(healthColor.opacity(0.14), in: Capsule())
                    }
                    .padding(.vertical, 2)
                    .hoverRowHighlight(hovered, cornerRadius: 6)
                    .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .buttonStyle(.plain)
                .onHover { uiState.hoveredControl = $0 ? "pwr.ssd" : (uiState.hoveredControl == "pwr.ssd" ? nil : uiState.hoveredControl) }

                if uiState.ssdExpanded {
                    VStack(spacing: 6) {
                        statRow("Life Used", "\(ssd.percentageUsed)%")
                        statRow("Data Written (TBW)", String(format: "%.1f TB", ssd.totalWrittenTB))
                        statRow("Power-On Hours", "\(ssd.powerOnHours.formatted()) hrs")
                        if let t = ssd.temperatureC {
                            statRow("SSD Temperature", settings.tempUnit.format(t, decimals: 0))
                        }
                    }
                    .padding(.leading, 14)
                }
            }
        }
    }

    private var cycleRatingBar: some View {
        let rated = max(1, snap.designCycleCount)
        let frac = min(1.0, Double(snap.cycleCount) / Double(rated))
        let barColor: Color = frac >= 0.9 ? VoltPalette.coralRed : (frac >= 0.7 ? VoltPalette.onHoldAmber : .blue)
        return GeometryReader { geo in
            RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                .fill(barColor.opacity(0.8))
                .frame(width: max(4, geo.size.width * CGFloat(frac)))
        }
        .frame(height: 5)
        .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 2.5, style: .continuous))
    }

    private var careScoreRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let score = history.careScore {
                let badgeColor: Color = score.score >= 85 ? .green : (score.score >= 65 ? VoltPalette.onHoldAmber : VoltPalette.coralRed)
                HStack {
                    Text("7-Day Care Score")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("\(score.score)/100")
                        .font(.system(size: 10.5, weight: .bold, design: .rounded))
                        .foregroundStyle(badgeColor)
                        .monospacedDigit()
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(badgeColor.opacity(0.15), in: Capsule())
                }
                Text("\(score.deepDrops) deep \(score.deepDrops == 1 ? "drop" : "drops") · \(score.heatMinutes)m warm · \(String(format: "%.1fh", score.floatHours)) at 100%")
                    .font(.system(size: 9.5))
                    .foregroundStyle(VoltPalette.secondaryCaption(colorScheme: colorScheme))
                    .monospacedDigit()
            } else {
                HStack {
                    Text("7-Day Care Score")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("Collecting 7-day baseline…")
                        .font(.system(size: 10))
                        .foregroundStyle(.tertiary)
                }
            }
        }
    }

    private var serviceHorizonRow: some View {
        let forecast = healthLog.serviceHorizonForecast
        return VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text("80% Service Horizon")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                Spacer()
                switch forecast.status {
                case .insufficientData:
                    Text("Needs 30d log")
                        .font(.system(size: 10))
                        .foregroundStyle(.tertiary)
                case .stable:
                    Text("Stable")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.green)
                case .projected(let date, let months, _):
                    Text(months == 0 ? "At threshold" : "~\(date.formatted(.dateTime.month(.abbreviated).year()))")
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(months < 12 ? VoltPalette.onHoldAmber : .primary)
                        .monospacedDigit()
                }
            }
            switch forecast.status {
            case .stable:
                Text("Stable — minimal wear detected")
                    .font(.system(size: 9.5))
                    .foregroundStyle(.tertiary)
            case .projected(_, let months, let cycles):
                if months > 0 {
                    let cycPart = cycles.map { " · ~\($0.formatted()) cycles left" } ?? ""
                    Text("~\(months) mo remaining\(cycPart) (linear trend)")
                        .font(.system(size: 9.5))
                        .foregroundStyle(VoltPalette.secondaryCaption(colorScheme: colorScheme))
                        .monospacedDigit()
                }
            case .insufficientData:
                EmptyView()
            }
        }
    }

    private var calibrationRow: some View {
        let calTs = settings.lastCalibrationTimestamp
        let daysAgo: Int? = calTs > 0
            ? max(0, Int(Date().timeIntervalSince1970 - calTs) / 86400)
            : nil
        let statusText: String = {
            guard let days = daysAgo else { return "Not yet recorded" }
            if days == 0 { return "Today" }
            if days == 1 { return "1 day ago" }
            return "\(days) days ago"
        }()

        let healthDiverges: Bool = {
            if let a = snap.appleHealthPercent, let r = snap.rawHealthPercent, abs(a - r) >= 6 {
                return true
            }
            if snap.nominalCapacitymAh > 0, snap.rawMaxCapacitymAh > 0 {
                let pct = abs(Double(snap.nominalCapacitymAh - snap.rawMaxCapacitymAh)) / Double(max(1, snap.nominalCapacitymAh)) * 100.0
                return pct >= 6.0
            }
            return false
        }()
        let overdue = (daysAgo == nil) || (daysAgo ?? 0) > 60
        let showNudge = healthDiverges && overdue

        return VStack(alignment: .leading, spacing: 4) {
            statRow("Calibration", statusText)
            if showNudge {
                HStack(spacing: 5) {
                    Image(systemName: "info.circle.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(VoltPalette.onHoldAmber)
                    Text("Gauge drift detected — a full cycle may improve accuracy")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(VoltPalette.onHoldAmber)
                }
            }
        }
    }

    private func cellVoltagesSection(_ cells: CellVoltageInfo) -> some View {
        let badgeColor: Color = {
            switch cells.status {
            case .balanced: return .green
            case .slightSpread: return VoltPalette.onHoldAmber
            case .imbalanced: return .red
            }
        }()

        return VStack(alignment: .leading, spacing: 6) {
            Button {
                withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                    uiState.cellVoltagesExpanded.toggle()
                }
            } label: {
                let hovered = uiState.hoveredControl == "pwr.cells"
                HStack(spacing: 6) {
                    Image(systemName: uiState.cellVoltagesExpanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 12)
                    Text("Cell Voltages")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.primary)
                    Spacer()
                    Text("Δ \(cells.deltaMV) mV · \(cells.status.rawValue)")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(badgeColor)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(badgeColor.opacity(0.14), in: Capsule())
                }
                .padding(.vertical, 3)
                .padding(.horizontal, 2)
                .background(hovered ? Color.primary.opacity(0.05) : Color.clear, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
            .buttonStyle(.plain)
            .onHover { uiState.hoveredControl = $0 ? "pwr.cells" : (uiState.hoveredControl == "pwr.cells" ? nil : uiState.hoveredControl) }

            if uiState.cellVoltagesExpanded {
                LazyVGrid(columns: [
                    GridItem(.flexible(), spacing: 6),
                    GridItem(.flexible(), spacing: 6),
                    GridItem(.flexible(), spacing: 6)
                ], spacing: 6) {
                    ForEach(Array(cells.millivolts.enumerated()), id: \.offset) { idx, mv in
                        HStack(spacing: 3) {
                            Text("C\(idx + 1):")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(.secondary)
                            Text(String(format: "%.3fV", Double(mv) / 1000.0))
                                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                }
            }
        }
    }

    private func lifetimeStatsSection(_ stats: LifetimeStats) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                    uiState.lifetimeStatsExpanded.toggle()
                }
            } label: {
                let hovered = uiState.hoveredControl == "pwr.lifetime"
                HStack(spacing: 6) {
                    Image(systemName: uiState.lifetimeStatsExpanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 12)
                    Text("Battery Lifetime")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.primary)
                    Spacer()
                }
                .padding(.vertical, 3)
                .padding(.horizontal, 2)
                .background(hovered ? Color.primary.opacity(0.05) : Color.clear, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
            .buttonStyle(.plain)
            .onHover { uiState.hoveredControl = $0 ? "pwr.lifetime" : (uiState.hoveredControl == "pwr.lifetime" ? nil : uiState.hoveredControl) }

            if uiState.lifetimeStatsExpanded {
                VStack(spacing: 6) {
                    if let hrs = stats.totalOperatingHours {
                        let days = hrs / 24
                        let label = days >= 1 ? "\(hrs.formatted()) hrs (\(days)d)" : "\(hrs.formatted()) hrs"
                        statRow("Operating Time", label)
                    }
                    if let maxT = stats.maxTemperatureC {
                        statRow("Peak Temperature", settings.tempUnit.format(maxT, decimals: 1))
                    }
                    if let minT = stats.minTemperatureC {
                        statRow("Lowest Temperature", settings.tempUnit.format(minT, decimals: 1))
                    }
                    if let maxChg = stats.maxChargeCurrentA {
                        statRow("Peak Charge Current", String(format: "%.1f A", maxChg))
                    }
                    if let maxDis = stats.maxDischargeCurrentA {
                        statRow("Peak Discharge", String(format: "%.1f A", maxDis))
                    }
                    if let highSoc = stats.timeAtHighSocHours, !highSoc.isEmpty {
                        let totalHrs = highSoc.reduce(0, +)
                        let formatted = totalHrs >= 48 ? String(format: "%.0f hrs (%.0fd)", totalHrs, totalHrs / 24.0) : String(format: "%.1f hrs", totalHrs)
                        statRow("Time at High SoC", formatted)
                    }
                    if let disc = stats.cellDisconnectCount {
                        statRow("Cell Disconnects", "\(disc)")
                    }
                    if let fw = stats.gasGaugeFirmwareVersion {
                        statRow("Gas Gauge FW", fw)
                    }
                }
                .padding(.leading, 14)
            }
        }
    }

    private var topEnergyCard: some View {
        VoltCard(cornerRadius: 14, padding: 12) {
            if processEnergy.topConsumers.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "leaf.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(.green)
                    Text("System is idle")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.secondary)
                }
            } else {
                let maxCPU = max(10.0, processEnergy.topConsumers.first?.cpuPercent ?? 10.0)
                VStack(spacing: 4) {
                    ForEach(processEnergy.topConsumers) { app in
                        let rowKey = "proc.\(app.pid)"
                        let hovered = uiState.hoveredControl == rowKey
                        HStack(spacing: 8) {
                            if let icon = app.icon {
                                Image(nsImage: icon)
                                    .resizable()
                                    .frame(width: 18, height: 18)
                            } else {
                                Image(systemName: "app.fill")
                                    .font(.system(size: 13))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 18, height: 18)
                            }
                            Text(app.name)
                                .font(.system(size: 11.5, weight: .medium))
                                .lineLimit(1)
                                .frame(maxWidth: .infinity, alignment: .leading)

                            if hovered && app.isGUIApp {
                                Button {
                                    Haptics.alignment()
                                    if let running = NSRunningApplication(processIdentifier: app.pid),
                                       running.bundleIdentifier != Bundle.main.bundleIdentifier {
                                        running.terminate()
                                    }
                                } label: {
                                    Text("Quit")
                                        .font(.system(size: 9.5, weight: .semibold))
                                        .foregroundStyle(.red)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.red.opacity(0.14), in: Capsule())
                                        .contentShape(Capsule())
                                }
                                .buttonStyle(.plain)
                                .help("Politely quit \(app.name)")
                            } else {
                                GeometryReader { geo in
                                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                                        .fill(Color.orange.opacity(0.75))
                                        .frame(width: max(4, geo.size.width * CGFloat(min(1.0, app.cpuPercent / maxCPU))))
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .frame(width: 52, height: 6)
                                .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 3, style: .continuous))
                            }

                            Text(String(format: "%.0f%%", app.cpuPercent))
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                                .frame(width: 34, alignment: .trailing)
                        }
                        .padding(.horizontal, 4)
                        .padding(.vertical, 3)
                        .hoverRowHighlight(hovered, cornerRadius: VoltBarMetrics.innerRadius)
                        .onHover { uiState.hoveredControl = $0 ? rowKey : (uiState.hoveredControl == rowKey ? nil : uiState.hoveredControl) }
                    }
                }
            }
        }
    }

    private var healthSparkline: some View {
        let plotted = healthLog.entries.compactMap { e -> (String, Int)? in
            guard let h = e.displayHealth else { return nil }
            return (e.date, h)
        }
        let lo = max(50, (plotted.map(\.1).min() ?? 80) - 3)
        let hi = min(100, (plotted.map(\.1).max() ?? 100) + 1)

        return Chart(plotted, id: \.0) { item in
            LineMark(
                x: .value("Date", item.0),
                y: .value("Health", item.1)
            )
            .foregroundStyle(Color.green)
            .lineStyle(StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
            .interpolationMethod(.catmullRom)
            AreaMark(
                x: .value("Date", item.0),
                yStart: .value("Base", lo),
                yEnd: .value("Health", item.1)
            )
            .foregroundStyle(
                LinearGradient(
                    colors: [Color.green.opacity(0.24), Color.green.opacity(0.02)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
        }
        .chartYScale(domain: lo...max(lo + 2, hi))
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
    }

    private var powerFlowCard: some View {
        let battW = snap.batteryPowerW
        let chargeW = max(0.0, battW)
        let dischargeW = max(0.0, -battW)
        let sysW = max(0.0, snap.smcSystemPowerW ?? dischargeW)

        return VoltCard(cornerRadius: 14, padding: 12) {
            if snap.isPluggedIn {
                let inputW = sysW + chargeW
                let total = max(0.1, inputW)
                let sysFrac = CGFloat(sysW / total)
                let chgFrac = CGFloat(chargeW / total)

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        flowNode(icon: "powerplug.fill", label: "Input", value: String(format: "%.1f W", inputW), color: .blue)
                        Image(systemName: "arrow.right")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.tertiary)
                        flowNode(icon: "laptopcomputer", label: "System", value: String(format: "%.1f W", sysW), color: .primary)
                        if chargeW >= 0.2 {
                            Image(systemName: "plus")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.tertiary)
                            flowNode(icon: "battery.100percent.bolt", label: "Charge", value: String(format: "+%.1f W", chargeW), color: .green)
                        }
                        Spacer(minLength: 0)
                    }

                    GeometryReader { geo in
                        HStack(spacing: 2) {
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(Color.blue.opacity(0.75))
                                .frame(width: max(4, geo.size.width * sysFrac))
                            if chargeW >= 0.2 {
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .fill(Color.green.opacity(0.85))
                                    .frame(width: max(4, geo.size.width * chgFrac))
                            }
                        }
                    }
                    .frame(height: 8)
                    .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                }
            } else {
                let loadW = max(dischargeW, sysW)
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        flowNode(icon: "battery.75percent", label: "Battery", value: String(format: "−%.1f W", dischargeW), color: .orange)
                        Image(systemName: "arrow.right")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.tertiary)
                        flowNode(icon: "laptopcomputer", label: "System", value: String(format: "%.1f W", loadW), color: .primary)
                        Spacer(minLength: 0)
                    }

                    let scale = CGFloat(min(1.0, loadW / max(15.0, Double(snap.adapter?.watts ?? 60))))
                    GeometryReader { geo in
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(Color.orange.opacity(0.8))
                            .frame(width: max(8, geo.size.width * scale))
                    }
                    .frame(height: 8)
                    .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                }
            }
        }
    }

    private var contextStripText: String? {
        var parts: [String] = []
        if let br = hardwareContext.displayBrightnessPercent {
            parts.append("Display \(br)%")
        }
        if let hz = hardwareContext.displayRefreshHz {
            parts.append("\(hz)Hz")
        }
        let usbCount = hardwareContext.usbDevices.count
        if usbCount > 0 {
            parts.append(usbCount == 1 ? "1 USB device" : "\(usbCount) USB devices")
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private var drainContextStrip: some View {
        HStack(spacing: 6) {
            Image(systemName: "display")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
            Text(contextStripText ?? "")
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 4)
    }

    private var usbPowerCard: some View {
        VoltCard(cornerRadius: VoltBarMetrics.cardRadius, padding: 11) {
            VStack(alignment: .leading, spacing: 6) {
                Button {
                    Haptics.alignment()
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                        uiState.usbPowerExpanded.toggle()
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: uiState.usbPowerExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 12)
                        Text("USB Power Draw")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.primary)
                        Spacer()
                        Text(String(format: "~%.1fW (est.)", hardwareContext.totalUSBWattsAt5V))
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    .padding(.vertical, 2)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Toggle external USB bus allocation details")

                if uiState.usbPowerExpanded {
                    VStack(spacing: 5) {
                        ForEach(hardwareContext.usbDevices) { dev in
                            HStack {
                                Text(dev.name)
                                    .font(.system(size: 10.5))
                                    .lineLimit(1)
                                Spacer()
                                Text(dev.currentmA > 0 ? "\(dev.currentmA) mA" : "Bus")
                                    .font(.system(size: 10, weight: .medium, design: .rounded))
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                            }
                            .padding(.leading, 18)
                        }
                        Text("Estimated from USB 5V bus allocation.")
                            .font(.system(size: 9))
                            .foregroundStyle(.tertiary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.leading, 18)
                    }
                }
            }
        }
    }

    private var savedChargersSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                Haptics.alignment()
                withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                    uiState.savedChargersExpanded.toggle()
                }
            } label: {
                let hovered = uiState.hoveredControl == "pwr.chargers"
                HStack(spacing: 6) {
                    Image(systemName: uiState.savedChargersExpanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 12)
                    Text("Saved Chargers")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.primary)
                    Spacer()
                    Text("\(adapterProfiles.profiles.count)")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                .padding(.vertical, 3)
                .padding(.horizontal, 2)
                .background(hovered ? Color.primary.opacity(0.05) : Color.clear, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
            .buttonStyle(.plain)
            .onHover { uiState.hoveredControl = $0 ? "pwr.chargers" : (uiState.hoveredControl == "pwr.chargers" ? nil : uiState.hoveredControl) }

            if uiState.savedChargersExpanded {
                VStack(spacing: 6) {
                    ForEach(adapterProfiles.profiles) { profile in
                        VStack(alignment: .leading, spacing: 3) {
                            if uiState.editingProfileID == profile.id {
                                HStack(spacing: 6) {
                                    TextField("Charger name", text: $uiState.editingProfileName)
                                        .textFieldStyle(.roundedBorder)
                                        .font(.system(size: 11))
                                        .onSubmit {
                                            adapterProfiles.rename(id: profile.id, to: uiState.editingProfileName)
                                            uiState.editingProfileID = nil
                                        }
                                    Button {
                                        adapterProfiles.rename(id: profile.id, to: uiState.editingProfileName)
                                        uiState.editingProfileID = nil
                                    } label: {
                                        Text("Save")
                                            .font(.system(size: 10, weight: .semibold))
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 3)
                                            .background(VoltPalette.selectedChipFill(colorScheme: colorScheme), in: Capsule())
                                            .contentShape(Capsule())
                                    }
                                    .buttonStyle(.plain)
                                }
                            } else {
                                HStack {
                                    Text(profile.displayName)
                                        .font(.system(size: 11, weight: .semibold))
                                        .lineLimit(1)
                                    Spacer()
                                    Text(profile.ratedWatts > 0 ? "\(profile.ratedWatts)W" : "USB")
                                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                                        .foregroundStyle(.secondary)
                                        .monospacedDigit()
                                }
                                let peakStr = profile.peakObservedW > 0.2 ? String(format: "Peak %.1fW", profile.peakObservedW) : "Peak —"
                                let tempStr = profile.avgChargeTempC.map { " · Avg \(settings.tempUnit.format($0, decimals: 1))" } ?? ""
                                let sessStr = " · \(profile.sessionCount)x"
                                let lastStr = " · \(profile.lastUsed.formatted(.dateTime.month(.abbreviated).day()))"
                                Text("\(peakStr)\(tempStr)\(sessStr)\(lastStr)")
                                    .font(.system(size: 9.5))
                                    .foregroundStyle(VoltPalette.secondaryCaption(colorScheme: colorScheme))
                                    .monospacedDigit()
                                    .lineLimit(1)
                            }
                        }
                        .padding(7)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .contextMenu {
                            Button("Rename Charger…") {
                                uiState.editingProfileName = profile.displayName
                                uiState.editingProfileID = profile.id
                            }
                            Button("Copy Specs") {
                                let specs = "\(profile.displayName) · \(profile.ratedWatts)W · Peak \(String(format: "%.1fW", profile.peakObservedW)) · \(profile.sessionCount) sessions"
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(specs, forType: .string)
                            }
                            Divider()
                            Button("Delete Profile", role: .destructive) {
                                adapterProfiles.remove(id: profile.id)
                            }
                        }
                    }
                }
            }
        }
    }

    private func flowNode(icon: String, label: String, value: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 3) {
                Image(systemName: icon)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(color)
                Text(label)
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(.secondary)
            }
            Text(value)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .monospacedDigit()
                .frame(minWidth: 52, alignment: .leading)
                .contentTransition(uiState.popoverVisible ? .numericText() : .identity)
        }
    }

    private func statRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .contentTransition(uiState.popoverVisible ? .numericText() : .identity)
        }
        .contentShape(Rectangle())
        .contextMenu {
            Button("Copy Value") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(value, forType: .string)
            }
            Button("Copy Label & Value") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString("\(label): \(value)", forType: .string)
            }
        }
    }

    private func copyBatteryReport() {
        let model = Self.hardwareModel()
        let osVer = ProcessInfo.processInfo.operatingSystemVersionString
        let adapterText: String
        if let a = snap.adapter, snap.isPluggedIn {
            adapterText = "\(a.name.isEmpty ? "Connected" : a.name) (\(a.watts)W)"
        } else {
            adapterText = "Not connected"
        }

        let report = """
        # VoltBar Battery Report
        - **Generated:** \(Date().formatted(date: .abbreviated, time: .shortened))
        - **Hardware:** `\(model)`
        - **macOS:** \(osVer)
        - **Charge:** \(snap.hasBattery ? "\(snap.percent)%" : "AC") (\(snap.statusLabel))
        - **macOS Health:** \(snap.appleHealthPercent.map { "\($0)%" } ?? "—")
        - **Raw Health:** \(snap.rawHealthPercent.map { "\($0)%" } ?? "—")
        - **Cycles:** \(snap.cycleCount) / \(snap.designCycleCount)
        - **Design Capacity:** \(snap.designCapacitymAh > 0 ? "\(snap.designCapacitymAh) mAh" : "—")
        - **Full Charge (raw):** \(snap.rawMaxCapacitymAh > 0 ? "\(snap.rawMaxCapacitymAh) mAh" : "—")
        - **Battery Age:** \(snap.batteryAgeText ?? "—")
        - **Temperature:** \(snap.effectiveTemperatureC.map { settings.tempUnit.format($0) } ?? "—")
        - **Thermal State:** \(VoltPalette.thermalStateLabel(snap.thermalState))
        - **Adapter:** \(adapterText)
        """

        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(report, forType: .string)
        uiState.reportCopied = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
            uiState.reportCopied = false
        }
    }

    private static func hardwareModel() -> String {
        var size: Int = 0
        sysctlbyname("hw.model", nil, &size, nil, 0)
        guard size > 0 else { return "Mac" }
        var buf = [CChar](repeating: 0, count: size)
        sysctlbyname("hw.model", &buf, &size, nil, 0)
        return String(cString: buf)
    }
}
