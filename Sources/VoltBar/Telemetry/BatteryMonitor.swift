import Combine
import Foundation
import IOKit
import IOKit.ps

final class BatteryMonitor: ObservableObject {
    @Published private(set) var snapshot = BatterySnapshot()
    @Published private(set) var lastChargeSession: ChargeSession?

    private let smc = SMCReader()
    private var timer: Timer?
    private var currentInterval: TimeInterval = 0
    private var popoverOpen: Bool = false
    private var fastPollingForMenuBar: Bool = false
    private var psRunLoopSource: CFRunLoopSource?
    private let onUpdateCallback: (BatterySnapshot) -> Void

    // EWMA discharge tracking
    private var ewmaDischargeW: Double?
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
        // Coalesce wakeups with 15-20% leeway
        timer?.tolerance = max(0.5, desired * 0.2)
    }

    func refresh() {
        var next = readBatterySnapshot()
        next.timestamp = Date()
        next.isLowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled
        next.thermalState = ProcessInfo.processInfo.thermalState

        let smcData = smc.read()
        next.smcAvailable = smcData.available
        next.smcVoltageV = smcData.batteryVoltageV
        next.smcAmperageA = smcData.batteryCurrentA
        next.smcSystemPowerW = smcData.systemPowerW
        next.smcTemperatureC = smcData.batteryTempC
        next.fanRPMs = smcData.fanRPMs

        updateEWMA(for: &next)
        updatePowerDeficit(for: &next)
        updateChargeSession(for: next)

        // Respect Low Power Mode interval adjustments cleanly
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

    private func updateEWMA(for snap: inout BatterySnapshot) {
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

    private func readBatterySnapshot() -> BatterySnapshot {
        var snap = BatterySnapshot()

        // 1. Read IOPowerSources (headline percentage, AC/charging state, time estimates)
        if let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
           let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef],
           !list.isEmpty {
            var foundBattery = false
            for ps in list {
                guard let desc = IOPSGetPowerSourceDescription(info, ps)?.takeUnretainedValue() as? [String: Any] else { continue }
                let type = desc[kIOPSTypeKey] as? String ?? ""
                if type != kIOPSInternalBatteryType { continue }
                foundBattery = true
                if let cur = desc[kIOPSCurrentCapacityKey] as? Int,
                   let max = desc[kIOPSMaxCapacityKey] as? Int, max > 0 {
                    snap.percent = Int((Double(cur) / Double(max) * 100.0).rounded())
                }
                snap.isCharging = (desc[kIOPSIsChargingKey] as? Bool) ?? false
                snap.isPluggedIn = (desc[kIOPSPowerSourceStateKey] as? String) == kIOPSACPowerValue
                snap.isFullyCharged = (desc[kIOPSIsChargedKey] as? Bool) ?? false

                if let tte = desc[kIOPSTimeToEmptyKey] as? Int, tte > 0 {
                    snap.timeToEmptyMinutes = tte
                }
                if let ttf = desc[kIOPSTimeToFullChargeKey] as? Int, ttf > 0 {
                    snap.timeToFullMinutes = ttf
                }
                break
            }
            snap.hasBattery = foundBattery
        } else {
            snap.hasBattery = false
            snap.isPluggedIn = true
        }

        // 2. Read IORegistry AppleSmartBattery (supports classic + macOS 27 BatteryData sub-dict)
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        if service != 0 {
            defer { IOObjectRelease(service) }
            var propsRef: Unmanaged<CFMutableDictionary>?
            if IORegistryEntryCreateCFProperties(service, &propsRef, kCFAllocatorDefault, 0) == KERN_SUCCESS,
               let dict = propsRef?.takeRetainedValue() as? [String: Any] {
                let bData = dict["BatteryData"] as? [String: Any]

                func intVal(_ key: String, fallbackSubKey: String? = nil) -> Int? {
                    if let n = dict[key] as? NSNumber { return n.intValue }
                    if let sub = fallbackSubKey ?? Optional(key), let n = bData?[sub] as? NSNumber { return n.intValue }
                    return nil
                }

                snap.hasBattery = true
                snap.designCapacitymAh = intVal("DesignCapacity") ?? 0
                snap.nominalCapacitymAh = intVal("NominalChargeCapacity") ?? 0

                if let rawMax = intVal("AppleRawMaxCapacity") {
                    snap.rawMaxCapacitymAh = rawMax
                } else if let full = bData?["FullChargeCapacity"] as? NSNumber {
                    snap.rawMaxCapacitymAh = full.intValue
                } else if let maxCap = dict["MaxCapacity"] as? NSNumber, maxCap.intValue > 100 {
                    snap.rawMaxCapacitymAh = maxCap.intValue
                } else {
                    snap.rawMaxCapacitymAh = snap.nominalCapacitymAh
                }

                snap.currentChargemAh = intVal("AppleRawCurrentCapacity", fallbackSubKey: "RemainingCapacity")
                    ?? intVal("CurrentCapacity")
                    ?? 0

                if let health = bData?["MaximumCapacityPercent"] as? NSNumber {
                    snap.appleHealthPercent = health.intValue
                } else if let health = dict["BatteryHealthMaximumCapacityPercent"] as? NSNumber {
                    snap.appleHealthPercent = health.intValue
                }

                snap.cycleCount = intVal("CycleCount") ?? 0
                snap.designCycleCount = intVal("DesignCycleCount9C") ?? 1000

                if let mfgRaw = dict["ManufactureDate"] ?? bData?["ManufactureDate"] {
                    snap.manufactureDate = Self.decodeManufactureDate(mfgRaw)
                }

                if let v = dict["Voltage"] as? NSNumber {
                    snap.voltageV = v.doubleValue / 1000.0
                }
                if let a = dict["Amperage"] as? NSNumber {
                    snap.amperageA = Double(a.int64Value) / 1000.0
                }
                if let temp = dict["Temperature"] as? NSNumber {
                    let c = temp.doubleValue > 1000 ? temp.doubleValue / 100.0 : temp.doubleValue / 10.0
                    if c > 0 && c < 85 {
                        snap.temperatureC = c
                    }
                }

                if let adapter = dict["AdapterDetails"] as? [String: Any] {
                    let watts = (adapter["Watts"] as? NSNumber)?.intValue ?? 0
                    let name = (adapter["Name"] as? String) ?? (adapter["Description"] as? String) ?? "Power Adapter"
                    let aVolt = ((adapter["AdapterVoltage"] as? NSNumber)?.doubleValue ?? 0) / 1000.0
                    let aAmp = ((adapter["Current"] as? NSNumber)?.doubleValue ?? 0) / 1000.0
                    if watts > 0 || !name.isEmpty {
                        snap.adapter = PowerAdapterInfo(watts: watts, name: name, voltageV: aVolt, amperageA: aAmp)
                    }
                }
            }
        }

        return snap
    }

    private static func decodeManufactureDate(_ raw: Any) -> Date? {
        if let date = raw as? Date {
            let yr = Calendar.current.component(.year, from: date)
            return (1990...2040).contains(yr) && date <= Date() ? date : nil
        }
        if let num = raw as? NSNumber {
            let val = num.intValue
            // Standard SBS 16-bit packed ManufactureDate: day=(val&0x1F), month=((val>>5)&0x0F), year=1980+((val>>9)&0x7F)
            let day = val & 0x1F
            let month = (val >> 5) & 0x0F
            let year = 1980 + ((val >> 9) & 0x7F)
            guard (1990...2040).contains(year), (1...12).contains(month), (1...31).contains(day) else {
                return nil
            }
            var comps = DateComponents()
            comps.year = year
            comps.month = month
            comps.day = day
            guard let date = Calendar(identifier: .gregorian).date(from: comps), date <= Date() else {
                return nil
            }
            return date
        }
        if let str = raw as? String {
            let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
            for fmt in ["yyyy-MM-dd", "yyyy/MM/dd", "MM/dd/yyyy"] {
                let df = DateFormatter()
                df.locale = Locale(identifier: "en_US_POSIX")
                df.dateFormat = fmt
                if let d = df.date(from: trimmed) {
                    let yr = Calendar.current.component(.year, from: d)
                    if (1990...2040).contains(yr) && d <= Date() { return d }
                }
            }
        }
        return nil
    }
}
