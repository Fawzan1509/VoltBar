import AppKit
import Foundation
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Smart Plug Presets & Charging Rule Models

enum SmartPlugActionType: String, CaseIterable, Codable, Identifiable {
    case webhook = "Webhook"
    case shortcut = "Shortcut"
    var id: String { rawValue }
    var title: String { rawValue }
}

enum SmartPlugPreset: String, CaseIterable, Identifiable {
    case homeAssistant = "Home Assistant"
    case shelly = "Shelly"
    case homeKit = "HomeKit Shortcut"
    var id: String { rawValue }
    var title: String { rawValue }

    var actionType: SmartPlugActionType {
        self == .homeKit ? .shortcut : .webhook
    }

    var offPlaceholder: String {
        switch self {
        case .homeAssistant: return "http://homeassistant.local:8123/api/webhook/charger_off"
        case .shelly: return "http://shellyplug.local/relay/0?turn=off"
        case .homeKit: return "VoltBar Plug Off"
        }
    }

    var onPlaceholder: String {
        switch self {
        case .homeAssistant: return "http://homeassistant.local:8123/api/webhook/charger_on"
        case .shelly: return "http://shellyplug.local/relay/0?turn=on"
        case .homeKit: return "VoltBar Plug On"
        }
    }
}

enum AutomationTrigger: String, CaseIterable, Codable, Identifiable {
    case pluggedIn = "Plugged In"
    case unplugged = "Unplugged"
    case chargeBelow = "Charge Below X%"
    case chargeAbove = "Charge Above X%"
    case tempAbove = "Temp Above X°C"
    case clamshellClosedAC = "Clamshell Closed on AC"

    var id: String { rawValue }
    var title: String { rawValue }

    var needsThreshold: Bool {
        switch self {
        case .chargeBelow, .chargeAbove, .tempAbove: return true
        default: return false
        }
    }
}

enum AutomationActionType: String, CaseIterable, Codable, Identifiable {
    case shortcut = "Run Apple Shortcut"
    case webhook = "HTTP Webhook (POST)"
    case keepAwake = "Toggle Keep Awake"
    case soundCue = "Play Sound Cue"
    case notchNotice = "Show Dynamic Island Notice"

    var id: String { rawValue }
    var title: String { rawValue }
}

struct AutomationRule: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var enabled: Bool = true
    var trigger: AutomationTrigger = .chargeAbove
    var threshold: Double = 80
    var actionType: AutomationActionType = .shortcut
    var actionPayload: String = ""
    var lastTriggeredAt: Date? = nil

    var summaryTitle: String {
        switch trigger {
        case .chargeBelow: return "Below \(Int(threshold))%"
        case .chargeAbove: return "Above \(Int(threshold))%"
        case .tempAbove: return "Temp > \(Int(threshold))°C"
        default: return trigger.title
        }
    }
}

struct AutoKeepAwakeAppItem: Identifiable, Equatable {
    var id: String { bundleID }
    var bundleID: String
    var name: String
    var icon: NSImage?
}

/// Manages zero-root automations:
/// 1. Smart Plug 80% Auto-Shutoff / 40% Turn-On (with strict cooldown & hysteresis)
/// 2. App-Triggered Auto Keep Awake (`NSWorkspace` launch/terminate observers — zero polling)
/// 3. Lightweight Charging Rules Engine (`Trigger → Action`, edge-triggered with hysteresis)
final class AutomationEngine: ObservableObject {
    @Published private(set) var smartPlugLastStatus: String? = nil
    @Published private(set) var activeAutoAwakeBundleID: String? = nil

    private let settings: AppSettings
    private let keepAwake: KeepAwakeManager
    private let notchHUD: NotchHUDController
    private var launchObserver: NSObjectProtocol?
    private var terminateObserver: NSObjectProtocol?
    private var runningWatchedBundleIDs = Set<String>()
    private var smartPlugLatchedState: String? = nil // "off" | "on"
    private var lastSmartPlugFire: Date = .distantPast
    private var ruleLatched: Set<UUID> = []
    private var lastPluggedState: Bool? = nil
    private var didAutoAssertKeepAwake = false

    private let session: URLSession = {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 5.0
        cfg.timeoutIntervalForResource = 5.0
        return URLSession(configuration: cfg)
    }()

    init(settings: AppSettings, keepAwake: KeepAwakeManager, notchHUD: NotchHUDController) {
        self.settings = settings
        self.keepAwake = keepAwake
        self.notchHUD = notchHUD
        registerWorkspaceObservers()
        refreshRunningWatchedApps()
    }

    deinit {
        let nc = NSWorkspace.shared.notificationCenter
        if let o = launchObserver { nc.removeObserver(o) }
        if let o = terminateObserver { nc.removeObserver(o) }
    }

    // MARK: - Evaluation (called on existing adaptive BatteryMonitor ticks)

    func evaluate(snapshot: BatterySnapshot) {
        guard snapshot.hasBattery else { return }
        evaluateSmartPlug(snapshot: snapshot)
        evaluateRules(snapshot: snapshot)
        evaluateAutoKeepAwakeSafety(snapshot: snapshot)
        lastPluggedState = snapshot.isPluggedIn
    }

