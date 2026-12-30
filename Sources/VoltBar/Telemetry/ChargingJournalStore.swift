import Foundation

struct ChargingCurvePoint: Codable, Identifiable, Equatable {
    var id: Int { pct }
    var pct: Int
    var watts: Double
    var tempC: Double?
}

struct ChargingJournalEntry: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var startTime: Date
    var endTime: Date
    var startPercent: Int
    var endPercent: Int
    var whAdded: Double
    var peakWatts: Double
    var avgWatts: Double
    var peakTempC: Double?
    var adapterName: String?
    var adapterWatts: Int?
    var curve: [ChargingCurvePoint]? = nil

    var gainedPercent: Int { max(0, endPercent - startPercent) }

    var durationSeconds: TimeInterval { max(0, endTime.timeIntervalSince(startTime)) }

    var formattedDuration: String {
        let mins = max(1, Int((durationSeconds / 60.0).rounded()))
        let h = mins / 60
        let m = mins % 60
        return h > 0 ? "\(h)h \(m)m" : "\(m)m"
    }
}

struct EnergyCostSummary: Equatable {
    var last30DaysKWh: Double
    var allTimeKWh: Double
    var sessionCount30Days: Int
    var sessionCountAllTime: Int

    /// Assumes ~88% wall-to-battery charging efficiency for AC draw estimate.
    static let chargingEfficiency: Double = 0.88

    func cost(for kWh: Double, ratePerKWh: Double) -> Double {
        max(0, kWh * max(0, ratePerKWh))
    }
}

/// Persists completed charging sessions (`>= 2 min`) to `charging_sessions.jsonl` (capped at 200)
/// and derives estimated wall electricity kWh + cost at ~88% AC-to-battery efficiency.
final class ChargingJournalStore: ObservableObject {
    @Published private(set) var entries: [ChargingJournalEntry] = []

    private let fileURL: URL?
    private let maxEntries = 200
    private let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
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
        self.fileURL = dir.appendingPathComponent("charging_sessions.jsonl")
        load()
    }

    init(previewEntries: [ChargingJournalEntry]) {
        self.fileURL = nil
        self.entries = previewEntries
    }

    var costSummary: EnergyCostSummary {
        let cutoff = Date().addingTimeInterval(-30 * 24 * 3600)
        var wh30 = 0.0
        var whAll = 0.0
        var count30 = 0
        for e in entries {
            let wallWh = max(0, e.whAdded) / EnergyCostSummary.chargingEfficiency
            whAll += wallWh
            if e.endTime >= cutoff {
                wh30 += wallWh
                count30 += 1
            }
        }
        return EnergyCostSummary(
            last30DaysKWh: wh30 / 1000.0,
            allTimeKWh: whAll / 1000.0,
            sessionCount30Days: count30,
            sessionCountAllTime: entries.count
        )
    }

    func record(_ entry: ChargingJournalEntry) {
        guard entry.durationSeconds >= 120.0, entry.whAdded >= 0.2 else { return }
        entries.insert(entry, at: 0)
        if entries.count > maxEntries {
            entries = Array(entries.prefix(maxEntries))
            rewrite()
        } else {
            append(entry)
        }
    }

    func clearAll() {
        entries.removeAll()
        if let fileURL {
            try? FileManager.default.removeItem(at: fileURL)
        }
    }

    private func load() {
        guard let fileURL, let raw = try? String(contentsOf: fileURL, encoding: .utf8) else { return }
        var loaded: [ChargingJournalEntry] = []
        for line in raw.split(separator: "\n") {
            guard let data = line.data(using: .utf8),
                  let entry = try? decoder.decode(ChargingJournalEntry.self, from: data) else { continue }
            loaded.append(entry)
        }
        loaded.sort { $0.endTime > $1.endTime }
        entries = Array(loaded.prefix(maxEntries))
    }

    private func append(_ entry: ChargingJournalEntry) {
        guard let fileURL, var data = try? encoder.encode(entry) else { return }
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

    private func rewrite() {
        guard let fileURL else { return }
        var combined = Data()
        for entry in entries.reversed() {
            if let d = try? encoder.encode(entry) {
                combined.append(d)
                combined.append(0x0A)
            }
        }
        try? combined.write(to: fileURL, options: .atomic)
    }
}
