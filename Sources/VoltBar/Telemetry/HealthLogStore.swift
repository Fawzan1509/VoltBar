import Foundation

/// Append-only daily battery health log (`health_log.jsonl`), never auto-pruned.
final class HealthLogStore: ObservableObject {
    @Published private(set) var entries: [HealthLogEntry] = []

    private let fileURL: URL?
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

    init(previewEntries: [HealthLogEntry]) {
        self.fileURL = nil
        self.entries = previewEntries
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

    /// Least-squares linear regression forecast to Apple's 80% service threshold (requires >= 30 days).
    var serviceHorizonForecast: ServiceHorizonForecast {
        guard entries.count >= 30,
              let first = entries.first,
              let last = entries.last,
              let d0 = dateFormatter.date(from: first.date),
              let dLast = dateFormatter.date(from: last.date),
              dLast.timeIntervalSince(d0) >= 29.0 * 86400.0 else {
            return ServiceHorizonForecast(status: .insufficientData, slopePerMonth: nil)
        }

        var xs: [Double] = []
        var ys: [Double] = []
        for entry in entries {
            guard let h = entry.displayHealth,
                  let d = dateFormatter.date(from: entry.date) else { continue }
            xs.append(d.timeIntervalSince(d0) / 86400.0)
            ys.append(Double(h))
        }
        guard xs.count >= 25 else {
            return ServiceHorizonForecast(status: .insufficientData, slopePerMonth: nil)
        }

        let n = Double(xs.count)
        let meanX = xs.reduce(0, +) / n
        let meanY = ys.reduce(0, +) / n
        var num = 0.0
        var den = 0.0
        for i in 0..<xs.count {
            let dx = xs[i] - meanX
            num += dx * (ys[i] - meanY)
            den += dx * dx
        }
        guard den > 0.0001 else {
            return ServiceHorizonForecast(status: .stable, slopePerMonth: 0)
        }

        let slopePerDay = num / den
        let slopePerMonth = slopePerDay * 30.4375
        let currentHealth = ys.last ?? meanY

        // Positive or near-flat slopes clamp cleanly to Stable
        guard slopePerDay < -0.005 else {
            return ServiceHorizonForecast(status: .stable, slopePerMonth: slopePerMonth)
        }
        if currentHealth <= 80.0 {
            return ServiceHorizonForecast(status: .projected(date: Date(), remainingMonths: 0, remainingCycles: 0), slopePerMonth: slopePerMonth)
        }

        let daysTo80 = (currentHealth - 80.0) / abs(slopePerDay)
        // Guard against absurd >10-year projections
        guard daysTo80.isFinite, daysTo80 <= 3650 else {
            return ServiceHorizonForecast(status: .stable, slopePerMonth: slopePerMonth)
        }

        let targetDate = Date().addingTimeInterval(daysTo80 * 86400.0)
        let remMonths = max(1, Int((daysTo80 / 30.4375).rounded()))

        var remCycles: Int? = nil
        let cycleDelta = last.cycleCount - first.cycleCount
        let totalDays = max(1.0, dLast.timeIntervalSince(d0) / 86400.0)
        if cycleDelta >= 5 {
            let cyclesPerDay = Double(cycleDelta) / totalDays
            if cyclesPerDay > 0.01 {
                remCycles = max(0, Int((daysTo80 * cyclesPerDay).rounded()))
            }
        }

        return ServiceHorizonForecast(
            status: .projected(date: targetDate, remainingMonths: remMonths, remainingCycles: remCycles),
            slopePerMonth: slopePerMonth
        )
    }

    private func rewriteAll() {
        guard let fileURL else { return }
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
        guard let fileURL, let raw = try? String(contentsOf: fileURL, encoding: .utf8) else { return }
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
}
