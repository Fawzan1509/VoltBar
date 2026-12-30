import AppKit
import Combine
import ServiceManagement
import VoltBarCore
import WidgetKit

final class VoltBarApp: NSObject, NSApplicationDelegate {
    private static let openPopoverNotification = Notification.Name("local.voltbar.app.openPopover")

    private var settings: AppSettings!
    private var uiState: UIState!
    private var accessibility: AccessibilityMonitor!
    private var sparkleUpdater: SparkleUpdater!
    private var history: HistoryStore!
    private var historyCache: HistoryWindowCache!
    private var healthLog: HealthLogStore!
    private var adapterProfiles: AdapterProfileStore!
    private var webhooks: WebhookManager!
    private var hardwareContext: HardwareContextMonitor!
    private var appWattage: AppWattageTracker!
    private var spikeExplainer: SpikeExplainer!
    private var calibration: CalibrationAssistant!
    private var companionServer: CompanionServer!
    private var calendarNudge: CalendarNudgeManager!
    private var abBenchmark: ABPowerBenchmark!
    private var cloudSync: CloudSettingsSync!
    private var onboardingController: OnboardingWindowController!
    private var upsOnBatteryLatched = Set<String>()
    private var throttleSince: Date? = nil
    private var throttleAlertLatched = false
    private var storageAlertLatched = false
    private var sleepBlockers: SleepBlockerInspector!
    private var chargingJournal: ChargingJournalStore!
    private var peripheralHistory: PeripheralHistoryStore!
    private var automationEngine: AutomationEngine!
    private var burnRateOverlay: BurnRateOverlayController!
    private var pinnedActivityPill: PinnedActivityPillController!
    private var nvmeReader: NVMeSMARTReader!
    private var stressTester: ChargerStressTester!
    private var sessionApps: SessionAppTracker!
    private var hudController: FloatingHUDController!
    private var notchHUD: NotchHUDController!
    private var plugHUD: PlugHUDController!
    private var criticalController: CriticalAlertController!
    private var airpodsHUD: AirPodsConnectHUD!
    private var localSync: LocalSyncManager!
    private var alerts: AlertManager!
    private var monitor: BatteryMonitor!
    private var sleepTracker: SleepDrainTracker!
    private var peripherals: PeripheralMonitor!
    private var processEnergy: ProcessEnergyMonitor!
    private var keepAwake: KeepAwakeManager!
    private var panelController: MenuBarPanelController!
    private var cancellables = Set<AnyCancellable>()
    private var lastWidgetReloadKey: String = ""
    private var lastKeepAwakeMode: AwakeMode?
    private var widgetCommandObserver: NSObjectProtocol?
    private var openPopoverObserver: NSObjectProtocol?

    deinit {
        if let obs = widgetCommandObserver {
            DistributedNotificationCenter.default().removeObserver(obs)
        }
        if let obs = openPopoverObserver {
            DistributedNotificationCenter.default().removeObserver(obs)
        }
    }