    // MARK: - 1. Smart Plug Charge Limiter

    private func evaluateSmartPlug(snapshot: BatterySnapshot) {
        guard settings.smartPlugEnabled else {
            smartPlugLatchedState = nil
            return
        }
        let cooldownOK = Date().timeIntervalSince(lastSmartPlugFire) >= 120.0
        let high = settings.smartPlugHighPercent
        let low = settings.smartPlugLowPercent

        if snapshot.isPluggedIn && snapshot.percent >= high {
            if smartPlugLatchedState != "off" && cooldownOK {
                smartPlugLatchedState = "off"
                lastSmartPlugFire = Date()
                fireSmartPlug(turnOn: false)
            }
        } else if !snapshot.isPluggedIn && snapshot.percent <= low {
            if smartPlugLatchedState != "on" && cooldownOK {
                smartPlugLatchedState = "on"
                lastSmartPlugFire = Date()
                fireSmartPlug(turnOn: true)
            }
        } else if snapshot.percent < high - 5 && snapshot.percent > low + 5 {
            smartPlugLatchedState = nil
        }
    }

    func fireSmartPlug(turnOn: Bool) {
        let target = turnOn ? settings.smartPlugOnTarget.trimmingCharacters(in: .whitespacesAndNewlines)
                            : settings.smartPlugOffTarget.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !target.isEmpty else {
            smartPlugLastStatus = turnOn ? "On target empty" : "Off target empty"
            return
        }

        let label = turnOn ? "Turn On" : "Turn Off"
        if settings.smartPlugActionType == .shortcut || target.hasPrefix("shortcuts://") {
            let ok = runShortcut(target)
            smartPlugLastStatus = ok ? "\(label) shortcut sent" : "Invalid shortcut"
        } else {
            sendWebhook(urlString: target, payload: [
                "source": "VoltBar",
                "event": turnOn ? "smart_plug_on" : "smart_plug_off"
            ]) { [weak self] msg in
                DispatchQueue.main.async {
                    self?.smartPlugLastStatus = "\(label): \(msg)"
                }
            }
        }
    }

    // MARK: - 2. App-Triggered Auto Keep Awake (NSWorkspace observers)

