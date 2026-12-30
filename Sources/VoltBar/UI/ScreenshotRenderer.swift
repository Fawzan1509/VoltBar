import AppKit
import SwiftUI
import VoltBarCore

/// Deterministic offscreen Retina (`2×`) screenshot generator triggered by `VoltBar --render-screenshots <dir>`.
/// Never touches real user `history.jsonl`, `health_log.jsonl`, or `UserDefaults`.
@MainActor
enum ScreenshotRenderer {
    static func run(outputDirectory: String) -> Int32 {
        let outURL = URL(fileURLWithPath: outputDirectory, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: outURL, withIntermediateDirectories: true)
        } catch {
            fputs("VoltBar: failed to create screenshot directory: \(error.localizedDescription)\n", stderr)
            return 1
        }

        let suiteName = "local.voltbar.screenshots.\(UUID().uuidString)"
        let ephemeralDefaults = UserDefaults(suiteName: suiteName)!
        defer { ephemeralDefaults.removePersistentDomain(forName: suiteName) }

        let settings = AppSettings(userDefaults: ephemeralDefaults)
        settings.liquidGlassEnabled = true
        settings.dynamicGlassTint = false
        settings.appearanceMode = .dark
        settings.hasCompletedWelcome = true
        settings.localSyncEnabled = true

        let uiState = UIState()
        uiState.popoverVisible = true
        uiState.historyMetric = .power
        uiState.powerBudgetExpanded = false
        uiState.cellVoltagesExpanded = true
        uiState.savedChargersExpanded = true

        let accessibility = AccessibilityMonitor()
        let sparkleUpdater = SparkleUpdater()
        let notchHUD = NotchHUDController(accessibility: accessibility)

        let now = Date()
        var snap = BatterySnapshot()
        snap.timestamp = now
        snap.hasBattery = true
        snap.percent = 68
        snap.isPluggedIn = true
        snap.isCharging = true
        snap.isFullyCharged = false
        snap.isLowPowerMode = false
        snap.thermalState = .nominal
        snap.timeToFullMinutes = 48
        snap.ewmaChargeW = 42.4
        snap.designCapacitymAh = 5780
        snap.rawMaxCapacitymAh = 5144
        snap.nominalCapacitymAh = 5210
        snap.currentChargemAh = 3498
        snap.appleHealthPercent = 91
        snap.cycleCount = 284
        snap.designCycleCount = 1000
        snap.manufactureDate = Calendar.current.date(byAdding: .month, value: -18, to: now)
        snap.voltageV = 12.14
        snap.amperageA = 3.49
        snap.smcAvailable = true
        snap.smcVoltageV = 12.14
        snap.smcAmperageA = 3.49
        snap.smcSystemPowerW = 14.8
        snap.smcTemperatureC = 33.2
        snap.fanRPMs = [2140, 2120]
        snap.adapter = PowerAdapterInfo(watts: 96, name: "96W USB-C Power Adapter", voltageV: 20.0, amperageA: 4.8)
        snap.powerTelemetry = PowerTelemetryInfo(systemVoltageInV: 20.0, systemCurrentInA: 2.86, systemLoadW: 14.8)
        snap.cellVoltages = CellVoltageInfo(millivolts: [4045, 4049, 4047])
        snap.lifetimeStats = LifetimeStats(
            totalOperatingHours: 1420,
            maxTemperatureC: 43.2,
            minTemperatureC: 15.8,
            maxChargeCurrentA: 6.4,
            maxDischargeCurrentA: 7.9
        )

        let lastCharge = ChargeSession(
            startTime: now.addingTimeInterval(-3600 * 5),
            endTime: now.addingTimeInterval(-3600 * 4.43),
            startPercent: 32,
            endPercent: 80,
            averageWatts: 41.0,
            peakTempC: 35.8
        )
        let monitor = BatteryMonitor(previewSnapshot: snap, lastChargeSession: lastCharge)

