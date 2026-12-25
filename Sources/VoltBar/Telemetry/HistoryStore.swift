import Foundation

final class HistoryStore: ObservableObject {
    @Published private(set) var samples: [HistorySample] = []

    private let fileURL: URL
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()
    private var lastSampleDate: Date?
    private var lastPercent: Int?
    private var lastPlugged: Bool?

    init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent("VoltBar", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        self.fileURL = dir.appendingPathComponent("history.jsonl")
        load()
    }

    func record(_ snap: BatterySnapshot) {
        guard snap.hasBattery else { return }
        let now = snap.timestamp
        let pluggedChanged = lastPlugged != nil && lastPlugged != snap.isPluggedIn
        let elapsed = lastSampleDate.map { now.timeIntervalSince($0) } ?? .infinity
        let pctDelta = abs((lastPercent ?? snap.percent) - snap.percent)

        let shouldRecord = lastSampleDate == nil
            || pluggedChanged
            || elapsed >= 300
            || (elapsed >= 60 && pctDelta >= 2)

        guard shouldRecord else { return }

        let sample = HistorySample(
            timestamp: now,
            percent: snap.percent,
            isPluggedIn: snap.isPluggedIn,
            isCharging: snap.isCharging,
            powerW: snap.smcSystemPowerW ?? abs(snap.batteryPowerW),
            temperatureC: snap.effectiveTemperatureC,
            healthPercent: snap.headlineHealthPercent
        )

        lastSampleDate = now
        lastPercent = snap.percent
        lastPlugged = snap.isPluggedIn

        samples.append(sample)
        // Retain last 14 days in memory
        let cutoff = now.addingTimeInterval(-14 * 86400)
        if samples.count > 4500 {
            samples.removeAll { $0.timestamp < cutoff }
        }
        appendToDisk(sample)
    }

    func filtered(hours: Int) -> [HistorySample] {
        let cutoff = Date().addingTimeInterval(TimeInterval(-hours * 3600))
        return samples.filter { $0.timestamp >= cutoff }
    }

    func exportCSV() -> String {
        var lines = ["timestamp,percent,plugged_in,charging,power_w,temp_c,health_percent"]
        let iso = ISO8601DateFormatter()
        for s in samples {
            let temp = s.temperatureC.map { String(format: "%.1f", $0) } ?? ""
            let health = s.healthPercent.map(String.init) ?? ""
            lines.append("\(iso.string(from: s.timestamp)),\(s.percent),\(s.isPluggedIn),\(s.isCharging),\(String(format: "%.2f", s.powerW)),\(temp),\(health)")
        }
        return lines.joined(separator: "\n")
    }

    private func load() {
        guard let raw = try? String(contentsOf: fileURL, encoding: .utf8) else { return }
        let cutoff = Date().addingTimeInterval(-14 * 86400)
        var loaded: [HistorySample] = []
        for line in raw.split(separator: "\n") {
            guard let data = line.data(using: .utf8),
                  let item = try? decoder.decode(HistorySample.self, from: data),
                  item.timestamp >= cutoff else { continue }
            loaded.append(item)
        }
        loaded.sort { $0.timestamp < $1.timestamp }
        samples = loaded
        if let last = loaded.last {
            lastSampleDate = last.timestamp
            lastPercent = last.percent
            lastPlugged = last.isPluggedIn
        }
    }

    private func appendToDisk(_ sample: HistorySample) {
        guard var data = try? encoder.encode(sample) else { return }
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
