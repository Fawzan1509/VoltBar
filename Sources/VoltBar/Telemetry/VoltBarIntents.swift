import AppIntents
import Foundation

/// Lightweight weak-reference bridge allowing AppIntents to read live state without opening windows.
enum VoltBarIntentBridge {
    static weak var monitor: BatteryMonitor?
    static weak var keepAwake: KeepAwakeManager?
    static weak var settings: AppSettings?
    static var onToggleBurnRatePill: (() -> Void)?
}

/// Active Focus Filter flag suppressing non-critical Dynamic Island HUD popups.
enum VoltBarFocusFilterState {
    private static let lock = NSLock()
    private static var _suppress = false
    static var suppressNonCriticalHUD: Bool {
        get { lock.lock(); defer { lock.unlock() }; return _suppress }
        set { lock.lock(); _suppress = newValue; lock.unlock() }
    }
}

@available(macOS 14.0, *)
struct VoltBarFocusFilterIntent: SetFocusFilterIntent {
    static var title: LocalizedStringResource = "VoltBar HUD Filter"
    static var description: IntentDescription? = IntentDescription("Optionally mute non-critical Dynamic Island popups while a Focus mode is active.")

    @Parameter(title: "Suppress Non-Critical HUD Alerts", default: true)
    var suppressNonCriticalHUD: Bool

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "VoltBar HUD",
            subtitle: suppressNonCriticalHUD ? "Mute non-critical popups" : "Allow all popups"
        )
    }

    func perform() async throws -> some IntentResult {
        VoltBarFocusFilterState.suppressNonCriticalHUD = suppressNonCriticalHUD
        return .result()
    }
}

@available(macOS 14.0, *)
enum KeepAwakeModeOption: String, AppEnum {
    case off
    case mac
    case display

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Keep Awake Mode"

    static var caseDisplayRepresentations: [KeepAwakeModeOption: DisplayRepresentation] = [
        .off: "Off",
        .mac: "Keep Mac Awake",
        .display: "Keep Display Awake"
    ]

    var awakeMode: AwakeMode {
        switch self {
        case .off: return .off
        case .mac: return .mac
        case .display: return .display
        }
    }
}

@available(macOS 14.0, *)
struct GetBatteryStatusIntent: AppIntent {
    static var title: LocalizedStringResource = "Get Battery Status"
    static var description = IntentDescription("Returns VoltBar's live charge percentage, charging state, power draw, temperature, and time remaining.")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        guard let monitor = VoltBarIntentBridge.monitor else {
            let msg = "VoltBar is not currently running."
            return .result(value: msg, dialog: IntentDialog(stringLiteral: msg))
        }
        let mode = VoltBarIntentBridge.settings?.timeEstimateMode ?? .smoothed
        let s = monitor.snapshot
        let watts = s.smcSystemPowerW ?? abs(s.batteryPowerW)
        let tempText = s.effectiveTemperatureC.map { String(format: "%.1f°C", $0) } ?? "N/A"
        let mins = s.effectiveTimeEstimateMinutes(mode: mode)
        let minsText = mins.map { "\($0) min" } ?? "N/A"

        let summary = "Charge: \(s.percent)% | Plugged In: \(s.isPluggedIn) | Charging: \(s.isCharging) | Power: \(String(format: "%.1f W", watts)) | Temp: \(tempText) | Remaining: \(minsText)"
        return .result(value: summary, dialog: IntentDialog(stringLiteral: summary))
    }
}

@available(macOS 14.0, *)
struct GetBatteryHealthIntent: AppIntent {
    static var title: LocalizedStringResource = "Get Battery Health"
    static var description = IntentDescription("Returns macOS and raw battery health percentages, cycle count, and capacity in mAh.")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        guard let monitor = VoltBarIntentBridge.monitor else {
            let msg = "VoltBar is not currently running."
            return .result(value: msg, dialog: IntentDialog(stringLiteral: msg))
        }
        let s = monitor.snapshot
        let macH = s.appleHealthPercent.map { "\($0)%" } ?? "N/A"
        let rawH = s.rawHealthPercent.map { "\($0)%" } ?? "N/A"
        let full = s.rawMaxCapacitymAh > 0 ? s.rawMaxCapacitymAh : s.nominalCapacitymAh
        let tempText = s.effectiveTemperatureC.map { String(format: "%.1f°C", $0) } ?? "N/A"
        let summary = "macOS Health: \(macH) | Raw Health: \(rawH) | Cycles: \(s.cycleCount) | Temp: \(tempText) | Capacity: \(full) / \(s.designCapacitymAh) mAh"
        return .result(value: summary, dialog: IntentDialog(stringLiteral: summary))
    }
}