        // Smooth 24h history with Discharging -> Charging -> On Hold -> Charging segments
        var histSamples: [HistorySample] = []
        for i in stride(from: 48, through: 0, by: -1) {
            let t = now.addingTimeInterval(-Double(i) * 1800)
            let pct: Int
            let plugged: Bool
            let charging: Bool
            let pw: Double
            let temp: Double
            if i > 30 {
                pct = max(28, 92 - (48 - i) * 3)
                plugged = false
                charging = false
                pw = -9.4 - Double(i % 4) * 1.1
                temp = 29.8 + Double(48 - i) * 0.14
            } else if i > 18 {
                pct = min(80, 38 + (30 - i) * 3)
                plugged = true
                charging = true
                pw = 38.0 - Double(30 - i) * 1.2
                temp = 34.5 + Double(i % 3) * 0.4
            } else if i > 8 {
                pct = 80
                plugged = true
                charging = false
                pw = 0.0
                temp = 31.2
            } else {
                pct = min(68, 52 + (8 - i) * 2)
                plugged = true
                charging = true
                pw = 42.4
                temp = 33.2
            }
            histSamples.append(HistorySample(
                timestamp: t,
                percent: pct,
                isPluggedIn: plugged,
                isCharging: charging,
                powerW: pw,
                temperatureC: temp,
                healthPercent: 91
            ))
        }
        let careScore = BatteryCareScore(score: 92, heatMinutes: 14, deepDrops: 0, floatHours: 1.5, computedAt: now)
        let history = HistoryStore(previewSamples: histSamples, careScore: careScore)

        // 35 days of health entries so Health Trend sparkline + 80% Service Horizon render cleanly
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd"
        let healthEntries: [HealthLogEntry] = (0..<35).reversed().map { offset in
            let d = Calendar.current.date(byAdding: .day, value: -offset, to: now)!
            let pct = 93 - Int(Double(35 - offset) * 0.07)
            return HealthLogEntry(
                date: df.string(from: d),
                macosHealthPercent: pct,
                rawHealthPercent: max(88, pct - 2),
                fullChargeMah: 5260 - (35 - offset) * 3,
                designMah: 5780,
                cycleCount: 256 + offset
            )
        }
        let healthLog = HealthLogStore(previewEntries: healthEntries)

