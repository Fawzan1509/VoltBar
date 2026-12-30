import AppKit
import Combine
import SwiftUI

final class MenuBarPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

final class MenuBarPanelController: NSObject {
    private let statusItem: NSStatusItem
    private let panel: MenuBarPanel
    private let settings: AppSettings
    private let uiState: UIState
    private let accessibility: AccessibilityMonitor
    private let sparkleUpdater: SparkleUpdater
    private let notchHUD: NotchHUDController
    private let monitor: BatteryMonitor
    private let history: HistoryStore
    private let healthLog: HealthLogStore
    private let adapterProfiles: AdapterProfileStore
    private let webhooks: WebhookManager
    private let hardwareContext: HardwareContextMonitor
    private let appWattage: AppWattageTracker
    private let spikeExplainer: SpikeExplainer
    private let calibration: CalibrationAssistant
    private let companionServer: CompanionServer
    private let calendarNudge: CalendarNudgeManager
    private let abBenchmark: ABPowerBenchmark
    private let cloudSync: CloudSettingsSync
    private let sleepBlockers: SleepBlockerInspector
    private let chargingJournal: ChargingJournalStore
    private let peripheralHistory: PeripheralHistoryStore
    private let automationEngine: AutomationEngine
    private let burnRateOverlay: BurnRateOverlayController
    private let pinnedActivityPill: PinnedActivityPillController
    private let nvmeReader: NVMeSMARTReader
    private var tripOverBudgetSince: Date? = nil
    private let stressTester: ChargerStressTester
    private let sessionApps: SessionAppTracker
    private let localSync: LocalSyncManager
    private let sleepTracker: SleepDrainTracker
    private let peripherals: PeripheralMonitor
    private let processEnergy: ProcessEnergyMonitor
    private let keepAwake: KeepAwakeManager
    private let onRefresh: () -> Void
    private var hotKey: GlobalHotKey?

    private var cancellables = Set<AnyCancellable>()
    private var eventMonitor: Any?
    private var localKeyMonitor: Any?
    private var localClickMonitor: Any?
    private var screenObserver: NSObjectProtocol?
    private let panelWidth: CGFloat = VoltBarMetrics.panelWidth
    private let panelHeight: CGFloat = VoltBarMetrics.panelHeight

    init(
        settings: AppSettings,
        uiState: UIState,
        accessibility: AccessibilityMonitor,
        sparkleUpdater: SparkleUpdater,
        notchHUD: NotchHUDController,
        monitor: BatteryMonitor,
        history: HistoryStore,
        healthLog: HealthLogStore,
        adapterProfiles: AdapterProfileStore,
        webhooks: WebhookManager,
        hardwareContext: HardwareContextMonitor,
        appWattage: AppWattageTracker,
        spikeExplainer: SpikeExplainer,
        calibration: CalibrationAssistant,
        companionServer: CompanionServer,
        calendarNudge: CalendarNudgeManager,
        abBenchmark: ABPowerBenchmark,
        cloudSync: CloudSettingsSync,
        sleepBlockers: SleepBlockerInspector,
        chargingJournal: ChargingJournalStore,
        peripheralHistory: PeripheralHistoryStore,
        automationEngine: AutomationEngine,
        burnRateOverlay: BurnRateOverlayController,
        pinnedActivityPill: PinnedActivityPillController,
        nvmeReader: NVMeSMARTReader,
        stressTester: ChargerStressTester,
        sessionApps: SessionAppTracker,
        localSync: LocalSyncManager,
        sleepTracker: SleepDrainTracker,
        peripherals: PeripheralMonitor,
        processEnergy: ProcessEnergyMonitor,
        keepAwake: KeepAwakeManager,
        onRefresh: @escaping () -> Void
    ) {
        self.settings = settings
        self.uiState = uiState
        self.accessibility = accessibility
        self.sparkleUpdater = sparkleUpdater
        self.notchHUD = notchHUD
        self.monitor = monitor
        self.history = history
        self.healthLog = healthLog
        self.adapterProfiles = adapterProfiles
        self.webhooks = webhooks
        self.hardwareContext = hardwareContext
        self.appWattage = appWattage
        self.spikeExplainer = spikeExplainer
        self.calibration = calibration
        self.companionServer = companionServer
        self.calendarNudge = calendarNudge
        self.abBenchmark = abBenchmark
        self.cloudSync = cloudSync
        self.sleepBlockers = sleepBlockers
        self.chargingJournal = chargingJournal
        self.peripheralHistory = peripheralHistory
        self.automationEngine = automationEngine
        self.burnRateOverlay = burnRateOverlay
        self.pinnedActivityPill = pinnedActivityPill
        self.nvmeReader = nvmeReader
        self.stressTester = stressTester
        self.sessionApps = sessionApps
        self.localSync = localSync
        self.sleepTracker = sleepTracker
        self.peripherals = peripherals
        self.processEnergy = processEnergy
        self.keepAwake = keepAwake
        self.onRefresh = onRefresh

        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        self.panel = MenuBarPanel(
            contentRect: NSRect(x: 0, y: 0, width: panelWidth, height: panelHeight),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        super.init()
        configurePanel()
        configureStatusItem()
        configureHotKey()
        bindUpdates()
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.ensurePanelOnScreen()
        }
    }

