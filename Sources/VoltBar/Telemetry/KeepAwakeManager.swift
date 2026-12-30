import Foundation
import IOKit.pwr_mgt

/// Pure public-API Keep Awake using IOPMAssertionCreateWithName (no sudoers or privileged helper).
final class KeepAwakeManager: ObservableObject {
    @Published private(set) var mode: AwakeMode = .off
    @Published private(set) var duration: AwakeDuration = .indefinite
    @Published private(set) var endsAt: Date? = nil
    @Published private(set) var remainingSeconds: TimeInterval? = nil
    @Published private(set) var sleepBlockers: [SleepBlocker] = []
    @Published private(set) var isLoadingBlockers: Bool = false

    private var assertionID: IOPMAssertionID = 0
    private var hasAssertion = false
    private var countdownTimer: Timer?

    deinit {
        countdownTimer?.invalidate()
        releaseAssertion()
    }

    var remainingCompactText: String? {
        guard mode != .off else { return nil }
        guard let rem = remainingSeconds else { return "∞" }
        let total = max(0, Int(rem.rounded(.up)))
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        if h > 0 { return String(format: "%dh %02dm", h, m) }
        if m > 0 { return String(format: "%dm %02ds", m, s) }
        return "\(s)s"
    }

    func setMode(_ newMode: AwakeMode) {
        guard newMode != mode else { return }
        stopCountdown()
        releaseAssertion()
        mode = newMode

        guard newMode != .off else {
            return
        }

        let assertionType: CFString = (newMode == .display)
            ? kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString
            : kIOPMAssertionTypePreventUserIdleSystemSleep as CFString

        var id: IOPMAssertionID = 0
        let kr = IOPMAssertionCreateWithName(
            assertionType,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            "VoltBar Keep Awake (\(newMode.title))" as CFString,
            &id
        )
        if kr == kIOReturnSuccess {
            assertionID = id
            hasAssertion = true
            startCountdownIfNeeded()
        } else {
            mode = .off
        }
    }

    func setDuration(_ newDuration: AwakeDuration) {
        duration = newDuration
        if mode != .off {
            startCountdownIfNeeded()
        }
    }

    func evaluateBatterySafety(snapshot: BatterySnapshot, settings: AppSettings, alerts: AlertManager) {
        guard mode != .off,
              snapshot.hasBattery,
              settings.keepAwakeMinBatteryEnabled,
              !snapshot.isPluggedIn,
              snapshot.percent <= settings.keepAwakeMinBatteryPercent else {
            return
        }
        setMode(.off)
        alerts.notifyKeepAwakeStopped(percent: snapshot.percent, threshold: settings.keepAwakeMinBatteryPercent)
    }

    func refreshSleepBlockers() {
        guard !isLoadingBlockers else { return }
        isLoadingBlockers = true

        DispatchQueue.global(qos: .utility).async { [weak self] in
            let raw = SleepBlockerInspector.readAssertions()
            let parsed = raw
                .filter { !$0.isVoltBar }
                .map { SleepBlocker(pid: Int($0.pid), processName: $0.processName, assertion: $0.assertionType, reason: $0.reason) }
            DispatchQueue.main.async {
                guard let self else { return }
                self.sleepBlockers = parsed
                self.isLoadingBlockers = false
            }
        }
    }

    private func startCountdownIfNeeded() {
        stopCountdown()
        guard let secs = duration.seconds else {
            endsAt = nil
            remainingSeconds = nil
            return
        }
        let target = Date().addingTimeInterval(secs)
        endsAt = target
        remainingSeconds = secs

        countdownTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self, let end = self.endsAt else { return }
            let rem = end.timeIntervalSinceNow
            if rem <= 0 {
                self.setMode(.off)
            } else {
                self.remainingSeconds = rem
            }
        }
        countdownTimer?.tolerance = 0.25
    }

    private func stopCountdown() {
        countdownTimer?.invalidate()
        countdownTimer = nil
        endsAt = nil
        remainingSeconds = nil
    }

    private func releaseAssertion() {
        if hasAssertion {
            IOPMAssertionRelease(assertionID)
            hasAssertion = false
            assertionID = 0
        }
    }
}
