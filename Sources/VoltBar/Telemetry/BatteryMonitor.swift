import Combine
import Foundation
import IOKit
import IOKit.ps
import VoltBarCore

final class BatteryMonitor: ObservableObject {
    @Published private(set) var snapshot = BatterySnapshot()
    @Published private(set) var lastChargeSession: ChargeSession?

    private let hardware = HardwareTelemetryReader()
    private var timer: Timer?
    private var currentInterval: TimeInterval = 0
    private var popoverOpen: Bool = false
    private var fastPollingForMenuBar: Bool = false
    private var psRunLoopSource: CFRunLoopSource?
    private let onUpdateCallback: (BatterySnapshot) -> Void

    // EWMA discharge & charge tracking
    private var ewmaDischargeW: Double?
    private var ewmaChargeW: Double?
    private var unpluggedSince: Date?
    private let ewmaAlpha: Double = 0.15

    // Power deficit tracking
    private var deficitSince: Date?

    // Active charge session tracking
    private var activeChargeStart: Date?
    private var activeChargeStartPct: Int = 0
    private var activeChargeWattSum: Double = 0
    private var activeChargeSamples: Int = 0
    private var activeChargePeakTempC: Double?
    private let lastChargeKey = "vb.lastChargeSession"

    init(fastPollingForMenuBar: Bool = false, onUpdate: @escaping (BatterySnapshot) -> Void) {
        self.fastPollingForMenuBar = fastPollingForMenuBar
        self.onUpdateCallback = onUpdate
        if let data = UserDefaults.standard.data(forKey: lastChargeKey),
           let saved = try? JSONDecoder().decode(ChargeSession.self, from: data) {
            self.lastChargeSession = saved
        }
        refresh()
        startPowerSourceListener()
        updatePollingSchedule()
    }

    /// Preview-only initializer for deterministic screenshot rendering (no timers, no IOKit, no UserDefaults writes).
    init(previewSnapshot: BatterySnapshot, lastChargeSession: ChargeSession? = nil) {
        self.onUpdateCallback = { _ in }
        self.snapshot = previewSnapshot
        self.lastChargeSession = lastChargeSession
    }

