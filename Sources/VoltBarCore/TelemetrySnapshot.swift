import Foundation

public enum VoltBarVersion {
    public static let marketing = "1.3.0"
    public static let build = "4"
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

    public init(
        totalOperatingHours: Int? = nil,
        maxTemperatureC: Double? = nil,
        minTemperatureC: Double? = nil,
        maxChargeCurrentA: Double? = nil,
        maxDischargeCurrentA: Double? = nil
    ) {
        self.totalOperatingHours = totalOperatingHours
        self.maxTemperatureC = maxTemperatureC
        self.minTemperatureC = minTemperatureC
        self.maxChargeCurrentA = maxChargeCurrentA
        self.maxDischargeCurrentA = maxDischargeCurrentA
    }

    public var hasAnyValue: Bool {
        totalOperatingHours != nil ||
        maxTemperatureC != nil ||
        minTemperatureC != nil ||
        maxChargeCurrentA != nil ||
        maxDischargeCurrentA != nil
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

    public init(watts: Int = 0, name: String = "", voltageV: Double = 0, amperageA: Double = 0) {
        self.watts = watts
        self.name = name
        self.voltageV = voltageV
        self.amperageA = amperageA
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

    public var adapter: CoreAdapterInfo?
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
        if let smcA = smcAmperageA {
            if abs(amperageA) > 0.01 && abs(smcA) > 0.01 && (smcA > 0) != (amperageA > 0) {
                return amperageA > 0 ? abs(smcA) : -abs(smcA)
            }
            return smcA
        }
        return amperageA
    }

    public var batteryPowerW: Double {
        let raw = effectiveVoltageV * effectiveAmperageA
        return abs(raw) < 0.15 ? 0.0 : raw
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
        peripherals: [WidgetPeripheralSnapshot] = []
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