@available(macOS 14.0, *)
struct SetKeepAwakeIntent: AppIntent {
    static var title: LocalizedStringResource = "Set Keep Awake"
    static var description = IntentDescription("Sets VoltBar Keep Awake mode (Off, Mac, or Display) with an optional duration in minutes.")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Mode")
    var mode: KeepAwakeModeOption

    @Parameter(title: "Duration (minutes)")
    var durationMinutes: Int?

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let keepAwake = VoltBarIntentBridge.keepAwake else {
            return .result(dialog: "VoltBar is not currently running.")
        }
        let selectedMode = mode.awakeMode
        let mins = durationMinutes
        await MainActor.run {
            if let mins, mins > 0 {
                let dur: AwakeDuration
                if mins <= 30 { dur = .min30 }
                else if mins <= 60 { dur = .hour1 }
                else if mins <= 120 { dur = .hour2 }
                else { dur = .indefinite }
                keepAwake.setDuration(dur)
            } else {
                keepAwake.setDuration(.indefinite)
            }
            keepAwake.setMode(selectedMode)
        }
        let label = selectedMode == .off ? "Keep Awake turned off." : "Keep Awake set to \(selectedMode.title)."
        return .result(dialog: IntentDialog(stringLiteral: label))
    }
}

@available(macOS 14.0, *)
struct SetKeepAwakeDurationIntent: AppIntent {
    static var title: LocalizedStringResource = "Set Keep Awake Duration"
    static var description = IntentDescription("Starts VoltBar Keep Awake in Mac or Display mode for a chosen duration in minutes, or turns it Off.")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Mode")
    var mode: KeepAwakeModeOption

    @Parameter(title: "Duration (minutes)", default: 60)
    var durationMinutes: Int

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let keepAwake = VoltBarIntentBridge.keepAwake else {
            return .result(dialog: "VoltBar is not currently running.")
        }
        let selectedMode = mode.awakeMode
        let mins = durationMinutes
        await MainActor.run {
            if selectedMode == .off {
                keepAwake.setMode(.off)
                return
            }
            if mins <= 0 {
                keepAwake.setDuration(.indefinite)
            } else if mins <= 30 {
                keepAwake.setDuration(.min30)
            } else if mins <= 60 {
                keepAwake.setDuration(.hour1)
            } else if mins <= 120 {
                keepAwake.setDuration(.hour2)
            } else {
                keepAwake.setDuration(.indefinite)
            }
            keepAwake.setMode(selectedMode)
        }
        let label: String
        if selectedMode == .off {
            label = "Keep Awake turned off."
        } else if mins <= 0 {
            label = "Keep Awake set to \(selectedMode.title) indefinitely."
        } else {
            label = "Keep Awake set to \(selectedMode.title) for \(mins) minutes."
        }
        return .result(dialog: IntentDialog(stringLiteral: label))
    }
}

@available(macOS 14.0, *)
struct GetVoltBarStatusIntent: AppIntent {
    static var title: LocalizedStringResource = "Get VoltBar Battery & Power Status"
    static var description = IntentDescription("Returns a structured summary of charge %, live watts, temperature, plugged-in state, health %, and time remaining.")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        guard let monitor = VoltBarIntentBridge.monitor else {
            let msg = "VoltBar is not currently running."
            return .result(value: msg, dialog: IntentDialog(stringLiteral: msg))
        }
        let mode = VoltBarIntentBridge.settings?.timeEstimateMode ?? .smoothed
        let s = monitor.latestSnapshot
        let watts = s.smcSystemPowerW ?? abs(s.batteryPowerW)
        let tempText = s.effectiveTemperatureC.map { String(format: "%.1f°C", $0) } ?? "N/A"
        let healthText = s.headlineHealthPercent.map { "\($0)%" } ?? "N/A"
        let minsText = s.effectiveTimeEstimateMinutes(mode: mode).map { "\($0) min" } ?? "N/A"
        let summary = "Charge: \(s.percent)% | Plugged In: \(s.isPluggedIn) | Power: \(String(format: "%.1f W", watts)) | Temp: \(tempText) | Health: \(healthText) | Remaining: \(minsText)"
        return .result(value: summary, dialog: IntentDialog(stringLiteral: summary))
    }
}

