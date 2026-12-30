import Foundation
import IOKit
import IOKit.ps

/// Shared read-only IOKit + AppleSMC hardware telemetry reader used by both VoltBar and the `voltbar` CLI.
public final class HardwareTelemetryReader {
    private let smc = SMCReader()
    private let serviceLock = NSLock()
    private var batteryService: io_service_t = 0
    private var rootDomainService: io_service_t = 0

    public init() {}

    deinit {
        close()
    }

    public func close() {
        serviceLock.lock()
        if batteryService != 0 {
            IOObjectRelease(batteryService)
            batteryService = 0
        }
        if rootDomainService != 0 {
            IOObjectRelease(rootDomainService)
            rootDomainService = 0
        }
        serviceLock.unlock()
        smc.close()
    }

    private func readBatteryProperties() -> [String: Any]? {
        serviceLock.lock()
        defer { serviceLock.unlock() }

        for attempt in 0..<2 {
            if batteryService == 0 {
                batteryService = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
            }
            guard batteryService != 0 else { return nil }

            var propsRef: Unmanaged<CFMutableDictionary>?
            let kr = IORegistryEntryCreateCFProperties(batteryService, &propsRef, kCFAllocatorDefault, 0)
            if kr == KERN_SUCCESS, let dict = propsRef?.takeRetainedValue() as? [String: Any] {
                return dict
            }
            // Stale handle after deep sleep or hardware reset — release and retry lazily once.
            IOObjectRelease(batteryService)
            batteryService = 0
            if attempt == 1 { break }
        }
        return nil
    }

