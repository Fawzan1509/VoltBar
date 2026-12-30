import AppKit
import Foundation
import SwiftUI
import UserNotifications

final class AlertManager {
    private var unplugLatched = false
    private var fullLatched = false
    private var hybridDrainLatched = false
    private var lowLatched = false
    private var heatLatched = false
    private var clamshellHeatLatched = false
    private var lowTimeLatched = false
    private var unusualDrainLatched = false
    private var criticalLatched = false
    private var milestoneLatched: Set<UUID> = []
    private var peripheralLatched: Set<String> = []
    private var nearbyMacLatched: Set<String> = []
    private var lastPlugStateForSound: Bool? = nil
    private var permissionRequested = false
    private let settings: AppSettings
    private let hudController: FloatingHUDController
    private let criticalController: CriticalAlertController
    private let notchHUD: NotchHUDController
    private let webhooks: WebhookManager

    init(
        settings: AppSettings,
        hudController: FloatingHUDController,
        criticalController: CriticalAlertController,
        notchHUD: NotchHUDController,
        webhooks: WebhookManager
    ) {
        self.settings = settings
        self.hudController = hudController
        self.criticalController = criticalController
        self.notchHUD = notchHUD
        self.webhooks = webhooks
    }

    func requestAuthorizationIfNeeded() {
        guard !permissionRequested, Bundle.main.bundleIdentifier != nil else { return }
        permissionRequested = true
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    func evaluate(snapshot: BatterySnapshot, settings: AppSettings, history: HistoryStore? = nil) {
        guard snapshot.hasBattery else { return }

        if snapshot.isPluggedIn {
            criticalController.dismiss()
            notchHUD.dismissCriticalIfShowing()
        }

        // Plug-in sound cue
        if let prevPlug = lastPlugStateForSound, !prevPlug && snapshot.isPluggedIn {
            SoundCuePlayer.play(
                settings.soundCuePlugIn,
                enabledGlobally: settings.soundCuesEnabled,
                isCritical: false,
                suppressWhenMirroring: settings.suppressHudWhenMirroring
            )
        }
        lastPlugStateForSound = snapshot.isPluggedIn

        // 0. Hybrid Drain (Drain-on-AC) warning
        if settings.hybridDrainAlertEnabled && snapshot.isHybridDrain {
            if !hybridDrainLatched {
                hybridDrainLatched = true
                let drawText = String(format: "−%.1fW", abs(snapshot.batteryPowerW))
                let title = "Draining on AC (\(drawText))"
                let body = "Charger cannot keep up with system load."
                if settings.hudStyle == .notch {
                    notchHUD.show(.alert(
                        id: "vb.hybriddrain",
                        title: title,
                        subtitle: body,
                        pillText: drawText,
                        icon: "bolt.trianglebadge.exclamationmark.fill",
                        accent: .orange,
                        duration: 5.0
                    ))
                }
                post(
                    id: "vb.hybriddrain",
                    title: title,
                    body: body,
                    hudIcon: "bolt.trianglebadge.exclamationmark.fill",
                    hudAccent: .orange,
                    skipNotch: true
                )
                sendPushIfEnabled(.drainOnAC, title: title, message: body, colorHex: 0xF59E0B)
            }
        } else if !snapshot.isPluggedIn || snapshot.batteryPowerW > 0.25 {
            hybridDrainLatched = false
        }

        // Fully charged phone push
        if snapshot.isPluggedIn && snapshot.isFullyCharged {
            if !fullLatched {
                fullLatched = true
                sendPushIfEnabled(.fullyCharged, title: "Mac Fully Charged (100%)", message: "Your Mac finished charging on AC.", colorHex: 0x22C55E)
            }
        } else if !snapshot.isPluggedIn || snapshot.percent <= 95 {
            fullLatched = false
        }

        // 1. Unplug reminder
        if settings.unplugReminderEnabled && snapshot.isPluggedIn && snapshot.percent >= settings.unplugTargetPercent {
            if !unplugLatched {
                unplugLatched = true
                SoundCuePlayer.play(
                    settings.soundCueUnplugTarget,
                    enabledGlobally: settings.soundCuesEnabled,
                    isCritical: false,
                    suppressWhenMirroring: settings.suppressHudWhenMirroring
                )
                if settings.hudStyle == .notch && settings.floatingHudAlertsEnabled {
                    notchHUD.show(.compact(
                        id: "vb.unplug",
                        icon: "powerplug.fill",
                        accent: .green,
                        leftText: "\(snapshot.percent)%",
                        rightText: "Target",
                        rightAccentText: "Hit",
                        duration: 3.5
                    ))
                }
                post(
                    id: "vb.unplug",
                    title: "Unplug Reminder — \(snapshot.percent)%",
                    body: "Your Mac reached your \(settings.unplugTargetPercent)% charge target.",
                    hudIcon: "powerplug.fill",
                    hudAccent: .green,
                    skipNotch: true
                )
                webhooks.fire(event: .unplugTargetReached, snapshot: snapshot, enabledGlobally: settings.webhooksEnabled)
                sendPushIfEnabled(.unplug80, title: "Unplug Reminder — \(snapshot.percent)%", message: "Your Mac reached your \(settings.unplugTargetPercent)% charge target.", colorHex: 0x22C55E)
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
                webhooks.fire(event: .lowBattery, snapshot: snapshot, enabledGlobally: settings.webhooksEnabled)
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
                webhooks.fire(event: .highTemp, snapshot: snapshot, enabledGlobally: settings.webhooksEnabled)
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

        // 3b. Clamshell Heat Guard (public AppleClamshellState from IOPMrootDomain)
        if settings.clamshellHeatGuardEnabled && snapshot.isClamshellClosed && snapshot.isPluggedIn {
            let tempHot = (snapshot.effectiveTemperatureC ?? 0) >= 39.0
            let thermalHigh = snapshot.thermalState == .serious || snapshot.thermalState == .critical
            if tempHot || thermalHigh {
                if !clamshellHeatLatched {
                    clamshellHeatLatched = true
                    let tempLabel = snapshot.effectiveTemperatureC.map { settings.tempUnit.format($0, decimals: 1) } ?? VoltPalette.thermalStateLabel(snapshot.thermalState)
                    let msg = "Clamshell warm (\(tempLabel)) — open lid for airflow"
                    if settings.hudStyle == .notch {
                        notchHUD.show(.alert(
                            id: "vb.clamshell",
                            title: "Clamshell Heat Guard",
                            subtitle: msg,
                            pillText: tempLabel,
                            icon: "laptopcomputer.trianglebadge.exclamationmark",
                            accent: VoltPalette.coralRed,
                            duration: 5.0
                        ))
                    }
                    post(
                        id: "vb.clamshell",
                        title: "Clamshell Heat Guard",
                        body: msg,
                        hudIcon: "laptopcomputer.trianglebadge.exclamationmark",
                        hudAccent: VoltPalette.coralRed,
                        skipNotch: true
                    )
                    sendPushIfEnabled(.clamshellHeat, title: "Clamshell Heat Guard", message: msg, colorHex: 0xEF4444)
                }
            } else if (snapshot.effectiveTemperatureC ?? 0) < 36.0 && !thermalHigh {
                clamshellHeatLatched = false
            }
        } else {
            clamshellHeatLatched = false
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

        // 5. Unusual Drain alert (requires >= 2h 7-day baseline, 15W floor, hysteresis at multiplier - 0.4)
        if settings.unusualDrainAlertEnabled, !snapshot.isPluggedIn,
           let history,
           let baseline = history.baselineDischargeW, baseline >= 1.0,
           let recent15 = history.recent15mDischargeW(livePowerW: snapshot.batteryPowerW) {
            let mult = max(1.2, settings.unusualDrainMultiplier)
            if recent15 >= baseline * mult && recent15 >= 15.0 {
                if !unusualDrainLatched {
                    unusualDrainLatched = true
                    webhooks.fire(event: .unusualDrain, snapshot: snapshot, enabledGlobally: settings.webhooksEnabled)
                    ProcessEnergyMonitor.captureOneShotCulprit(minCPU: 15.0) { [weak self] culprit in
                        guard let self else { return }
                        let baseBody = String(format: "Drawing %.1fW vs your usual %.1fW baseline.", recent15, baseline)
                        let body = culprit.map { String(format: "%@ Top process: %@ (%.0f%% CPU)", baseBody, $0.name, $0.cpuPercent) } ?? baseBody
                        self.post(
                            id: "vb.unusualdrain",
                            title: String(format: "Unusual Drain — %.1f× Normal", recent15 / baseline),
                            body: body,
                            hudIcon: "flame.fill",
                            hudAccent: .orange
                        )
                    }
                }
            } else if recent15 < baseline * max(1.0, mult - 0.4) {
                unusualDrainLatched = false
            }
        } else if snapshot.isPluggedIn {
            unusualDrainLatched = false
        }

        // 6. Critical "Last-Chance" Battery Escalation (3%–5%)
        if settings.criticalAlertEnabled, !snapshot.isPluggedIn, snapshot.percent <= settings.criticalAlertThreshold {
            if !criticalLatched {
                criticalLatched = true
                SoundCuePlayer.play(
                    settings.soundCueCritical,
                    enabledGlobally: settings.soundCuesEnabled,
                    isCritical: true,
                    suppressWhenMirroring: false
                )
                let mins = snapshot.effectiveTimeEstimateMinutes(mode: settings.timeEstimateMode)
                sendPushIfEnabled(.critical, title: "Critical Battery — \(snapshot.percent)%", message: "Plug in immediately to avoid shutdown.", colorHex: 0xEF4444)
                if settings.hudStyle == .notch {
                    notchHUD.show(.critical(percent: snapshot.percent, minutesLeft: mins))
                } else {
                    criticalController.show(percent: snapshot.percent, minutesLeft: mins)
                }
            }
        } else if snapshot.isPluggedIn || snapshot.percent > settings.criticalAlertThreshold + 5 {
            criticalLatched = false
        }

        // 7. Custom Battery Milestones (with ±5% or plug-state reversal hysteresis)
        for m in settings.customMilestones where m.enabled {
            if m.direction == .rising {
                if snapshot.isPluggedIn && snapshot.percent >= m.percent {
                    if !milestoneLatched.contains(m.id) {
                        milestoneLatched.insert(m.id)
                        if m.playSound { NSSound(named: NSSound.Name("Tink"))?.play() }
                        if settings.hudStyle == .notch && settings.floatingHudAlertsEnabled {
                            notchHUD.show(.compact(
                                id: "vb.milestone.\(m.id.uuidString)",
                                icon: "flag.checkered",
                                accent: .green,
                                leftText: "\(snapshot.percent)%",
                                rightText: "Goal",
                                rightAccentText: "Hit",
                                duration: 3.5
                            ))
                        }
                        post(
                            id: "vb.milestone.\(m.id.uuidString)",
                            title: "Milestone Reached — \(snapshot.percent)%",
                            body: "Your Mac charged up to your \(m.percent)% milestone.",
                            hudIcon: "flag.checkered",
                            hudAccent: .green,
                            skipNotch: true
                        )
                    }
                } else if !snapshot.isPluggedIn || snapshot.percent <= m.percent - 5 {
                    milestoneLatched.remove(m.id)
                }
            } else {
                if !snapshot.isPluggedIn && snapshot.percent <= m.percent {
                    if !milestoneLatched.contains(m.id) {
                        milestoneLatched.insert(m.id)
                        if m.playSound { NSSound(named: NSSound.Name("Tink"))?.play() }
                        if settings.hudStyle == .notch && settings.floatingHudAlertsEnabled {
                            notchHUD.show(.compact(
                                id: "vb.milestone.\(m.id.uuidString)",
                                icon: "flag.fill",
                                accent: .orange,
                                leftText: "\(snapshot.percent)%",
                                rightText: "Limit",
                                rightAccentText: "Low",
                                duration: 3.5
                            ))
                        }
                        post(
                            id: "vb.milestone.\(m.id.uuidString)",
                            title: "Milestone Reached — \(snapshot.percent)%",
                            body: "Your Mac dropped to your \(m.percent)% milestone.",
                            hudIcon: "flag.fill",
                            hudAccent: .orange,
                            skipNotch: true
                        )
                    }
                } else if snapshot.isPluggedIn || snapshot.percent >= m.percent + 5 {
                    milestoneLatched.remove(m.id)
                }
            }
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
        let rateStr = String(format: "%.1f%%/hr", session.drainRatePerHour)
        post(
            id: "vb.sleepdrain",
            title: "Sleep Drain — −\(session.percentLost)% (\(rateStr))",
            body: "Dropped \(session.startPercent)% → \(session.endPercent)% over \(session.formattedDuration) (alert ≥ \(threshold)%).",
            hudIcon: "bed.double.fill",
            hudAccent: .orange
        )
    }

    func notifyPeripheralLowDays(device: PeripheralDevice, days: Int) {
        let label = days == 0 ? "under 1 day left" : "~\(days) day left"
        post(
            id: "vb.periph.days.\(device.id)",
            title: "\(device.name) — \(label)",
            body: "Estimated battery runtime is low based on recent usage.",
            hudIcon: device.kind.systemImage,
            hudAccent: .orange
        )
    }

    func evaluateNearbyMacs(_ macs: [NearbyMac], settings: AppSettings) {
        guard settings.localSyncEnabled && settings.nearbyMacAlertsEnabled else { return }
        for mac in macs where mac.modelClass != "Desktop" {
            let highKey = "\(mac.id):high"
            let lowKey = "\(mac.id):low"
            if mac.isPluggedIn && mac.percent >= 95 {
                if !nearbyMacLatched.contains(highKey) {
                    nearbyMacLatched.insert(highKey)
                    post(
                        id: "vb.mac.\(highKey)",
                        title: "\(mac.name) — \(mac.percent)%",
                        body: mac.percent >= 100 ? "Fully charged on AC." : "Almost fully charged.",
                        hudIcon: "laptopcomputer",
                        hudAccent: .green
                    )
                }
            } else if !mac.isPluggedIn || mac.percent <= 88 {
                nearbyMacLatched.remove(highKey)
            }

            if !mac.isPluggedIn && mac.percent < 15 {
                if !nearbyMacLatched.contains(lowKey) {
                    nearbyMacLatched.insert(lowKey)
                    post(
                        id: "vb.mac.\(lowKey)",
                        title: "\(mac.name) Low — \(mac.percent)%",
                        body: "Nearby Mac battery is below 15%.",
                        hudIcon: "laptopcomputer",
                        hudAccent: .red
                    )
                }
            } else if mac.isPluggedIn || mac.percent >= 22 {
                nearbyMacLatched.remove(lowKey)
            }
        }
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

    private func sendPushIfEnabled(_ key: PushEventKey, title: String, message: String, colorHex: Int) {
        guard settings.pushEnabledEvents.contains(key.rawValue) else { return }
        let hasCreds = !settings.pushEndpointOrTopic.isEmpty || (!settings.pushToken.isEmpty && !settings.pushChatOrUserID.isEmpty)
        guard hasCreds else { return }
        webhooks.sendPush(
            preset: settings.pushPreset,
            endpointOrTopic: settings.pushEndpointOrTopic,
            token: settings.pushToken,
            chatOrUserID: settings.pushChatOrUserID,
            title: title,
            message: message,
            colorHex: colorHex,
            completion: { _ in }
        )
    }

    private func post(id: String, title: String, body: String, hudIcon: String, hudAccent: Color, skipNotch: Bool = false) {
        if settings.floatingHudAlertsEnabled {
            if settings.hudStyle == .notch {
                if !skipNotch {
                    notchHUD.show(.alert(
                        id: id,
                        title: title,
                        subtitle: body,
                        pillText: nil,
                        icon: hudIcon,
                        accent: hudAccent,
                        duration: 4.5
                    ))
                }
            } else {
                hudController.show(title: title, body: body, icon: hudIcon, accent: hudAccent)
            }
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
