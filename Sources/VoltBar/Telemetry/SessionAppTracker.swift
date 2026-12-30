import AppKit
import Foundation

struct SessionAppUsage: Codable, Identifiable, Equatable {
    var id: String { bundleID }
    var bundleID: String
    var name: String
    var activeSeconds: TimeInterval
}

/// Zero-polling foreground app tracker active only while unplugged.
/// Observes `didActivateApplicationNotification`, `willSleepNotification`, and `didWakeNotification`.
final class SessionAppTracker: ObservableObject {
    @Published private(set) var apps: [SessionAppUsage] = []

    private let fileURL: URL
    private var currentBundleID: String?
    private var currentAppName: String?
    private var activeSince: Date?
    private var isUnplugged = false
    private var isSleeping = false

    private var activateObserver: NSObjectProtocol?
    private var sleepObserver: NSObjectProtocol?
    private var wakeObserver: NSObjectProtocol?

    init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent("VoltBar", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        self.fileURL = dir.appendingPathComponent("session_apps.json")
        load()
        registerObservers()
    }

    deinit {
        let nc = NSWorkspace.shared.notificationCenter
        if let o = activateObserver { nc.removeObserver(o) }
        if let o = sleepObserver { nc.removeObserver(o) }
        if let o = wakeObserver { nc.removeObserver(o) }
    }

    func clearAll() {
        apps.removeAll()
        activeSince = nil
        currentBundleID = nil
        currentAppName = nil
        try? FileManager.default.removeItem(at: fileURL)
    }

    func updatePowerState(isPluggedIn: Bool) {
        let nowUnplugged = !isPluggedIn
        if nowUnplugged && !isUnplugged {
            // Fresh unplug transition: reset session leaderboard and start tracking frontmost app
            isUnplugged = true
            apps = []
            if let front = NSWorkspace.shared.frontmostApplication {
                beginTracking(app: front)
            }
            save()
        } else if !nowUnplugged && isUnplugged {
            // Plugged back in: flush elapsed seconds and pause tracking (keep snapshot for "Last Unplugged Session")
            flushElapsed()
            isUnplugged = false
            activeSince = nil
            save()
        }
    }

    func topApps(limit: Int = 3) -> [(name: String, percent: Int, icon: NSImage?)] {
        let total = apps.reduce(0.0) { $0 + $1.activeSeconds }
        guard total >= 5.0 else { return [] }
        let sorted = apps.sorted { $0.activeSeconds > $1.activeSeconds }.prefix(limit)
        return sorted.map { item in
            let pct = Int(((item.activeSeconds / total) * 100.0).rounded())
            let icon = NSWorkspace.shared.runningApplications
                .first { $0.bundleIdentifier == item.bundleID }?.icon
            return (item.name, pct, icon)
        }
    }

    private func registerObservers() {
        let nc = NSWorkspace.shared.notificationCenter
        activateObserver = nc.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let self, self.isUnplugged, !self.isSleeping,
                  let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else {
                return
            }
            self.flushElapsed()
            self.beginTracking(app: app)
        }

        sleepObserver = nc.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self else { return }
            self.flushElapsed()
            self.isSleeping = true
            self.activeSince = nil
            self.save()
        }

        wakeObserver = nc.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self else { return }
            self.isSleeping = false
            if self.isUnplugged, let front = NSWorkspace.shared.frontmostApplication {
                self.beginTracking(app: front)
            }
        }
    }

    private func beginTracking(app: NSRunningApplication) {
        let bid = app.bundleIdentifier ?? app.localizedName ?? "unknown"
        guard !bid.lowercased().contains("voltbar") else {
            activeSince = nil
            return
        }
        currentBundleID = bid
        currentAppName = app.localizedName ?? bid
        activeSince = Date()
    }

    private func flushElapsed() {
        guard let since = activeSince, let bid = currentBundleID, let name = currentAppName else { return }
        let dt = Date().timeIntervalSince(since)
        activeSince = nil
        guard dt >= 1.0, dt < 12 * 3600 else { return }
        if let idx = apps.firstIndex(where: { $0.bundleID == bid }) {
            apps[idx].activeSeconds += dt
            apps[idx].name = name
        } else {
            apps.append(SessionAppUsage(bundleID: bid, name: name, activeSeconds: dt))
        }
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode([SessionAppUsage].self, from: data) else {
            return
        }
        apps = decoded
    }

    private func save() {
        if let data = try? JSONEncoder().encode(apps) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }
}