    private func registerWorkspaceObservers() {
        let nc = NSWorkspace.shared.notificationCenter
        launchObserver = nc.addObserver(forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main) { [weak self] note in
            guard let self,
                  let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  let bid = app.bundleIdentifier else { return }
            self.handleAppChange(bundleID: bid, launched: true)
        }
        terminateObserver = nc.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) { [weak self] note in
            guard let self,
                  let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  let bid = app.bundleIdentifier else { return }
            self.handleAppChange(bundleID: bid, launched: false)
        }
    }

    func refreshRunningWatchedApps() {
        let watched = Set(settings.autoKeepAwakeBundleIDs)
        guard !watched.isEmpty else {
            runningWatchedBundleIDs.removeAll()
            if didAutoAssertKeepAwake {
                didAutoAssertKeepAwake = false
                activeAutoAwakeBundleID = nil
                keepAwake.setMode(.off)
            }
            return
        }
        var live = Set<String>()
        for app in NSWorkspace.shared.runningApplications {
            if let bid = app.bundleIdentifier, watched.contains(bid), !app.isTerminated {
                live.insert(bid)
            }
        }
        runningWatchedBundleIDs = live
        syncAutoKeepAwakeState()
    }

    private func handleAppChange(bundleID: String, launched: Bool) {
        guard settings.autoKeepAwakeBundleIDs.contains(bundleID) else { return }
        if launched {
            runningWatchedBundleIDs.insert(bundleID)
        } else {
            runningWatchedBundleIDs.remove(bundleID)
        }
        syncAutoKeepAwakeState()
    }

    private func syncAutoKeepAwakeState() {
        if let first = runningWatchedBundleIDs.first {
            // Never override a user-selected manual Keep Awake timer.
            if keepAwake.mode == .off {
                let targetMode: AwakeMode = settings.autoKeepAwakeMode == .display ? .display : .mac
                keepAwake.setDuration(.indefinite)
                keepAwake.setMode(targetMode)
                didAutoAssertKeepAwake = true
                activeAutoAwakeBundleID = first
            }
        } else if didAutoAssertKeepAwake {
            didAutoAssertKeepAwake = false
            activeAutoAwakeBundleID = nil
            keepAwake.setMode(.off)
        }
    }

    private func evaluateAutoKeepAwakeSafety(snapshot: BatterySnapshot) {
        guard didAutoAssertKeepAwake, !snapshot.isPluggedIn else { return }
        if snapshot.percent <= settings.autoKeepAwakeMinBattery {
            didAutoAssertKeepAwake = false
            activeAutoAwakeBundleID = nil
            keepAwake.setMode(.off)
        }
    }

    func pickApplicationToWatch() {
        let panel = NSOpenPanel()
        panel.title = "Choose App for Auto Keep Awake"
        panel.allowedContentTypes = [.applicationBundle]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        if panel.runModal() == .OK, let url = panel.url,
           let bundle = Bundle(url: url),
           let bid = bundle.bundleIdentifier,
           !settings.autoKeepAwakeBundleIDs.contains(bid) {
            settings.autoKeepAwakeBundleIDs.append(bid)
            refreshRunningWatchedApps()
        }
    }

    static func resolveAppItem(bundleID: String) -> AutoKeepAwakeAppItem {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            let name = FileManager.default.displayName(atPath: url.path)
            let icon = NSWorkspace.shared.icon(forFile: url.path)
            return AutoKeepAwakeAppItem(bundleID: bundleID, name: name.replacingOccurrences(of: ".app", with: ""), icon: icon)
        }
        return AutoKeepAwakeAppItem(bundleID: bundleID, name: bundleID, icon: nil)
    }

    // MARK: - 3. Lightweight Charging Rules Engine

    private func evaluateRules(snapshot: BatterySnapshot) {
        guard !settings.automationRules.isEmpty else { return }
        var changed = false
        var updated = settings.automationRules

        for i in updated.indices where updated[i].enabled {
            let rule = updated[i]
            let fired: Bool
            let reset: Bool

            switch rule.trigger {
            case .pluggedIn:
                fired = (lastPluggedState == false) && snapshot.isPluggedIn
                reset = !snapshot.isPluggedIn
            case .unplugged:
                fired = (lastPluggedState == true) && !snapshot.isPluggedIn
                reset = snapshot.isPluggedIn
            case .chargeBelow:
                fired = !snapshot.isPluggedIn && Double(snapshot.percent) <= rule.threshold
                reset = snapshot.isPluggedIn || Double(snapshot.percent) >= rule.threshold + 5
            case .chargeAbove:
                fired = snapshot.isPluggedIn && Double(snapshot.percent) >= rule.threshold
                reset = !snapshot.isPluggedIn || Double(snapshot.percent) <= rule.threshold - 5
            case .tempAbove:
                let t = snapshot.effectiveTemperatureC ?? 0
                fired = t >= rule.threshold
                reset = t <= rule.threshold - 3.0
            case .clamshellClosedAC:
                fired = snapshot.isClamshellClosed && snapshot.isPluggedIn
                reset = !snapshot.isClamshellClosed || !snapshot.isPluggedIn
            }

            if fired && !ruleLatched.contains(rule.id) {
                ruleLatched.insert(rule.id)
                execute(rule: rule, snapshot: snapshot)
                updated[i].lastTriggeredAt = Date()
                changed = true
            } else if reset {
                ruleLatched.remove(rule.id)
            }
        }

        if changed {
            settings.automationRules = updated
        }
    }

    private func execute(rule: AutomationRule, snapshot: BatterySnapshot) {
        SoundCuePlayer.play(
            settings.soundCueRuleTriggered,
            enabledGlobally: settings.soundCuesEnabled,
            isCritical: false,
            suppressWhenMirroring: settings.suppressHudWhenMirroring
        )

        switch rule.actionType {
        case .shortcut:
            _ = runShortcut(rule.actionPayload)
        case .webhook:
            sendWebhook(urlString: rule.actionPayload, payload: [
                "source": "VoltBar",
                "trigger": rule.trigger.rawValue,
                "percent": snapshot.percent,
                "power_w": (snapshot.batteryPowerW * 10).rounded() / 10,
                "temp_c": snapshot.effectiveTemperatureC ?? 0
            ], completion: { _ in })
        case .keepAwake:
            let next: AwakeMode = keepAwake.mode == .off ? .mac : .off
            keepAwake.setMode(next)
        case .soundCue:
            let opt = SoundCueOption(rawValue: rule.actionPayload) ?? .glass
            SoundCuePlayer.playPreview(opt)
        case .notchNotice:
            let msg = rule.actionPayload.isEmpty ? rule.summaryTitle : rule.actionPayload
            notchHUD.show(.alert(
                id: "vb.rule.\(rule.id.uuidString)",
                title: "VoltBar Rule",
                subtitle: msg,
                pillText: "\(snapshot.percent)%",
                icon: "bolt.badge.automatic.fill",
                accent: .accentColor,
                duration: 4.0
            ))
        }
    }

    @discardableResult
    private func runShortcut(_ input: String) -> Bool {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        let url: URL?
        if trimmed.lowercased().hasPrefix("shortcuts://") {
            url = URL(string: trimmed)
        } else {
            let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? trimmed
            url = URL(string: "shortcuts://run-shortcut?name=\(encoded)")
        }
        guard let url else { return false }
        return NSWorkspace.shared.open(url)
    }

    private func sendWebhook(urlString: String, payload: [String: Any], completion: @escaping (String) -> Void) {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            completion("Invalid URL")
            return
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: payload)
        session.dataTask(with: req) { _, resp, err in
            if let err {
                completion(err.localizedDescription)
                return
            }
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            completion((200..<300).contains(code) ? "OK (\(code))" : "HTTP \(code)")
        }.resume()
    }
}
