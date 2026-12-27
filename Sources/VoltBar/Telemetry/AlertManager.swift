import Foundation
import SwiftUI
import UserNotifications

final class AlertManager {
    private var unplugLatched = false
    private var lowLatched = false
    private var heatLatched = false
    private var lowTimeLatched = false
    private var peripheralLatched: Set<String> = []
    private var permissionRequested = false
    private let settings: AppSettings
    private let hudController: FloatingHUDController

    init(settings: AppSettings, hudController: FloatingHUDController) {
        self.settings = settings
        self.hudController = hudController
    }

    func requestAuthorizationIfNeeded() {
        guard !permissionRequested, Bundle.main.bundleIdentifier != nil else { return }
        permissionRequested = true
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    func evaluate(snapshot: BatterySnapshot, settings: AppSettings) {
        guard snapshot.hasBattery else { return }

        // 1. Unplug reminder
        if settings.unplugReminderEnabled && snapshot.isPluggedIn && snapshot.percent >= settings.unplugTargetPercent {
            if !unplugLatched {
                unplugLatched = true
                post(
                    id: "vb.unplug",
                    title: "Unplug Reminder — \(snapshot.percent)%",
                    body: "Your Mac reached your \(settings.unplugTargetPercent)% charge target.",
                    hudIcon: "powerplug.fill",
                    hudAccent: .green
                )
            }
        } else if !snapshot.isPluggedIn || snapshot.percent <= settings.unplugTargetPercent - 5 {
            unplugLatched = false
        }

        // 2. Low battery reminder
        if settings.lowBatteryAlertEnabled && !snapshot.isPluggedIn && snapshot.percent <= settings.lowBatteryThreshold {
            if !lowLatched {
                lowLatched = true
                post(
                    id: "vb.low",
                    title: "Low Battery — \(snapshot.percent)%",
                    body: "Plug in your Mac soon to avoid losing work.",
                    hudIcon: "exclamationmark.triangle.fill",
                    hudAccent: .red
                )
            }
        } else if snapshot.isPluggedIn || snapshot.percent >= settings.lowBatteryThreshold + 5 {
            lowLatched = false
        }

        // 3. Temperature alert with one-shot overheating culprit detection
        if settings.heatAlertEnabled, let temp = snapshot.effectiveTemperatureC, temp >= settings.heatThresholdC {
            if !heatLatched {
                heatLatched = true
                let tempStr = settings.tempUnit.format(temp)
                let threshStr = settings.tempUnit.format(settings.heatThresholdC)
                ProcessEnergyMonitor.captureOneShotCulprit(minCPU: 15.0) { [weak self] culprit in
                    guard let self else { return }
                    let body: String
                    if let culprit {
                        body = String(format: "Battery hit %@ — Top process: %@ (%.0f%% CPU)", tempStr, culprit.name, culprit.cpuPercent)
                    } else {
                        body = "Your battery is above your \(threshStr) alert threshold."
                    }
                    self.post(
                        id: "vb.heat",
                        title: "Warm Battery — \(tempStr)",
                        body: body,
                        hudIcon: "thermometer.high",
                        hudAccent: .orange
                    )
                }
            }
        } else if let temp = snapshot.effectiveTemperatureC, temp <= settings.heatThresholdC - 3.0 {
            heatLatched = false
        }

        // 4. Predictive minutes-left alert
        if settings.lowTimeAlertEnabled, !snapshot.isPluggedIn,
           let mins = snapshot.effectiveTimeEstimateMinutes(mode: settings.timeEstimateMode) {
            if mins <= settings.lowTimeThresholdMinutes {
                if !lowTimeLatched {
                    lowTimeLatched = true
                    post(
                        id: "vb.lowtime",
                        title: "Low Time Remaining — \(mins)m",
                        body: "Estimated battery runtime dropped to \(mins) minutes (\(snapshot.percent)%).",
                        hudIcon: "clock.badge.exclamationmark",
                        hudAccent: .red
                    )
                }
            } else if mins >= settings.lowTimeThresholdMinutes + 10 {
                lowTimeLatched = false
            }
        } else if snapshot.isPluggedIn {
            lowTimeLatched = false
        }
    }

    func evaluatePeripherals(_ devices: [PeripheralDevice], settings: AppSettings) {
        guard settings.peripheralLowBatteryAlertEnabled else { return }
        let threshold = settings.peripheralLowBatteryThreshold
        for dev in devices {
            let levels = [dev.batteryPercent, dev.leftPercent, dev.rightPercent, dev.casePercent].compactMap { $0 }
            guard let lowest = levels.min() else { continue }
            let isCharging = dev.leftCharging || dev.rightCharging || dev.caseCharging
            if isCharging || lowest >= threshold + 10 {
                peripheralLatched.remove(dev.id)
                continue
            }
            if lowest <= threshold && !peripheralLatched.contains(dev.id) {
                peripheralLatched.insert(dev.id)
                post(
                    id: "vb.periph.\(dev.id)",
                    title: "\(dev.name) Low — \(lowest)%",
                    body: "Battery dropped to or below your \(threshold)% peripheral alert threshold.",
                    hudIcon: dev.kind.systemImage,
                    hudAccent: .orange
                )
            }
        }
    }

    func notifySleepDrain(session: SleepSession, threshold: Int) {
        post(
            id: "vb.sleepdrain",
            title: "High Sleep Drain — −\(session.percentLost)%",
            body: "Dropped from \(session.startPercent)% to \(session.endPercent)% over \(session.formattedDuration) (alert threshold: \(threshold)%).",
            hudIcon: "bed.double.fill",
            hudAccent: .orange
        )
    }

    func notifyKeepAwakeStopped(percent: Int, threshold: Int) {
        post(
            id: "vb.keepawake.safety",
            title: "Keep Awake Disabled at \(percent)%",
            body: "Battery reached your \(threshold)% safety threshold while unplugged.",
            hudIcon: "cup.and.saucer.fill",
            hudAccent: .orange
        )
    }

    private func post(id: String, title: String, body: String, hudIcon: String, hudAccent: Color) {
        if settings.floatingHudAlertsEnabled {
            hudController.show(title: title, body: body, icon: hudIcon, accent: hudAccent)
        }
        guard Bundle.main.bundleIdentifier != nil else { return }
        requestAuthorizationIfNeeded()
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let req = UNNotificationRequest(identifier: id, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(req)
    }
}
