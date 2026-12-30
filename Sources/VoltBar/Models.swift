import AppKit
import Foundation
import SwiftUI
import VoltBarCore

enum AppTab: String, CaseIterable, Identifiable {
    case overview
    case history
    case devices
    case power
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: return "Overview"
        case .history: return "History"
        case .devices: return "Devices"
        case .power: return "Power"
        case .settings: return "Settings"
        }
    }

    var systemImage: String {
        switch self {
        case .overview: return "battery.100percent"
        case .history: return "chart.xyaxis.line"
        case .devices: return "airpodspro"
        case .power: return "bolt.fill"
        case .settings: return "slider.horizontal.3"
        }
    }
}

enum MenuBarDisplayMode: String, CaseIterable, Identifiable {
    case icon
    case percent
    case iconAndPercent
    case watts
    case timeRemaining
    case clockTime
    case temperature
    case iconPercentWatts
    case custom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .icon: return "Icon"
        case .percent: return "%"
        case .iconAndPercent: return "Icon + %"
        case .watts: return "Watts"
        case .timeRemaining: return "Time"
        case .clockTime: return "Clock"
        case .temperature: return "Temp"
        case .iconPercentWatts: return "% + W"
        case .custom: return "Custom"
        }
    }

    var requiresFastPolling: Bool {
        self == .watts || self == .iconPercentWatts || self == .custom
    }
}

enum MenuBarTokenMetric: String, CaseIterable, Identifiable {
    case percent
    case watts
    case temp
    case time
    case cycles
    case health

    var id: String { rawValue }

    var title: String {
        switch self {
        case .percent: return "Charge %"
        case .watts: return "Watts"
        case .temp: return "Temp"
        case .time: return "Time"
        case .cycles: return "Cycles"
        case .health: return "Health"
        }
    }
}

struct NVMeSMARTInfo: Equatable {
    var percentageUsed: Int
    var remainingHealthPercent: Int
    var totalWrittenTB: Double
    var powerOnHours: UInt64
    var temperatureC: Double?
}

struct ChargerStressResult: Equatable {
    var peakWatts: Double
    var avgVoltageV: Double
    var minVoltageV: Double
    var maxVoltageV: Double
    var tempRiseC: Double?
    var throttledNote: String?
    var durationSeconds: Int
    var completedAt: Date
}

enum MenuBarIconStyle: String, CaseIterable, Identifiable {
    case voltRing
    case voltBolt
    case powerGauge
    case sparkline

    var id: String { rawValue }

    var title: String {
        switch self {
        case .voltRing: return "Ring"
        case .voltBolt: return "Bolt"
        case .powerGauge: return "Gauge"
        case .sparkline: return "Spark"
        }
    }
}

enum TimeEstimateMode: String, CaseIterable, Identifiable {
    case smoothed
    case macosNative

    var id: String { rawValue }

    var title: String {
        switch self {
        case .smoothed: return "Smoothed"
        case .macosNative: return "macOS Native"
        }
    }
}

enum LiquidGlassVariant: String, CaseIterable, Identifiable {
    case regular
    case clear

    var id: String { rawValue }

    var title: String {
        switch self {
        case .regular: return "Regular"
        case .clear: return "Clear"
        }
    }
}

enum HUDStyle: String, CaseIterable, Identifiable {
    case notch
    case glassPill

    var id: String { rawValue }

    var title: String {
        switch self {
        case .notch: return "Notch Island"
        case .glassPill: return "Glass Pill"
        }
    }
}

enum AppearanceMode: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }

    var nsAppearance: NSAppearance? {
        switch self {
        case .system: return nil
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

enum TempUnit: String, CaseIterable, Identifiable {
    case celsius
    case fahrenheit

    var id: String { rawValue }

    var title: String {
        switch self {
        case .celsius: return "°C"
        case .fahrenheit: return "°F"
        }
    }

    func value(_ celsius: Double) -> Double {
        switch self {
        case .celsius: return celsius
        case .fahrenheit: return celsius * 9.0 / 5.0 + 32.0
        }
    }

    func format(_ celsius: Double, decimals: Int = 1) -> String {
        let v = value(celsius)
        switch self {
        case .celsius:
            return String(format: "%.\(decimals)f°C", v)
        case .fahrenheit:
            return String(format: "%.\(decimals)f°F", v)
        }
    }
}

enum CapacityUnit: String, CaseIterable, Identifiable {
    case mah
    case wh

    var id: String { rawValue }

    var title: String {
        switch self {
        case .mah: return "mAh"
        case .wh: return "Wh"
        }
    }

    var toggled: CapacityUnit { self == .mah ? .wh : .mah }
}

enum OverviewCardID: String, CaseIterable, Identifiable {
    case powerBudget
    case lastSleep
    case unplugReminder
    case keepAwake

    var id: String { rawValue }

    static let defaultOrder: [String] = allCases.map(\.rawValue)

    var title: String {
        switch self {
        case .powerBudget: return "Power Budget"
        case .lastSleep: return "Last Sleep"
        case .unplugReminder: return "Unplug Reminder"
        case .keepAwake: return "Keep Awake"
        }
    }

    var systemImage: String {
        switch self {
        case .powerBudget: return "gauge.with.dots.needle.33percent"
        case .lastSleep: return "bed.double.fill"
        case .unplugReminder: return "bell.badge.fill"
        case .keepAwake: return "cup.and.saucer.fill"
        }
    }
}

struct AdapterProfile: Codable, Identifiable, Equatable {
    var id: String
    var displayName: String
    var originalName: String
    var manufacturer: String?
    var modelID: String?
    var ratedWatts: Int
    var peakObservedW: Double
    var avgChargeTempSumC: Double
    var avgChargeTempCount: Int
    var sessionCount: Int
    var lastUsed: Date

    var avgChargeTempC: Double? {
        guard avgChargeTempCount > 0 else { return nil }
        return avgChargeTempSumC / Double(avgChargeTempCount)
    }
}

enum UpdateCheckState: Equatable {
    case idle
    case checking
    case upToDate(String)
    case available(version: String, url: URL)
    case error(String)
}

enum WebhookEvent: String, CaseIterable, Codable, Identifiable {
    case unplugTargetReached = "unplug_target_reached"
    case lowBattery = "low_battery"
    case highTemp = "high_temp"
    case unusualDrain = "unusual_drain"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .unplugTargetReached: return "Unplug Target"
        case .lowBattery: return "Low Battery"
        case .highTemp: return "High Temp"
        case .unusualDrain: return "Unusual Drain"
        }
    }
}

struct WebhookRule: Codable, Identifiable, Equatable {
    var id: String { event.rawValue }
    var event: WebhookEvent
    var enabled: Bool = false
    var url: String = ""
    var method: String = "POST"
    var bodyTemplate: String = "{\"event\":\"{{event}}\",\"percent\":{{percent}},\"power_w\":{{power_w}},\"temp_c\":{{temp_c}}}"
    var scriptPath: String = ""
}

struct NearbyMac: Identifiable, Equatable {
    var id: String
    var name: String
    var modelClass: String
    var percent: Int
    var isPluggedIn: Bool
    var isCharging: Bool
    var isOnHold: Bool
    var watts: Double
    var lastUpdated: Date
}

