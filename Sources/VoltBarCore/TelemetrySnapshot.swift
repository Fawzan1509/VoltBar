import Foundation

public enum VoltBarVersion {
    public static let marketing = "2.4.0"
    public static let build = "17"
}

public struct UPSDeviceInfo: Codable, Identifiable, Equatable {
    public var id: String { name }
    public var name: String
    public var percent: Int
    public var isOnBatteryBackup: Bool
    public var timeToEmptyMinutes: Int?

    public init(name: String, percent: Int, isOnBatteryBackup: Bool, timeToEmptyMinutes: Int? = nil) {
        self.name = name
        self.percent = percent
        self.isOnBatteryBackup = isOnBatteryBackup
        self.timeToEmptyMinutes = timeToEmptyMinutes
    }
}

public struct USBPDRail: Codable, Identifiable, Equatable {
    public var id: String { "\(Int((voltageV * 10).rounded()))-\(Int((currentA * 100).rounded()))" }
    public var voltageV: Double
    public var currentA: Double
    public var watts: Int { Int((voltageV * currentA).rounded()) }
    public var isActive: Bool

    public init(voltageV: Double, currentA: Double, isActive: Bool = false) {
        self.voltageV = voltageV
        self.currentA = currentA
        self.isActive = isActive
    }

    public var label: String {
        let vStr = voltageV.truncatingRemainder(dividingBy: 1) == 0 ? String(format: "%.0fV", voltageV) : String(format: "%.1fV", voltageV)
        let aStr = currentA.truncatingRemainder(dividingBy: 1) == 0 ? String(format: "%.0fA", currentA) : String(format: "%.1fA", currentA)
        let epr = watts > 100 ? " EPR" : ""
        return "\(vStr)/\(aStr) (\(watts)W\(epr))"
    }
}

public struct FanReading: Codable, Identifiable, Equatable {
    public var id: Int { index }
    public var index: Int
    public var rpm: Int
    public var maxRPM: Int?

    public init(index: Int, rpm: Int, maxRPM: Int? = nil) {
        self.index = index
        self.rpm = rpm
        self.maxRPM = maxRPM
    }

    public var speedPercent: Int? {
        guard let mx = maxRPM, mx > 0 else { return nil }
        return max(0, min(100, Int((Double(rpm) / Double(mx) * 100.0).rounded())))
    }
}

public struct ThermalSensorReading: Codable, Identifiable, Equatable {
    public var id: String { key }
    public var key: String
    public var label: String
    public var celsius: Double

    public init(key: String, label: String, celsius: Double) {
        self.key = key
        self.label = label
        self.celsius = celsius
    }
}

public enum CellBalanceStatus: String, Codable, Equatable {
    case balanced = "Balanced"
    case slightSpread = "Slight Spread"
    case imbalanced = "Imbalanced"

    public static func classify(deltaMV: Int) -> CellBalanceStatus {
        if deltaMV < 20 { return .balanced }
        if deltaMV <= 50 { return .slightSpread }
        return .imbalanced
    }
}

public struct CellVoltageInfo: Codable, Equatable {
    public var millivolts: [Int]

    public init(millivolts: [Int]) {
        self.millivolts = millivolts
    }

    public var deltaMV: Int {
        guard let lo = millivolts.min(), let hi = millivolts.max() else { return 0 }
        return max(0, hi - lo)
    }

    public var status: CellBalanceStatus {
        CellBalanceStatus.classify(deltaMV: deltaMV)
    }
}

public struct LifetimeStats: Codable, Equatable {
    public var totalOperatingHours: Int?
    public var maxTemperatureC: Double?
    public var minTemperatureC: Double?
    public var maxChargeCurrentA: Double?
    public var maxDischargeCurrentA: Double?
    public var timeAtHighSocHours: [Double]?
    public var cellDisconnectCount: Int?
    public var gasGaugeFirmwareVersion: String?