        let adapterProfiles = AdapterProfileStore(previewProfiles: [
            AdapterProfile(
                id: "96w-desk",
                displayName: "Desk 96W USB-C",
                originalName: "96W USB-C Power Adapter",
                manufacturer: "Apple Inc.",
                modelID: "0x0001",
                ratedWatts: 96,
                peakObservedW: 68.4,
                avgChargeTempSumC: 34.1 * 18,
                avgChargeTempCount: 18,
                sessionCount: 18,
                lastUsed: now
            )
        ])
        let webhooks = WebhookManager()
        let hardwareContext = HardwareContextMonitor()
        let appWattage = AppWattageTracker(previewEntries: [
            AppWattageEntry(bundleID: "com.apple.dt.Xcode", appName: "Xcode", totalWattSeconds: 18 * 1800, sampleCount: 60, totalSeconds: 1800, lastSeen: now),
            AppWattageEntry(bundleID: "com.apple.Safari", appName: "Safari", totalWattSeconds: 11 * 1200, sampleCount: 40, totalSeconds: 1200, lastSeen: now)
        ])
        let spikeExplainer = SpikeExplainer(previewExplanation: nil, previewBadges: [
            DisplayPowerBadge(id: "hz120", label: "120Hz ProMotion", systemImage: "sparkles.tv", tooltip: "120Hz active", isWarning: false)
        ])
        let calibration = CalibrationAssistant(previewState: CalibrationProgress())
        let companionServer = CompanionServer(settings: settings, snapshotProvider: { snap }, keepAwakeProvider: { ("Off", nil) })
        let calendarNudge = CalendarNudgeManager(notchHUD: notchHUD)
        let abBenchmark = ABPowerBenchmark()
        let cloudSync = CloudSettingsSync()
        let sleepBlockers = SleepBlockerInspector()
        let chargingJournal = ChargingJournalStore(previewEntries: [
            ChargingJournalEntry(
                startTime: now.addingTimeInterval(-3600 * 5),
                endTime: now.addingTimeInterval(-3600 * 4.4),
                startPercent: 32,
                endPercent: 80,
                whAdded: 31.2,
                peakWatts: 62.4,
                avgWatts: 41.0,
                peakTempC: 35.8,
                adapterName: "96W USB-C",
                adapterWatts: 96
            )
        ])
        let peripheralHistory = PeripheralHistoryStore(previewForecasts: [:])
        let keepAwakePreview = KeepAwakeManager()
        let automationEngine = AutomationEngine(settings: settings, keepAwake: keepAwakePreview, notchHUD: notchHUD)
        let nvmeReader = NVMeSMARTReader()
        let stressTester = ChargerStressTester()
        let sessionApps = SessionAppTracker()
        let airPods = PeripheralDevice(
            id: "preview-airpods-pro-2",
            name: "AirPods Pro 2",
            kind: .airPods,
            batteryPercent: nil,
            leftPercent: 92,
            rightPercent: 88,
            casePercent: 74,
            leftCharging: true,
            rightCharging: false,
            caseCharging: false,
            source: "Proximity"
        )
        let peripherals = PeripheralMonitor(previewDevices: [airPods])
        let localSync = LocalSyncManager(previewMacs: [
            NearbyMac(
                id: "studio-mbp",
                name: "Studio MacBook Pro",
                modelClass: "MacBook",
                percent: 84,
                isPluggedIn: true,
                isCharging: false,
                isOnHold: true,
                watts: 0,
                lastUpdated: now
            )
        ])
        let sleepSession = SleepSession(
            sleepStart: now.addingTimeInterval(-3600 * 8),
            wakeTime: now.addingTimeInterval(-3600 * 1),
            startPercent: 94,
            endPercent: 91,
            percentLost: 3,
            mAhLost: 156,
            durationSeconds: 7 * 3600,
            darkWakeCount: 2,
            wakeReasons: ["Bluetooth", "Network / Power Nap"]
        )
        let sleepTracker = SleepDrainTracker(previewLastSession: sleepSession)
        let processEnergy = ProcessEnergyMonitor(previewConsumers: [
            EnergyConsumer(pid: 101, name: "Xcode", cpuPercent: 44, icon: nil, isGUIApp: true),
            EnergyConsumer(pid: 102, name: "Safari", cpuPercent: 21, icon: nil, isGUIApp: true),
            EnergyConsumer(pid: 103, name: "Ghostty", cpuPercent: 14, icon: nil, isGUIApp: true),
            EnergyConsumer(pid: 104, name: "Figma", cpuPercent: 9, icon: nil, isGUIApp: true),
            EnergyConsumer(pid: 105, name: "WindowServer", cpuPercent: 6, icon: nil, isGUIApp: false)
        ])
        let keepAwake = KeepAwakeManager()

        let tabs: [(AppTab, String)] = [
            (.overview, "overview.png"),
            (.history, "history.png"),
            (.devices, "devices.png"),
            (.power, "power.png"),
            (.settings, "settings.png")
        ]

        var allOK = true
        for (tab, filename) in tabs {
            settings.selectedTab = tab
            let root = ScreenshotPopoverShell(
                tab: tab,
                accent: VoltPalette.batteryAccent(for: snap, colorScheme: .dark),
                footerText: "96W Adapter · Fast Charge"
            ) {
                switch tab {
                case .overview: OverviewTab()
                case .history: HistoryTab()
                case .devices: DevicesTab()
                case .power: PowerTab()
                case .settings: SettingsTab()
                }
            }
            .environmentObject(settings)
            .environmentObject(uiState)
            .environmentObject(accessibility)
            .environmentObject(sparkleUpdater)
            .environmentObject(notchHUD)
            .environmentObject(monitor)
            .environmentObject(history)
            .environmentObject(healthLog)
            .environmentObject(adapterProfiles)
            .environmentObject(webhooks)
            .environmentObject(hardwareContext)
            .environmentObject(appWattage)
            .environmentObject(spikeExplainer)
            .environmentObject(calibration)
            .environmentObject(companionServer)
            .environmentObject(calendarNudge)
            .environmentObject(abBenchmark)
            .environmentObject(cloudSync)
            .environmentObject(sleepBlockers)
            .environmentObject(chargingJournal)
            .environmentObject(peripheralHistory)
            .environmentObject(automationEngine)
            .environmentObject(nvmeReader)
            .environmentObject(stressTester)
            .environmentObject(sessionApps)
            .environmentObject(localSync)
            .environmentObject(sleepTracker)
            .environmentObject(peripherals)
            .environmentObject(processEnergy)
            .environmentObject(keepAwake)
            .environment(\.colorScheme, .dark)

            if !savePNG(view: root, to: outURL.appendingPathComponent(filename)) {
                allOK = false
            }
        }

