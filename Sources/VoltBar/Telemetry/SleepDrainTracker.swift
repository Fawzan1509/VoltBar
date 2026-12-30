import AppKit
import Foundation
import IOKit

final class SleepDrainTracker: ObservableObject {
    @Published private(set) var lastSession: SleepSession?
    @Published private(set) var sessions: [SleepSession] = []

    private let fileURL: URL?
    private let pendingKey = "vb.pendingSleepSnapshot"
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()
    private let maxStoredSessions = 50

    private let snapshotProvider: () -> BatterySnapshot
    private let settings: AppSettings?
    private let alerts: AlertManager?
    private var sleepObserver: NSObjectProtocol?
    private var wakeObserver: NSObjectProtocol?

    init(snapshotProvider: @escaping () -> BatterySnapshot, settings: AppSettings, alerts: AlertManager) {
        self.snapshotProvider = snapshotProvider
        self.settings = settings
        self.alerts = alerts

        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent("VoltBar", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        self.fileURL = dir.appendingPathComponent("sleep_sessions.jsonl")

        loadSessions()
        registerObservers()
    }

    init(previewLastSession: SleepSession?) {
        self.fileURL = nil
        self.snapshotProvider = { BatterySnapshot() }
        self.settings = nil
        self.alerts = nil
        self.lastSession = previewLastSession
        self.sessions = previewLastSession.map { [$0] } ?? []
    }

    deinit {
        let nc = NSWorkspace.shared.notificationCenter
        if let o = sleepObserver { nc.removeObserver(o) }
        if let o = wakeObserver { nc.removeObserver(o) }
    }

    func clearAll() {
        sessions.removeAll()
        lastSession = nil
        UserDefaults.standard.removeObject(forKey: pendingKey)
        if let fileURL {
            try? FileManager.default.removeItem(at: fileURL)
        }
    }

    private func registerObservers() {
        let nc = NSWorkspace.shared.notificationCenter
        sleepObserver = nc.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            self?.handleWillSleep()
        }
        wakeObserver = nc.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.handleDidWake()
        }
    }

    private func handleWillSleep() {
        let snap = snapshotProvider()
        guard snap.hasBattery else { return }
        let pending = PendingSleepSnapshot(
            timestamp: Date(),
            percent: snap.percent,
            currentChargemAh: snap.currentChargemAh,
            isPluggedIn: snap.isPluggedIn
        )
        if let data = try? encoder.encode(pending) {
            UserDefaults.standard.set(data, forKey: pendingKey)
        }
    }

    private func handleDidWake() {
        guard let data = UserDefaults.standard.data(forKey: pendingKey),
              let pre = try? decoder.decode(PendingSleepSnapshot.self, from: data) else {
            return
        }
        UserDefaults.standard.removeObject(forKey: pendingKey)

        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
            guard let self else { return }
            let nowSnap = self.snapshotProvider()
            guard nowSnap.hasBattery else { return }

            let wakeTime = Date()
            let duration = wakeTime.timeIntervalSince(pre.timestamp)
            guard !pre.isPluggedIn, !nowSnap.isPluggedIn, duration >= 300 else {
                return
            }

            let pctLost = max(0, pre.percent - nowSnap.percent)
            let mAhLost = max(0, pre.currentChargemAh - nowSnap.currentChargemAh)

            // Read public IOPMrootDomain wake metadata (zero root, zero pmset subprocess).
            DispatchQueue.global(qos: .utility).async { [weak self] in
                let wakeReasons = Self.readRootDomainWakeReasons()
                DispatchQueue.main.async {
                    guard let self else { return }
                    let session = SleepSession(
                        sleepStart: pre.timestamp,
                        wakeTime: wakeTime,
                        startPercent: pre.percent,
                        endPercent: nowSnap.percent,
                        percentLost: pctLost,
                        mAhLost: mAhLost,
                        durationSeconds: duration,
                        darkWakeCount: wakeReasons.isEmpty ? nil : wakeReasons.count,
                        wakeReasons: wakeReasons.isEmpty ? nil : wakeReasons
                    )

                    self.lastSession = session
                    self.sessions.append(session)
                    if self.sessions.count > self.maxStoredSessions {
                        self.sessions.removeFirst(self.sessions.count - self.maxStoredSessions)
                        self.rewriteSessions()
                    } else {
                        self.appendSession(session)
                    }

                    if let settings = self.settings, let alerts = self.alerts, settings.sleepDrainAlertEnabled {
                        let minSeconds = TimeInterval(max(1, settings.sleepAutopsyMinHours) * 3600)
                        let pctPerHrHit = duration >= minSeconds && session.drainRatePerHour >= settings.sleepDrainAlertPercentPerHour
                        let legacyHit = pctLost >= settings.sleepDrainThreshold
                        if pctPerHrHit || legacyHit {
                            alerts.notifySleepDrain(session: session, threshold: settings.sleepDrainThreshold)
                        }
                    }
                }
            }
        }
    }

    private static func readRootDomainWakeReasons() -> [String] {
        let rootDomain = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard rootDomain != 0 else { return [] }
        defer { IOObjectRelease(rootDomain) }

        var reasons: [String] = []
        for key in ["Wake Reason", "LastWakeReason"] {
            if let prop = IORegistryEntryCreateCFProperty(rootDomain, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? String {
                let cleaned = prop.trimmingCharacters(in: .whitespacesAndNewlines)
                if !cleaned.isEmpty && !reasons.contains(cleaned) {
                    reasons.append(cleaned)
                }
            }
        }
        return reasons
    }

    private func loadSessions() {
        guard let fileURL, let raw = try? String(contentsOf: fileURL, encoding: .utf8) else { return }
        var loaded: [SleepSession] = []
        for line in raw.split(separator: "\n") {
            guard let data = line.data(using: .utf8),
                  let item = try? decoder.decode(SleepSession.self, from: data) else { continue }
            loaded.append(item)
        }
        loaded.sort { $0.wakeTime < $1.wakeTime }
        if loaded.count > maxStoredSessions {
            loaded = Array(loaded.suffix(maxStoredSessions))
        }
        sessions = loaded
        lastSession = loaded.last
    }

    private func appendSession(_ session: SleepSession) {
        guard let fileURL, var data = try? encoder.encode(session) else { return }
        data.append(0x0A)
        if FileManager.default.fileExists(atPath: fileURL.path),
           let handle = try? FileHandle(forWritingTo: fileURL) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
        } else {
            try? data.write(to: fileURL)
        }
    }

    private func rewriteSessions() {
        guard let fileURL else { return }
        var combined = Data()
        for s in sessions {
            if let d = try? encoder.encode(s) {
                combined.append(d)
                combined.append(0x0A)
            }
        }
        try? combined.write(to: fileURL, options: .atomic)
    }
}