    public init(
        totalOperatingHours: Int? = nil,
        maxTemperatureC: Double? = nil,
        minTemperatureC: Double? = nil,
        maxChargeCurrentA: Double? = nil,
        maxDischargeCurrentA: Double? = nil,
        timeAtHighSocHours: [Double]? = nil,
        cellDisconnectCount: Int? = nil,
        gasGaugeFirmwareVersion: String? = nil
    ) {
        self.totalOperatingHours = totalOperatingHours
        self.maxTemperatureC = maxTemperatureC
        self.minTemperatureC = minTemperatureC
        self.maxChargeCurrentA = maxChargeCurrentA
        self.maxDischargeCurrentA = maxDischargeCurrentA
        self.timeAtHighSocHours = timeAtHighSocHours
        self.cellDisconnectCount = cellDisconnectCount
        self.gasGaugeFirmwareVersion = gasGaugeFirmwareVersion
    }

    public var hasAnyValue: Bool {
        totalOperatingHours != nil ||
        maxTemperatureC != nil ||
        minTemperatureC != nil ||
        maxChargeCurrentA != nil ||
        maxDischargeCurrentA != nil ||
        (timeAtHighSocHours?.isEmpty == false) ||
        cellDisconnectCount != nil ||
        gasGaugeFirmwareVersion != nil
    }
}

public struct PowerTelemetryInfo: Codable, Equatable {
    public var systemVoltageInV: Double?
    public var systemCurrentInA: Double?
    public var systemLoadW: Double?

    public init(systemVoltageInV: Double? = nil, systemCurrentInA: Double? = nil, systemLoadW: Double? = nil) {
        self.systemVoltageInV = systemVoltageInV
        self.systemCurrentInA = systemCurrentInA
        self.systemLoadW = systemLoadW
    }

    public var negotiatedInputW: Double? {
        guard let v = systemVoltageInV, let a = systemCurrentInA, v > 0, a > 0 else { return nil }
        return v * a
    }
}

public struct CoreAdapterInfo: Codable, Equatable {
    public var watts: Int = 0
    public var name: String = ""
    public var voltageV: Double = 0
    public var amperageA: Double = 0
    public var manufacturer: String? = nil
    public var modelID: String? = nil

    public init(
        watts: Int = 0,
        name: String = "",
        voltageV: Double = 0,
        amperageA: Double = 0,
        manufacturer: String? = nil,
        modelID: String? = nil
    ) {
        self.watts = watts
        self.name = name
        self.voltageV = voltageV
        self.amperageA = amperageA
        self.manufacturer = manufacturer
        self.modelID = modelID
    }
}

public enum ChargePhase: String, Codable, Equatable {
    case onHold = "On Hold"
    case full = "Full"
    case fastCharge = "Fast Charge"
    case charging = "Charging"
    case tapering = "Tapering"
    case trickle = "Trickle"
    case deficit = "Power Deficit"

    public static func classify(pluggedIn: Bool, charging: Bool, percent: Int, batteryPowerW: Double) -> ChargePhase? {
        guard pluggedIn else { return nil }
        if batteryPowerW < -0.15 { return .deficit }
        if !charging {
            return percent >= 99 ? .full : .onHold
        }
        if percent >= 80 && batteryPowerW >= 3.0 { return .tapering }
        if batteryPowerW >= 25.0 && percent < 80 { return .fastCharge }
        if batteryPowerW >= 8.0 && percent < 80 { return .charging }
        if batteryPowerW > 0.15 && batteryPowerW < 3.0 { return .trickle }
        return percent >= 99 ? .full : .onHold
    }
}

public enum BatterySampleState: String, Codable, Equatable {
    case charging
    case onHold
    case deficit
    case discharging

    public static func classify(pluggedIn: Bool, charging: Bool, powerW: Double) -> BatterySampleState {
        if !pluggedIn { return .discharging }
        if powerW < -0.15 { return .deficit }
        if charging && powerW > 0.15 { return .charging }
        return .onHold
    }
}

public struct CoreBatteryReading {
    public var timestamp: Date = Date()
    public var hasBattery: Bool = true
    public var percent: Int = 0
    public var isCharging: Bool = false
    public var isPluggedIn: Bool = false
    public var isFullyCharged: Bool = false
    public var isLowPowerMode: Bool = false
    public var isClamshellClosed: Bool = false
    public var thermalState: ProcessInfo.ThermalState = .nominal
    public var timeToEmptyMinutes: Int?
    public var timeToFullMinutes: Int?
    public var manufactureDate: Date?

