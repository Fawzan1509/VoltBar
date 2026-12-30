import Foundation
import SwiftUI

struct CalibrationProgress: Codable, Equatable {
    enum Step: Int, Codable, CaseIterable {
        case inactive = 0
        case chargeTo100 = 1
        case restAt100 = 2
        case dischargeTo10 = 3
        case rechargeTo100 = 4
        case completed = 5
    }

    var step: Step = .inactive
    var startedAt: Date? = nil
    var restStartedAt: Date? = nil
    var initialDriftPercent: Double? = nil
    var finalDriftPercent: Double? = nil
    var completedAt: Date? = nil

    var isActive: Bool {
        step != .inactive && step != .completed
    }
}

/// Guided 4-step Battery Calibration Assistant persisted across sleep/reboots in `vb.calibrationState`.
final class CalibrationAssistant: ObservableObject {
    @Published private(set) var state: CalibrationProgress

    private let stateKey = "vb.calibrationState"
    private let notchHUD: NotchHUDController?
    private let settings: AppSettings?
    private let restDurationSeconds: TimeInterval = 2 * 3600

    init(settings: AppSettings, notchHUD: NotchHUDController) {
        self.settings = settings
        self.notchHUD = notchHUD
        if let data = UserDefaults.standard.data(forKey: stateKey),
           let decoded = try? JSONDecoder().decode(CalibrationProgress.self, from: data) {
            self.state = decoded
        } else {
            self.state = CalibrationProgress()
        }
    }

    init(previewState: CalibrationProgress = CalibrationProgress()) {
        self.settings = nil
        self.notchHUD = nil
        self.state = previewState
    }

    static func driftPercent(for snapshot: BatterySnapshot) -> Double? {
        guard snapshot.hasBattery, snapshot.rawMaxCapacitymAh > 0 else { return nil }
        let rawPct = (Double(snapshot.currentChargemAh) / Double(snapshot.rawMaxCapacitymAh)) * 100.0
        return abs(Double(snapshot.percent) - rawPct)
    }

    var restRemainingSeconds: TimeInterval? {
        guard state.step == .restAt100, let start = state.restStartedAt else { return nil }
        return max(0, restDurationSeconds - Date().timeIntervalSince(start))
    }

    var restRemainingText: String? {
        guard let rem = restRemainingSeconds else { return nil }
        let mins = Int((rem / 60.0).rounded(.up))
        let h = mins / 60
        let m = mins % 60
        return h > 0 ? "\(h)h \(m)m left" : "\(m)m left"
    }

    func start(snapshot: BatterySnapshot) {
        state = CalibrationProgress(
            step: snapshot.isPluggedIn && snapshot.percent >= 99 ? .restAt100 : .chargeTo100,
            startedAt: Date(),
            restStartedAt: (snapshot.isPluggedIn && snapshot.percent >= 99) ? Date() : nil,
            initialDriftPercent: Self.driftPercent(for: snapshot),
            finalDriftPercent: nil,
            completedAt: nil
        )
        persist()
    }

    func cancel() {
        state = CalibrationProgress()
        persist()
    }

    func evaluate(snapshot: BatterySnapshot) {
        guard state.isActive, snapshot.hasBattery else { return }
        var advancedMessage: String? = nil

        switch state.step {
        case .chargeTo100:
            if snapshot.isPluggedIn && snapshot.percent >= 99 {
                state.step = .restAt100
                state.restStartedAt = Date()
                advancedMessage = "Step 1 done — rest plugged in for 2 hours"
            }
        case .restAt100:
            if !snapshot.isPluggedIn {
                // Keep step waiting if briefly unplugged
                return
            }
            if let restStart = state.restStartedAt, Date().timeIntervalSince(restStart) >= restDurationSeconds {
                state.step = .dischargeTo10
                advancedMessage = "Step 2 done — use on battery down to ~10%"
            }
        case .dischargeTo10:
            if !snapshot.isPluggedIn && snapshot.percent <= 12 {
                state.step = .rechargeTo100
                advancedMessage = "Step 3 done — plug in and charge to 100%"
            }
        case .rechargeTo100:
            if snapshot.isPluggedIn && snapshot.percent >= 99 {
                state.step = .completed
                state.finalDriftPercent = Self.driftPercent(for: snapshot)
                state.completedAt = Date()
                settings?.lastCalibrationTimestamp = Date().timeIntervalSince1970
                advancedMessage = "Calibration complete!"
            }
        case .inactive, .completed:
            break
        }

        if let msg = advancedMessage {
            persist()
            notchHUD?.show(.alert(
                id: "vb.calibration.\(state.step.rawValue)",
                title: "Battery Calibration",
                subtitle: msg,
                pillText: "\(snapshot.percent)%",
                icon: "checkmark.seal.fill",
                accent: .green,
                duration: 4.5
            ))
        }
    }

    private func persist() {
        if state.step == .inactive {
            UserDefaults.standard.removeObject(forKey: stateKey)
        } else if let data = try? JSONEncoder().encode(state) {
            UserDefaults.standard.set(data, forKey: stateKey)
        }
    }
}
