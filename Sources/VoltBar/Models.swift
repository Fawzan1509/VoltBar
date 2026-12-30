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
    case prismBolt

    var id: String { rawValue }

    var title: String {
        switch self {
        case .voltRing: return "Ring"
        case .voltBolt: return "Bolt"
        case .powerGauge: return "Gauge"
        case .sparkline: return "Spark"
        case .prismBolt: return "Prism Bolt"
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
    var minVoltageV: Double? = nil
    var avgVoltageSumV: Double? = nil
    var avgVoltageCount: Int? = nil
    var throttleDipCount: Int? = nil

    var avgChargeTempC: Double? {
        guard avgChargeTempCount > 0 else { return nil }
        return avgChargeTempSumC / Double(avgChargeTempCount)
    }

    var avgInputVoltageV: Double? {
        guard let sum = avgVoltageSumV, let cnt = avgVoltageCount, cnt > 0 else { return nil }
        return sum / Double(cnt)
    }

    var stabilityGrade: (grade: String, summary: String) {
        let ratio = ratedWatts > 0 ? (peakObservedW / Double(ratedWatts)) : 0
        let avgV = avgInputVoltageV ?? 0
        let minV = minVoltageV ?? avgV
        let sag = avgV > 5.0 ? max(0, (avgV - minV) / avgV) : 0
        let dips = throttleDipCount ?? 0

        if ratedWatts >= 90 && peakObservedW > 10 && peakObservedW <= 62 {
            return ("C", "Capped at 60W · check cable")
        }
        if sag > 0.14 || dips >= 6 {
            return ("D", "Voltage sag / throttling")
        }
        if sag > 0.08 || dips >= 3 {
            return ("B", String(format: "Minor sag · %.1fV avg", avgV))
        }
        if avgV > 5.0 && ratio >= 0.65 && dips == 0 {
            return ("A+", String(format: "Rock-solid %.1fV", avgV))
        }
        if avgV > 5.0 && ratio >= 0.45 {
            return ("A", String(format: "Stable %.1fV", avgV))
        }
        if peakObservedW < 10 && sessionCount <= 1 {
            return ("B", "Collecting data")
        }
        return ("A", "Normal delivery")
    }
}

enum PushProviderPreset: String, CaseIterable, Codable, Identifiable {
    case ntfy = "ntfy.sh"
    case telegram = "Telegram Bot"
    case discord = "Discord Webhook"
    case pushover = "Pushover"

    var id: String { rawValue }
    var title: String { rawValue }
}

enum PushEventKey: String, CaseIterable, Codable, Identifiable {
    case unplug80 = "Unplug Target"
    case clamshellHeat = "Clamshell Overheat"
    case critical = "Critical Battery"
    case fullyCharged = "Fully Charged"
    case drainOnAC = "Drain on AC"

    var id: String { rawValue }
    var title: String { rawValue }
}

enum InterfaceMode: String, CaseIterable, Identifiable {
    case simple
    case pro

    var id: String { rawValue }
    var title: String { self == .simple ? "Simple" : "Pro" }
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
    private static var lastScrubTime: CFTimeInterval = 0

    static func alignment() {
        guard UserDefaults.standard.object(forKey: "vb.hapticsEnabled") as? Bool ?? true else { return }
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
    }

    static func levelChange() {
        guard UserDefaults.standard.object(forKey: "vb.hapticsEnabled") as? Bool ?? true else { return }
        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .default)
    }

    static func throttledAlignment(minInterval: CFTimeInterval = 0.06) {
        let now = CFAbsoluteTimeGetCurrent()
        guard now - lastScrubTime >= minInterval else { return }
        lastScrubTime = now
        alignment()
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
    /// True when plugged in, not on hold, and battery is actively draining (>= 2.0 W) for >= 45s.
    var isHybridDrain: Bool = false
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
    var fanCount: Int = 0
    var fans: [FanReading] = []
    var thermalSensors: [ThermalSensorReading] = []

    var adapter: PowerAdapterInfo?
    var usbPDRails: [USBPDRail] = []
    var upsDevices: [UPSDeviceInfo] = []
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

    var cableCapNotice: String? {
        guard isPluggedIn, let maxRail = usbPDRails.map(\.watts).max(), let adapter = adapter else { return nil }
        if adapter.watts >= 90 && maxRail <= 62 {
            return "Adapter appears capped at 60W (20V/3A non-eMarked cable)"
        }
        if adapter.watts >= 130 && maxRail <= 102 {
            return "Adapter appears capped at 100W (20V/5A non-EPR cable)"
        }
        if isCableBottlenecked {
            return "Input capped at 60W — check USB-C cable rating"
        }
        return nil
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

    /// Piecewise CC (up to 80%) + exponential CV taper (80% -> 100%) projection for "Leave By" calculator.
    func leaveByProjection(minutes: Int) -> (targetPercent: Int, targetClock: String, needsFasterCharger: Bool)? {
        guard hasBattery, isPluggedIn, isCharging, percent < 100 else { return nil }
        let chargeW = max(1.0, batteryPowerW > 0.5 ? batteryPowerW : (ewmaChargeW ?? 15.0))
        let maxCap = max(500, rawMaxCapacitymAh > 0 ? rawMaxCapacitymAh : (nominalCapacitymAh > 0 ? nominalCapacitymAh : designCapacitymAh))
        let maxWh = Double(maxCap) * (effectiveVoltageV > 5.0 ? effectiveVoltageV : 11.4) / 1000.0
        let hrs = Double(max(5, minutes)) / 60.0

        var simPct = Double(percent)
        let steps = max(10, minutes)
        let dt = hrs / Double(steps)
        for _ in 0..<steps {
            if simPct >= 100.0 { break }
            // Full CC rate up to 80%, smooth exponential taper above 80%
            let taperFactor = simPct < 80.0 ? 1.0 : max(0.22, exp(-0.08 * (simPct - 80.0)))
            let addedWh = chargeW * taperFactor * dt
            simPct = min(100.0, simPct + (addedWh / maxWh) * 100.0)
        }
        let target = Date().addingTimeInterval(TimeInterval(minutes * 60))
        let clock = target.formatted(.dateTime.hour().minute())
        let outPct = Int(simPct.rounded())
        let slowBrick = percent < 80 && outPct < 80 && (adapter?.watts ?? 0) < 60
        return (outPct, clock, slowBrick)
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
    // Optional 15-minute compaction metadata (present only on compacted rows older than 7 days).
    var minPercent: Int? = nil
    var maxPercent: Int? = nil
    var minPowerW: Double? = nil
    var maxPowerW: Double? = nil
    var minTempC: Double? = nil
    var maxTempC: Double? = nil
    var bucketSamples: Int? = nil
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
    @Published var uiStateTripBudgetHours: Int = 4
    @Published var settingsSearchQuery: String = ""
    @Published var externalHudNote: String? = nil
    @Published var ssdExpanded: Bool = false
    @Published var usbRailsExpanded: Bool = false
    @Published var sleepBlockersPowerExpanded: Bool = true
    @Published var fansThermalsExpanded: Bool = true
    @Published var recentChargesExpanded: Bool = false
    @Published var copiedIntegrationSnippet: String? = nil
    @Published var whatIfWatts: Double = 14.0
    @Published var whatIfCustomized: Bool = false
    @Published var showBatteryAuditSheet: Bool = false
    @Published var selectedCurveIDs: [UUID] = []
    @Published var pushTestStatus: String? = nil
    @Published var menuBarMeasuredWidthPt: CGFloat = 0
    @Published var showOnboardingRequested: Bool = false
    @Published var leaveByMinutes: Int = 30
    @Published var modulesExpanded: Bool = false
    @Published var copiedShellSnippet: String? = nil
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
    @Published var prismBoltSemanticColor: Bool {
        didSet { defaults.set(prismBoltSemanticColor, forKey: "vb.prismBoltSemanticColor") }
    }
    @Published var hybridDrainAlertEnabled: Bool {
        didSet { defaults.set(hybridDrainAlertEnabled, forKey: "vb.hybridDrainAlertEnabled") }
    }
    @Published var sleepAutopsyMinHours: Int {
        didSet { defaults.set(sleepAutopsyMinHours, forKey: "vb.sleepAutopsyMinHours") }
    }
    @Published var sleepDrainAlertPercentPerHour: Double {
        didSet { defaults.set(sleepDrainAlertPercentPerHour, forKey: "vb.sleepDrainAlertPercentPerHour") }
    }
    @Published var smartPlugEnabled: Bool {
        didSet { defaults.set(smartPlugEnabled, forKey: "vb.smartPlugEnabled") }
    }
    @Published var smartPlugHighPercent: Int {
        didSet { defaults.set(smartPlugHighPercent, forKey: "vb.smartPlugHighPercent") }
    }
    @Published var smartPlugLowPercent: Int {
        didSet { defaults.set(smartPlugLowPercent, forKey: "vb.smartPlugLowPercent") }
    }
    @Published var smartPlugActionType: SmartPlugActionType {
        didSet { defaults.set(smartPlugActionType.rawValue, forKey: "vb.smartPlugActionType") }
    }
    @Published var smartPlugOffTarget: String {
        didSet { defaults.set(smartPlugOffTarget, forKey: "vb.smartPlugOffTarget") }
    }
    @Published var smartPlugOnTarget: String {
        didSet { defaults.set(smartPlugOnTarget, forKey: "vb.smartPlugOnTarget") }
    }
    @Published var autoKeepAwakeBundleIDs: [String] {
        didSet { defaults.set(autoKeepAwakeBundleIDs, forKey: "vb.autoKeepAwakeBundleIDs") }
    }
    @Published var autoKeepAwakeMode: AwakeMode {
        didSet { defaults.set(autoKeepAwakeMode.rawValue, forKey: "vb.autoKeepAwakeMode") }
    }
    @Published var autoKeepAwakeMinBattery: Int {
        didSet { defaults.set(autoKeepAwakeMinBattery, forKey: "vb.autoKeepAwakeMinBattery") }
    }
    @Published var automationRules: [AutomationRule] {
        didSet {
            if let data = try? JSONEncoder().encode(automationRules) {
                defaults.set(data, forKey: "vb.automationRules")
            }
        }
    }
    @Published var zenMenuBarEnabled: Bool {
        didSet { defaults.set(zenMenuBarEnabled, forKey: "vb.zenMenuBarEnabled") }
    }
    @Published var zenLowPercent: Int {
        didSet { defaults.set(zenLowPercent, forKey: "vb.zenLowPercent") }
    }
    @Published var zenHighPercent: Int {
        didSet { defaults.set(zenHighPercent, forKey: "vb.zenHighPercent") }
    }
    @Published var zenWattThreshold: Double {
        didSet { defaults.set(zenWattThreshold, forKey: "vb.zenWattThreshold") }
    }
    @Published var tripBudgetTargetEnd: Double {
        didSet { defaults.set(tripBudgetTargetEnd, forKey: "vb.tripBudgetTargetEnd") }
    }
    @Published var tripBudgetReservePercent: Int {
        didSet { defaults.set(tripBudgetReservePercent, forKey: "vb.tripBudgetReservePercent") }
    }
    @Published var peripheralLowDaysAlertEnabled: Bool {
        didSet { defaults.set(peripheralLowDaysAlertEnabled, forKey: "vb.peripheralLowDaysAlertEnabled") }
    }
    @Published var energyCurrency: String {
        didSet { defaults.set(energyCurrency, forKey: "vb.energyCurrency") }
    }
    @Published var energyRatePerKWh: Double {
        didSet { defaults.set(energyRatePerKWh, forKey: "vb.energyRatePerKWh") }
    }
    @Published var pinnedActivityPillEnabled: Bool {
        didSet { defaults.set(pinnedActivityPillEnabled, forKey: "vb.pinnedActivityPillEnabled") }
    }
    @Published var burnRateOverlayVisible: Bool {
        didSet { defaults.set(burnRateOverlayVisible, forKey: "vb.burnRateOverlayVisible") }
    }
    @Published var burnRateOverlayOrigin: String {
        didSet { defaults.set(burnRateOverlayOrigin, forKey: "vb.burnRateOverlayOrigin") }
    }
    @Published var nearbyMacAlertsEnabled: Bool {
        didSet { defaults.set(nearbyMacAlertsEnabled, forKey: "vb.nearbyMacAlertsEnabled") }
    }
    @Published var soundCuesEnabled: Bool {
        didSet { defaults.set(soundCuesEnabled, forKey: "vb.soundCuesEnabled") }
    }
    @Published var soundCuePlugIn: SoundCueOption {
        didSet { defaults.set(soundCuePlugIn.rawValue, forKey: "vb.soundCuePlugIn") }
    }
    @Published var soundCueUnplugTarget: SoundCueOption {
        didSet { defaults.set(soundCueUnplugTarget.rawValue, forKey: "vb.soundCueUnplugTarget") }
    }
    @Published var soundCueCritical: SoundCueOption {
        didSet { defaults.set(soundCueCritical.rawValue, forKey: "vb.soundCueCritical") }
    }
    @Published var soundCueRuleTriggered: SoundCueOption {
        didSet { defaults.set(soundCueRuleTriggered.rawValue, forKey: "vb.soundCueRuleTriggered") }
    }
    @Published var companionServerEnabled: Bool {
        didSet { defaults.set(companionServerEnabled, forKey: "vb.companionServerEnabled") }
    }
    @Published var companionServerPort: Int {
        didSet { defaults.set(companionServerPort, forKey: "vb.companionServerPort") }
    }
    @Published var companionServerPinEnabled: Bool {
        didSet { defaults.set(companionServerPinEnabled, forKey: "vb.companionServerPinEnabled") }
    }
    @Published var companionServerPin: String {
        didSet { defaults.set(companionServerPin, forKey: "vb.companionServerPin") }
    }
    @Published var companionAutoPauseOnBattery: Bool {
        didSet { defaults.set(companionAutoPauseOnBattery, forKey: "vb.companionAutoPauseOnBattery") }
    }
    @Published var hasCompletedOnboarding: Bool {
        didSet { defaults.set(hasCompletedOnboarding, forKey: "vb.hasCompletedOnboarding") }
    }
    @Published var lowPowerShortcutName: String {
        didSet { defaults.set(lowPowerShortcutName, forKey: "vb.lowPowerShortcutName") }
    }
    @Published var pushPreset: PushProviderPreset {
        didSet { defaults.set(pushPreset.rawValue, forKey: "vb.pushPreset") }
    }
    @Published var pushEndpointOrTopic: String {
        didSet { defaults.set(pushEndpointOrTopic, forKey: "vb.pushEndpointOrTopic") }
    }
    @Published var pushToken: String {
        didSet { defaults.set(pushToken, forKey: "vb.pushToken") }
    }
    @Published var pushChatOrUserID: String {
        didSet { defaults.set(pushChatOrUserID, forKey: "vb.pushChatOrUserID") }
    }
    @Published var pushEnabledEvents: [String] {
        didSet { defaults.set(pushEnabledEvents, forKey: "vb.pushEnabledEvents") }
    }
    @Published var interfaceMode: InterfaceMode {
        didSet { defaults.set(interfaceMode.rawValue, forKey: "vb.interfaceMode") }
    }
    @Published var modSsdSmart: Bool { didSet { defaults.set(modSsdSmart, forKey: "vb.module.ssdSmart") } }
    @Published var modPdoRails: Bool { didSet { defaults.set(modPdoRails, forKey: "vb.module.pdoRails") } }
    @Published var modSleepBlockers: Bool { didSet { defaults.set(modSleepBlockers, forKey: "vb.module.sleepBlockers") } }
    @Published var modUsbPower: Bool { didSet { defaults.set(modUsbPower, forKey: "vb.module.usbPower") } }
    @Published var modFansThermals: Bool { didSet { defaults.set(modFansThermals, forKey: "vb.module.fansThermals") } }
    @Published var modAbBenchmark: Bool { didSet { defaults.set(modAbBenchmark, forKey: "vb.module.abBenchmark") } }
    @Published var modRulesEngine: Bool { didSet { defaults.set(modRulesEngine, forKey: "vb.module.rulesEngine") } }
    @Published var modCompanionServer: Bool { didSet { defaults.set(modCompanionServer, forKey: "vb.module.companionServer") } }
    @Published var modCliAndShellCache: Bool { didSet { defaults.set(modCliAndShellCache, forKey: "vb.module.cliAndShellCache") } }
    @Published var calendarNudgeEnabled: Bool { didSet { defaults.set(calendarNudgeEnabled, forKey: "vb.calendarNudgeEnabled") } }
    @Published var calendarNudgeLeadMinutes: Int { didSet { defaults.set(calendarNudgeLeadMinutes, forKey: "vb.calendarNudgeLeadMinutes") } }
    @Published var calendarNudgeBatteryThreshold: Int { didSet { defaults.set(calendarNudgeBatteryThreshold, forKey: "vb.calendarNudgeBatteryThreshold") } }
    @Published var thermalThrottleAlertEnabled: Bool { didSet { defaults.set(thermalThrottleAlertEnabled, forKey: "vb.thermalThrottleAlertEnabled") } }
    @Published var storageHelperActive: Bool { didSet { defaults.set(storageHelperActive, forKey: "vb.storageHelperActive") } }
    @Published var shellCacheEnabled: Bool { didSet { defaults.set(shellCacheEnabled, forKey: "vb.shellCacheEnabled") } }
    @Published var iCloudSyncEnabled: Bool { didSet { defaults.set(iCloudSyncEnabled, forKey: "vb.iCloudSyncEnabled") } }

    func applyWorkspacePreset(_ mode: InterfaceMode) {
        interfaceMode = mode
        let on = (mode == .pro)
        modSsdSmart = on
        modPdoRails = on
        modSleepBlockers = on
        modUsbPower = on
        modFansThermals = on
        modAbBenchmark = on
        modRulesEngine = on
        modCompanionServer = on
        modCliAndShellCache = on
    }
    /// Session-only Privacy Demo Mode flag (never mutates persisted user device names).
    @Published var demoModeEnabled: Bool = false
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
            "vb.prismBoltSemanticColor": true,
            "vb.hybridDrainAlertEnabled": true,
            "vb.sleepAutopsyMinHours": 2,
            "vb.sleepDrainAlertPercentPerHour": 1.5,
            "vb.smartPlugEnabled": false,
            "vb.smartPlugHighPercent": 80,
            "vb.smartPlugLowPercent": 40,
            "vb.smartPlugActionType": SmartPlugActionType.webhook.rawValue,
            "vb.smartPlugOffTarget": "",
            "vb.smartPlugOnTarget": "",
            "vb.autoKeepAwakeBundleIDs": [String](),
            "vb.autoKeepAwakeMode": AwakeMode.mac.rawValue,
            "vb.autoKeepAwakeMinBattery": 20,
            "vb.zenMenuBarEnabled": false,
            "vb.zenLowPercent": 30,
            "vb.zenHighPercent": 80,
            "vb.zenWattThreshold": 25.0,
            "vb.tripBudgetTargetEnd": 0.0,
            "vb.tripBudgetReservePercent": 10,
            "vb.peripheralLowDaysAlertEnabled": true,
            "vb.energyCurrency": Locale.current.currencySymbol ?? "$",
            "vb.energyRatePerKWh": 0.15,
            "vb.pinnedActivityPillEnabled": false,
            "vb.burnRateOverlayVisible": false,
            "vb.burnRateOverlayOrigin": "",
            "vb.nearbyMacAlertsEnabled": true,
            "vb.soundCuesEnabled": false,
            "vb.soundCuePlugIn": SoundCueOption.glass.rawValue,
            "vb.soundCueUnplugTarget": SoundCueOption.tink.rawValue,
            "vb.soundCueCritical": SoundCueOption.hero.rawValue,
            "vb.soundCueRuleTriggered": SoundCueOption.pop.rawValue,
            "vb.companionServerEnabled": false,
            "vb.companionServerPort": 8472,
            "vb.companionServerPinEnabled": true,
            "vb.companionServerPin": String(format: "%04d", Int.random(in: 1000...9999)),
            "vb.companionAutoPauseOnBattery": true,
            "vb.hasCompletedOnboarding": false,
            "vb.lowPowerShortcutName": "Toggle Low Power Mode",
            "vb.pushPreset": PushProviderPreset.ntfy.rawValue,
            "vb.pushEndpointOrTopic": "",
            "vb.pushToken": "",
            "vb.pushChatOrUserID": "",
            "vb.pushEnabledEvents": [PushEventKey.unplug80.rawValue, PushEventKey.clamshellHeat.rawValue, PushEventKey.critical.rawValue],
            "vb.calendarNudgeEnabled": false,
            "vb.calendarNudgeLeadMinutes": 35,
            "vb.calendarNudgeBatteryThreshold": 35,
            "vb.thermalThrottleAlertEnabled": true,
            "vb.storageHelperActive": false,
            "vb.shellCacheEnabled": false,
            "vb.iCloudSyncEnabled": false,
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
        self.prismBoltSemanticColor = defaults.bool(forKey: "vb.prismBoltSemanticColor")
        self.hybridDrainAlertEnabled = defaults.bool(forKey: "vb.hybridDrainAlertEnabled")
        let minHrs = defaults.integer(forKey: "vb.sleepAutopsyMinHours")
        self.sleepAutopsyMinHours = max(1, min(12, minHrs == 0 ? 2 : minHrs))
        let pctPerHr = defaults.double(forKey: "vb.sleepDrainAlertPercentPerHour")
        self.sleepDrainAlertPercentPerHour = pctPerHr > 0 ? pctPerHr : 1.5
        self.smartPlugEnabled = defaults.bool(forKey: "vb.smartPlugEnabled")
        let spHi = defaults.integer(forKey: "vb.smartPlugHighPercent")
        self.smartPlugHighPercent = (50...100).contains(spHi) ? spHi : 80
        let spLo = defaults.integer(forKey: "vb.smartPlugLowPercent")
        self.smartPlugLowPercent = (10...70).contains(spLo) ? spLo : 40
        self.smartPlugActionType = SmartPlugActionType(rawValue: defaults.string(forKey: "vb.smartPlugActionType") ?? "") ?? .webhook
        self.smartPlugOffTarget = defaults.string(forKey: "vb.smartPlugOffTarget") ?? ""
        self.smartPlugOnTarget = defaults.string(forKey: "vb.smartPlugOnTarget") ?? ""
        self.autoKeepAwakeBundleIDs = defaults.stringArray(forKey: "vb.autoKeepAwakeBundleIDs") ?? []
        self.autoKeepAwakeMode = AwakeMode(rawValue: defaults.string(forKey: "vb.autoKeepAwakeMode") ?? "") ?? .mac
        let akMin = defaults.integer(forKey: "vb.autoKeepAwakeMinBattery")
        self.autoKeepAwakeMinBattery = (5...50).contains(akMin) ? akMin : 20
        if let rData = defaults.data(forKey: "vb.automationRules"),
           let decoded = try? JSONDecoder().decode([AutomationRule].self, from: rData) {
            self.automationRules = decoded
        } else {
            self.automationRules = []
        }
        self.zenMenuBarEnabled = defaults.bool(forKey: "vb.zenMenuBarEnabled")
        let zLo = defaults.integer(forKey: "vb.zenLowPercent")
        self.zenLowPercent = (10...60).contains(zLo) ? zLo : 30
        let zHi = defaults.integer(forKey: "vb.zenHighPercent")
        self.zenHighPercent = (60...100).contains(zHi) ? zHi : 80
        let zW = defaults.double(forKey: "vb.zenWattThreshold")
        self.zenWattThreshold = zW > 0 ? zW : 25.0
        self.tripBudgetTargetEnd = defaults.double(forKey: "vb.tripBudgetTargetEnd")
        let tbRes = defaults.integer(forKey: "vb.tripBudgetReservePercent")
        self.tripBudgetReservePercent = (0...30).contains(tbRes) ? tbRes : 10
        self.peripheralLowDaysAlertEnabled = defaults.bool(forKey: "vb.peripheralLowDaysAlertEnabled")
        let curr = defaults.string(forKey: "vb.energyCurrency") ?? ""
        self.energyCurrency = curr.isEmpty ? (Locale.current.currencySymbol ?? "$") : curr
        let rate = defaults.double(forKey: "vb.energyRatePerKWh")
        self.energyRatePerKWh = rate >= 0 ? rate : 0.15
        self.pinnedActivityPillEnabled = defaults.bool(forKey: "vb.pinnedActivityPillEnabled")
        self.burnRateOverlayVisible = defaults.bool(forKey: "vb.burnRateOverlayVisible")
        self.burnRateOverlayOrigin = defaults.string(forKey: "vb.burnRateOverlayOrigin") ?? ""
        self.nearbyMacAlertsEnabled = defaults.bool(forKey: "vb.nearbyMacAlertsEnabled")
        self.soundCuesEnabled = defaults.bool(forKey: "vb.soundCuesEnabled")
        self.soundCuePlugIn = SoundCueOption(rawValue: defaults.string(forKey: "vb.soundCuePlugIn") ?? "") ?? .glass
        self.soundCueUnplugTarget = SoundCueOption(rawValue: defaults.string(forKey: "vb.soundCueUnplugTarget") ?? "") ?? .tink
        self.soundCueCritical = SoundCueOption(rawValue: defaults.string(forKey: "vb.soundCueCritical") ?? "") ?? .hero
        let hadPriorSettings = defaults.dictionaryRepresentation().keys.contains { $0.hasPrefix("vb.") && $0 != "vb.hasCompletedOnboarding" && $0 != "vb.companionServerPin" && $0 != "vb.interfaceMode" }
        // Fresh installs default to Simple; existing upgraders default smoothly to Pro.
        let resolvedMode: InterfaceMode
        if let rawMode = defaults.string(forKey: "vb.interfaceMode"), let m = InterfaceMode(rawValue: rawMode) {
            resolvedMode = m
        } else {
            resolvedMode = hadPriorSettings ? .pro : .simple
            defaults.set(resolvedMode.rawValue, forKey: "vb.interfaceMode")
        }
        self.interfaceMode = resolvedMode
        let proDefault = (resolvedMode == .pro)
        self.modSsdSmart = (defaults.object(forKey: "vb.module.ssdSmart") as? Bool) ?? proDefault
        self.modPdoRails = (defaults.object(forKey: "vb.module.pdoRails") as? Bool) ?? proDefault
        self.modSleepBlockers = (defaults.object(forKey: "vb.module.sleepBlockers") as? Bool) ?? proDefault
        self.modUsbPower = (defaults.object(forKey: "vb.module.usbPower") as? Bool) ?? proDefault
        self.modFansThermals = (defaults.object(forKey: "vb.module.fansThermals") as? Bool) ?? proDefault
        self.modAbBenchmark = (defaults.object(forKey: "vb.module.abBenchmark") as? Bool) ?? proDefault
        self.modRulesEngine = (defaults.object(forKey: "vb.module.rulesEngine") as? Bool) ?? proDefault
        self.modCompanionServer = (defaults.object(forKey: "vb.module.companionServer") as? Bool) ?? proDefault
        self.modCliAndShellCache = (defaults.object(forKey: "vb.module.cliAndShellCache") as? Bool) ?? proDefault
        self.calendarNudgeEnabled = defaults.bool(forKey: "vb.calendarNudgeEnabled")
        let lead = defaults.integer(forKey: "vb.calendarNudgeLeadMinutes")
        self.calendarNudgeLeadMinutes = lead > 0 ? lead : 35
        let calBatt = defaults.integer(forKey: "vb.calendarNudgeBatteryThreshold")
        self.calendarNudgeBatteryThreshold = calBatt > 0 ? calBatt : 35
        self.thermalThrottleAlertEnabled = (defaults.object(forKey: "vb.thermalThrottleAlertEnabled") as? Bool) ?? true
        self.storageHelperActive = defaults.bool(forKey: "vb.storageHelperActive")
        self.shellCacheEnabled = defaults.bool(forKey: "vb.shellCacheEnabled")
        self.iCloudSyncEnabled = defaults.bool(forKey: "vb.iCloudSyncEnabled")
        self.soundCueRuleTriggered = SoundCueOption(rawValue: defaults.string(forKey: "vb.soundCueRuleTriggered") ?? "") ?? .pop
        self.companionServerEnabled = defaults.bool(forKey: "vb.companionServerEnabled")
        let cp = defaults.integer(forKey: "vb.companionServerPort")
        self.companionServerPort = (1024...65535).contains(cp) ? cp : 8472
        self.companionServerPinEnabled = defaults.bool(forKey: "vb.companionServerPinEnabled")
        self.companionAutoPauseOnBattery = (defaults.object(forKey: "vb.companionAutoPauseOnBattery") as? Bool) ?? true
        let existingPin = defaults.string(forKey: "vb.companionServerPin") ?? ""
        if existingPin.count == 4 {
            self.companionServerPin = existingPin
        } else {
            let gen = String(format: "%04d", Int.random(in: 1000...9999))
            defaults.set(gen, forKey: "vb.companionServerPin")
            self.companionServerPin = gen
        }
        // Auto-skip onboarding for returning users upgrading from older VoltBar builds.
        if defaults.object(forKey: "vb.hasCompletedOnboarding") == nil && hadPriorSettings {
            defaults.set(true, forKey: "vb.hasCompletedOnboarding")
            self.hasCompletedOnboarding = true
        } else {
            self.hasCompletedOnboarding = defaults.bool(forKey: "vb.hasCompletedOnboarding")
        }
        self.lowPowerShortcutName = defaults.string(forKey: "vb.lowPowerShortcutName") ?? "Toggle Low Power Mode"
        self.pushPreset = PushProviderPreset(rawValue: defaults.string(forKey: "vb.pushPreset") ?? "") ?? .ntfy
        self.pushEndpointOrTopic = defaults.string(forKey: "vb.pushEndpointOrTopic") ?? ""
        self.pushToken = defaults.string(forKey: "vb.pushToken") ?? ""
        self.pushChatOrUserID = defaults.string(forKey: "vb.pushChatOrUserID") ?? ""
        self.pushEnabledEvents = defaults.stringArray(forKey: "vb.pushEnabledEvents") ?? [PushEventKey.unplug80.rawValue, PushEventKey.clamshellHeat.rawValue, PushEventKey.critical.rawValue]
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

    /// Computes live Trip Budget status when a target end time is active while unplugged.
    func tripBudgetStatus(snapshot: BatterySnapshot) -> (isActive: Bool, targetW: Double, currentW: Double, isOverBudget: Bool, remainingLabel: String)? {
        guard tripBudgetTargetEnd > 0, snapshot.hasBattery, !snapshot.isPluggedIn else { return nil }
        let remSeconds = tripBudgetTargetEnd - Date().timeIntervalSince1970
        guard remSeconds > 60 else { return nil }
        let remHours = remSeconds / 3600.0
        let totalWh = (Double(snapshot.currentChargemAh) * snapshot.effectiveVoltageV) / 1000.0
        let reserveFraction = Double(max(0, min(50, tripBudgetReservePercent))) / 100.0
        let usableMaxWh = (Double(max(1, snapshot.rawMaxCapacitymAh > 0 ? snapshot.rawMaxCapacitymAh : snapshot.designCapacitymAh)) * snapshot.effectiveVoltageV) / 1000.0
        let usableWh = max(0, totalWh - (usableMaxWh * reserveFraction))
        let targetW = usableWh / remHours
        let currentW = snapshot.powerBudgetCurrentDrawW
        let over = currentW >= 0.2 && currentW > targetW
        let mins = Int((remSeconds / 60.0).rounded())
        let h = mins / 60
        let m = mins % 60
        let label = h > 0 ? "\(h)h \(m)m left" : "\(m)m left"
        return (true, targetW, currentW, over, label)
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
        self.prismBoltSemanticColor = defaults.bool(forKey: "vb.prismBoltSemanticColor")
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