    public var designCapacitymAh: Int = 0
    public var currentChargemAh: Int = 0
    public var nominalCapacitymAh: Int = 0
    public var rawMaxCapacitymAh: Int = 0
    public var appleHealthPercent: Int?
    public var cycleCount: Int = 0
    public var designCycleCount: Int = 1000

    public var voltageV: Double = 0
    public var amperageA: Double = 0
    public var temperatureC: Double?

    public var smcAvailable: Bool = false
    public var smcVoltageV: Double?
    public var smcAmperageA: Double?
    public var smcSystemPowerW: Double?
    public var smcTemperatureC: Double?
    public var fanRPMs: [Int] = []
    public var fanCount: Int = 0
    public var fans: [FanReading] = []
    public var thermalSensors: [ThermalSensorReading] = []

    public var adapter: CoreAdapterInfo?
    public var usbPDRails: [USBPDRail] = []
    public var upsDevices: [UPSDeviceInfo] = []
    public var powerTelemetry: PowerTelemetryInfo?
    public var cellVoltages: CellVoltageInfo?
    public var lifetimeStats: LifetimeStats?

    public init() {}

    public var effectiveTemperatureC: Double? {
        smcTemperatureC ?? temperatureC
    }

    public var effectiveVoltageV: Double {
        if let v = smcVoltageV, v > 5.0, v < 30.0 { return v }
        return voltageV
    }

    public var effectiveAmperageA: Double {
        let ioValid = abs(amperageA) > 0.001
        if let smcA = smcAmperageA, abs(smcA) > 0.001 {
            // Cross-check SMC B0AC sign against IORegistry signed current (>0 charging, <0 discharging).
            if ioValid && (smcA > 0) != (amperageA > 0) {
                return amperageA > 0 ? abs(smcA) : -abs(smcA)
            }
            return smcA
        }
        if ioValid {
            return amperageA
        }
        // Fallback when unplugged and both B0AC and IORegistry report 0: derive negative discharge current from system power.
        if !isPluggedIn, let sysW = smcSystemPowerW, sysW > 0.15, effectiveVoltageV > 5.0 {
            return -(sysW / effectiveVoltageV)
        }
        return 0.0
    }

    /// True signed battery power in watts (+ charging, - discharging, clamped to [-200, 200], noise < 0.15 W zeroed).
    public var batteryPowerW: Double {
        let raw = effectiveVoltageV * effectiveAmperageA
        let bounded = raw.isFinite && raw >= -200.0 && raw <= 200.0 ? raw : 0.0
        if abs(bounded) >= 0.15 {
            return bounded
        }
        if !isPluggedIn, let sysW = smcSystemPowerW, sysW >= 0.15, sysW <= 200.0 {
            return -sysW
        }
        return 0.0
    }

    public var isOnHold: Bool {
        isPluggedIn && !isCharging && batteryPowerW >= -0.15
    }

    public var rawHealthPercent: Int? {
        guard designCapacitymAh > 0 else { return nil }
        let maxCap = rawMaxCapacitymAh > 0 ? rawMaxCapacitymAh : nominalCapacitymAh
        guard maxCap > 0 else { return nil }
        return min(100, Int((Double(maxCap) / Double(designCapacitymAh) * 100.0).rounded()))
    }

    public var headlineHealthPercent: Int? {
        appleHealthPercent ?? rawHealthPercent
    }

    public var batteryAgeText: String? {
        guard let mfg = manufactureDate else { return nil }
        let comps = Calendar.current.dateComponents([.year, .month], from: mfg, to: Date())
        let yrs = comps.year ?? 0
        let mos = comps.month ?? 0
        guard yrs >= 0, mos >= 0, yrs < 25 else { return nil }
        let dateLabel = mfg.formatted(.dateTime.month(.abbreviated).year())
        if yrs > 0 && mos > 0 { return "\(yrs) yr \(mos) mo · \(dateLabel)" }
        if yrs > 0 { return "\(yrs) yr · \(dateLabel)" }
        return "\(max(1, mos)) mo · \(dateLabel)"
    }

