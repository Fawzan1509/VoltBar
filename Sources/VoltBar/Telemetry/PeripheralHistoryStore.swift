import Foundation

struct PeripheralHistoryPoint: Codable, Equatable {
    var deviceID: String
    var name: String
    var percent: Int
    var timestamp: Date
}

/// Logs passive/on-demand peripheral battery readings to `peripheral_history.jsonl` (zero extra BLE scans)
/// and calculates clamped linear "Days Remaining" forecasts once >= 24h of discharge span exists.
final class PeripheralHistoryStore: ObservableObject {
    @Published private(set) var forecasts: [String: Int] = [:]

    private let fileURL: URL?
    private var points: [PeripheralHistoryPoint] = []
    private var lastLoggedByDevice: [String: (pct: Int, ts: Date)] = [:]
    private var alertedLowDays: Set<String> = []
    private let maxAgeSeconds: TimeInterval = 30 * 24 * 3600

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
        self.fileURL = dir.appendingPathComponent("peripheral_history.jsonl")
        load()
        recomputeForecasts()
    }

    init(previewForecasts: [String: Int]) {
        self.fileURL = nil
        self.forecasts = previewForecasts
    }

    func record(devices: [PeripheralDevice], onLowDays: ((PeripheralDevice, Int) -> Void)? = nil) {
        let now = Date()
        var didAppend = false
        for dev in devices {
            guard let pct = dev.batteryPercent, pct >= 0, pct <= 100 else { continue }
            if let last = lastLoggedByDevice[dev.id] {
                let elapsed = now.timeIntervalSince(last.ts)
                if elapsed < 1800 && last.pct == pct { continue }
                if elapsed < 300 { continue }
            }
            let pt = PeripheralHistoryPoint(deviceID: dev.id, name: dev.name, percent: pct, timestamp: now)
            points.append(pt)
            lastLoggedByDevice[dev.id] = (pct, now)
            append(pt)
            didAppend = true

            // Reset low-days alert latch if recharged meaningfully
            if pct >= 40 {
                alertedLowDays.remove(dev.id)
            }
        }
        if didAppend {
            pruneIfNeeded(now: now)
            recomputeForecasts()
            if let onLowDays {
                for dev in devices {
                    if let days = forecasts[dev.id], days <= 1, !alertedLowDays.contains(dev.id) {
                        alertedLowDays.insert(dev.id)
                        onLowDays(dev, days)
                    }
                }
            }
        }
    }

    func daysRemaining(for deviceID: String) -> Int? {
        forecasts[deviceID]
    }

    func forecastText(for deviceID: String) -> String? {
        guard let days = forecasts[deviceID] else { return nil }
        if days == 0 { return "<1 day left" }
        return days == 1 ? "~1 day left" : "~\(days) days left"
    }

    func clearAll() {
        points.removeAll()
        lastLoggedByDevice.removeAll()
        forecasts.removeAll()
        alertedLowDays.removeAll()
        if let fileURL {
            try? FileManager.default.removeItem(at: fileURL)
        }
    }

    private func recomputeForecasts() {
        let grouped = Dictionary(grouping: points, by: \.deviceID)
        var next: [String: Int] = [:]
        for (id, devPoints) in grouped {
            let sorted = devPoints.sorted { $0.timestamp < $1.timestamp }
            guard let latest = sorted.last else { continue }

            // Walk backward to the start of the current uninterrupted discharge segment (ignore recharges > +5%)
            var segment: [PeripheralHistoryPoint] = [latest]
            for i in stride(from: sorted.count - 2, through: 0, by: -1) {
                let candidate = sorted[i]
                let nextNewer = segment.first!
                if nextNewer.percent - candidate.percent > 5 {
                    break
                }
                segment.insert(candidate, at: 0)
            }

            guard let first = segment.first else { continue }
            let spanSeconds = latest.timestamp.timeIntervalSince(first.timestamp)
            guard spanSeconds >= 24 * 3600 else { continue }
            let dropPct = Double(first.percent - latest.percent)
            guard dropPct >= 3.0 else { continue }

            let pctPerDay = dropPct / (spanSeconds / 86400.0)
            guard pctPerDay > 0.2 else { continue }
            let estDays = Int((Double(latest.percent) / pctPerDay).rounded())
            next[id] = max(0, min(180, estDays))
        }
        forecasts = next
    }

    private func pruneIfNeeded(now: Date) {
        let cutoff = now.addingTimeInterval(-maxAgeSeconds)
        if points.count > 1200 || (points.first.map { $0.timestamp < cutoff } ?? false) {
            points = points.filter { $0.timestamp >= cutoff }
            rewrite()
        }
    }

    private func load() {
        guard let fileURL, let raw = try? String(contentsOf: fileURL, encoding: .utf8) else { return }
        let cutoff = Date().addingTimeInterval(-maxAgeSeconds)
        var loaded: [PeripheralHistoryPoint] = []
        for line in raw.split(separator: "\n") {
            guard let data = line.data(using: .utf8),
                  let pt = try? decoder.decode(PeripheralHistoryPoint.self, from: data),
                  pt.timestamp >= cutoff else { continue }
            loaded.append(pt)
            lastLoggedByDevice[pt.deviceID] = (pt.percent, pt.timestamp)
        }
        points = loaded
    }

    private func append(_ pt: PeripheralHistoryPoint) {
        guard let fileURL, var data = try? encoder.encode(pt) else { return }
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
        for pt in points {
            if let d = try? encoder.encode(pt) {
                combined.append(d)
                combined.append(0x0A)
            }
        }
        try? combined.write(to: fileURL, options: .atomic)
    }
}