    deinit {
        removeMonitors()
        if let obs = screenObserver {
            NotificationCenter.default.removeObserver(obs)
        }
    }

    private func configurePanel() {
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .popUpMenu
        panel.collectionBehavior = [.transient, .ignoresCycle, .fullScreenAuxiliary]
        panel.hidesOnDeactivate = false
        panel.isMovableByWindowBackground = false
        panel.appearance = settings.appearanceMode.nsAppearance

        let rootView = PopoverRootView(
            onRefresh: onRefresh,
            onClose: { [weak self] in self?.closePanel() },
            onTogglePin: { [weak self] in self?.togglePin() }
        )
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

        let hosting = NSHostingView(rootView: rootView)
        hosting.wantsLayer = true
        hosting.layer?.backgroundColor = NSColor.clear.cgColor
        panel.contentView = hosting
    }

    private func configureStatusItem() {
        guard let button = statusItem.button else { return }
        button.target = self
        button.action = #selector(handleStatusItemClick(_:))
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        updateStatusItem(with: monitor.snapshot)
    }

    private func configureHotKey() {
        hotKey = GlobalHotKey { [weak self] in
            self?.togglePanel()
        }
        hotKey?.setOption(settings.globalHotkey)
    }

    private func bindUpdates() {
        monitor.$snapshot
            .receive(on: RunLoop.main)
            .sink { [weak self] snap in
                self?.updateStatusItem(with: snap)
            }
            .store(in: &cancellables)

        settings.$menuBarMode
            .receive(on: RunLoop.main)
            .sink { [weak self] mode in
                guard let self else { return }
                self.monitor.setMenuBarRequiresFastPolling(mode.requiresFastPolling)
                self.updateStatusItem(with: self.monitor.snapshot)
            }
            .store(in: &cancellables)

        settings.$menuBarAutoExpand
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self else { return }
                self.updateStatusItem(with: self.monitor.snapshot)
            }
            .store(in: &cancellables)

