import Foundation

/// Append-only daily battery health log (`health_log.jsonl`), never auto-pruned.
final class HealthLogStore: ObservableObject {
    @Published private(set) var entries: [HealthLogEntry] = []

    private let fileURL: URL
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()
    private let dateFormatter: DateFormatter = {
        let df = DateFormatter()
        df.calendar = Calendar(identifier: .gregorian)
        df.locale = Locale(identifier: "en_US_POSIX")
        df.dateFormat = "yyyy-MM-dd"
        return df
    }()

    init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent("VoltBar", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        self.fileURL = dir.appendingPathComponent("health_log.jsonl")
        load()
    }

    func record(_ snap: BatterySnapshot) {
        guard snap.hasBattery, snap.designCapacitymAh > 0 else { return }
        let today = dateFormatter.string(from: snap.timestamp)
        if entries.last?.date == today { return }

        let entry = HealthLogEntry(
            date: today,
            macosHealthPercent: snap.appleHealthPercent,
            rawHealthPercent: snap.rawHealthPercent,
            fullChargeMah: snap.rawMaxCapacitymAh > 0 ? snap.rawMaxCapacitymAh : snap.nominalCapacitymAh,
            designMah: snap.designCapacitymAh,
            cycleCount: snap.cycleCount
        )
        entries.append(entry)
        appendToDisk(entry)
    }

    /// Projected wear rate (% per 100 cycles) when sufficient delta exists.
    var projectedWearPer100Cycles: Double? {
        guard entries.count >= 2,
              let first = entries.first,
              let last = entries.last else { return nil }
        let cycleDelta = last.cycleCount - first.cycleCount
        guard cycleDelta >= 5,
              let h1 = first.rawHealthPercent ?? first.macosHealthPercent,
              let h2 = last.rawHealthPercent ?? last.macosHealthPercent else { return nil }
        let healthDrop = Double(h1 - h2)
        guard healthDrop >= 0 else { return nil }
        return (healthDrop / Double(cycleDelta)) * 100.0
    }

    /// Merges imported daily health entries by date without losing newer local days.
    @discardableResult
    func mergeEntries(_ incoming: [HealthLogEntry]) -> Int {
        var byDate: [String: HealthLogEntry] = [:]
        for e in incoming {
            byDate[e.date] = e
        }
        // Local entries win on same date so newer/existing data is preserved
        for e in entries {
            byDate[e.date] = e
        }
        entries = byDate.values.sorted { $0.date < $1.date }
        rewriteAll()
        return entries.count
    }

    private func rewriteAll() {
        var combined = Data()
        for entry in entries {
            if let d = try? encoder.encode(entry) {
                combined.append(d)
                combined.append(0x0A)
            }
        }
        try? combined.write(to: fileURL, options: .atomic)
    }

    private func load() {
        guard let raw = try? String(contentsOf: fileURL, encoding: .utf8) else { return }
        var loaded: [HealthLogEntry] = []
        for line in raw.split(separator: "\n") {
            guard let data = line.data(using: .utf8),
                  let entry = try? decoder.decode(HealthLogEntry.self, from: data) else { continue }
            loaded.append(entry)
        }
        loaded.sort { $0.date < $1.date }
        entries = loaded
    }

    private func appendToDisk(_ entry: HealthLogEntry) {
        guard var data = try? encoder.encode(entry) else { return }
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
}
