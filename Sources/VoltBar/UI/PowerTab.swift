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
    @EnvironmentObject private var spikeExplainer: SpikeExplainer
    @EnvironmentObject private var calibration: CalibrationAssistant
    @EnvironmentObject private var keepAwake: KeepAwakeManager
    @EnvironmentObject private var abBenchmark: ABPowerBenchmark
    @EnvironmentObject private var sleepBlockers: SleepBlockerInspector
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
                HStack(spacing: 5) {
                    Button {
                        Haptics.alignment()
                        withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                            uiState.showBatteryAuditSheet.toggle()
                        }
                    } label: {
                        let active = uiState.showBatteryAuditSheet
                        HStack(spacing: 3) {
                            Image(systemName: "checklist")
                                .font(.system(size: 9.5, weight: .semibold))
                            Text("Audit")
                                .font(.system(size: 10, weight: .semibold))
                        }
                        .foregroundStyle(active ? Color.accentColor : Color.secondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4)
                        .background(
                            active ? VoltPalette.selectedChipFill(colorScheme: colorScheme) : (colorScheme == .dark ? Color.white.opacity(0.07) : Color.black.opacity(0.05)),
                            in: Capsule()
                        )
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .help("Scan active battery drains (Battery Saver Audit)")

                    Button {
                        Haptics.levelChange()
                        settings.burnRateOverlayVisible.toggle()
                    } label: {
                        let hovered = uiState.hoveredControl == "pwr.pill"
                        let active = settings.burnRateOverlayVisible
                        HStack(spacing: 3) {
                            Image(systemName: active ? "pip.fill" : "pip")
                                .font(.system(size: 9.5, weight: .semibold))
                            Text("Pill")
                                .font(.system(size: 10, weight: .semibold))
                        }
                        .foregroundStyle(active ? Color.accentColor : (hovered ? Color.primary : Color.secondary))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4)
                        .background(
                            active ? VoltPalette.selectedChipFill(colorScheme: colorScheme) : (colorScheme == .dark ? Color.white.opacity(hovered ? 0.14 : 0.07) : Color.black.opacity(hovered ? 0.10 : 0.05)),
                            in: Capsule()
                        )
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .onHover { uiState.hoveredControl = $0 ? "pwr.pill" : (uiState.hoveredControl == "pwr.pill" ? nil : uiState.hoveredControl) }
                    .help("Toggle floating burn-rate mini pill (⌘B)")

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
            }

            powerFlowCard

            if uiState.showBatteryAuditSheet {
                batterySaverAuditCard
            }

            if snap.isHybridDrain {
                VoltCard(cornerRadius: 12, padding: 9) {
                    HStack(spacing: 7) {
                        Image(systemName: "bolt.trianglebadge.exclamationmark.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(.orange)
                        Text(String(format: "Draining on AC (−%.1fW) · Charger cannot keep up", abs(snap.batteryPowerW)))
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.orange)
                            .monospacedDigit()
                        Spacer(minLength: 0)
                    }
                }
            }

            if !snap.isPluggedIn && snap.hasBattery {
                tripBudgetCard
            }

            if contextStripText != nil {
                drainContextStrip
            }

            if settings.modUsbPower && !hardwareContext.usbDevices.isEmpty {
                usbPowerCard
            }

            if settings.modSleepBlockers {
                preventingSleepCard
            }

            if settings.modAbBenchmark {
                abBenchmarkCard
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
                    HStack {
                        Text("CPU Ceiling")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                        Spacer()
                        let cpu = CPUPowerCeilingReader.read(thermalState: snap.thermalState)
                        let cColor = cpu.isThrottling ? VoltPalette.coralRed : Color.primary
                        Text(cpu.displayText)
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(cColor)
                            .monospacedDigit()
                    }
                    if settings.modFansThermals && !snap.fans.isEmpty {
                        ForEach(snap.fans) { fan in
                            Divider().opacity(0.4)
                            let pctPart = fan.speedPercent.map { " (\($0)%)" } ?? ""
                            statRow(snap.fans.count == 1 ? "Fan Speed" : "Fan \(fan.index + 1)", "\(fan.rpm.formatted()) RPM\(pctPart)")
                        }
                    } else if !snap.fanRPMs.isEmpty {
                        ForEach(Array(snap.fanRPMs.enumerated()), id: \.offset) { idx, rpm in
                            Divider().opacity(0.4)
                            statRow(snap.fanRPMs.count == 1 ? "Fan Speed" : "Fan \(idx + 1)", "\(rpm.formatted()) RPM")
                        }
                    }
                    if settings.modFansThermals && !snap.thermalSensors.isEmpty {
                        Divider().opacity(0.4)
                        thermalSensorsSection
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
                        if settings.modPdoRails && !snap.usbPDRails.isEmpty {
                            Divider().opacity(0.4)
                            VStack(alignment: .leading, spacing: 5) {
                                Text("USB-PD Profiles (PDOs)")
                                    .font(.system(size: 10.5, weight: .medium))
                                    .foregroundStyle(.secondary)
                                LazyVGrid(columns: [GridItem(.adaptive(minimum: 90), spacing: 5)], alignment: .leading, spacing: 5) {
                                    ForEach(snap.usbPDRails) { rail in
                                        Text(rail.label)
                                            .font(.system(size: 9.5, weight: rail.isActive ? .bold : .medium, design: .rounded))
                                            .monospacedDigit()
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.8)
                                            .foregroundStyle(rail.isActive ? Color.green : Color.secondary)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 3)
                                            .frame(maxWidth: .infinity)
                                            .background(
                                                rail.isActive ? Color.green.opacity(0.16) : Color.primary.opacity(0.05),
                                                in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                                            )
                                            .overlay {
                                                if rail.isActive {
                                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                                        .strokeBorder(Color.green.opacity(0.45), lineWidth: 0.75)
                                                }
                                            }
                                    }
                                }
                            }
                        }
                        if let capMsg = snap.cableCapNotice {
                            Divider().opacity(0.4)
                            HStack(spacing: 6) {
                                Image(systemName: "cable.connector")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(VoltPalette.onHoldAmber)
                                Text(capMsg)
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

                if settings.modPdoRails && (snap.isPluggedIn || stressTester.lastResult != nil) {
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
                    Divider()
                    Button("Export 1-Page PDF Report…") {
                        HardwarePDFReportExporter.exportInteractive(
                            snapshot: snap,
                            careScore: history.careScore,
                            healthEntries: healthLog.entries,
                            ssdInfo: nvmeReader.info,
                            tempUnit: settings.tempUnit
                        )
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
                    calibrationAssistantSection
                    if settings.interfaceMode == .pro {
                        Divider().opacity(0.4)
                        storageHelperSection
                    }
                    Divider().opacity(0.4)
                    wearVsAppleCurveSection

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

            if settings.showSsdHealth && settings.modSsdSmart, let ssd = nvmeReader.info {
                SectionLabel(text: "SSD Health")
                ssdHealthCard(ssd)
            }
        }
        .onAppear {
            history.computeCareScoreIfNeeded()
            if settings.showSsdHealth && settings.modSsdSmart {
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
                    Haptics.levelChange()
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
            Group {
                if processEnergy.topConsumers.isEmpty {
                    HStack(spacing: 8) {
                        Image(systemName: "leaf.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(.green)
                        Text("System is idle")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                } else {
                    let maxCPU = max(10.0, processEnergy.topConsumers.first?.cpuPercent ?? 10.0)
                    VStack(spacing: 4) {
                        ForEach(processEnergy.topConsumers.prefix(5)) { app in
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
                                    .truncationMode(.tail)
                                    .frame(maxWidth: .infinity, alignment: .leading)

                                ZStack(alignment: .trailing) {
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
                                }
                                .frame(width: 52, height: 18, alignment: .trailing)

                                Text(String(format: "%.0f%%", app.cpuPercent))
                                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                                    .monospacedDigit()
                                    .lineLimit(1)
                                    .frame(width: 34, alignment: .trailing)
                            }
                            .frame(height: 20)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 2)
                            .hoverRowHighlight(hovered, cornerRadius: VoltBarMetrics.innerRadius)
                            .onHover { uiState.hoveredControl = $0 ? rowKey : (uiState.hoveredControl == rowKey ? nil : uiState.hoveredControl) }
                        }
                        Spacer(minLength: 0)
                    }
                }
            }
            // Fixed slot height prevents Battery Wear below from drifting up/down as live app rows change count.
            .frame(height: 128, alignment: .top)
            .transaction { $0.animation = nil }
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
            Group {
                if snap.isPluggedIn {
                    let wallIn = snap.powerTelemetry?.negotiatedInputW ?? (sysW + chargeW)
                    let loadW = snap.powerTelemetry?.systemLoadW ?? sysW
                    let total = max(0.1, loadW + max(0, chargeW))
                    let sysFrac = CGFloat(loadW / total)
                    let chgFrac = CGFloat(max(0, chargeW) / total)

                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            flowNode(icon: "powerplug.fill", label: "Wall In", value: String(format: "%.1f W", wallIn), color: .blue)
                            Image(systemName: "arrow.right")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(.tertiary)
                            flowNode(icon: "laptopcomputer", label: "System", value: String(format: "%.1f W", loadW), color: .primary)
                            if abs(battW) >= 0.2 {
                                Image(systemName: battW > 0 ? "plus" : "minus")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(.tertiary)
                                flowNode(
                                    icon: battW > 0 ? "battery.100percent.bolt" : "exclamationmark.triangle.fill",
                                    label: "Battery",
                                    value: String(format: "%+.1f W", battW),
                                    color: battW > 0 ? .green : .orange
                                )
                            }
                            Spacer(minLength: 0)
                        }
                        .frame(height: 36, alignment: .center)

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
                        .frame(height: 36, alignment: .center)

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
            .frame(minHeight: 52, alignment: .center)
            .transaction { $0.animation = nil }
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
                            HStack(spacing: 6) {
                                VStack(alignment: .leading, spacing: 0.5) {
                                    Text(dev.name)
                                        .font(.system(size: 10.5))
                                        .lineLimit(1)
                                    if let vendor = dev.vendor {
                                        Text(vendor)
                                            .font(.system(size: 9))
                                            .foregroundStyle(.tertiary)
                                            .lineLimit(1)
                                    }
                                }
                                Spacer()
                                Text(dev.currentLabel)
                                    .font(.system(size: 10, weight: .medium, design: .rounded))
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                            }
                            .padding(.leading, 18)
                        }
                        Text(snap.isPluggedIn ? "Estimated from USB 5V bus allocation." : "Bus-powered devices draw from battery while unplugged (5V estimate).")
                            .font(.system(size: 9))
                            .foregroundStyle(.tertiary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.leading, 18)
                    }
                }
            }
        }
    }

    private var batterySaverAuditCard: some View {
        let highCPU = processEnergy.topConsumers.filter { $0.isGUIApp && $0.cpuPercent >= 12.0 }
        let hasUSB = !hardwareContext.usbDevices.isEmpty
        let hasHDR = spikeExplainer.displayBadges.contains(where: { $0.id == "hdr" })
        let hasProMotion = spikeExplainer.hasProMotion120Hz
        let awakeOn = keepAwake.mode != .off
        let allClear = !awakeOn && highCPU.isEmpty && !hasUSB && !hasHDR && !hasProMotion

        return VoltCard(cornerRadius: VoltBarMetrics.cardRadius, padding: 11) {
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Label("Battery Saver Audit", systemImage: "checklist")
                        .font(.system(size: 11.5, weight: .semibold))
                    Spacer()
                    Button {
                        uiState.showBatteryAuditSheet = false
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                }

                if allClear {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.seal.fill").foregroundStyle(.green)
                        Text("All clear — running efficiently")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(.green)
                    }
                } else {
                    if awakeOn {
                        HStack {
                            Text("Keep Awake active (\(keepAwake.mode.title))")
                                .font(.system(size: 10.5))
                            Spacer()
                            Button {
                                Haptics.levelChange()
                                keepAwake.setMode(.off)
                            } label: {
                                Text("Turn Off")
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .foregroundStyle(.orange)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2.5)
                                    .background(Color.orange.opacity(0.14), in: Capsule())
                                    .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    ForEach(highCPU.prefix(3)) { app in
                        HStack {
                            Text("\(app.name) (\(Int(app.cpuPercent))% CPU)")
                                .font(.system(size: 10.5))
                                .lineLimit(1)
                            Spacer()
                            Button {
                                if let running = NSRunningApplication(processIdentifier: app.pid),
                                   running.bundleIdentifier != Bundle.main.bundleIdentifier {
                                    running.terminate()
                                }
                            } label: {
                                Text("Quit")
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .foregroundStyle(.red)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2.5)
                                    .background(Color.red.opacity(0.14), in: Capsule())
                                    .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    if hasUSB {
                        Text(String(format: "USB peripherals connected (~%.1fW est. 5V bus)", hardwareContext.totalUSBWattsAt5V))
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                    if hasHDR || hasProMotion {
                        let modeLabel = (hasHDR && hasProMotion) ? "XDR/HDR & 120Hz ProMotion" : (hasHDR ? "XDR / HDR" : "120Hz ProMotion")
                        Text("\(modeLabel) active — lowering brightness saves watts.")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                    Button {
                        let name = settings.lowPowerShortcutName.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "Toggle%20Low%20Power%20Mode"
                        if let url = URL(string: "shortcuts://run-shortcut?name=\(name)") {
                            NSWorkspace.shared.open(url)
                        }
                    } label: {
                        Text("Run Low Power Mode Shortcut")
                            .font(.system(size: 10, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 5)
                            .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                            .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var calibrationAssistantSection: some View {
        let calTs = settings.lastCalibrationTimestamp
        let daysAgo: Int? = calTs > 0 ? max(0, Int(Date().timeIntervalSince1970 - calTs) / 86400) : nil
        let statusText: String = {
            guard let days = daysAgo else { return "Not yet recorded" }
            if days == 0 { return "Calibrated today" }
            if days == 1 { return "Calibrated 1 day ago" }
            return "Calibrated \(days) days ago"
        }()
        let drift = CalibrationAssistant.driftPercent(for: snap)
        let st = calibration.state
        let needsNudge = (drift ?? 0) >= 4.0 && !st.isActive

        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 1.5) {
                    Text("Calibration")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(.primary)
                    Text(needsNudge ? String(format: "%@ · Drift %.1f%%", statusText, drift ?? 0) : statusText)
                        .font(.system(size: 10.5))
                        .foregroundStyle(needsNudge ? VoltPalette.onHoldAmber : .secondary)
                        .lineLimit(1)
                }
                Spacer()
                if st.isActive {
                    Button {
                        calibration.cancel()
                    } label: {
                        Text("Cancel")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Color.primary.opacity(0.06), in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                } else {
                    Button {
                        Haptics.levelChange()
                        calibration.start(snapshot: snap)
                    } label: {
                        Text(st.step == .completed ? "Run Again" : "Start Guide")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(Color.accentColor)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Color.accentColor.opacity(0.14), in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }

            if st.isActive {
                let steps: [(CalibrationProgress.Step, String)] = [
                    (.chargeTo100, "1. Charge to 100%"),
                    (.restAt100, "2. Rest plugged in 2h \(calibration.restRemainingText.map { "(\($0))" } ?? "")"),
                    (.dischargeTo10, "3. Use on battery to ~10%"),
                    (.rechargeTo100, "4. Recharge back to 100%")
                ]
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(steps, id: \.0.rawValue) { step, label in
                        let done = st.step.rawValue > step.rawValue
                        let current = st.step == step
                        HStack(spacing: 5) {
                            Image(systemName: done ? "checkmark.circle.fill" : (current ? "record.circle" : "circle"))
                                .font(.system(size: 9.5))
                                .foregroundStyle(done ? .green : (current ? Color.accentColor : .secondary))
                            Text(label)
                                .font(.system(size: 9.5, weight: current ? .semibold : .regular))
                                .foregroundStyle(current ? .primary : .secondary)
                        }
                    }
                }
            } else if st.step == .completed {
                let before = st.initialDriftPercent.map { String(format: "%.1f%%", $0) } ?? "—"
                let after = st.finalDriftPercent.map { String(format: "%.1f%%", $0) } ?? "—"
                Text("Completed · Drift \(before) → \(after)")
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(.green)
            }
        }
        .padding(.top, 2)
    }

    private var abBenchmarkCard: some View {
        VoltCard(cornerRadius: VoltBarMetrics.cardRadius, padding: 11) {
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Label("A/B Power Benchmark", systemImage: "scale.3d")
                        .font(.system(size: 11.5, weight: .semibold))
                    Spacer()
                    if abBenchmark.phase == .idle || abBenchmark.phase == .finished {
                        Picker("", selection: $abBenchmark.durationSeconds) {
                            Text("30s").tag(30)
                            Text("60s").tag(60)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(width: 86)
                    }
                }

                switch abBenchmark.phase {
                case .idle:
                    HStack(spacing: 6) {
                        TextField("Setup A", text: $abBenchmark.labelA)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 10))
                        TextField("Setup B", text: $abBenchmark.labelB)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 10))
                    }
                    Button {
                        Haptics.levelChange()
                        abBenchmark.startPhaseA { monitor.snapshot }
                    } label: {
                        Text("Start Measuring \(abBenchmark.labelA)")
                            .font(.system(size: 10.5, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 5)
                            .background(Color.accentColor.opacity(0.16), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                            .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    }
                    .buttonStyle(.plain)
                case .measuringA, .measuringB:
                    let lbl = abBenchmark.phase == .measuringA ? abBenchmark.labelA : abBenchmark.labelB
                    HStack {
                        Text(String(format: "Measuring %@ · %ds/%ds (%.1fW)", lbl, abBenchmark.elapsedSeconds, abBenchmark.durationSeconds, abBenchmark.liveWatts))
                            .font(.system(size: 10, weight: .medium))
                            .monospacedDigit()
                        Spacer()
                        Button("Cancel") { abBenchmark.cancel() }
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(.red)
                            .buttonStyle(.plain)
                    }
                    ProgressView(value: abBenchmark.progress)
                case .readyForB:
                    if let a = abBenchmark.resultA {
                        Text(String(format: "%@ avg: %.1fW · Switch to %@ now.", a.label, a.avgWatts, abBenchmark.labelB))
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                    HStack(spacing: 6) {
                        Button("Cancel") { abBenchmark.cancel() }
                            .font(.system(size: 10, weight: .medium))
                            .buttonStyle(.plain)
                        Spacer()
                        Button {
                            Haptics.levelChange()
                            abBenchmark.startPhaseB { monitor.snapshot }
                        } label: {
                            Text("Measure \(abBenchmark.labelB)")
                                .font(.system(size: 10, weight: .semibold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4.5)
                                .background(Color.accentColor.opacity(0.16), in: Capsule())
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                case .finished:
                    if let c = abBenchmark.comparison {
                        Text(c.summaryText)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.green)
                            .monospacedDigit()
                        HStack {
                            Button("Copy Result") { abBenchmark.copyResult() }
                                .font(.system(size: 9.5, weight: .semibold))
                                .buttonStyle(.plain)
                            Spacer()
                            Button("Run Again") { abBenchmark.cancel() }
                                .font(.system(size: 9.5, weight: .semibold))
                                .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    private var storageHelperSection: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text("50% Storage Mode Helper")
                        .font(.system(size: 12.5, weight: .medium))
                    Text("Alert at 48–52% for long-term storage")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Toggle("", isOn: $settings.storageHelperActive)
                    .toggleStyle(.switch)
                    .labelsHidden()
                    .controlSize(.mini)
            }
            if settings.storageHelperActive {
                let msg: String = {
                    if snap.percent > 52 { return "Unplug and use until ~50% (now \(snap.percent)%)." }
                    if snap.percent < 48 { return "Plug in to charge up to ~50% (now \(snap.percent)%)." }
                    return "50% target reached — safe to shut down and store!"
                }()
                HStack {
                    Text(msg)
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle((48...52).contains(snap.percent) ? Color.green : Color.secondary)
                    Spacer()
                    if (48...52).contains(snap.percent) {
                        Button("Done") { settings.storageHelperActive = false }
                            .font(.system(size: 9.5, weight: .semibold))
                            .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var wearVsAppleCurveSection: some View {
        let cycles = Double(max(0, snap.cycleCount))
        let expected = max(80.0, 100.0 - (cycles / 1000.0) * 20.0)
        let actual = Double(snap.headlineHealthPercent ?? 100)
        let delta = actual - expected
        let ahead = delta >= 0

        return VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text("vs. Apple Design Curve")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(String(format: "%@%.1f%% %@", ahead ? "+" : "−", abs(delta), ahead ? "ahead" : "behind"))
                    .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(ahead ? Color.green : VoltPalette.onHoldAmber)
                    .monospacedDigit()
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background((ahead ? Color.green : VoltPalette.onHoldAmber).opacity(0.14), in: Capsule())
            }
            Chart {
                LineMark(x: .value("Cycles", 0), y: .value("Expected", 100.0), series: .value("Ref", "Apple Ref"))
                    .foregroundStyle(Color.secondary.opacity(0.55))
                    .lineStyle(StrokeStyle(lineWidth: 1.2, dash: [3, 3]))
                LineMark(x: .value("Cycles", 1000), y: .value("Expected", 80.0), series: .value("Ref", "Apple Ref"))
                    .foregroundStyle(Color.secondary.opacity(0.55))
                    .lineStyle(StrokeStyle(lineWidth: 1.2, dash: [3, 3]))
                PointMark(x: .value("Cycles", min(1000, snap.cycleCount)), y: .value("Actual", actual))
                    .foregroundStyle(ahead ? Color.green : VoltPalette.onHoldAmber)
                    .symbolSize(44)
            }
            .chartXScale(domain: 0...1000)
            .chartYScale(domain: 70...102)
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .frame(height: 44)
        }
    }

    private var tripBudgetCard: some View {
        let active = settings.tripBudgetStatus(snapshot: snap)
        return VoltCard(cornerRadius: VoltBarMetrics.cardRadius, padding: 11) {
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Label("Trip Budget", systemImage: "airplane")
                        .font(.system(size: 11.5, weight: .semibold))
                    Spacer()
                    if let active {
                        let color: Color = active.isOverBudget ? VoltPalette.onHoldAmber : .green
                        Text(active.isOverBudget ? "Over Budget" : "On Track")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(color)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(color.opacity(0.15), in: Capsule())
                        Button {
                            Haptics.alignment()
                            settings.tripBudgetTargetEnd = 0
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                                .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .help("Clear Trip Budget")
                    } else {
                        Text("Reserve \(settings.tripBudgetReservePercent)%")
                            .font(.system(size: 9.5))
                            .foregroundStyle(.tertiary)
                    }
                }

                HStack(spacing: 6) {
                    ForEach([2, 4, 6, 8], id: \.self) { hrs in
                        Button {
                            Haptics.alignment()
                            settings.tripBudgetTargetEnd = Date().addingTimeInterval(TimeInterval(hrs * 3600)).timeIntervalSince1970
                        } label: {
                            Text("\(hrs)h")
                                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 4.5)
                                .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                                .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }

                if let active {
                    Text(String(format: "%@ · Target ≤ %.1fW · Now %.1fW (floor %d%%)", active.remainingLabel, active.targetW, active.currentW, settings.tripBudgetReservePercent))
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
        }
    }

    private var preventingSleepCard: some View {
        VoltCard(cornerRadius: VoltBarMetrics.cardRadius, padding: 11) {
            VStack(alignment: .leading, spacing: 6) {
                Button {
                    Haptics.alignment()
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                        uiState.sleepBlockersPowerExpanded.toggle()
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: uiState.sleepBlockersPowerExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 12)
                        Text("Preventing Sleep")
                            .font(.system(size: 11.5, weight: .semibold))
                        Spacer()
                        Text(sleepBlockers.blockers.isEmpty ? "Clear" : "\(sleepBlockers.blockers.count)")
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                            .foregroundStyle(sleepBlockers.blockers.isEmpty ? Color.green : VoltPalette.onHoldAmber)
                            .monospacedDigit()
                    }
                    .padding(.vertical, 2)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if uiState.sleepBlockersPowerExpanded {
                    if sleepBlockers.blockers.isEmpty {
                        CalmEmptyState(symbol: "moon.zzz", caption: "No active sleep blockers")
                            .padding(.vertical, -8)
                    } else {
                        VStack(spacing: 5) {
                            ForEach(sleepBlockers.blockers.prefix(6)) { b in
                                HStack(spacing: 7) {
                                    if let icon = b.icon {
                                        Image(nsImage: icon).resizable().frame(width: 15, height: 15)
                                    } else {
                                        Image(systemName: b.isVoltBar ? "bolt.fill" : "moon.zzz.fill")
                                            .font(.system(size: 10))
                                            .foregroundStyle(b.isVoltBar ? Color.accentColor : .secondary)
                                            .frame(width: 15)
                                    }
                                    VStack(alignment: .leading, spacing: 0.5) {
                                        HStack(spacing: 4) {
                                            Text(b.processName)
                                                .font(.system(size: 10.5, weight: .semibold))
                                                .lineLimit(1)
                                            if b.isVoltBar {
                                                Text("VoltBar")
                                                    .font(.system(size: 8.5, weight: .bold))
                                                    .foregroundStyle(Color.accentColor)
                                                    .padding(.horizontal, 4)
                                                    .padding(.vertical, 1)
                                                    .background(Color.accentColor.opacity(0.14), in: Capsule())
                                            }
                                        }
                                        Text("\(b.assertionType) · \(b.reason)")
                                            .font(.system(size: 9))
                                            .foregroundStyle(.tertiary)
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                    if let dur = b.formattedDuration {
                                        Text(dur)
                                            .font(.system(size: 9.5, weight: .medium))
                                            .foregroundStyle(.secondary)
                                            .monospacedDigit()
                                    }
                                }
                                .padding(.leading, 14)
                            }
                        }
                    }
                }
            }
        }
    }

    private var thermalSensorsSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                Haptics.alignment()
                withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                    uiState.fansThermalsExpanded.toggle()
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: uiState.fansThermalsExpanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 12)
                    Text("Thermal Sensors")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.primary)
                    Spacer()
                    Text("\(snap.thermalSensors.count)")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                .padding(.vertical, 2)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if uiState.fansThermalsExpanded {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 5) {
                    ForEach(snap.thermalSensors) { sensor in
                        HStack {
                            Text(sensor.label)
                                .font(.system(size: 9.5))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            Spacer()
                            Text(settings.tempUnit.format(sensor.celsius, decimals: 0))
                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                        }
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4)
                        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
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
                                    let shownCharger = settings.demoModeEnabled
                                        ? (profile.ratedWatts >= 85 ? "96W USB-C Charger" : "65W GaN Brick")
                                        : profile.displayName
                                    let stab = profile.stabilityGrade
                                    let gradeColor: Color = {
                                        if stab.grade.hasPrefix("A") { return .green }
                                        if stab.grade == "B" { return .cyan }
                                        if stab.grade == "C" { return VoltPalette.onHoldAmber }
                                        return VoltPalette.coralRed
                                    }()
                                    Text(shownCharger)
                                        .font(.system(size: 11, weight: .semibold))
                                        .lineLimit(1)
                                    Text(stab.grade)
                                        .font(.system(size: 8.5, weight: .bold, design: .rounded))
                                        .foregroundStyle(gradeColor)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(gradeColor.opacity(0.16), in: Capsule())
                                    Spacer()
                                    Text(profile.ratedWatts > 0 ? "\(profile.ratedWatts)W" : "USB")
                                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                                        .foregroundStyle(.secondary)
                                        .monospacedDigit()
                                }
                                Text(profile.stabilityGrade.summary)
                                    .font(.system(size: 8.5, weight: .medium))
                                    .foregroundStyle(.secondary)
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
                    .lineLimit(1)
            }
            Text(value)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(minWidth: 52, alignment: .leading)
        }
        .transaction { $0.animation = nil }
    }

    private func statRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer()
            Text(value)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .transaction { $0.animation = nil }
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