        settings.$lowBatteryThreshold
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self else { return }
                self.updateStatusItem(with: self.monitor.snapshot)
            }
            .store(in: &cancellables)

        settings.$heatThresholdC
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self else { return }
                self.updateStatusItem(with: self.monitor.snapshot)
            }
            .store(in: &cancellables)

        settings.$menuBarIconStyle
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self else { return }
                self.updateStatusItem(with: self.monitor.snapshot)
            }
            .store(in: &cancellables)

        settings.$timeEstimateMode
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self else { return }
                self.updateStatusItem(with: self.monitor.snapshot)
            }
            .store(in: &cancellables)

        settings.$tempUnit
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self else { return }
                self.updateStatusItem(with: self.monitor.snapshot)
            }
            .store(in: &cancellables)

        settings.$appearanceMode
            .receive(on: RunLoop.main)
            .sink { [weak self] mode in
                self?.panel.appearance = mode.nsAppearance
            }
            .store(in: &cancellables)

        settings.$globalHotkey
            .receive(on: RunLoop.main)
            .sink { [weak self] opt in
                self?.hotKey?.setOption(opt)
            }
            .store(in: &cancellables)

        Publishers.MergeMany(
            settings.$menuBarStackedLayout.map { _ in () }.eraseToAnyPublisher(),
            settings.$menuBarTopMetric.map { _ in () }.eraseToAnyPublisher(),
            settings.$menuBarBottomMetric.map { _ in () }.eraseToAnyPublisher(),
            settings.$menuBarCustomFormat.map { _ in () }.eraseToAnyPublisher(),
            settings.$menuBarDecimalPrecision.map { _ in () }.eraseToAnyPublisher(),
            settings.$menuBarHideTimeOnAC.map { _ in () }.eraseToAnyPublisher(),
            settings.$prismBoltSemanticColor.map { _ in () }.eraseToAnyPublisher(),
            settings.$criticalAlertThreshold.map { _ in () }.eraseToAnyPublisher(),
            settings.$zenMenuBarEnabled.map { _ in () }.eraseToAnyPublisher(),
            settings.$zenLowPercent.map { _ in () }.eraseToAnyPublisher(),
            settings.$zenHighPercent.map { _ in () }.eraseToAnyPublisher(),
            settings.$zenWattThreshold.map { _ in () }.eraseToAnyPublisher(),
            settings.$tripBudgetTargetEnd.map { _ in () }.eraseToAnyPublisher(),
            settings.$tripBudgetReservePercent.map { _ in () }.eraseToAnyPublisher(),
            settings.$burnRateOverlayVisible.map { _ in () }.eraseToAnyPublisher(),
            settings.$pinnedActivityPillEnabled.map { _ in () }.eraseToAnyPublisher()
        )
        .receive(on: RunLoop.main)
        .sink { [weak self] in
            guard let self else { return }
            let snap = self.monitor.snapshot
            self.updateStatusItem(with: snap)
            self.burnRateOverlay.update(snapshot: snap, settings: self.settings)
            self.pinnedActivityPill.update(snapshot: snap, keepAwake: self.keepAwake, stressTester: self.stressTester)
        }
        .store(in: &cancellables)
    }

    private func isTripOverBudgetSustained(for snap: BatterySnapshot) -> Bool {
        if let tb = settings.tripBudgetStatus(snapshot: snap), tb.isOverBudget {
            if let since = tripOverBudgetSince {
                return snap.timestamp.timeIntervalSince(since) >= 20.0
            }
            tripOverBudgetSince = snap.timestamp
            return false
        }
        tripOverBudgetSince = nil
        return false
    }

    private func effectiveMenuBarMode(for snap: BatterySnapshot) -> MenuBarDisplayMode {
        let watts = snap.smcSystemPowerW ?? abs(snap.batteryPowerW)
        let isHot = (snap.effectiveTemperatureC ?? 0) >= (settings.heatThresholdC - 3.0)

        if settings.zenMenuBarEnabled {
            let tripActive = settings.tripBudgetStatus(snapshot: snap) != nil
            let awakeActive = keepAwake.mode != .off
            let inComfortRange = !snap.hasBattery || (snap.percent >= settings.zenLowPercent && snap.percent <= settings.zenHighPercent)
            let calmWatts = watts < settings.zenWattThreshold
            let isZenCalm = !snap.isCharging && !snap.isPowerDeficit && !isHot && inComfortRange && calmWatts && !tripActive && !awakeActive
            if isZenCalm {
                return .icon
            }
            return settings.menuBarMode
        }

        guard settings.menuBarAutoExpand else { return settings.menuBarMode }
        let isCalm = snap.isPluggedIn && !snap.isPowerDeficit && !isHot && (!snap.hasBattery || snap.percent > settings.lowBatteryThreshold)
        return isCalm ? .icon : settings.menuBarMode
    }

    private func updateStatusItem(with snap: BatterySnapshot) {
        guard let button = statusItem.button else { return }
        let mode = effectiveMenuBarMode(for: snap)

        if settings.menuBarStackedLayout {
            let top = MenuBarTokenFormatter.value(for: settings.menuBarTopMetric, snapshot: snap, settings: settings)
            let bot = MenuBarTokenFormatter.value(for: settings.menuBarBottomMetric, snapshot: snap, settings: settings)
            button.image = MenuBarIconRenderer.renderStacked(
                top: top.isEmpty ? "—" : top,
                bottom: bot.isEmpty ? (snap.isPluggedIn ? "AC" : "—") : bot
            )
            button.imagePosition = .imageOnly
            button.title = ""
            return
        }

        let isDarkMenuBar = button.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let tripOverBudget = isTripOverBudgetSustained(for: snap)
        let icon = MenuBarIconRenderer.render(
            style: settings.menuBarIconStyle,
            snapshot: snap,
            menuBarMode: mode,
            sparklineWatts: settings.menuBarIconStyle == .sparkline
                ? history.recentSparklineWatts(currentW: snap.smcSystemPowerW ?? abs(snap.batteryPowerW))
                : [],
            prismSemanticColor: settings.prismBoltSemanticColor,
            criticalThreshold: settings.criticalAlertThreshold,
            isDarkMenuBar: isDarkMenuBar,
            tripOverBudget: tripOverBudget
        )
        let watts = snap.smcSystemPowerW ?? abs(snap.batteryPowerW)
        let gap = "\u{2009}" // subtle ~4 pt optical gap beside the 18 pt template icon
        button.contentTintColor = tripOverBudget ? NSColor.systemOrange : nil

        switch mode {
        case .icon:
            button.image = icon
            button.imagePosition = .imageOnly
            button.title = ""
        case .percent:
            button.image = nil
            button.imagePosition = .noImage
            button.title = MenuBarTokenFormatter.value(for: .percent, snapshot: snap, settings: settings)
            button.font = NSFont.monospacedDigitSystemFont(ofSize: 12.5, weight: .medium)
        case .iconAndPercent:
            button.image = icon
            button.imagePosition = .imageLeading
            button.title = "\(gap)\(MenuBarTokenFormatter.value(for: .percent, snapshot: snap, settings: settings))"
            button.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        case .watts:
            button.image = icon
            button.imagePosition = .imageLeading
            button.title = String(format: "%@%.1fW", gap, watts)
            button.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        case .timeRemaining:
            button.image = icon
            button.imagePosition = .imageLeading
            let txt = snap.compactTimeText(mode: settings.timeEstimateMode) ?? (snap.hasBattery ? "\(snap.percent)%" : "AC")
            button.title = "\(gap)\(txt)"
            button.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        case .clockTime:
            button.image = icon
            button.imagePosition = .imageLeading
            let txt = snap.projectedClockTime(mode: settings.timeEstimateMode).map { "→ \($0)" } ?? (snap.hasBattery ? "\(snap.percent)%" : "AC")
            button.title = "\(gap)\(txt)"
            button.font = NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .medium)
        case .temperature:
            button.image = icon
            button.imagePosition = .imageLeading
            if let temp = snap.effectiveTemperatureC {
                button.title = "\(gap)\(settings.tempUnit.format(temp, decimals: settings.menuBarDecimalPrecision ? 1 : 0))"
            } else {
                button.title = snap.hasBattery ? "\(gap)\(snap.percent)%" : "\(gap)AC"
            }
            button.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        case .iconPercentWatts:
            button.image = icon
            button.imagePosition = .imageLeading
            if snap.hasBattery {
                button.title = String(format: "%@%d%% · %.1fW", gap, snap.percent, watts)
            } else {
                button.title = String(format: "%@%.1fW", gap, watts)
            }
            button.font = NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .medium)
        case .custom:
            button.image = icon
            button.imagePosition = .imageLeading
            let formatted = MenuBarTokenFormatter.format(template: settings.menuBarCustomFormat, snapshot: snap, settings: settings)
            button.title = "\(gap)\(formatted)"
            button.font = NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .medium)
        }
        let measured = statusItem.button?.fittingSize.width ?? 0
        if measured > 0 && abs(uiState.menuBarMeasuredWidthPt - measured) > 0.5 {
            uiState.menuBarMeasuredWidthPt = measured
        }
    }

    @objc private func handleStatusItemClick(_ sender: NSStatusBarButton) {
        let event = NSApp.currentEvent
        let isRightClick = event?.type == .rightMouseUp || (event?.modifierFlags.contains(.control) == true)
        if isRightClick {
            if panel.isVisible {
                closePanel()
            }
            showContextMenu(relativeTo: sender)
        } else {
            togglePanel()
        }
    }

    private func showContextMenu(relativeTo button: NSStatusBarButton) {
        let menu = NSMenu()
        let snap = monitor.snapshot

        let wVal = snap.isPluggedIn ? snap.batteryPowerW : -(snap.smcSystemPowerW.map { snap.batteryPowerW < -0.15 ? abs(snap.batteryPowerW) : $0 } ?? abs(snap.batteryPowerW))
        let wStr = abs(wVal) < 0.15 ? "0.0W" : (wVal > 0 ? String(format: "+%.1fW", wVal) : String(format: "−%.1fW", abs(wVal)))
        let tempPart = snap.effectiveTemperatureC.map { " · \(settings.tempUnit.format($0, decimals: 1))" } ?? ""
        let headerTitle = snap.hasBattery
            ? "\(snap.percent)% · \(wStr)\(tempPart)"
            : "\(snap.statusLabel) · \(wStr)"
        let headerItem = NSMenuItem(title: headerTitle, action: nil, keyEquivalent: "")
        headerItem.isEnabled = false
        menu.addItem(headerItem)
        menu.addItem(.separator())

        // Keep Awake submenu
        let awakeItem = NSMenuItem(title: "Keep Awake", action: nil, keyEquivalent: "")
        let awakeSub = NSMenu()
        let choices: [(String, AwakeMode, AwakeDuration)] = [
            ("Off", .off, .indefinite),
            ("Mac · 1h", .mac, .hour1),
            ("Mac · 2h", .mac, .hour2),
            ("Display · 1h", .display, .hour1),
            ("Indefinite", .mac, .indefinite)
        ]
        for (idx, choice) in choices.enumerated() {
            let mi = NSMenuItem(title: choice.0, action: #selector(selectKeepAwakePreset(_:)), keyEquivalent: "")
            mi.target = self
            mi.tag = idx
            let isMatch: Bool = {
                switch choice.1 {
                case .off: return keepAwake.mode == .off
                case .mac: return keepAwake.mode == .mac && keepAwake.duration == choice.2
                case .display: return keepAwake.mode == .display && keepAwake.duration == choice.2
                }
            }()
            mi.state = isMatch ? .on : .off
            awakeSub.addItem(mi)
        }
        awakeItem.submenu = awakeSub
        menu.addItem(awakeItem)

        let pinItem = NSMenuItem(title: "Pin Popover", action: #selector(pinPopoverFromMenu), keyEquivalent: "p")
        pinItem.target = self
        pinItem.state = uiState.isPinned ? .on : .off
        menu.addItem(pinItem)

        let burnItem = NSMenuItem(title: "Floating Burn-Rate Pill", action: #selector(toggleBurnRateOverlayFromMenu), keyEquivalent: "b")
        burnItem.target = self
        burnItem.state = settings.burnRateOverlayVisible ? .on : .off
        menu.addItem(burnItem)

        let demoItem = NSMenuItem(title: "Privacy Demo Mode", action: #selector(toggleDemoModeFromMenu), keyEquivalent: "")
        demoItem.target = self
        demoItem.state = settings.demoModeEnabled ? .on : .off
        menu.addItem(demoItem)

        if settings.localSyncEnabled && !localSync.nearbyMacs.isEmpty {
            menu.addItem(.separator())
            let macHdr = NSMenuItem(title: "Nearby Macs", action: nil, keyEquivalent: "")
            macHdr.isEnabled = false
            menu.addItem(macHdr)
            for mac in localSync.nearbyMacs.prefix(4) {
                let st = mac.isCharging ? "Charging" : (mac.isOnHold ? "On Hold" : (mac.isPluggedIn ? "AC" : "Battery"))
                let txt = mac.modelClass == "Desktop" ? "\(mac.name) · AC" : "\(mac.name) · \(mac.percent)% (\(st))"
                let mi = NSMenuItem(title: txt, action: #selector(openDevicesTabFromMenu), keyEquivalent: "")
                mi.target = self
                menu.addItem(mi)
            }
        }

        let copyItem = NSMenuItem(title: "Copy One-Line Status", action: #selector(copyOneLineStatus), keyEquivalent: "")
        copyItem.target = self
        menu.addItem(copyItem)

        let updateItem = NSMenuItem(title: "Check for Updates…", action: #selector(checkForUpdatesFromMenu), keyEquivalent: "")
        updateItem.target = self
        menu.addItem(updateItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Quit VoltBar", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
        button.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func selectKeepAwakePreset(_ sender: NSMenuItem) {
        switch sender.tag {
        case 0:
            keepAwake.setMode(.off)
        case 1:
            keepAwake.setDuration(.hour1)
            keepAwake.setMode(.mac)
        case 2:
            keepAwake.setDuration(.hour2)
            keepAwake.setMode(.mac)
        case 3:
            keepAwake.setDuration(.hour1)
            keepAwake.setMode(.display)
        case 4:
            keepAwake.setDuration(.indefinite)
            keepAwake.setMode(.mac)
        default:
            break
        }
    }

    @objc private func pinPopoverFromMenu() {
        togglePin()
    }

    @objc private func toggleBurnRateOverlayFromMenu() {
        burnRateOverlay.toggle()
        burnRateOverlay.update(snapshot: monitor.snapshot, settings: settings)
    }

    @objc private func toggleDemoModeFromMenu() {
        settings.demoModeEnabled.toggle()
    }

    @objc private func openDevicesTabFromMenu() {
        settings.selectedTab = .devices
        openPanel()
    }

    @objc private func copyOneLineStatus() {
        let s = monitor.snapshot
        let wVal = s.isPluggedIn ? s.batteryPowerW : -(s.smcSystemPowerW.map { s.batteryPowerW < -0.15 ? abs(s.batteryPowerW) : $0 } ?? abs(s.batteryPowerW))
        let wStr = abs(wVal) < 0.15 ? "0.0W" : (wVal > 0 ? String(format: "+%.1fW", wVal) : String(format: "−%.1fW", abs(wVal)))
        let tempPart = s.effectiveTemperatureC.map { " · \(settings.tempUnit.format($0, decimals: 1))" } ?? ""
        let estPart = s.effectiveTimeEstimateText(mode: settings.timeEstimateMode).map { " · \($0)" } ?? ""
        let line = s.hasBattery
            ? "\(s.percent)% (\(s.statusLabel)) · \(wStr)\(tempPart)\(estPart)"
            : "\(s.statusLabel) · \(wStr)"
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(line, forType: .string)
    }

    @objc private func checkForUpdatesFromMenu() {
        sparkleUpdater.checkForUpdates()
    }

    @objc private func quitApp() {
        NSApplication.shared.terminate(nil)
    }

    @objc private func togglePanel() {
        if panel.isVisible {
            closePanel()
        } else {
            openPanel()
        }
    }

    private func clampedOrigin(for desired: NSPoint, on screen: NSScreen?) -> NSPoint {
        let targetScreen = screen ?? NSScreen.main ?? NSScreen.screens.first
        let visibleFrame = targetScreen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let pad = VoltBarMetrics.screenEdgeMargin
        let x = max(visibleFrame.minX + pad, min(desired.x, visibleFrame.maxX - panelWidth - pad))
        let y = max(visibleFrame.minY + pad, min(desired.y, visibleFrame.maxY - panelHeight - pad))
        return NSPoint(x: x, y: y)
    }

    private func anchoredOrigin() -> NSPoint {
        guard let button = statusItem.button,
              let btnWindow = button.window else {
            return clampedOrigin(for: NSPoint(x: 200, y: 400), on: nil)
        }
        let btnFrame = btnWindow.convertToScreen(button.convert(button.bounds, to: nil))
        let desired = NSPoint(x: btnFrame.midX - panelWidth / 2.0, y: btnFrame.minY - panelHeight - 6)
        return clampedOrigin(for: desired, on: btnWindow.screen)
    }

    private func ensurePanelOnScreen() {
        guard panel.isVisible else { return }
        if !uiState.isPinned {
            let origin = anchoredOrigin()
            panel.setFrameOrigin(origin)
        } else {
            let current = panel.frame.origin
            let screen = NSScreen.screens.first { $0.frame.intersects(panel.frame) } ?? NSScreen.main
            panel.setFrameOrigin(clampedOrigin(for: current, on: screen))
        }
    }

    func togglePin() {
        uiState.isPinned.toggle()
        Haptics.levelChange()
        if uiState.isPinned {
            panel.level = .floating
            panel.isMovableByWindowBackground = true
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        } else {
            panel.level = .popUpMenu
            panel.isMovableByWindowBackground = false
            panel.collectionBehavior = [.transient, .ignoresCycle, .fullScreenAuxiliary]
            let target = anchoredOrigin()
            let rect = NSRect(x: target.x, y: target.y, width: panelWidth, height: panelHeight)
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.2
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                panel.animator().setFrame(rect, display: true)
            }
        }
    }

    func openPanel() {
        if !uiState.isPinned {
            let origin = anchoredOrigin()
            panel.setFrame(NSRect(x: origin.x, y: origin.y, width: panelWidth, height: panelHeight), display: true)
        }
        panel.alphaValue = 0
        // Passive focus discipline: order front without stealing keyboard focus from active apps/terminals.
        panel.orderFront(nil)

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.16
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 1
        }

        uiState.popoverVisible = true
        monitor.setPopoverOpen(true)
        if settings.selectedTab == .devices {
            peripherals.start()
            localSync.startBrowsing()
        }
        if settings.selectedTab == .power {
            hardwareContext.refresh()
            sleepBlockers.refresh()
            processEnergy.start()
            if settings.showSsdHealth {
                nvmeReader.refreshIfNeeded(force: false)
            }
        }
        if uiState.sleepBlockersExpanded {
            keepAwake.refreshSleepBlockers()
        }
        installMonitors()
    }

    func closePanel() {
        removeMonitors()
        uiState.popoverVisible = false
        monitor.setPopoverOpen(false)
        processEnergy.stop()
        peripherals.stop()
        localSync.stopBrowsing()
        uiState.hoveredTab = nil
        uiState.hoveredControl = nil
        uiState.scrubbedSampleID = nil
        uiState.lastHapticSampleID = nil
        uiState.settingsSearchQuery = ""
        uiState.externalHudNote = nil
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.12
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            self?.panel.orderOut(nil)
        })
    }

    private func installMonitors() {
        removeMonitors()
        eventMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            guard let self, self.panel.isVisible, !self.uiState.isPinned else { return }
            self.closePanel()
        }
        localClickMonitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self] event in
            guard let self, self.panel.isVisible, event.window === self.panel else { return event }
            if let hit = self.panel.contentView?.hitTest(event.locationInWindow),
               hit is NSTextField || hit is NSTextView || hit.superview is NSTextField {
                NSApp.activate(ignoringOtherApps: false)
                self.panel.makeKey()
            }
            return event
        }
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.panel.isVisible else { return event }
            if event.keyCode == 53 { // Esc
                if !self.uiState.isPinned {
                    self.closePanel()
                }
                return nil
            }
            if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == [.command, .shift],
               let chars = event.charactersIgnoringModifiers?.lowercased(), chars == "d" {
                self.settings.demoModeEnabled.toggle()
                Haptics.alignment()
                return nil
            }
            if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
               let chars = event.charactersIgnoringModifiers?.lowercased() {
                switch chars {
                case "1": self.settings.selectedTab = .overview; return nil
                case "2": self.settings.selectedTab = .history; return nil
                case "3": self.settings.selectedTab = .devices; return nil
                case "4": self.settings.selectedTab = .power; return nil
                case "5": self.settings.selectedTab = .settings; return nil
                case "r": self.onRefresh(); return nil
                case "p": self.togglePin(); return nil
                case "b":
                    self.burnRateOverlay.toggle()
                    self.burnRateOverlay.update(snapshot: self.monitor.snapshot, settings: self.settings)
                    return nil
                case "f":
                    if self.settings.selectedTab == .settings {
                        NSApp.activate(ignoringOtherApps: false)
                        self.panel.makeKey()
                        NotificationCenter.default.post(name: Notification.Name("local.voltbar.focusSettingsSearch"), object: nil)
                        return nil
                    }
                case "k":
                    let next: AwakeMode
                    switch self.keepAwake.mode {
                    case .off: next = .mac
                    case .mac: next = .display
                    case .display: next = .off
                    }
                    self.keepAwake.setMode(next)
                    return nil
                default: break
                }
            }
            return event
        }
    }

    private func removeMonitors() {
        if let m = eventMonitor {
            NSEvent.removeMonitor(m)
            eventMonitor = nil
        }
        if let m = localKeyMonitor {
            NSEvent.removeMonitor(m)
            localKeyMonitor = nil
        }
        if let m = localClickMonitor {
            NSEvent.removeMonitor(m)
            localClickMonitor = nil
        }
    }
}
