import AppKit
import Foundation

struct AppWattageEntry: Codable, Identifiable, Equatable {
    var id: String { bundleID }
    var bundleID: String
    var appName: String
    var totalWattSeconds: Double
    var sampleCount: Int
    var totalSeconds: TimeInterval
    var lastSeen: Date

    var averageWatts: Double {
        guard totalSeconds > 0 else { return 0 }
        return totalWattSeconds / totalSeconds
    }

    var formattedActiveTime: String {
        let mins = Int((totalSeconds / 60.0).rounded())
        let h = mins / 60
        let m = mins % 60
        if h > 0 { return "\(h)h \(m)m" }
        return "\(max(1, m))m"
    }
}

/// Piggybacks strictly on VoltBar's existing adaptive battery polling ticks — zero extra timers.
/// Accumulates rolling 7-day foreground discharge wattage per app to `app_wattage.json`.
final class AppWattageTracker: ObservableObject {
    @Published private(set) var entries: [AppWattageEntry] = []

    private let fileURL: URL?
    private let maxEntries = 50
    private let retentionSeconds: TimeInterval = 7 * 24 * 3600
    private var lastTickTime: Date?
    private var lastBundleID: String?
    private var dirtyCount = 0
    private var isSleeping = false
    private var sleepObserver: NSObjectProtocol?
    private var wakeObserver: NSObjectProtocol?
    private var quitObserver: NSObjectProtocol?

    private let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.sortedKeys]
        return e
    }()
    private let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent("VoltBar", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        self.fileURL = dir.appendingPathComponent("app_wattage.json")
        load()
        registerLifecycleObservers()
    }

    init(previewEntries: [AppWattageEntry]) {
        self.fileURL = nil
        self.entries = previewEntries
    }

    deinit {
        let ws = NSWorkspace.shared.notificationCenter
        if let o = sleepObserver { ws.removeObserver(o) }
        if let o = wakeObserver { ws.removeObserver(o) }
        if let o = quitObserver { NotificationCenter.default.removeObserver(o) }
        flush()
    }

    func recordTick(snapshot: BatterySnapshot) {
        guard snapshot.hasBattery, !snapshot.isPluggedIn, !isSleeping else {
            lastTickTime = nil
            lastBundleID = nil
            return
        }
        let now = snapshot.timestamp
        let drawW = snapshot.powerBudgetCurrentDrawW
        guard drawW >= 0.5 && drawW <= 180.0 else {
            lastTickTime = now
            return
        }
        guard let front = NSWorkspace.shared.frontmostApplication,
              let bid = front.bundleIdentifier,
              !bid.isEmpty,
              !bid.lowercased().contains("voltbar") else {
            lastTickTime = now
            return
        }
        let name = front.localizedName ?? bid

        defer {
            lastTickTime = now
            lastBundleID = bid
        }

        guard let prev = lastTickTime, lastBundleID == bid else { return }
        let dt = now.timeIntervalSince(prev)
        // Ignore sleep/large gaps; cap single interval to 90s
        guard dt >= 1.0 && dt <= 90.0 else { return }

        if let idx = entries.firstIndex(where: { $0.bundleID == bid }) {
            entries[idx].totalWattSeconds += drawW * dt
            entries[idx].sampleCount += 1
            entries[idx].totalSeconds += dt
            entries[idx].lastSeen = now
            entries[idx].appName = name
        } else {
            entries.append(AppWattageEntry(
                bundleID: bid,
                appName: name,
                totalWattSeconds: drawW * dt,
                sampleCount: 1,
                totalSeconds: dt,
                lastSeen: now
            ))
        }

        dirtyCount += 1
        if dirtyCount >= 10 {
            pruneAndSort(now: now)
            flush()
        }
    }

    func leaderboard(limit: Int = 6, minMinutes: Double = 5.0) -> [AppWattageEntry] {
        let minSeconds = minMinutes * 60.0
        return entries
            .filter { $0.totalSeconds >= minSeconds }
            .sorted { $0.averageWatts > $1.averageWatts }
            .prefix(limit)
            .map { $0 }
    }

    static func icon(for bundleID: String) -> NSImage? {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
            return nil
        }
        return NSWorkspace.shared.icon(forFile: url.path)
    }

    func resetAll() {
        entries.removeAll()
        lastTickTime = nil
        lastBundleID = nil
        dirtyCount = 0
        if let fileURL {
            try? FileManager.default.removeItem(at: fileURL)
        }
    }

    func flush() {
        guard let fileURL else { return }
        guard dirtyCount > 0 else { return }
        dirtyCount = 0
        pruneAndSort(now: Date())
        if let data = try? encoder.encode(entries) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }

    private func pruneAndSort(now: Date) {
        let cutoff = now.addingTimeInterval(-retentionSeconds)
        entries = entries
            .filter { $0.lastSeen >= cutoff }
            .sorted { $0.totalWattSeconds > $1.totalWattSeconds }
        if entries.count > maxEntries {
            entries = Array(entries.prefix(maxEntries))
        }
    }

    private func load() {
        guard let fileURL, let data = try? Data(contentsOf: fileURL),
              let decoded = try? decoder.decode([AppWattageEntry].self, from: data) else {
            return
        }
        entries = decoded
        pruneAndSort(now: Date())
    }

    private func registerLifecycleObservers() {
        let ws = NSWorkspace.shared.notificationCenter
        sleepObserver = ws.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            self?.isSleeping = true
            self?.lastTickTime = nil
            self?.flush()
        }
        wakeObserver = ws.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.isSleeping = false
            self?.lastTickTime = nil
        }
        quitObserver = NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            self?.flush()
        }
    }
}