struct UnpluggedSessionSummary {
    var samples: [HistorySample]
    var startDate: Date
    var endDate: Date
    var isCompleted: Bool
    var activeSeconds: TimeInterval
    var sleepSeconds: TimeInterval
    var energyWh: Double
    var averageWatts: Double
}

struct CustomMilestone: Codable, Identifiable, Equatable {
    enum Direction: String, Codable, CaseIterable, Identifiable {
        case rising
        case falling
        var id: String { rawValue }
        var title: String { self == .rising ? "Rising" : "Falling" }
    }

    var id: UUID = UUID()
    var percent: Int
    var direction: Direction
    var enabled: Bool = true
    var playSound: Bool = false
}

enum ChargeHoldReason: Equatable {
    case thermalHold
    case chargeLimit

    var label: String {
        switch self {
        case .thermalHold: return "Paused (Warm Battery)"
        case .chargeLimit: return "On Hold (Charge Limit)"
        }
    }
}

/// Fine-grained high-frequency telemetry slice so wattage ticks avoid diffing slow metadata cards.
struct BatteryLiveState: Equatable {
    var percent: Int = 0
    var batteryPowerW: Double = 0
    var systemPowerW: Double? = nil
    var amperageA: Double = 0
    var isPluggedIn: Bool = false
    var isCharging: Bool = false
    var isOnHold: Bool = false
    var chargePhase: ChargePhase? = nil
    var holdReason: ChargeHoldReason? = nil
}

/// Fine-grained slow-changing battery metadata slice.
struct BatteryMetaState: Equatable {
    var cycleCount: Int = 0
    var designCapacitymAh: Int = 0
    var macosHealthPercent: Int? = nil
    var rawHealthPercent: Int? = nil
    var batteryAgeText: String? = nil
    var cellVoltages: CellVoltageInfo? = nil
    var lifetimeStats: LifetimeStats? = nil
}

struct DrainInsight: Equatable {
    enum Tone: Equatable { case high, normal, efficient }
    var text: String
    var tone: Tone
    var baselineW: Double
    var recent15mW: Double
}

enum Haptics {
    static func alignment() {
        guard UserDefaults.standard.object(forKey: "vb.hapticsEnabled") as? Bool ?? true else { return }
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
    }
}

enum HistoryMetric: String, CaseIterable, Identifiable {
    case charge
    case power
    case temp

    var id: String { rawValue }

    var title: String {
        switch self {
        case .charge: return "Charge %"
        case .power: return "Power (W)"
        case .temp: return "Temp"
        }
    }
}

enum AwakeMode: String, CaseIterable, Identifiable {
    case off
    case mac
    case display

    var id: String { rawValue }

    var title: String {
        switch self {
        case .off: return "Off"
        case .mac: return "Mac"
        case .display: return "Display"
        }
    }

    var systemImage: String {
        switch self {
        case .off: return "moon.zzz"
        case .mac: return "cup.and.saucer.fill"
        case .display: return "sun.max.fill"
        }
    }
}

enum AwakeDuration: String, CaseIterable, Identifiable {
    case min30
    case hour1
    case hour2
    case indefinite

    var id: String { rawValue }

    var title: String {
        switch self {
        case .min30: return "30m"
        case .hour1: return "1h"
        case .hour2: return "2h"
        case .indefinite: return "∞"
        }
    }

    var seconds: TimeInterval? {
        switch self {
        case .min30: return 30 * 60
        case .hour1: return 60 * 60
        case .hour2: return 2 * 60 * 60
        case .indefinite: return nil
        }
    }
}

struct SleepBlocker: Identifiable, Equatable {
    var id: String { "\(pid)-\(processName)-\(assertion)" }
    var pid: Int
    var processName: String
    var assertion: String
    var reason: String
}

struct PendingSleepSnapshot: Codable, Equatable {
    var timestamp: Date
    var percent: Int
    var currentChargemAh: Int
    var isPluggedIn: Bool
}

struct SleepSession: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var sleepStart: Date
    var wakeTime: Date
    var startPercent: Int
    var endPercent: Int
    var percentLost: Int
    var mAhLost: Int
    var durationSeconds: TimeInterval
    var darkWakeCount: Int? = nil
    var wakeReasons: [String]? = nil

    var drainRatePerHour: Double {
        let hours = durationSeconds / 3600.0
        guard hours > 0 else { return 0 }
        return Double(percentLost) / hours
    }

    var formattedDuration: String {
        let totalMins = Int((durationSeconds / 60.0).rounded())
        let h = totalMins / 60
        let m = totalMins % 60
        if h > 0 { return "\(h)h \(m)m" }
        return "\(m)m"
    }

    var wakeSummaryText: String? {
        guard let count = darkWakeCount, count > 0 else { return nil }
        let label = count == 1 ? "1 dark wake" : "\(count) dark wakes"
        if let reasons = wakeReasons, !reasons.isEmpty {
            return "\(label) · \(reasons.prefix(2).joined(separator: ", "))"
        }
        return label
    }
}

struct ChargeSession: Codable, Equatable {
    var startTime: Date
    var endTime: Date
    var startPercent: Int
    var endPercent: Int
    var averageWatts: Double
    var peakTempC: Double?

    var gainedPercent: Int { max(0, endPercent - startPercent) }

    var formattedDuration: String {
        let totalMins = max(1, Int((endTime.timeIntervalSince(startTime) / 60.0).rounded()))
        let h = totalMins / 60
        let m = totalMins % 60
        if h > 0 { return "\(h)h \(m)m" }
        return "\(m)m"
    }

    func summaryText(tempUnit: TempUnit) -> String {
        let tempPart = peakTempC.map { " · peak \(tempUnit.format($0, decimals: 1))" } ?? ""
        return String(format: "+%d%% in %@ · avg %.0fW%@", gainedPercent, formattedDuration, averageWatts, tempPart)
    }
}

struct HealthLogEntry: Codable, Identifiable, Equatable {
    var id: String { date }
    var date: String
    var macosHealthPercent: Int?
    var rawHealthPercent: Int?
    var fullChargeMah: Int
    var designMah: Int
    var cycleCount: Int

    enum CodingKeys: String, CodingKey {
        case date
        case macosHealthPercent = "macos_health_percent"
        case rawHealthPercent = "raw_health_percent"
        case fullChargeMah = "full_charge_mah"
        case designMah = "design_mah"
        case cycleCount = "cycle_count"
    }

    var displayHealth: Int? {
        macosHealthPercent ?? rawHealthPercent
    }
}

struct EnergyConsumer: Identifiable, Equatable {
    var id: pid_t { pid }
    var pid: pid_t
    var name: String
    var cpuPercent: Double
    var icon: NSImage?
    var isGUIApp: Bool = false

    static func == (lhs: EnergyConsumer, rhs: EnergyConsumer) -> Bool {
        lhs.pid == rhs.pid && lhs.name == rhs.name && lhs.cpuPercent == rhs.cpuPercent && lhs.isGUIApp == rhs.isGUIApp
    }
}

struct BatteryCareScore: Equatable {
    var score: Int
    var heatMinutes: Int
    var deepDrops: Int
    var floatHours: Double
    var computedAt: Date