    public var isCableBottlenecked: Bool {
        guard isPluggedIn, let adapter = adapter, adapter.watts >= 90 else { return false }
        let demanding = (isCharging && percent < 80) || ((powerTelemetry?.systemLoadW ?? smcSystemPowerW ?? 0) >= 45.0)
        guard demanding else { return false }
        if let vIn = powerTelemetry?.systemVoltageInV, let aIn = powerTelemetry?.systemCurrentInA {
            return vIn >= 18.0 && vIn <= 22.0 && aIn > 0 && aIn <= 3.05 && (vIn * aIn) <= 62.0
        }
        return adapter.voltageV >= 18.0 && adapter.amperageA > 0 && adapter.amperageA <= 3.05
    }

    public var thermalStateName: String {
        switch thermalState {
        case .nominal: return "Nominal"
        case .fair: return "Fair"
        case .serious: return "Serious"
        case .critical: return "Critical"
        @unknown default: return "Unknown"
        }
    }
}

// MARK: - Shared Widget Snapshot (App Group with ad-hoc fallback)

public struct WidgetPeripheralSnapshot: Codable, Identifiable, Equatable {
    public var id: String
    public var name: String
    public var percent: Int
    public var kind: String

    public init(id: String, name: String, percent: Int, kind: String) {
        self.id = id
        self.name = name
        self.percent = percent
        self.kind = kind
    }
}

public struct WidgetSnapshot: Codable, Equatable {
    public var updatedAt: Date
    public var hasBattery: Bool
    public var percent: Int
    public var isPluggedIn: Bool
    public var isCharging: Bool
    public var isOnHold: Bool
    public var statusLabel: String
    public var healthPercent: Int?
    public var temperatureC: Double?
    public var powerW: Double
    public var systemPowerW: Double?
    public var timeRemainingMinutes: Int?
    public var keepAwakeActive: Bool
    public var peripherals: [WidgetPeripheralSnapshot]
    public var nearbyMacName: String?
    public var nearbyMacPercent: Int?
    public var nearbyMacCharging: Bool?

    public init(
        updatedAt: Date = Date(),
        hasBattery: Bool = true,
        percent: Int = 0,
        isPluggedIn: Bool = false,
        isCharging: Bool = false,
        isOnHold: Bool = false,
        statusLabel: String = "On Battery",
        healthPercent: Int? = nil,
        temperatureC: Double? = nil,
        powerW: Double = 0,
        systemPowerW: Double? = nil,
        timeRemainingMinutes: Int? = nil,
        keepAwakeActive: Bool = false,
        peripherals: [WidgetPeripheralSnapshot] = [],
        nearbyMacName: String? = nil,
        nearbyMacPercent: Int? = nil,
        nearbyMacCharging: Bool? = nil
    ) {
        self.updatedAt = updatedAt
        self.hasBattery = hasBattery
        self.percent = percent
        self.isPluggedIn = isPluggedIn
        self.isCharging = isCharging
        self.isOnHold = isOnHold
        self.statusLabel = statusLabel
        self.healthPercent = healthPercent
        self.temperatureC = temperatureC
        self.powerW = powerW
        self.systemPowerW = systemPowerW
        self.timeRemainingMinutes = timeRemainingMinutes
        self.keepAwakeActive = keepAwakeActive
        self.peripherals = peripherals
        self.nearbyMacName = nearbyMacName
        self.nearbyMacPercent = nearbyMacPercent
        self.nearbyMacCharging = nearbyMacCharging
    }
}

public enum WidgetSnapshotStore {
    public static let appGroupID = "group.local.voltbar.app"
    public static let fileName = "widget_snapshot.json"
    public static let keepAwakeCommandKey = "vb.widget.keepAwakeRequested"
    public static let keepAwakeNotificationName = Notification.Name("local.voltbar.keepAwakeChanged")

    public static var snapshotURL: URL {
        if let groupURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID) {
            return groupURL.appendingPathComponent(fileName)
        }
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent("VoltBar", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent(fileName)
    }

    public static func write(_ snapshot: WidgetSnapshot) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(snapshot) else { return }
        try? data.write(to: snapshotURL, options: .atomic)
    }

    public static func read() -> WidgetSnapshot? {
        guard let data = try? Data(contentsOf: snapshotURL) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(WidgetSnapshot.self, from: data)
    }
}