@available(macOS 14.0, *)
struct StartKeepAwakeIntent: AppIntent {
    static var title: LocalizedStringResource = "Start VoltBar Keep Awake"
    static var description = IntentDescription("Prevents your Mac or Display from sleeping with an optional duration in minutes.")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Mode", default: .mac)
    var mode: KeepAwakeModeOption

    @Parameter(title: "Duration (minutes)")
    var durationMinutes: Int?

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let keepAwake = VoltBarIntentBridge.keepAwake else {
            return .result(dialog: "VoltBar is not currently running.")
        }
        let targetMode: AwakeMode = mode == .display ? .display : .mac
        let mins = durationMinutes
        await MainActor.run {
            if let mins, mins > 0 {
                if mins <= 30 { keepAwake.setDuration(.min30) }
                else if mins <= 60 { keepAwake.setDuration(.hour1) }
                else if mins <= 120 { keepAwake.setDuration(.hour2) }
                else { keepAwake.setDuration(.indefinite) }
            } else {
                keepAwake.setDuration(.indefinite)
            }
            keepAwake.setMode(targetMode)
        }
        let msg = mins.map { "Keep Awake (\(targetMode.title)) started for \($0)m." } ?? "Keep Awake (\(targetMode.title)) started."
        return .result(dialog: IntentDialog(stringLiteral: msg))
    }
}

@available(macOS 14.0, *)
struct StopKeepAwakeIntent: AppIntent {
    static var title: LocalizedStringResource = "Stop VoltBar Keep Awake"
    static var description = IntentDescription("Turns off VoltBar Keep Awake immediately.")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let keepAwake = VoltBarIntentBridge.keepAwake else {
            return .result(dialog: "VoltBar is not currently running.")
        }
        await MainActor.run {
            keepAwake.setMode(.off)
        }
        return .result(dialog: "VoltBar Keep Awake stopped.")
    }
}

@available(macOS 14.0, *)
struct ToggleBurnRatePillIntent: AppIntent {
    static var title: LocalizedStringResource = "Toggle VoltBar Floating Burn-Rate Pill"
    static var description = IntentDescription("Shows or hides VoltBar's compact floating burn-rate overlay.")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        await MainActor.run {
            VoltBarIntentBridge.onToggleBurnRatePill?()
        }
        let visible = VoltBarIntentBridge.settings?.burnRateOverlayVisible ?? false
        let msg = visible ? "Burn-Rate Pill shown." : "Burn-Rate Pill hidden."
        return .result(dialog: IntentDialog(stringLiteral: msg))
    }
}

@available(macOS 14.0, *)
struct VoltBarShortcutsProvider: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: GetVoltBarStatusIntent(),
            phrases: ["Get battery status in \(.applicationName)", "VoltBar status in \(.applicationName)"],
            shortTitle: "Battery Status",
            systemImageName: "bolt.circle"
        )
        AppShortcut(
            intent: GetBatteryHealthIntent(),
            phrases: ["Get battery health in \(.applicationName)"],
            shortTitle: "Battery Health",
            systemImageName: "heart.circle"
        )
        AppShortcut(
            intent: StartKeepAwakeIntent(),
            phrases: ["Start Keep Awake in \(.applicationName)"],
            shortTitle: "Start Keep Awake",
            systemImageName: "cup.and.saucer.fill"
        )
        AppShortcut(
            intent: StopKeepAwakeIntent(),
            phrases: ["Stop Keep Awake in \(.applicationName)"],
            shortTitle: "Stop Keep Awake",
            systemImageName: "moon.zzz"
        )
        AppShortcut(
            intent: ToggleBurnRatePillIntent(),
            phrases: ["Toggle burn rate pill in \(.applicationName)"],
            shortTitle: "Burn-Rate Pill",
            systemImageName: "pip"
        )
    }
}