    var badgeColorName: String {
        if score >= 85 { return "green" }
        if score >= 65 { return "amber" }
        return "coral"
    }
}

struct ServiceHorizonForecast: Equatable {
    enum Status: Equatable {
        case insufficientData
        case stable
        case projected(date: Date, remainingMonths: Int, remainingCycles: Int?)
    }

    var status: Status
    var slopePerMonth: Double?
}

enum GlobalHotkeyOption: String, CaseIterable, Identifiable {
    case off
    case optionCmdV
    case controlOptionV
    case optionShiftV

    var id: String { rawValue }

    var title: String {
        switch self {
        case .off: return "Off"
        case .optionCmdV: return "⌥⌘V"
        case .controlOptionV: return "⌃⌥V"
        case .optionShiftV: return "⌥⇧V"
        }
    }
}

struct PowerAdapterInfo: Equatable {
    var watts: Int = 0
    var name: String = ""
    var voltageV: Double = 0
    var amperageA: Double = 0
    var manufacturer: String? = nil
    var modelID: String? = nil
}

struct BatterySnapshot: Equatable {
    var timestamp: Date = Date()
    var hasBattery: Bool = true
    var percent: Int = 0
    var isCharging: Bool = false
    var isPluggedIn: Bool = false
    var isFullyCharged: Bool = false
    var isLowPowerMode: Bool = false
    var isClamshellClosed: Bool = false
    var thermalState: ProcessInfo.ThermalState = .nominal
    var timeToEmptyMinutes: Int?
    var timeToFullMinutes: Int?
    var smoothedTimeToEmptyMinutes: Int?
    var ewmaDischargeW: Double? = nil
    var ewmaChargeW: Double? = nil
    var isPowerDeficit: Bool = false
    var manufactureDate: Date? = nil

    var designCapacitymAh: Int = 0
    var currentChargemAh: Int = 0
    var nominalCapacitymAh: Int = 0
    var rawMaxCapacitymAh: Int = 0
    var appleHealthPercent: Int?
    var cycleCount: Int = 0
    var designCycleCount: Int = 1000

    var voltageV: Double = 0
    var amperageA: Double = 0
    var temperatureC: Double?

    var smcAvailable: Bool = false
    var smcVoltageV: Double?
    var smcAmperageA: Double?
    var smcSystemPowerW: Double?
    var smcTemperatureC: Double?
    var fanRPMs: [Int] = []

    var adapter: PowerAdapterInfo?
    var powerTelemetry: PowerTelemetryInfo?
    var cellVoltages: CellVoltageInfo?
    var lifetimeStats: LifetimeStats?

    var effectiveTemperatureC: Double? {
        smcTemperatureC ?? temperatureC
    }

    var effectiveVoltageV: Double {
        if let v = smcVoltageV, v > 5.0, v < 30.0 { return v }
        return voltageV
    }

