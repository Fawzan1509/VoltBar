import Foundation
import SwiftUI
import UserNotifications

final class AlertManager {
    private var unplugLatched = false
    private var lowLatched = false
    private var heatLatched = false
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

        // 3. Temperature alert
        if settings.heatAlertEnabled, let temp = snapshot.effectiveTemperatureC, temp >= settings.heatThresholdC {
            if !heatLatched {
                heatLatched = true
                post(
                    id: "vb.heat",
                    title: "Warm Battery — \(settings.tempUnit.format(temp))",
                    body: "Your battery is above your \(settings.tempUnit.format(settings.heatThresholdC)) alert threshold.",
                    hudIcon: "thermometer.high",
                    hudAccent: .orange
                )
            }
        } else if let temp = snapshot.effectiveTemperatureC, temp <= settings.heatThresholdC - 3.0 {
            heatLatched = false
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