    private func readClamshellClosed() -> Bool {
        serviceLock.lock()
        defer { serviceLock.unlock() }

        for attempt in 0..<2 {
            if rootDomainService == 0 {
                rootDomainService = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
            }
            guard rootDomainService != 0 else { return false }

            if let prop = IORegistryEntryCreateCFProperty(rootDomainService, "AppleClamshellState" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() {
                if let b = prop as? Bool { return b }
                if let n = prop as? NSNumber { return n.boolValue }
                return false
            }
            IOObjectRelease(rootDomainService)
            rootDomainService = 0
            if attempt == 1 { break }
        }
        return false
    }

    public func read() -> CoreBatteryReading {
        var snap = readIORegistryAndPowerSources()
        snap.timestamp = Date()
        snap.isLowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled
        snap.thermalState = ProcessInfo.processInfo.thermalState
        snap.isClamshellClosed = readClamshellClosed()

        let smcData = smc.read()
        snap.smcAvailable = smcData.available
        snap.smcVoltageV = smcData.batteryVoltageV
        snap.smcAmperageA = smcData.batteryCurrentA
        snap.smcSystemPowerW = smcData.systemPowerW
        snap.smcTemperatureC = smcData.batteryTempC
        snap.fanRPMs = smcData.fanRPMs
        snap.fanCount = smcData.fanCount
        snap.fans = smcData.fans
        snap.thermalSensors = smcData.thermalSensors
        return snap
    }

    private func readIORegistryAndPowerSources() -> CoreBatteryReading {
        var snap = CoreBatteryReading()

        // 1. IOPowerSources
        if let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
           let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef],
           !list.isEmpty {
            var foundBattery = false
            var foundUPS: [UPSDeviceInfo] = []
            for ps in list {
                guard let desc = IOPSGetPowerSourceDescription(info, ps)?.takeUnretainedValue() as? [String: Any] else { continue }
                let type = desc[kIOPSTypeKey] as? String ?? ""
                if type == kIOPSUPSType {
                    let uName = (desc[kIOPSNameKey] as? String) ?? "UPS Backup"
                    let cur = (desc[kIOPSCurrentCapacityKey] as? Int) ?? 0
                    let maxCap = max(1, (desc[kIOPSMaxCapacityKey] as? Int) ?? 100)
                    let pct = max(0, min(100, Int((Double(cur) / Double(maxCap) * 100.0).rounded())))
                    let onBatt = (desc[kIOPSPowerSourceStateKey] as? String) == kIOPSBatteryPowerValue
                    let tte = (desc[kIOPSTimeToEmptyKey] as? Int).flatMap { $0 > 0 ? $0 : nil }
                    foundUPS.append(UPSDeviceInfo(name: uName, percent: pct, isOnBatteryBackup: onBatt, timeToEmptyMinutes: tte))
                    continue
                }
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
            }
            snap.upsDevices = foundUPS
            snap.hasBattery = foundBattery
        } else {
            snap.hasBattery = false
            snap.isPluggedIn = true
        }

        // 2. Persistent IORegistry AppleSmartBattery handle (supports classic + macOS 27 BatteryData sub-dict)
        if let dict = readBatteryProperties() {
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

                if let v = (dict["Voltage"] as? NSNumber) ?? (bData?["Voltage"] as? NSNumber) {
                    snap.voltageV = v.doubleValue / 1000.0
                }
                // Prefer InstantAmperage over Amperage (checking top-level and BatteryData),
                // decoding 64-bit signed two's-complement safely so negative discharge never collapses to 0.
                let rawCurrent = Self.signedInt64(dict["InstantAmperage"])
                    ?? Self.signedInt64(bData?["InstantAmperage"])
                    ?? Self.signedInt64(dict["Amperage"])
                    ?? Self.signedInt64(bData?["Amperage"])
                if let mA = rawCurrent {
                    let amps = Double(mA) / 1000.0
                    if amps >= -25.0 && amps <= 25.0 {
                        snap.amperageA = amps
                    }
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
                    let mfg = adapter["Manufacturer"] as? String
                    let modelID = (adapter["AdapterID"] as? NSNumber).map { "\($0.intValue)" }
                        ?? (adapter["Model"] as? String)
                        ?? (adapter["SerialString"] as? String)
                    if watts > 0 || !name.isEmpty {
                        snap.adapter = CoreAdapterInfo(
                            watts: watts,
                            name: name,
                            voltageV: aVolt,
                            amperageA: aAmp,
                            manufacturer: mfg,
                            modelID: modelID
                        )
                    }
                    // Parse USB-PD PDO profiles from UsbHvcMenu when exposed
                    if let hvcMenu = adapter["UsbHvcMenu"] as? [[String: Any]] {
                        let activeIdx = (adapter["UsbHvcHvcIndex"] as? NSNumber)?.intValue
                        var rails: [USBPDRail] = []
                        for (idx, item) in hvcMenu.enumerated() {
                            let mv = (item["MaxVoltage"] as? NSNumber)?.doubleValue ?? 0
                            let ma = (item["MaxCurrent"] as? NSNumber)?.doubleValue ?? 0
                            let v = mv > 100 ? mv / 1000.0 : mv
                            let a = ma > 100 ? ma / 1000.0 : ma
                            if v >= 4.0 && v <= 55.0 && a >= 0.5 && a <= 10.0 {
                                let matchesActive: Bool = {
                                    if let activeIdx { return idx == activeIdx }
                                    return aVolt > 0 && abs(v - aVolt) < 1.0
                                }()
                                rails.append(USBPDRail(voltageV: v, currentA: a, isActive: matchesActive))
                            }
                        }
                        snap.usbPDRails = rails
                    }
                }

                // Phase 1.1: Per-cell voltages (mV)
                if let cellsRaw = bData?["CellVoltage"] as? [NSNumber] {
                    let mvs = cellsRaw.map(\.intValue).filter { $0 > 1500 && $0 < 5000 }
                    if !mvs.isEmpty {
                        snap.cellVoltages = CellVoltageInfo(millivolts: mvs)
                    }
                }

                // Phase 1.2: LifetimeData + High-SOC / Controller telemetry
                let ltDict = bData?["LifetimeData"] as? [String: Any]
                let opHrs = (ltDict?["TotalOperatingTime"] as? NSNumber)?.intValue
                let maxT = (ltDict?["MaximumTemperature"] as? NSNumber).flatMap { Self.decodeLifetimeTemp($0.doubleValue) }
                let minT = (ltDict?["MinimumTemperature"] as? NSNumber).flatMap { Self.decodeLifetimeTemp($0.doubleValue) }
                let maxChg = (ltDict?["MaximumChargeCurrent"] as? NSNumber).flatMap { v -> Double? in
                    let a = abs(v.doubleValue) / 1000.0
                    return a > 0 && a < 30 ? a : nil
                }
                let maxDis = (ltDict?["MaximumDischargeCurrent"] as? NSNumber).flatMap { v -> Double? in
                    let a = abs(v.doubleValue) / 1000.0
                    return a > 0 && a < 40 ? a : nil
                }
                let highSocBands = (ltDict?["TimeAtHighSoc"] as? Data).flatMap(Self.decodeTimeAtHighSoc)
                let disconnectCount = (dict["BatteryCellDisconnectCount"] as? NSNumber)?.intValue
                let fwVersion: String? = {
                    if let s = dict["GasGaugeFirmwareVersion"] as? String {
                        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
                        return t.isEmpty ? nil : t
                    }
                    if let n = dict["GasGaugeFirmwareVersion"] as? NSNumber {
                        let v = n.uint32Value
                        return v > 0 ? String(format: "0x%X", v) : nil
                    }
                    return nil
                }()
                let stats = LifetimeStats(
                    totalOperatingHours: opHrs.flatMap { $0 > 0 ? $0 : nil },
                    maxTemperatureC: maxT,
                    minTemperatureC: minT,
                    maxChargeCurrentA: maxChg,
                    maxDischargeCurrentA: maxDis,
                    timeAtHighSocHours: highSocBands,
                    cellDisconnectCount: disconnectCount.flatMap { $0 >= 0 && $0 < 10000 ? $0 : nil },
                    gasGaugeFirmwareVersion: fwVersion
                )
                if stats.hasAnyValue {
                    snap.lifetimeStats = stats
                }

                // Phase 1.3: PowerTelemetryData (negotiated USB-PD input)
                if let ptd = dict["PowerTelemetryData"] as? [String: Any] {
                    let vIn = (ptd["SystemVoltageIn"] as? NSNumber).flatMap { v -> Double? in
                        let volts = v.doubleValue / 1000.0
                        return volts > 0 && volts < 60 ? volts : nil
                    }
                    let aIn = (ptd["SystemCurrentIn"] as? NSNumber).flatMap { a -> Double? in
                        let amps = a.doubleValue / 1000.0
                        return amps >= 0 && amps < 20 ? amps : nil
                    }
                    let loadW = (ptd["SystemLoad"] as? NSNumber).flatMap { w -> Double? in
                        let watts = w.doubleValue / 1000.0
                        return watts >= 0 && watts < 500 ? watts : nil
                    }
                    if vIn != nil || aIn != nil || loadW != nil {
                        snap.powerTelemetry = PowerTelemetryInfo(
                            systemVoltageInV: vIn,
                            systemCurrentInA: aIn,
                            systemLoadW: loadW
                        )
                    }
                }
        }

        return snap
    }