    func applicationWillFinishLaunching(_ notification: Notification) {
        // Single-instance guard: notify existing instance to open its popover and exit before creating a second NSStatusItem.
        let bundleID = Bundle.main.bundleIdentifier ?? "local.voltbar.app"
        let myPID = ProcessInfo.processInfo.processIdentifier
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
            .filter { $0.processIdentifier != myPID && !$0.isTerminated }
        if !others.isEmpty {
            DistributedNotificationCenter.default().postNotificationName(
                Self.openPopoverNotification,
                object: nil,
                userInfo: nil,
                deliverImmediately: true
            )
            NSApp.terminate(nil)
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        settings = AppSettings()
        settings.launchAtLogin = (SMAppService.mainApp.status == .enabled)
        uiState = UIState()
        accessibility = AccessibilityMonitor()
        sparkleUpdater = SparkleUpdater()
        history = HistoryStore()
        historyCache = HistoryWindowCache()
        healthLog = HealthLogStore()
        adapterProfiles = AdapterProfileStore()
        webhooks = WebhookManager()
        hardwareContext = HardwareContextMonitor()
        appWattage = AppWattageTracker()
        spikeExplainer = SpikeExplainer()
        sleepBlockers = SleepBlockerInspector()
        chargingJournal = ChargingJournalStore()
        peripheralHistory = PeripheralHistoryStore()
        nvmeReader = NVMeSMARTReader()
        stressTester = ChargerStressTester()
        sessionApps = SessionAppTracker()
        hudController = FloatingHUDController(settings: settings)
        notchHUD = NotchHUDController(accessibility: accessibility, settings: settings)
        calibration = CalibrationAssistant(settings: settings, notchHUD: notchHUD)
        calendarNudge = CalendarNudgeManager(notchHUD: notchHUD)
        abBenchmark = ABPowerBenchmark()
        cloudSync = CloudSettingsSync()
        onboardingController = OnboardingWindowController()
        plugHUD = PlugHUDController(settings: settings, accessibility: accessibility, notchHUD: notchHUD)
        criticalController = CriticalAlertController(settings: settings)
        airpodsHUD = AirPodsConnectHUD(settings: settings, notchHUD: notchHUD)
        localSync = LocalSyncManager()
        alerts = AlertManager(
            settings: settings,
            hudController: hudController,
            criticalController: criticalController,
            notchHUD: notchHUD,
            webhooks: webhooks
        )
        peripherals = PeripheralMonitor()
        peripherals.setUSBCheckEnabled(settings.usbIosDeviceCheckEnabled)
        processEnergy = ProcessEnergyMonitor()
        keepAwake = KeepAwakeManager()
        automationEngine = AutomationEngine(settings: settings, keepAwake: keepAwake, notchHUD: notchHUD)
        burnRateOverlay = BurnRateOverlayController(settings: settings) { [weak self] in
            self?.settings.selectedTab = .power
            self?.panelController?.openPanel()
        }
        pinnedActivityPill = PinnedActivityPillController(
            settings: settings,
            onOpenPower: { [weak self] in
                self?.settings.selectedTab = .power
                self?.panelController?.openPanel()
            },
            onStop: { [weak self] in
                guard let self else { return }
                if self.stressTester.isRunning {
                    self.stressTester.stop(savePartial: true)
                } else if self.keepAwake.mode != .off {
                    self.keepAwake.setMode(.off)
                } else {
                    self.settings.pinnedActivityPillEnabled = false
                }
                self.pinnedActivityPill.hide()
            }
        )

        localSync.onNearbyMacsChanged = { [weak self] macs in
            guard let self else { return }
            self.alerts.evaluateNearbyMacs(macs, settings: self.settings)
            if let monitor = self.monitor {
                self.writeWidgetSnapshot(from: monitor.snapshot, forceReload: false)
            }
        }

        peripherals.$devices
            .receive(on: RunLoop.main)
            .sink { [weak self] devs in
                guard let self else { return }
                self.peripheralHistory.record(devices: devs) { dev, days in
                    if self.settings.peripheralLowDaysAlertEnabled {
                        self.alerts.notifyPeripheralLowDays(device: dev, days: days)
                    }
                }
            }
            .store(in: &cancellables)

        settings.$usbIosDeviceCheckEnabled
            .sink { [weak self] enabled in
                self?.peripherals.setUSBCheckEnabled(enabled)
            }
            .store(in: &cancellables)

        settings.$airpodsConnectHudEnabled
            .sink { [weak self] enabled in
                self?.airpodsHUD.setEnabled(enabled)
            }
            .store(in: &cancellables)

        settings.$localSyncEnabled
            .sink { [weak self] enabled in
                guard let self, let monitor = self.monitor else { return }
                self.localSync.setEnabled(enabled, snapshot: monitor.snapshot)
                if enabled && self.settings.selectedTab == .devices && self.uiState.popoverVisible {
                    self.localSync.startBrowsing()
                }
            }
            .store(in: &cancellables)

        settings.$companionServerEnabled
            .sink { [weak self] enabled in
                self?.companionServer?.setEnabled(enabled)
            }
            .store(in: &cancellables)

        settings.$companionServerPort
            .sink { [weak self] _ in
                self?.companionServer?.restartIfRunning()
            }
            .store(in: &cancellables)

        settings.$shellCacheEnabled
            .sink { enabled in
                if !enabled {
                    ShellPromptCache.cleanup()
                }
            }
            .store(in: &cancellables)

        uiState.$showOnboardingRequested
            .sink { [weak self] show in
                guard let self, show else { return }
                self.uiState.showOnboardingRequested = false
                self.onboardingController.show(settings: self.settings, notchHUD: self.notchHUD)
            }
            .store(in: &cancellables)

        keepAwake.$mode
            .sink { [weak self] mode in
                guard let self else { return }
                let prev = self.lastKeepAwakeMode
                self.lastKeepAwakeMode = mode
                guard let monitor = self.monitor else { return }
                self.writeWidgetSnapshot(from: monitor.snapshot, forceReload: true)
                if let prev, prev != mode, self.settings.hudStyle == .notch, self.settings.floatingHudAlertsEnabled {
                    self.notchHUD.show(.compact(
                        id: "vb.keepawake",
                        icon: mode.systemImage,
                        accent: mode == .off ? .secondary : VoltPalette.onHoldAmber,
                        leftText: mode == .off ? "Sleep" : "Awake",
                        rightText: mode == .off ? "Normal" : mode.title,
                        rightAccentText: nil,
                        duration: 2.5
                    ))
                }
                self.pinnedActivityPill.update(snapshot: monitor.snapshot, keepAwake: self.keepAwake, stressTester: self.stressTester)
            }
            .store(in: &cancellables)

        widgetCommandObserver = DistributedNotificationCenter.default().addObserver(
            forName: WidgetSnapshotStore.keepAwakeNotificationName,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let self else { return }
            let enabled = (note.userInfo?["enabled"] as? Bool)
                ?? UserDefaults(suiteName: WidgetSnapshotStore.appGroupID)?.bool(forKey: WidgetSnapshotStore.keepAwakeCommandKey)
                ?? false
            self.keepAwake.setMode(enabled ? .mac : .off)
        }

        openPopoverObserver = DistributedNotificationCenter.default().addObserver(
            forName: Self.openPopoverNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.panelController?.openPanel()
        }

        monitor = BatteryMonitor(
            fastPollingForMenuBar: settings.menuBarMode.requiresFastPolling
        ) { [weak self] snap in
            guard let self else { return }
            self.history.record(snap, settings: self.settings)
            self.history.compactHistoryIfNeeded(isPluggedIn: snap.isPluggedIn)
            self.healthLog.record(snap)
            self.adapterProfiles.record(snapshot: snap)
            self.sessionApps.updatePowerState(isPluggedIn: snap.isPluggedIn)
            self.plugHUD.observe(snapshot: snap)
            self.localSync.updateBroadcast(snapshot: snap)
            self.alerts.evaluate(snapshot: snap, settings: self.settings, history: self.history)
            self.appWattage.recordTick(snapshot: snap)
            self.spikeExplainer.evaluate(snapshot: snap)
            self.calibration.evaluate(snapshot: snap)
            self.calendarNudge.evaluate(snapshot: snap, settings: self.settings)
            self.evaluateUPSAlerts(snapshot: snap)
            self.evaluateThrottleAlert(snapshot: snap)
            self.evaluateStorageHelper(snapshot: snap)
            self.companionServer?.evaluateAutoPause(isPluggedIn: snap.isPluggedIn)
            ShellPromptCache.write(snapshot: snap, settings: self.settings, keepAwakeActive: self.keepAwake.mode != .off)
            self.automationEngine.evaluate(snapshot: snap)
            let fastOverlay = self.stressTester.isRunning || (self.abBenchmark.phase == .measuringA || self.abBenchmark.phase == .measuringB)
            self.burnRateOverlay.update(snapshot: snap, settings: self.settings, forceFast: fastOverlay)
            self.panelController?.updateStatusItemFromBackground(snap)
            self.pinnedActivityPill.update(snapshot: snap, keepAwake: self.keepAwake, stressTester: self.stressTester)
            if self.settings.peripheralLowBatteryAlertEnabled {
                let passive = self.peripherals.readPassiveHIDDevices()
                self.alerts.evaluatePeripherals(passive, settings: self.settings)
                self.peripheralHistory.record(devices: passive) { dev, days in
                    if self.settings.peripheralLowDaysAlertEnabled {
                        self.alerts.notifyPeripheralLowDays(device: dev, days: days)
                    }
                }
            }
            self.keepAwake.evaluateBatterySafety(snapshot: snap, settings: self.settings, alerts: self.alerts)
            self.writeWidgetSnapshot(from: snap, forceReload: false)
        }
        monitor.onChargeSessionCompleted = { [weak self] entry in
            self?.chargingJournal.record(entry)
        }

        companionServer = CompanionServer(
            settings: settings,
            snapshotProvider: { [weak self] in self?.monitor.snapshot ?? BatterySnapshot() },
            keepAwakeProvider: { [weak self] in
                guard let self else { return ("Off", nil) }
                return (self.keepAwake.mode.title, self.keepAwake.remainingCompactText)
            }
        )
        if settings.companionServerEnabled {
            companionServer.start()
        }

        // Bind lightweight bridge for AppIntents / Shortcuts
        VoltBarIntentBridge.monitor = monitor
        VoltBarIntentBridge.keepAwake = keepAwake
        VoltBarIntentBridge.settings = settings
        VoltBarIntentBridge.onToggleBurnRatePill = { [weak self] in
            guard let self else { return }
            self.burnRateOverlay.toggle()
            self.burnRateOverlay.update(snapshot: self.monitor.latestSnapshot, settings: self.settings)
        }

        sleepTracker = SleepDrainTracker(
            snapshotProvider: { [weak self] in self?.monitor.snapshot ?? BatterySnapshot() },
            settings: settings,
            alerts: alerts
        )

        panelController = MenuBarPanelController(
            settings: settings,
            uiState: uiState,
            accessibility: accessibility,
            sparkleUpdater: sparkleUpdater,
            notchHUD: notchHUD,
            monitor: monitor,
            history: history,
            historyCache: historyCache,
            healthLog: healthLog,
            adapterProfiles: adapterProfiles,
            webhooks: webhooks,
            hardwareContext: hardwareContext,
            appWattage: appWattage,
            spikeExplainer: spikeExplainer,
            calibration: calibration,
            companionServer: companionServer,
            calendarNudge: calendarNudge,
            abBenchmark: abBenchmark,
            cloudSync: cloudSync,
            sleepBlockers: sleepBlockers,
            chargingJournal: chargingJournal,
            peripheralHistory: peripheralHistory,
            automationEngine: automationEngine,
            burnRateOverlay: burnRateOverlay,
            pinnedActivityPill: pinnedActivityPill,
            nvmeReader: nvmeReader,
            stressTester: stressTester,
            sessionApps: sessionApps,
            localSync: localSync,
            sleepTracker: sleepTracker,
            peripherals: peripherals,
            processEnergy: processEnergy,
            keepAwake: keepAwake,
            onRefresh: { [weak self] in
                self?.monitor.refresh()
                if self?.settings.selectedTab == .power {
                    self?.hardwareContext.refresh()
                    self?.sleepBlockers.refresh()
                    if self?.settings.showSsdHealth == true {
                        self?.nvmeReader.refreshIfNeeded(force: true)
                    }
                }
                if self?.uiState.sleepBlockersExpanded == true {
                    self?.keepAwake.refreshSleepBlockers()
                }
            }
        )

        if !settings.hasCompletedOnboarding {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
                guard let self else { return }
                self.onboardingController.show(settings: self.settings, notchHUD: self.notchHUD)
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        monitor?.shutdown()
        panelController?.shutdown()
        companionServer?.stop()
        appWattage?.flush()
    }

    private func evaluateUPSAlerts(snapshot: BatterySnapshot) {
        for ups in snapshot.upsDevices {
            if ups.isOnBatteryBackup {
                if !upsOnBatteryLatched.contains(ups.id) {
                    upsOnBatteryLatched.insert(ups.id)
                    let rem = ups.timeToEmptyMinutes.map { "\($0)m remaining" } ?? "\(ups.percent)%"
                    notchHUD.show(.alert(
                        id: "vb.ups.\(ups.id)",
                        title: "UPS on Battery Backup",
                        subtitle: "\(ups.name) · \(rem)",
                        pillText: "\(ups.percent)%",
                        icon: "bolt.batteryblock.fill",
                        accent: .red,
                        duration: 5.5
                    ))
                }
            } else {
                upsOnBatteryLatched.remove(ups.id)
            }
        }
    }

    private func evaluateThrottleAlert(snapshot: BatterySnapshot) {
        guard settings.thermalThrottleAlertEnabled else {
            throttleSince = nil
            throttleAlertLatched = false
            return
        }
        let cpu = CPUPowerCeilingReader.read(thermalState: snapshot.thermalState)
        if cpu.isThrottling {
            if let since = throttleSince {
                if snapshot.timestamp.timeIntervalSince(since) >= 30.0 && !throttleAlertLatched {
                    throttleAlertLatched = true
                    notchHUD.show(.alert(
                        id: "vb.throttle",
                        title: "Thermal Throttling",
                        subtitle: "CPU Ceiling: \(cpu.displayText)",
                        pillText: "Warm",
                        icon: "thermometer.high",
                        accent: VoltPalette.coralRed,
                        duration: 5.0
                    ))
                }
            } else {
                throttleSince = snapshot.timestamp
            }
        } else {
            throttleSince = nil
            throttleAlertLatched = false
        }
    }

    private func evaluateStorageHelper(snapshot: BatterySnapshot) {
        guard settings.storageHelperActive, snapshot.hasBattery else {
            storageAlertLatched = false
            return
        }
        if (48...52).contains(snapshot.percent) {
            if !storageAlertLatched {
                storageAlertLatched = true
                notchHUD.show(.alert(
                    id: "vb.storage50",
                    title: "50% Storage Target Reached",
                    subtitle: "Safe to shut down and store your Mac.",
                    pillText: "\(snapshot.percent)%",
                    icon: "archivebox.fill",
                    accent: .green,
                    duration: 5.5
                ))
            }
        } else {
            storageAlertLatched = false
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            handleDeepLink(url)
        }
    }

    private func handleDeepLink(_ url: URL) {
        guard url.scheme?.lowercased() == "voltbar" else { return }
        let host = url.host?.lowercased() ?? ""
        let pathParts = url.path.split(separator: "/").map { $0.lowercased() }
        let action = pathParts.first ?? ""
        let comps = URLComponents(url: url, resolvingAgainstBaseURL: false)
        let minsParam = comps?.queryItems?.first(where: { $0.name == "minutes" })?.value.flatMap(Int.init)

        switch host {
        case "open":
            if let tab = AppTab(rawValue: action) {
                settings.selectedTab = tab
            }
            panelController?.openPanel()
        case "keep-awake":
            switch action {
            case "off":
                keepAwake.setMode(.off)
            case "toggle":
                keepAwake.setMode(keepAwake.mode == .off ? .mac : .off)
            case "mac", "display":
                let mode: AwakeMode = action == "display" ? .display : .mac
                if let mins = minsParam {
                    if mins <= 30 { keepAwake.setDuration(.min30) }
                    else if mins <= 60 { keepAwake.setDuration(.hour1) }
                    else if mins <= 120 { keepAwake.setDuration(.hour2) }
                    else { keepAwake.setDuration(.indefinite) }
                } else {
                    keepAwake.setDuration(.indefinite)
                }
                keepAwake.setMode(mode)
            default:
                break
            }
        case "pin":
            if action == "toggle" {
                panelController?.togglePin()
            }
        default:
            break
        }
    }

    private func writeWidgetSnapshot(from snap: BatterySnapshot, forceReload: Bool) {
        let pinnedSet = Set(settings.pinnedDeviceIDs)
        let candidateDevices = peripherals.devices.filter { $0.batteryPercent != nil }
        let ordered = candidateDevices.sorted { a, b in
            let aPin = pinnedSet.contains(a.id)
            let bPin = pinnedSet.contains(b.id)
            if aPin != bPin { return aPin }
            return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
        }
        let topPeripherals = ordered.prefix(2).compactMap { dev -> WidgetPeripheralSnapshot? in
            guard let pct = dev.batteryPercent else { return nil }
            return WidgetPeripheralSnapshot(id: dev.id, name: dev.name, percent: pct, kind: dev.kind.rawValue)
        }

        let isAwake = keepAwake.mode != .off
        let firstMac = settings.localSyncEnabled ? localSync.nearbyMacs.first(where: { $0.modelClass != "Desktop" }) : nil
        let widgetSnap = WidgetSnapshot(
            updatedAt: snap.timestamp,
            hasBattery: snap.hasBattery,
            percent: snap.percent,
            isPluggedIn: snap.isPluggedIn,
            isCharging: snap.isCharging && snap.batteryPowerW > 0.15,
            isOnHold: snap.isOnHold,
            statusLabel: snap.statusLabel,
            healthPercent: snap.headlineHealthPercent,
            temperatureC: snap.effectiveTemperatureC,
            powerW: snap.batteryPowerW,
            systemPowerW: snap.smcSystemPowerW,
            timeRemainingMinutes: snap.effectiveTimeEstimateMinutes(mode: settings.timeEstimateMode),
            keepAwakeActive: isAwake,
            peripherals: topPeripherals,
            nearbyMacName: firstMac?.name,
            nearbyMacPercent: firstMac?.percent,
            nearbyMacCharging: firstMac?.isCharging
        )
        WidgetSnapshotStore.write(widgetSnap)

        let reloadKey = "\(snap.percent)|\(snap.isPluggedIn)|\(snap.isCharging && snap.batteryPowerW > 0.15)|\(snap.isOnHold)|\(isAwake)|\(firstMac?.percent ?? -1)"
        if forceReload || reloadKey != lastWidgetReloadKey {
            lastWidgetReloadKey = reloadKey
            WidgetCenter.shared.reloadTimelines(ofKind: "VoltBarDesktopWidget")
            if #available(macOS 26.0, *) {
                ControlCenter.shared.reloadAllControls()
            }
        }
    }
}