    var effectiveAmperageA: Double {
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
    var batteryPowerW: Double {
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

    /// Positive discharge magnitude used by Power Budget (preferring signed battery draw, then EWMA, then system power).
    var powerBudgetCurrentDrawW: Double {
        if batteryPowerW < -0.15 {
            return abs(batteryPowerW)
        }
        if let ewma = ewmaDischargeW, ewma >= 0.15 {
            return ewma
        }
        if let sysW = smcSystemPowerW, sysW >= 0.15 {
            return sysW
        }
        return 0.0
    }

    var chargePhase: ChargePhase? {
        ChargePhase.classify(
            pluggedIn: isPluggedIn,
            charging: isCharging,
            percent: percent,
            batteryPowerW: batteryPowerW
        )
    }

    var isOnHold: Bool {
        isPluggedIn && !isCharging && percent < 99 && batteryPowerW >= -0.15
    }

    var holdReason: ChargeHoldReason? {
        guard isOnHold else { return nil }
        if let temp = effectiveTemperatureC, temp >= 40.0 {
            return .thermalHold
        }
        return .chargeLimit
    }

    var liveState: BatteryLiveState {
        BatteryLiveState(
            percent: percent,
            batteryPowerW: batteryPowerW,
            systemPowerW: smcSystemPowerW,
            amperageA: effectiveAmperageA,
            isPluggedIn: isPluggedIn,
            isCharging: isCharging,
            isOnHold: isOnHold,
            chargePhase: chargePhase,
            holdReason: holdReason
        )
    }

    var metaState: BatteryMetaState {
        BatteryMetaState(
            cycleCount: cycleCount,
            designCapacitymAh: designCapacitymAh,
            macosHealthPercent: appleHealthPercent,
            rawHealthPercent: rawHealthPercent,
            batteryAgeText: batteryAgeText,
            cellVoltages: cellVoltages,
            lifetimeStats: lifetimeStats
        )
    }

    var isCableBottlenecked: Bool {
        guard isPluggedIn, let adapter = adapter, adapter.watts >= 90 else { return false }
        let demanding = (isCharging && percent < 80) || ((powerTelemetry?.systemLoadW ?? smcSystemPowerW ?? 0) >= 45.0)
        guard demanding else { return false }
        if let vIn = powerTelemetry?.systemVoltageInV, let aIn = powerTelemetry?.systemCurrentInA {
            return vIn >= 18.0 && vIn <= 22.0 && aIn > 0 && aIn <= 3.05 && (vIn * aIn) <= 62.0
        }
        return adapter.voltageV >= 18.0 && adapter.amperageA > 0 && adapter.amperageA <= 3.05
    }

    var rawHealthPercent: Int? {
        guard designCapacitymAh > 0 else { return nil }
        let maxCap = rawMaxCapacitymAh > 0 ? rawMaxCapacitymAh : nominalCapacitymAh
        guard maxCap > 0 else { return nil }
        return min(100, Int((Double(maxCap) / Double(designCapacitymAh) * 100.0).rounded()))
    }

    var headlineHealthPercent: Int? {
        appleHealthPercent ?? rawHealthPercent
    }

    var batteryAgeText: String? {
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

    var statusLabel: String {
        if !hasBattery { return "On AC Power" }
        if isFullyCharged && isPluggedIn { return "Fully Charged" }
        if isCharging && batteryPowerW > 0.15 { return "Charging" }
        if let reason = holdReason { return reason.label }
        if isPluggedIn { return "Power Adapter" }
        return "On Battery"
    }

    func effectiveTimeEstimateMinutes(mode: TimeEstimateMode) -> Int? {
        if isCharging, let mins = timeToFullMinutes, mins > 0, mins < 24 * 60 { return mins }
        if !isPluggedIn {
            if mode == .smoothed, let sm = smoothedTimeToEmptyMinutes, sm > 0, sm < 48 * 60 {
                return sm
            }
            if let mins = timeToEmptyMinutes, mins > 0, mins < 48 * 60 {
                return mins
            }
        }
        return nil
    }

    /// Split lithium-ion CC/CV ETA estimates while actively charging below 80%.
    var splitChargeETAs: (to80: Int, to100: Int)? {
        guard isPluggedIn, isCharging, batteryPowerW > 0.15, percent < 80 else { return nil }
        let chargeW = max(batteryPowerW, ewmaChargeW ?? batteryPowerW)
        let maxCap = rawMaxCapacitymAh > 0 ? rawMaxCapacitymAh : (nominalCapacitymAh > 0 ? nominalCapacitymAh : designCapacitymAh)
        guard chargeW > 1.0, maxCap > 500, effectiveVoltageV > 5.0 else { return nil }

        let target80mAh = Double(maxCap) * 0.80
        let remainTo80mAh = max(0, target80mAh - Double(currentChargemAh))
        let energyTo80Wh = remainTo80mAh * effectiveVoltageV / 1000.0
        let minsTo80 = max(1, Int(((energyTo80Wh / chargeW) * 60.0).rounded()))

        // Empirical CV taper phase (80% -> 100%) takes ~1.7× the linear rate of the final 20%
        let tail20Wh = (Double(maxCap) * 0.20) * effectiveVoltageV / 1000.0
        let estimatedTailMins = (tail20Wh / chargeW) * 60.0 * 1.7
        let empiricalFull = minsTo80 + max(10, Int(estimatedTailMins.rounded()))

        let minsTo100: Int
        if let macTTF = timeToFullMinutes,
           macTTF >= minsTo80 + 5,
           macTTF <= minsTo80 + Int(estimatedTailMins * 2.5) + 15 {
            minsTo100 = macTTF
        } else {
            minsTo100 = empiricalFull
        }

        return (to80: min(minsTo80, 12 * 60), to100: min(max(minsTo80 + 5, minsTo100), 24 * 60))
    }

    func effectiveTimeEstimateText(mode: TimeEstimateMode) -> String? {
        if let split = splitChargeETAs {
            return "80% in \(formatDuration(split.to80)) · Full in \(formatDuration(split.to100))"
        }
        guard let mins = effectiveTimeEstimateMinutes(mode: mode) else { return nil }
        if isCharging {
            return percent >= 80 ? "Full in \(formatDuration(mins))" : "\(formatDuration(mins)) until full"
        }
        return "\(formatDuration(mins)) remaining"
    }

    func compactTimeText(mode: TimeEstimateMode) -> String? {
        guard let mins = effectiveTimeEstimateMinutes(mode: mode) else { return nil }
        return String(format: "%d:%02d", mins / 60, mins % 60)
    }

    func projectedClockTime(mode: TimeEstimateMode) -> String? {
        guard let mins = effectiveTimeEstimateMinutes(mode: mode) else { return nil }
        let target = Date().addingTimeInterval(TimeInterval(mins * 60))
        return target.formatted(.dateTime.hour().minute())
    }

    func projectedClockLabel(mode: TimeEstimateMode) -> String? {
        guard let clock = projectedClockTime(mode: mode) else { return nil }
        return isCharging ? "Full ~\(clock)" : "Empty ~\(clock)"
    }

    private func formatDuration(_ minutes: Int) -> String {
        let h = minutes / 60
        let m = minutes % 60
        if h > 0 { return "\(h)h \(m)m" }
        return "\(m)m"
    }
}

struct HistorySample: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var timestamp: Date
    var percent: Int
    var isPluggedIn: Bool
    var isCharging: Bool
    var powerW: Double
    var temperatureC: Double?
    var healthPercent: Int?
}

enum PeripheralKind: String, Equatable {
    case airPods
    case headphones
    case mouse
    case keyboard
    case trackpad
    case other

    var systemImage: String {
        switch self {
        case .airPods: return "airpodspro"
        case .headphones: return "headphones"
        case .mouse: return "computermouse.fill"
        case .keyboard: return "keyboard.fill"
        case .trackpad: return "rectangle.and.hand.point.up.left.filled"
        case .other: return "dot.radiowaves.left.and.right"
        }
    }
}

struct PeripheralDevice: Identifiable, Equatable {
    var id: String
    var name: String
    var kind: PeripheralKind
    var batteryPercent: Int?
    var leftPercent: Int?
    var rightPercent: Int?
    var casePercent: Int?
    var leftCharging: Bool = false
    var rightCharging: Bool = false
    var caseCharging: Bool = false
    var source: String
    var lastSeen: Date = Date()
}

/// Non-persisted interactive UI state (kept in ObservableObject to avoid SwiftUI @State macro dependency on CLT).
final class UIState: ObservableObject {
    @Published var hoveredTab: AppTab? = nil
    @Published var hoveredControl: String? = nil
    @Published var sleepBlockersExpanded: Bool = false
    @Published var scrubbedSampleID: UUID? = nil
    @Published var lastHapticSampleID: UUID? = nil
    @Published var historyMetric: HistoryMetric = .charge
    @Published var showHiddenDevices: Bool = false
    @Published var reportCopied: Bool = false
    @Published var powerBudgetExpanded: Bool = false
    @Published var powerBudgetHours: Int = 4
    @Published var cellVoltagesExpanded: Bool = false
    @Published var lifetimeStatsExpanded: Bool = false
    @Published var sleepReasonsExpanded: Bool = false
    @Published var cliInstallCopied: Bool = false
    @Published var isPinned: Bool = false
    @Published var popoverVisible: Bool = false
    @Published var scrollToBatteryWear: Bool = false
    @Published var savedChargersExpanded: Bool = false
    @Published var updateCheckState: UpdateCheckState = .idle
    @Published var editingProfileID: String? = nil
    @Published var editingProfileName: String = ""
    @Published var backupStatusMessage: String? = nil
    @Published var webhookTestStatuses: [String: String] = [:]
    @Published var expandedWebhookEvent: String? = nil
    @Published var diagnosticsStatusMessage: String? = nil
    @Published var newMilestonePercent: Int = 50
    @Published var newMilestoneDirection: CustomMilestone.Direction = .falling
    @Published var newMilestoneSound: Bool = false
    @Published var usbPowerExpanded: Bool = true
    @Published var settingsSearchQuery: String = ""
    @Published var externalHudNote: String? = nil
    @Published var ssdExpanded: Bool = false
}

final class AppSettings: ObservableObject {
    private let defaults: UserDefaults

    @Published var liquidGlassEnabled: Bool {
        didSet { defaults.set(liquidGlassEnabled, forKey: "vb.liquidGlassEnabled") }
    }
    @Published var liquidGlassVariant: LiquidGlassVariant {
        didSet { defaults.set(liquidGlassVariant.rawValue, forKey: "vb.liquidGlassVariant") }
    }
    @Published var dynamicGlassTint: Bool {
        didSet { defaults.set(dynamicGlassTint, forKey: "vb.dynamicGlassTint") }
    }
    @Published var appearanceMode: AppearanceMode {
        didSet { defaults.set(appearanceMode.rawValue, forKey: "vb.appearanceMode") }
    }
    @Published var menuBarMode: MenuBarDisplayMode {
        didSet { defaults.set(menuBarMode.rawValue, forKey: "vb.menuBarMode") }
    }
    @Published var menuBarIconStyle: MenuBarIconStyle {
        didSet { defaults.set(menuBarIconStyle.rawValue, forKey: "vb.menuBarIconStyle") }
    }
    @Published var timeEstimateMode: TimeEstimateMode {
        didSet { defaults.set(timeEstimateMode.rawValue, forKey: "vb.timeEstimateMode") }
    }
    @Published var tempUnit: TempUnit {
        didSet { defaults.set(tempUnit.rawValue, forKey: "vb.tempUnit") }
    }
    @Published var unplugReminderEnabled: Bool {
        didSet { defaults.set(unplugReminderEnabled, forKey: "vb.unplugReminderEnabled") }
    }
    @Published var unplugTargetPercent: Int {
        didSet { defaults.set(unplugTargetPercent, forKey: "vb.unplugTargetPercent") }
    }
    @Published var lowBatteryAlertEnabled: Bool {
        didSet { defaults.set(lowBatteryAlertEnabled, forKey: "vb.lowBatteryAlertEnabled") }
    }
    @Published var lowBatteryThreshold: Int {
        didSet { defaults.set(lowBatteryThreshold, forKey: "vb.lowBatteryThreshold") }
    }
    @Published var heatAlertEnabled: Bool {
        didSet { defaults.set(heatAlertEnabled, forKey: "vb.heatAlertEnabled") }
    }
    @Published var heatThresholdC: Double {
        didSet { defaults.set(heatThresholdC, forKey: "vb.heatThresholdC") }
    }
    @Published var sleepDrainAlertEnabled: Bool {
        didSet { defaults.set(sleepDrainAlertEnabled, forKey: "vb.sleepDrainAlertEnabled") }
    }
    @Published var sleepDrainThreshold: Int {
        didSet { defaults.set(sleepDrainThreshold, forKey: "vb.sleepDrainThreshold") }
    }
    @Published var keepAwakeMinBatteryEnabled: Bool {
        didSet { defaults.set(keepAwakeMinBatteryEnabled, forKey: "vb.keepAwakeMinBatteryEnabled") }
    }
    @Published var keepAwakeMinBatteryPercent: Int {
        didSet { defaults.set(keepAwakeMinBatteryPercent, forKey: "vb.keepAwakeMinBatteryPercent") }
    }
    @Published var pinnedDeviceIDs: [String] {
        didSet { defaults.set(pinnedDeviceIDs, forKey: "vb.pinnedDeviceIDs") }
    }
    @Published var hiddenDeviceIDs: [String] {
        didSet { defaults.set(hiddenDeviceIDs, forKey: "vb.hiddenDeviceIDs") }
    }
    @Published var globalShortcutEnabled: Bool {
        didSet { defaults.set(globalShortcutEnabled, forKey: "vb.globalShortcutEnabled") }
    }
    @Published var showClockTimeEstimate: Bool {
        didSet { defaults.set(showClockTimeEstimate, forKey: "vb.showClockTimeEstimate") }
    }
    @Published var floatingHudAlertsEnabled: Bool {
        didSet { defaults.set(floatingHudAlertsEnabled, forKey: "vb.floatingHudAlertsEnabled") }
    }
    @Published var menuBarAutoExpand: Bool {
        didSet { defaults.set(menuBarAutoExpand, forKey: "vb.menuBarAutoExpand") }
    }
    @Published var lowTimeAlertEnabled: Bool {
        didSet { defaults.set(lowTimeAlertEnabled, forKey: "vb.lowTimeAlertEnabled") }
    }
    @Published var lowTimeThresholdMinutes: Int {
        didSet { defaults.set(lowTimeThresholdMinutes, forKey: "vb.lowTimeThresholdMinutes") }
    }
    @Published var peripheralLowBatteryAlertEnabled: Bool {
        didSet { defaults.set(peripheralLowBatteryAlertEnabled, forKey: "vb.peripheralLowBatteryAlertEnabled") }
    }
    @Published var peripheralLowBatteryThreshold: Int {
        didSet { defaults.set(peripheralLowBatteryThreshold, forKey: "vb.peripheralLowBatteryThreshold") }
    }
    @Published var usbIosDeviceCheckEnabled: Bool {
        didSet { defaults.set(usbIosDeviceCheckEnabled, forKey: "vb.usbIosDeviceCheckEnabled") }
    }
    @Published var capacityUnit: CapacityUnit {
        didSet { defaults.set(capacityUnit.rawValue, forKey: "vb.capacityUnit") }
    }
    @Published var overviewCardOrder: [String] {
        didSet { defaults.set(overviewCardOrder, forKey: "vb.overviewCardOrder") }
    }
    @Published var hiddenOverviewCards: [String] {
        didSet { defaults.set(hiddenOverviewCards, forKey: "vb.hiddenOverviewCards") }
    }
    @Published var hapticsEnabled: Bool {
        didSet { defaults.set(hapticsEnabled, forKey: "vb.hapticsEnabled") }
    }
    @Published var unusualDrainAlertEnabled: Bool {
        didSet { defaults.set(unusualDrainAlertEnabled, forKey: "vb.unusualDrainAlertEnabled") }
    }
    @Published var unusualDrainMultiplier: Double {
        didSet { defaults.set(unusualDrainMultiplier, forKey: "vb.unusualDrainMultiplier") }
    }
    @Published var lastCalibrationTimestamp: Double {
        didSet {
            if lastCalibrationTimestamp > 0 {
                defaults.set(lastCalibrationTimestamp, forKey: "vb.lastCalibrationTimestamp")
            } else {
                defaults.removeObject(forKey: "vb.lastCalibrationTimestamp")
            }
        }
    }
    @Published var webhooksEnabled: Bool {
        didSet { defaults.set(webhooksEnabled, forKey: "vb.webhooksEnabled") }
    }
    @Published var airpodsConnectHudEnabled: Bool {
        didSet { defaults.set(airpodsConnectHudEnabled, forKey: "vb.airpodsConnectHudEnabled") }
    }
    @Published var localSyncEnabled: Bool {
        didSet { defaults.set(localSyncEnabled, forKey: "vb.localSyncEnabled") }
    }
    @Published var criticalAlertEnabled: Bool {
        didSet { defaults.set(criticalAlertEnabled, forKey: "vb.criticalAlertEnabled") }
    }
    @Published var criticalAlertThreshold: Int {
        didSet { defaults.set(criticalAlertThreshold, forKey: "vb.criticalAlertThreshold") }
    }
    @Published var plugHudEnabled: Bool {
        didSet { defaults.set(plugHudEnabled, forKey: "vb.plugHudEnabled") }
    }
    @Published var hasCompletedWelcome: Bool {
        didSet { defaults.set(hasCompletedWelcome, forKey: "vb.hasCompletedWelcome") }
    }
    @Published var hudStyle: HUDStyle {
        didSet { defaults.set(hudStyle.rawValue, forKey: "vb.hudStyle") }
    }
    @Published var clamshellHeatGuardEnabled: Bool {
        didSet { defaults.set(clamshellHeatGuardEnabled, forKey: "vb.clamshellHeatGuardEnabled") }
    }
    @Published var menuBarStackedLayout: Bool {
        didSet { defaults.set(menuBarStackedLayout, forKey: "vb.menuBarStackedLayout") }
    }
    @Published var menuBarTopMetric: MenuBarTokenMetric {
        didSet { defaults.set(menuBarTopMetric.rawValue, forKey: "vb.menuBarTopMetric") }
    }
    @Published var menuBarBottomMetric: MenuBarTokenMetric {
        didSet { defaults.set(menuBarBottomMetric.rawValue, forKey: "vb.menuBarBottomMetric") }
    }
    @Published var menuBarCustomFormat: String {
        didSet { defaults.set(menuBarCustomFormat, forKey: "vb.menuBarCustomFormat") }
    }
    @Published var menuBarDecimalPrecision: Bool {
        didSet { defaults.set(menuBarDecimalPrecision, forKey: "vb.menuBarDecimalPrecision") }
    }
    @Published var menuBarHideTimeOnAC: Bool {
        didSet { defaults.set(menuBarHideTimeOnAC, forKey: "vb.menuBarHideTimeOnAC") }
    }
    @Published var showSsdHealth: Bool {
        didSet { defaults.set(showSsdHealth, forKey: "vb.showSsdHealth") }
    }
    @Published var hudExternalMonitorsEnabled: Bool {
        didSet { defaults.set(hudExternalMonitorsEnabled, forKey: "vb.hudExternalMonitorsEnabled") }
    }
    @Published var suppressHudWhenMirroring: Bool {
        didSet { defaults.set(suppressHudWhenMirroring, forKey: "vb.suppressHudWhenMirroring") }
    }
    @Published var hideHudFromScreenCapture: Bool {
        didSet { defaults.set(hideHudFromScreenCapture, forKey: "vb.hideHudFromScreenCapture") }
    }
    @Published var globalHotkey: GlobalHotkeyOption {
        didSet {
            defaults.set(globalHotkey.rawValue, forKey: "vb.globalHotkey")
            let shouldEnable = (globalHotkey != .off)
            if globalShortcutEnabled != shouldEnable {
                globalShortcutEnabled = shouldEnable
            }
        }
    }
    @Published var customMilestones: [CustomMilestone] {
        didSet {
            if let data = try? JSONEncoder().encode(customMilestones) {
                defaults.set(data, forKey: "vb.customMilestones")
            }
        }
    }

    var orderedOverviewCardIDs: [OverviewCardID] {
        var ids = overviewCardOrder.compactMap(OverviewCardID.init(rawValue:))
        for card in OverviewCardID.allCases where !ids.contains(card) {
            ids.append(card)
        }
        return ids
    }

    var visibleOrderedOverviewCards: [OverviewCardID] {
        let hidden = Set(hiddenOverviewCards)
        return orderedOverviewCardIDs.filter { !hidden.contains($0.rawValue) }
    }

    func moveOverviewCard(_ card: OverviewCardID, offset: Int) {
        var current = orderedOverviewCardIDs.map(\.rawValue)
        guard let idx = current.firstIndex(of: card.rawValue) else { return }
        let dest = idx + offset
        guard dest >= 0, dest < current.count else { return }
        current.swapAt(idx, dest)
        overviewCardOrder = current
    }

    func isOverviewCardVisible(_ card: OverviewCardID) -> Bool {
        !hiddenOverviewCards.contains(card.rawValue)
    }

    func toggleOverviewCardVisibility(_ card: OverviewCardID) {
        if let idx = hiddenOverviewCards.firstIndex(of: card.rawValue) {
            hiddenOverviewCards.remove(at: idx)
        } else {
            hiddenOverviewCards.append(card.rawValue)
        }
    }

    @Published var selectedTab: AppTab = .overview
    @Published var historyRangeHours: Int = 24
    @Published var exportMessage: String? = nil
    @Published var launchAtLogin: Bool = false
    @Published var loginStatusNote: String? = nil

    init(userDefaults: UserDefaults = .standard) {
        self.defaults = userDefaults
        defaults.register(defaults: [
            "vb.liquidGlassEnabled": true,
            "vb.liquidGlassVariant": LiquidGlassVariant.regular.rawValue,
            "vb.dynamicGlassTint": false,
            "vb.appearanceMode": AppearanceMode.system.rawValue,
            "vb.menuBarMode": MenuBarDisplayMode.iconAndPercent.rawValue,
            "vb.menuBarIconStyle": MenuBarIconStyle.voltRing.rawValue,
            "vb.timeEstimateMode": TimeEstimateMode.smoothed.rawValue,
            "vb.tempUnit": TempUnit.celsius.rawValue,
            "vb.unplugReminderEnabled": true,
            "vb.unplugTargetPercent": 80,
            "vb.lowBatteryAlertEnabled": true,
            "vb.lowBatteryThreshold": 20,
            "vb.heatAlertEnabled": true,
            "vb.heatThresholdC": 42.0,
            "vb.sleepDrainAlertEnabled": true,
            "vb.sleepDrainThreshold": 5,
            "vb.keepAwakeMinBatteryEnabled": true,
            "vb.keepAwakeMinBatteryPercent": 20,
            "vb.pinnedDeviceIDs": [String](),
            "vb.hiddenDeviceIDs": [String](),
            "vb.globalShortcutEnabled": false,
            "vb.globalHotkey": GlobalHotkeyOption.off.rawValue,
            "vb.clamshellHeatGuardEnabled": true,
            "vb.menuBarStackedLayout": false,
            "vb.menuBarTopMetric": MenuBarTokenMetric.percent.rawValue,
            "vb.menuBarBottomMetric": MenuBarTokenMetric.watts.rawValue,
            "vb.menuBarCustomFormat": "{percent} · {watts}",
            "vb.menuBarDecimalPrecision": false,
            "vb.menuBarHideTimeOnAC": true,
            "vb.showSsdHealth": true,
            "vb.hudExternalMonitorsEnabled": true,
            "vb.suppressHudWhenMirroring": true,
            "vb.hideHudFromScreenCapture": false,
            "vb.showClockTimeEstimate": true,
            "vb.floatingHudAlertsEnabled": false,
            "vb.menuBarAutoExpand": false,
            "vb.lowTimeAlertEnabled": false,
            "vb.lowTimeThresholdMinutes": 15,
            "vb.peripheralLowBatteryAlertEnabled": false,
            "vb.peripheralLowBatteryThreshold": 20,
            "vb.usbIosDeviceCheckEnabled": true,
            "vb.capacityUnit": CapacityUnit.mah.rawValue,
            "vb.overviewCardOrder": OverviewCardID.defaultOrder,
            "vb.hiddenOverviewCards": [String](),
            "vb.hapticsEnabled": true,
            "vb.unusualDrainAlertEnabled": false,
            "vb.unusualDrainMultiplier": 2.0,
            "vb.webhooksEnabled": false,
            "vb.airpodsConnectHudEnabled": true,
            "vb.localSyncEnabled": false,
            "vb.criticalAlertEnabled": true,
            "vb.criticalAlertThreshold": 5,
            "vb.plugHudEnabled": true,
            "vb.hasCompletedWelcome": false,
            "vb.hudStyle": HUDStyle.notch.rawValue
        ])

        self.liquidGlassEnabled = defaults.bool(forKey: "vb.liquidGlassEnabled")
        self.liquidGlassVariant = LiquidGlassVariant(rawValue: defaults.string(forKey: "vb.liquidGlassVariant") ?? "") ?? .regular
        self.dynamicGlassTint = defaults.bool(forKey: "vb.dynamicGlassTint")
        self.appearanceMode = AppearanceMode(rawValue: defaults.string(forKey: "vb.appearanceMode") ?? "") ?? .system
        self.menuBarMode = MenuBarDisplayMode(rawValue: defaults.string(forKey: "vb.menuBarMode") ?? "") ?? .iconAndPercent
        self.menuBarIconStyle = MenuBarIconStyle(rawValue: defaults.string(forKey: "vb.menuBarIconStyle") ?? "") ?? .voltRing
        self.timeEstimateMode = TimeEstimateMode(rawValue: defaults.string(forKey: "vb.timeEstimateMode") ?? "") ?? .smoothed
        self.tempUnit = TempUnit(rawValue: defaults.string(forKey: "vb.tempUnit") ?? "") ?? .celsius
        self.unplugReminderEnabled = defaults.bool(forKey: "vb.unplugReminderEnabled")
        self.unplugTargetPercent = defaults.integer(forKey: "vb.unplugTargetPercent")
        self.lowBatteryAlertEnabled = defaults.bool(forKey: "vb.lowBatteryAlertEnabled")
        self.lowBatteryThreshold = defaults.integer(forKey: "vb.lowBatteryThreshold")
        self.heatAlertEnabled = defaults.bool(forKey: "vb.heatAlertEnabled")
        self.heatThresholdC = defaults.double(forKey: "vb.heatThresholdC")
        self.sleepDrainAlertEnabled = defaults.bool(forKey: "vb.sleepDrainAlertEnabled")
        self.sleepDrainThreshold = defaults.integer(forKey: "vb.sleepDrainThreshold")
        self.keepAwakeMinBatteryEnabled = defaults.bool(forKey: "vb.keepAwakeMinBatteryEnabled")
        self.keepAwakeMinBatteryPercent = defaults.integer(forKey: "vb.keepAwakeMinBatteryPercent")
        self.pinnedDeviceIDs = defaults.stringArray(forKey: "vb.pinnedDeviceIDs") ?? []
        self.hiddenDeviceIDs = defaults.stringArray(forKey: "vb.hiddenDeviceIDs") ?? []
        self.globalShortcutEnabled = defaults.bool(forKey: "vb.globalShortcutEnabled")
        self.showClockTimeEstimate = defaults.bool(forKey: "vb.showClockTimeEstimate")
        self.floatingHudAlertsEnabled = defaults.bool(forKey: "vb.floatingHudAlertsEnabled")
        self.menuBarAutoExpand = defaults.bool(forKey: "vb.menuBarAutoExpand")
        self.lowTimeThresholdMinutes = defaults.integer(forKey: "vb.lowTimeThresholdMinutes")
        self.lowTimeAlertEnabled = defaults.bool(forKey: "vb.lowTimeAlertEnabled")
        self.peripheralLowBatteryThreshold = defaults.integer(forKey: "vb.peripheralLowBatteryThreshold")
        self.peripheralLowBatteryAlertEnabled = defaults.bool(forKey: "vb.peripheralLowBatteryAlertEnabled")
        self.usbIosDeviceCheckEnabled = defaults.bool(forKey: "vb.usbIosDeviceCheckEnabled")
        self.capacityUnit = CapacityUnit(rawValue: defaults.string(forKey: "vb.capacityUnit") ?? "") ?? .mah
        self.overviewCardOrder = defaults.stringArray(forKey: "vb.overviewCardOrder") ?? OverviewCardID.defaultOrder
        self.hiddenOverviewCards = defaults.stringArray(forKey: "vb.hiddenOverviewCards") ?? []
        self.hapticsEnabled = defaults.bool(forKey: "vb.hapticsEnabled")
        self.unusualDrainAlertEnabled = defaults.bool(forKey: "vb.unusualDrainAlertEnabled")
        let mult = defaults.double(forKey: "vb.unusualDrainMultiplier")
        self.unusualDrainMultiplier = mult > 0 ? mult : 2.0
        self.lastCalibrationTimestamp = defaults.double(forKey: "vb.lastCalibrationTimestamp")
        self.webhooksEnabled = defaults.bool(forKey: "vb.webhooksEnabled")
        self.airpodsConnectHudEnabled = defaults.bool(forKey: "vb.airpodsConnectHudEnabled")
        self.localSyncEnabled = defaults.bool(forKey: "vb.localSyncEnabled")
        self.criticalAlertEnabled = defaults.bool(forKey: "vb.criticalAlertEnabled")
        let crit = defaults.integer(forKey: "vb.criticalAlertThreshold")
        self.criticalAlertThreshold = (3...5).contains(crit) ? crit : 5
        self.plugHudEnabled = defaults.bool(forKey: "vb.plugHudEnabled")
        self.hasCompletedWelcome = defaults.bool(forKey: "vb.hasCompletedWelcome")
        self.hudStyle = HUDStyle(rawValue: defaults.string(forKey: "vb.hudStyle") ?? "") ?? .notch
        self.clamshellHeatGuardEnabled = defaults.bool(forKey: "vb.clamshellHeatGuardEnabled")
        self.menuBarStackedLayout = defaults.bool(forKey: "vb.menuBarStackedLayout")
        self.menuBarTopMetric = MenuBarTokenMetric(rawValue: defaults.string(forKey: "vb.menuBarTopMetric") ?? "") ?? .percent
        self.menuBarBottomMetric = MenuBarTokenMetric(rawValue: defaults.string(forKey: "vb.menuBarBottomMetric") ?? "") ?? .watts
        self.menuBarCustomFormat = defaults.string(forKey: "vb.menuBarCustomFormat") ?? "{percent} · {watts}"
        self.menuBarDecimalPrecision = defaults.bool(forKey: "vb.menuBarDecimalPrecision")
        self.menuBarHideTimeOnAC = defaults.bool(forKey: "vb.menuBarHideTimeOnAC")
        self.showSsdHealth = defaults.bool(forKey: "vb.showSsdHealth")
        self.hudExternalMonitorsEnabled = defaults.bool(forKey: "vb.hudExternalMonitorsEnabled")
        self.suppressHudWhenMirroring = defaults.bool(forKey: "vb.suppressHudWhenMirroring")
        self.hideHudFromScreenCapture = defaults.bool(forKey: "vb.hideHudFromScreenCapture")
        if let rawHK = defaults.string(forKey: "vb.globalHotkey"),
           let opt = GlobalHotkeyOption(rawValue: rawHK) {
            self.globalHotkey = opt
        } else {
            self.globalHotkey = defaults.bool(forKey: "vb.globalShortcutEnabled") ? .optionCmdV : .off
        }
        if let mData = defaults.data(forKey: "vb.customMilestones"),
           let decoded = try? JSONDecoder().decode([CustomMilestone].self, from: mData) {
            self.customMilestones = decoded
        } else {
            self.customMilestones = []
        }
    }

    /// Removes all `vb.*` preferences while preserving Sparkle updater state and log files.
    func resetAllToDefaults() {
        for key in defaults.dictionaryRepresentation().keys where key.hasPrefix("vb.") {
            if key == "vb.pendingSleepSnapshot" || key == "vb.lastChargeSession" { continue }
            defaults.removeObject(forKey: key)
        }
        reloadFromDefaults()
    }

    func reloadFromDefaults() {
        self.liquidGlassEnabled = defaults.bool(forKey: "vb.liquidGlassEnabled")
        self.liquidGlassVariant = LiquidGlassVariant(rawValue: defaults.string(forKey: "vb.liquidGlassVariant") ?? "") ?? .regular
        self.dynamicGlassTint = defaults.bool(forKey: "vb.dynamicGlassTint")
        self.appearanceMode = AppearanceMode(rawValue: defaults.string(forKey: "vb.appearanceMode") ?? "") ?? .system
        self.menuBarMode = MenuBarDisplayMode(rawValue: defaults.string(forKey: "vb.menuBarMode") ?? "") ?? .iconAndPercent
        self.menuBarIconStyle = MenuBarIconStyle(rawValue: defaults.string(forKey: "vb.menuBarIconStyle") ?? "") ?? .voltRing
        self.timeEstimateMode = TimeEstimateMode(rawValue: defaults.string(forKey: "vb.timeEstimateMode") ?? "") ?? .smoothed
        self.tempUnit = TempUnit(rawValue: defaults.string(forKey: "vb.tempUnit") ?? "") ?? .celsius
        self.unplugReminderEnabled = defaults.bool(forKey: "vb.unplugReminderEnabled")
        self.unplugTargetPercent = defaults.integer(forKey: "vb.unplugTargetPercent")
        self.lowBatteryAlertEnabled = defaults.bool(forKey: "vb.lowBatteryAlertEnabled")
        self.lowBatteryThreshold = defaults.integer(forKey: "vb.lowBatteryThreshold")
        self.heatAlertEnabled = defaults.bool(forKey: "vb.heatAlertEnabled")
        self.heatThresholdC = defaults.double(forKey: "vb.heatThresholdC")
        self.sleepDrainAlertEnabled = defaults.bool(forKey: "vb.sleepDrainAlertEnabled")
        self.sleepDrainThreshold = defaults.integer(forKey: "vb.sleepDrainThreshold")
        self.keepAwakeMinBatteryEnabled = defaults.bool(forKey: "vb.keepAwakeMinBatteryEnabled")
        self.keepAwakeMinBatteryPercent = defaults.integer(forKey: "vb.keepAwakeMinBatteryPercent")
        self.pinnedDeviceIDs = defaults.stringArray(forKey: "vb.pinnedDeviceIDs") ?? []
        self.hiddenDeviceIDs = defaults.stringArray(forKey: "vb.hiddenDeviceIDs") ?? []
        self.globalShortcutEnabled = defaults.bool(forKey: "vb.globalShortcutEnabled")
        self.showClockTimeEstimate = defaults.bool(forKey: "vb.showClockTimeEstimate")
        self.floatingHudAlertsEnabled = defaults.bool(forKey: "vb.floatingHudAlertsEnabled")
        self.menuBarAutoExpand = defaults.bool(forKey: "vb.menuBarAutoExpand")
        self.lowTimeThresholdMinutes = defaults.integer(forKey: "vb.lowTimeThresholdMinutes")
        self.lowTimeAlertEnabled = defaults.bool(forKey: "vb.lowTimeAlertEnabled")
        self.peripheralLowBatteryThreshold = defaults.integer(forKey: "vb.peripheralLowBatteryThreshold")
        self.peripheralLowBatteryAlertEnabled = defaults.bool(forKey: "vb.peripheralLowBatteryAlertEnabled")
        self.usbIosDeviceCheckEnabled = defaults.bool(forKey: "vb.usbIosDeviceCheckEnabled")
        self.capacityUnit = CapacityUnit(rawValue: defaults.string(forKey: "vb.capacityUnit") ?? "") ?? .mah
        self.overviewCardOrder = defaults.stringArray(forKey: "vb.overviewCardOrder") ?? OverviewCardID.defaultOrder
        self.hiddenOverviewCards = defaults.stringArray(forKey: "vb.hiddenOverviewCards") ?? []
        self.hapticsEnabled = defaults.bool(forKey: "vb.hapticsEnabled")
        self.unusualDrainAlertEnabled = defaults.bool(forKey: "vb.unusualDrainAlertEnabled")
        let mult = defaults.double(forKey: "vb.unusualDrainMultiplier")
        self.unusualDrainMultiplier = mult > 0 ? mult : 2.0
        self.lastCalibrationTimestamp = defaults.double(forKey: "vb.lastCalibrationTimestamp")
        self.webhooksEnabled = defaults.bool(forKey: "vb.webhooksEnabled")
        self.airpodsConnectHudEnabled = defaults.bool(forKey: "vb.airpodsConnectHudEnabled")
        self.localSyncEnabled = defaults.bool(forKey: "vb.localSyncEnabled")
        self.criticalAlertEnabled = defaults.bool(forKey: "vb.criticalAlertEnabled")
        let crit = defaults.integer(forKey: "vb.criticalAlertThreshold")
        self.criticalAlertThreshold = (3...5).contains(crit) ? crit : 5
        self.plugHudEnabled = defaults.bool(forKey: "vb.plugHudEnabled")
        self.hasCompletedWelcome = defaults.bool(forKey: "vb.hasCompletedWelcome")
        self.hudStyle = HUDStyle(rawValue: defaults.string(forKey: "vb.hudStyle") ?? "") ?? .notch
        self.clamshellHeatGuardEnabled = defaults.bool(forKey: "vb.clamshellHeatGuardEnabled")
        self.menuBarStackedLayout = defaults.bool(forKey: "vb.menuBarStackedLayout")
        self.menuBarTopMetric = MenuBarTokenMetric(rawValue: defaults.string(forKey: "vb.menuBarTopMetric") ?? "") ?? .percent
        self.menuBarBottomMetric = MenuBarTokenMetric(rawValue: defaults.string(forKey: "vb.menuBarBottomMetric") ?? "") ?? .watts
        self.menuBarCustomFormat = defaults.string(forKey: "vb.menuBarCustomFormat") ?? "{percent} · {watts}"
        self.menuBarDecimalPrecision = defaults.bool(forKey: "vb.menuBarDecimalPrecision")
        self.menuBarHideTimeOnAC = defaults.bool(forKey: "vb.menuBarHideTimeOnAC")
        self.showSsdHealth = defaults.bool(forKey: "vb.showSsdHealth")
        self.hudExternalMonitorsEnabled = defaults.bool(forKey: "vb.hudExternalMonitorsEnabled")
        self.suppressHudWhenMirroring = defaults.bool(forKey: "vb.suppressHudWhenMirroring")
        self.hideHudFromScreenCapture = defaults.bool(forKey: "vb.hideHudFromScreenCapture")
        if let rawHK = defaults.string(forKey: "vb.globalHotkey"),
           let opt = GlobalHotkeyOption(rawValue: rawHK) {
            self.globalHotkey = opt
        } else {
            self.globalHotkey = defaults.bool(forKey: "vb.globalShortcutEnabled") ? .optionCmdV : .off
        }
        if let mData = defaults.data(forKey: "vb.customMilestones"),
           let decoded = try? JSONDecoder().decode([CustomMilestone].self, from: mData) {
            self.customMilestones = decoded
        } else {
            self.customMilestones = []
        }
    }
}