    private static func signedInt64(_ raw: Any?) -> Int64? {
        guard let raw else { return nil }
        if let u = raw as? UInt64 {
            return Int64(bitPattern: u)
        }
        if let i = raw as? Int64 {
            return i
        }
        if let n = raw as? NSNumber {
            // Check CFNumber unsigned 64-bit / int64 two's-complement cleanly
            return n.int64Value
        }
        return nil
    }

    private static func decodeTimeAtHighSoc(_ data: Data) -> [Double]? {
        guard data.count >= 4, data.count % 4 == 0 else { return nil }
        let bytes = [UInt8](data)
        let count = bytes.count / 4
        var values: [Double] = []
        values.reserveCapacity(count)
        for i in 0..<count {
            let base = i * 4
            let raw = UInt32(bytes[base])
                | (UInt32(bytes[base + 1]) << 8)
                | (UInt32(bytes[base + 2]) << 16)
                | (UInt32(bytes[base + 3]) << 24)
            // AppleSmartBattery TimeAtHighSoc counters are stored in minutes (or seconds on older controllers);
            // reject absurd values (> ~15 years of minutes) and convert to hours.
            guard raw < 8_000_000 else { return nil }
            values.append(Double(raw) / 60.0)
        }
        return values.contains(where: { $0 > 0 }) ? values : nil
    }

    private static func decodeLifetimeTemp(_ raw: Double) -> Double? {
        // Handle decicelsius (e.g. 425 => 42.5°C) vs whole °C (e.g. 42 => 42.0°C)
        let candidate = abs(raw) > 100 ? raw / 10.0 : raw
        return (-20.0...90.0).contains(candidate) ? candidate : nil
    }

    public static func decodeManufactureDate(_ raw: Any) -> Date? {
        if let date = raw as? Date {
            let yr = Calendar.current.component(.year, from: date)
            return (1990...2040).contains(yr) && date <= Date() ? date : nil
        }
        if let num = raw as? NSNumber {
            let val = num.intValue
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