        // Dynamic Island Compact Wing preview
        let compactModel = NotchHUDViewModel()
        compactModel.metrics = NotchMetrics(
            screenFrame: NSRect(x: 0, y: 0, width: 1512, height: 982),
            visibleFrame: NSRect(x: 0, y: 0, width: 1512, height: 944),
            hasNotch: true,
            isBuiltin: true,
            presentationStyle: .builtInNotch,
            notchWidth: 185,
            notchHeight: 38,
            hostWidth: 480,
            hostHeight: 82
        )
        compactModel.event = .compact(
            id: "shot.plug",
            icon: "bolt.fill",
            accent: .green,
            leftText: "80%",
            rightText: "96W",
            rightAccentText: "Fast",
            duration: 3.0
        )
        compactModel.isExpanded = true
        compactModel.contentVisible = true
        let compactView = NotchIslandView(model: compactModel, onHoverChanged: { _ in }, onDismiss: {})
            .background(Color(red: 0.14, green: 0.18, blue: 0.28))
        if !savePNG(view: compactView, to: outURL.appendingPathComponent("notch-hud-compact.png")) {
            allOK = false
        }

        // Dynamic Island Expanded Island preview
        let expandedModel = NotchHUDViewModel()
        expandedModel.metrics = NotchMetrics(
            screenFrame: NSRect(x: 0, y: 0, width: 1512, height: 982),
            visibleFrame: NSRect(x: 0, y: 0, width: 1512, height: 944),
            hasNotch: true,
            isBuiltin: true,
            presentationStyle: .builtInNotch,
            notchWidth: 185,
            notchHeight: 38,
            hostWidth: 480,
            hostHeight: 152
        )
        expandedModel.event = .airPods(device: airPods)
        expandedModel.isExpanded = true
        expandedModel.contentVisible = true
        let expandedView = NotchIslandView(model: expandedModel, onHoverChanged: { _ in }, onDismiss: {})
            .background(Color(red: 0.14, green: 0.18, blue: 0.28))
        if !savePNG(view: expandedView, to: outURL.appendingPathComponent("notch-hud-expanded.png")) {
            allOK = false
        }

        // External Monitor Floating Island previews (zero fake camera gap)
        let extCompactModel = NotchHUDViewModel()
        extCompactModel.metrics = NotchMetrics(
            screenFrame: NSRect(x: 0, y: 0, width: 1920, height: 1080),
            visibleFrame: NSRect(x: 0, y: 0, width: 1920, height: 1055),
            hasNotch: false,
            isBuiltin: false,
            presentationStyle: .externalFloatingIsland,
            notchWidth: 0,
            notchHeight: 0,
            hostWidth: 480,
            hostHeight: 74
        )
        extCompactModel.event = compactModel.event
        extCompactModel.isExpanded = true
        extCompactModel.contentVisible = true
        let extCompactView = NotchIslandView(model: extCompactModel, onHoverChanged: { _ in }, onDismiss: {})
            .background(Color(red: 0.14, green: 0.18, blue: 0.28))
        if !savePNG(view: extCompactView, to: outURL.appendingPathComponent("external-island-compact.png")) {
            allOK = false
        }

        let extExpandedModel = NotchHUDViewModel()
        extExpandedModel.metrics = NotchMetrics(
            screenFrame: NSRect(x: 0, y: 0, width: 1920, height: 1080),
            visibleFrame: NSRect(x: 0, y: 0, width: 1920, height: 1055),
            hasNotch: false,
            isBuiltin: false,
            presentationStyle: .externalFloatingIsland,
            notchWidth: 0,
            notchHeight: 0,
            hostWidth: 480,
            hostHeight: 118
        )
        extExpandedModel.event = .airPods(device: airPods)
        extExpandedModel.isExpanded = true
        extExpandedModel.contentVisible = true
        let extExpandedView = NotchIslandView(model: extExpandedModel, onHoverChanged: { _ in }, onDismiss: {})
            .background(Color(red: 0.14, green: 0.18, blue: 0.28))
        if !savePNG(view: extExpandedView, to: outURL.appendingPathComponent("external-island-expanded.png")) {
            allOK = false
        }

