import AppKit
import Combine
import ServiceManagement
import VoltBarCore
import WidgetKit

final class VoltBarApp: NSObject, NSApplicationDelegate {
    private var settings: AppSettings!
    private var uiState: UIState!
    private var history: HistoryStore!
    private var healthLog: HealthLogStore!
    private var adapterProfiles: AdapterProfileStore!
    private var hudController: FloatingHUDController!
    private var alerts: AlertManager!
    private var monitor: BatteryMonitor!
    private var sleepTracker: SleepDrainTracker!
    private var peripherals: PeripheralMonitor!
    private var processEnergy: ProcessEnergyMonitor!
    private var keepAwake: KeepAwakeManager!
    private var panelController: MenuBarPanelController!
    private var cancellables = Set<AnyCancellable>()
    private var lastWidgetReloadKey: String = ""
    private var widgetCommandObserver: NSObjectProtocol?

    deinit {
        if let obs = widgetCommandObserver {
            DistributedNotificationCenter.default().removeObserver(obs)
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        settings = AppSettings()
        settings.launchAtLogin = (SMAppService.mainApp.status == .enabled)
        uiState = UIState()
        history = HistoryStore()
        healthLog = HealthLogStore()
        adapterProfiles = AdapterProfileStore()
        hudController = FloatingHUDController(settings: settings)
        alerts = AlertManager(settings: settings, hudController: hudController)
        peripherals = PeripheralMonitor()
        peripherals.setUSBCheckEnabled(settings.usbIosDeviceCheckEnabled)
        processEnergy = ProcessEnergyMonitor()
        keepAwake = KeepAwakeManager()

        settings.$usbIosDeviceCheckEnabled
            .sink { [weak self] enabled in
                self?.peripherals.setUSBCheckEnabled(enabled)
            }
            .store(in: &cancellables)

        keepAwake.$mode
            .sink { [weak self] _ in
                guard let self, let monitor = self.monitor else { return }
                self.writeWidgetSnapshot(from: monitor.snapshot, forceReload: true)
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

        monitor = BatteryMonitor(
            fastPollingForMenuBar: settings.menuBarMode.requiresFastPolling
        ) { [weak self] snap in
            guard let self else { return }
            self.history.record(snap)
            self.healthLog.record(snap)
            self.adapterProfiles.record(snapshot: snap)
            self.alerts.evaluate(snapshot: snap, settings: self.settings)
            if self.settings.peripheralLowBatteryAlertEnabled {
                let passive = self.peripherals.readPassiveHIDDevices()
                self.alerts.evaluatePeripherals(passive, settings: self.settings)
            }
            self.keepAwake.evaluateBatterySafety(snapshot: snap, settings: self.settings, alerts: self.alerts)
            self.writeWidgetSnapshot(from: snap, forceReload: false)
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
            adapterProfiles: adapterProfiles,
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
            peripherals: topPeripherals
        )
        WidgetSnapshotStore.write(widgetSnap)

        let reloadKey = "\(snap.percent)|\(snap.isPluggedIn)|\(snap.isCharging && snap.batteryPowerW > 0.15)|\(snap.isOnHold)|\(isAwake)"
        if forceReload || reloadKey != lastWidgetReloadKey {
            lastWidgetReloadKey = reloadKey
            WidgetCenter.shared.reloadTimelines(ofKind: "VoltBarDesktopWidget")
            if #available(macOS 26.0, *) {
                ControlCenter.shared.reloadControls(ofKind: "local.voltbar.control.keepawake")
            }
        }
    }
}