    deinit {
        timer?.invalidate()
        if let src = psRunLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), src, .commonModes)
        }
    }

    func setPopoverOpen(_ open: Bool) {
        popoverOpen = open
        updatePollingSchedule()
        if open {
            refresh()
        }
    }

    func setMenuBarRequiresFastPolling(_ required: Bool) {
        guard required != fastPollingForMenuBar else { return }
        fastPollingForMenuBar = required
        updatePollingSchedule()
    }

    private func updatePollingSchedule() {
        let desired: TimeInterval
        if popoverOpen || fastPollingForMenuBar {
            desired = 3.0
        } else if ProcessInfo.processInfo.isLowPowerModeEnabled {
            desired = 45.0
        } else {
            desired = 30.0
        }
        guard desired != currentInterval else { return }
        currentInterval = desired
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: desired, repeats: true) { [weak self] _ in
            self?.refresh()
        }
        // Coalesce wakeups with 20% leeway
        timer?.tolerance = max(0.5, desired * 0.2)
    }

    func refresh() {
        let reading = hardware.read()
        var next = Self.map(reading)

        updateEWMA(for: &next)
        updatePowerDeficit(for: &next)
        updateChargeSession(for: next)

        if currentInterval > 0 && !(popoverOpen || fastPollingForMenuBar) {
            updatePollingSchedule()
        }

        if Thread.isMainThread {
            snapshot = next
            onUpdateCallback(next)
        } else {
            DispatchQueue.main.async {
                self.snapshot = next
                self.onUpdateCallback(next)
            }
        }
    }

    private static func map(_ r: CoreBatteryReading) -> BatterySnapshot {
        var s = BatterySnapshot()
        s.timestamp = r.timestamp
        s.hasBattery = r.hasBattery
        s.percent = r.percent
        s.isCharging = r.isCharging
        s.isPluggedIn = r.isPluggedIn
        s.isFullyCharged = r.isFullyCharged
        s.isLowPowerMode = r.isLowPowerMode
        s.isClamshellClosed = r.isClamshellClosed
        s.thermalState = r.thermalState
        s.timeToEmptyMinutes = r.timeToEmptyMinutes
        s.timeToFullMinutes = r.timeToFullMinutes
        s.manufactureDate = r.manufactureDate
        s.designCapacitymAh = r.designCapacitymAh
        s.currentChargemAh = r.currentChargemAh
        s.nominalCapacitymAh = r.nominalCapacitymAh
        s.rawMaxCapacitymAh = r.rawMaxCapacitymAh
        s.appleHealthPercent = r.appleHealthPercent
        s.cycleCount = r.cycleCount
        s.designCycleCount = r.designCycleCount
        s.voltageV = r.voltageV
        s.amperageA = r.amperageA
        s.temperatureC = r.temperatureC
        s.smcAvailable = r.smcAvailable
        s.smcVoltageV = r.smcVoltageV
        s.smcAmperageA = r.smcAmperageA
        s.smcSystemPowerW = r.smcSystemPowerW
        s.smcTemperatureC = r.smcTemperatureC
        s.fanRPMs = r.fanRPMs
        s.adapter = r.adapter.map {
            PowerAdapterInfo(
                watts: $0.watts,
                name: $0.name,
                voltageV: $0.voltageV,
                amperageA: $0.amperageA,
                manufacturer: $0.manufacturer,
                modelID: $0.modelID
            )
        }
        s.powerTelemetry = r.powerTelemetry
        s.cellVoltages = r.cellVoltages
        s.lifetimeStats = r.lifetimeStats
        return s
    }

    private func updateEWMA(for snap: inout BatterySnapshot) {
        if snap.hasBattery && snap.isPluggedIn && snap.isCharging && snap.batteryPowerW > 0.5 && snap.batteryPowerW < 200.0 {
            if let prev = ewmaChargeW {
                ewmaChargeW = ewmaAlpha * snap.batteryPowerW + (1.0 - ewmaAlpha) * prev
            } else {
                ewmaChargeW = snap.batteryPowerW
            }
            snap.ewmaChargeW = ewmaChargeW
        } else {
            ewmaChargeW = nil
            snap.ewmaChargeW = nil
        }

        guard snap.hasBattery, !snap.isPluggedIn else {
            ewmaDischargeW = nil
            unpluggedSince = nil
            snap.smoothedTimeToEmptyMinutes = nil
            return
        }

        if unpluggedSince == nil {
            unpluggedSince = snap.timestamp
        }

        let dischargeW = max(0.0, -snap.batteryPowerW)
        if dischargeW > 0.5 && dischargeW < 150.0 {
            if let prev = ewmaDischargeW {
                ewmaDischargeW = ewmaAlpha * dischargeW + (1.0 - ewmaAlpha) * prev
            } else {
                ewmaDischargeW = dischargeW
            }
        }
        snap.ewmaDischargeW = ewmaDischargeW

        // Fall back to macOS native estimate during the first 2 minutes after unplugging
        let elapsed = snap.timestamp.timeIntervalSince(unpluggedSince ?? snap.timestamp)
        guard elapsed >= 120.0,
              let avgW = ewmaDischargeW, avgW > 0.5,
              snap.currentChargemAh > 0,
              snap.effectiveVoltageV > 5.0 else {
            snap.smoothedTimeToEmptyMinutes = nil
            return
        }

        let remainingWh = Double(snap.currentChargemAh) * snap.effectiveVoltageV / 1000.0
        let mins = Int(((remainingWh / avgW) * 60.0).rounded())
        if mins > 0 && mins < 48 * 60 {
            snap.smoothedTimeToEmptyMinutes = mins
        }
    }

    private func updatePowerDeficit(for snap: inout BatterySnapshot) {
        if snap.hasBattery && snap.isPluggedIn && snap.batteryPowerW < -1.5 {
            if let since = deficitSince {
                snap.isPowerDeficit = snap.timestamp.timeIntervalSince(since) > 15.0
            } else {
                deficitSince = snap.timestamp
                snap.isPowerDeficit = false
            }
        } else {
            deficitSince = nil
            snap.isPowerDeficit = false
        }
    }

    private func updateChargeSession(for snap: BatterySnapshot) {
        guard snap.hasBattery else { return }
        if snap.isCharging && snap.batteryPowerW > 0.5 {
            if activeChargeStart == nil {
                activeChargeStart = snap.timestamp
                activeChargeStartPct = snap.percent
                activeChargeWattSum = 0
                activeChargeSamples = 0
                activeChargePeakTempC = nil
            }
            activeChargeWattSum += snap.batteryPowerW
            activeChargeSamples += 1
            if let t = snap.effectiveTemperatureC {
                activeChargePeakTempC = max(activeChargePeakTempC ?? t, t)
            }
        } else if let start = activeChargeStart {
            let duration = snap.timestamp.timeIntervalSince(start)
            if duration >= 60.0 && activeChargeSamples > 0 && snap.percent > activeChargeStartPct {
                let session = ChargeSession(
                    startTime: start,
                    endTime: snap.timestamp,
                    startPercent: activeChargeStartPct,
                    endPercent: snap.percent,
                    averageWatts: activeChargeWattSum / Double(activeChargeSamples),
                    peakTempC: activeChargePeakTempC
                )
                lastChargeSession = session
                if let data = try? JSONEncoder().encode(session) {
                    UserDefaults.standard.set(data, forKey: lastChargeKey)
                }
            }
            activeChargeStart = nil
            activeChargeWattSum = 0
            activeChargeSamples = 0
            activeChargePeakTempC = nil
        }
    }

    private func startPowerSourceListener() {
        let context = UnsafeMutableRawPointer(Unmanaged.passUnretained(self).toOpaque())
        if let src = IOPSNotificationCreateRunLoopSource({ ctx in
            guard let ctx else { return }
            let monitor = Unmanaged<BatteryMonitor>.fromOpaque(ctx).takeUnretainedValue()
            monitor.refresh()
        }, context)?.takeRetainedValue() {
            psRunLoopSource = src
            CFRunLoopAddSource(CFRunLoopGetMain(), src, .commonModes)
        }
    }
}