        return allOK ? 0 : 1
    }

    private static func savePNG<V: View>(view: V, to url: URL) -> Bool {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2.0
        guard let nsImage = renderer.nsImage,
              let tiff = nsImage.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else {
            fputs("VoltBar: failed to render \(url.lastPathComponent)\n", stderr)
            return false
        }
        do {
            try png.write(to: url, options: .atomic)
            return true
        } catch {
            fputs("VoltBar: failed to write \(url.lastPathComponent): \(error.localizedDescription)\n", stderr)
            return false
        }
    }
}

/// Offscreen popover shell avoiding `NSScrollView` / `GlassEffectContainer` so `ImageRenderer`
/// rasterizes every tab's cards, charts, rings, and controls sharply at `2×` Retina.
private struct ScreenshotPopoverShell<Content: View>: View {
    var tab: AppTab
    var accent: Color
    var footerText: String
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 7) {
                HStack(spacing: 6) {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 22, height: 22)
                        .background(accent.gradient, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    Text("VoltBar")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                }
                Spacer()
                HStack(spacing: 4) {
                    Image(systemName: "sparkles").font(.system(size: 10.5, weight: .semibold))
                    Text("Glass").font(.system(size: 10.5, weight: .semibold))
                }
                .foregroundStyle(Color.accentColor)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(Color.accentColor.opacity(0.18), in: Capsule())

                Image(systemName: "pin")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.75))
                    .frame(width: 26, height: 26)
                    .background(Color.white.opacity(0.09), in: Circle())

                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.75))
                    .frame(width: 26, height: 26)
                    .background(Color.white.opacity(0.09), in: Circle())
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)
            .padding(.bottom, 8)

            HStack(spacing: 2) {
                ForEach(AppTab.allCases) { item in
                    let isSelected = item == tab
                    VStack(spacing: 2) {
                        Image(systemName: item.systemImage)
                            .font(.system(size: 11.5, weight: isSelected ? .semibold : .regular))
                        Text(item.title)
                            .font(.system(size: 9.5, weight: isSelected ? .semibold : .medium))
                    }
                    .foregroundStyle(isSelected ? Color.white : Color.white.opacity(0.68))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.vertical, 5)
                    .background(
                        isSelected ? Color.white.opacity(0.16) : Color.clear,
                        in: RoundedRectangle(cornerRadius: VoltBarMetrics.innerRadius, style: .continuous)
                    )
                }
            }
            .frame(height: 42)
            .padding(VoltBarMetrics.tabBarInset)
            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: VoltBarMetrics.cardRadius, style: .continuous))
            .padding(.horizontal, 12)
            .padding(.bottom, 10)

            Divider().opacity(0.25)

            Color.clear
                .overlay(alignment: .top) {
                    content()
                        .padding(.horizontal, 14)
                        .padding(.top, 12)
                        .padding(.bottom, 16)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .top)
                }
                .clipped()
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider().opacity(0.25)

            HStack {
                HStack(spacing: 5) {
                    Circle().fill(Color.green).frame(width: 6, height: 6)
                    Text(footerText)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.75))
                        .monospacedDigit()
                }
                Spacer()
                Text("Quit")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.75))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
        }
        .frame(width: VoltBarMetrics.panelWidth, height: VoltBarMetrics.panelHeight)
        .background(
            LinearGradient(
                colors: [Color(red: 0.11, green: 0.14, blue: 0.21), Color(red: 0.08, green: 0.10, blue: 0.16)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .overlay(
            RoundedRectangle(cornerRadius: VoltBarMetrics.panelRadius, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(0.32), Color.white.opacity(0.08)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.0
                )
        )
        .clipShape(RoundedRectangle(cornerRadius: VoltBarMetrics.panelRadius, style: .continuous))
    }
}
