import AppKit
import ServiceManagement

final class VoltBarApp: NSObject, NSApplicationDelegate {
    private var settings: AppSettings!
    private var uiState: UIState!
    private var history: HistoryStore!
    private var healthLog: HealthLogStore!
    private var hudController: FloatingHUDController!
    private var alerts: AlertManager!
    private var monitor: BatteryMonitor!
    private var sleepTracker: SleepDrainTracker!
    private var peripherals: PeripheralMonitor!
    private var processEnergy: ProcessEnergyMonitor!
    private var keepAwake: KeepAwakeManager!
    private var panelController: MenuBarPanelController!

    func applicationDidFinishLaunching(_ notification: Notification) {
        settings = AppSettings()
        settings.launchAtLogin = (SMAppService.mainApp.status == .enabled)
        uiState = UIState()
        history = HistoryStore()
        healthLog = HealthLogStore()
        hudController = FloatingHUDController(settings: settings)
        alerts = AlertManager(settings: settings, hudController: hudController)
        peripherals = PeripheralMonitor()
        processEnergy = ProcessEnergyMonitor()
        keepAwake = KeepAwakeManager()

        monitor = BatteryMonitor(
            fastPollingForMenuBar: settings.menuBarMode.requiresFastPolling
        ) { [weak self] snap in
            guard let self else { return }
            self.history.record(snap)
            self.healthLog.record(snap)
            self.alerts.evaluate(snapshot: snap, settings: self.settings)
            self.keepAwake.evaluateBatterySafety(snapshot: snap, settings: self.settings, alerts: self.alerts)
        }

        // Bind lightweight bridge for AppIntents / Shortcuts
        VoltBarIntentBridge.monitor = monitor
        VoltBarIntentBridge.keepAwake = keepAwake
        VoltBarIntentBridge.settings = settings

        sleepTracker = SleepDrainTracker(
            snapshotProvider: { [weak self] in self?.monitor.snapshot ?? BatterySnapshot() },
            settings: settings,
            alerts: alerts
        )

        panelController = MenuBarPanelController(
            settings: settings,
            uiState: uiState,
            monitor: monitor,
            history: history,
            healthLog: healthLog,
            sleepTracker: sleepTracker,
            peripherals: peripherals,
            processEnergy: processEnergy,
            keepAwake: keepAwake,
            onRefresh: { [weak self] in
                self?.monitor.refresh()
                if self?.uiState.sleepBlockersExpanded == true {
                    self?.keepAwake.refreshSleepBlockers()
                }
            }
        )
    }
}
