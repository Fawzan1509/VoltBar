import Foundation

final class HistoryStore: ObservableObject {
    @Published private(set) var samples: [HistorySample] = []
    @Published private(set) var careScore: BatteryCareScore? = nil

    private let fileURL: URL?
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()
    private var lastSampleDate: Date?
    private var lastPercent: Int?
    private var lastPlugged: Bool?
    private var lastCareScoreDayKey: String?

    // Incremental calibration tracker (avoids re-scanning history on every 3s tick)
    private enum CalibrationStage: Int { case idle = 0, seenFull = 1, seenLow = 2 }
    private var calStage: CalibrationStage = .idle

    init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent("VoltBar", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        self.fileURL = dir.appendingPathComponent("history.jsonl")
        load()
    }

    init(previewSamples: [HistorySample], careScore: BatteryCareScore? = nil) {
        self.fileURL = nil
        self.samples = previewSamples
        self.careScore = careScore
        self.lastCareScoreDayKey = "preview"
    }

    /// Computes and caches the 7-day Battery Care Score at most once per calendar day (lazily on Power tab open).
    func computeCareScoreIfNeeded() {
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd"
        let dayKey = df.string(from: Date())
        if lastCareScoreDayKey == dayKey { return }
        lastCareScoreDayKey = dayKey

        let cutoff = Date().addingTimeInterval(-7 * 86400)
        let recent = samples.filter { $0.timestamp >= cutoff }
        guard let first = recent.first,
              let last = recent.last,
              last.timestamp.timeIntervalSince(first.timestamp) >= 86400 else {
            careScore = nil
            return
        }

        var heatMinutes = 0.0
        var floatHours = 0.0
        var deepDrops = 0
        var inDeepDrop = first.percent < 15
        if inDeepDrop { deepDrops = 1 }

        for i in 1..<recent.count {
            let prev = recent[i - 1]
            let cur = recent[i]
            let dt = cur.timestamp.timeIntervalSince(prev.timestamp)
            // Ignore sleep gaps > 20 min
            if dt > 0 && dt <= 1200 {
                if (prev.temperatureC ?? 0) >= 38.0 {
                    heatMinutes += dt / 60.0
                }
                if prev.isPluggedIn && prev.percent >= 99 {
                    floatHours += dt / 3600.0
                }
            }
            if cur.percent < 15 && !inDeepDrop {
                deepDrops += 1
                inDeepDrop = true
            } else if cur.percent >= 20 {
                inDeepDrop = false
            }
        }

        let heatPenalty = min(35.0, heatMinutes / 10.0)
        let dropPenalty = min(40.0, Double(deepDrops * 8))
        let floatPenalty = min(25.0, floatHours * 0.5)
        let finalScore = max(0, min(100, Int((100.0 - heatPenalty - dropPenalty - floatPenalty).rounded())))

        careScore = BatteryCareScore(
            score: finalScore,
            heatMinutes: Int(heatMinutes.rounded()),
            deepDrops: deepDrops,
            floatHours: floatHours,
            computedAt: Date()
        )
    }

    func record(_ snap: BatterySnapshot, settings: AppSettings? = nil) {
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
            powerW: snap.batteryPowerW,
            temperatureC: snap.effectiveTemperatureC,
            healthPercent: snap.headlineHealthPercent
        )

        lastSampleDate = now
        lastPercent = snap.percent
        lastPlugged = snap.isPluggedIn

        samples.append(sample)
        let cutoff = now.addingTimeInterval(-14 * 86400)
        if samples.count > 4500 {
            samples.removeAll { $0.timestamp < cutoff }
        }
        appendToDisk(sample)
        advanceCalibration(with: sample, settings: settings)
    }

    func filtered(hours: Int) -> [HistorySample] {
        let cutoff = Date().addingTimeInterval(TimeInterval(-hours * 3600))
        return samples.filter { $0.timestamp >= cutoff }
    }

    /// 6 wattage magnitudes covering the last 15 minutes for the menu bar `sparkline` icon.
    func recentSparklineWatts(currentW: Double) -> [Double] {
        let now = Date()
        let windowStart = now.addingTimeInterval(-15 * 60)
        let recent = samples.filter { $0.timestamp >= windowStart }
        var buckets = [Double](repeating: 0, count: 6)
        var counts = [Int](repeating: 0, count: 6)
        for s in recent {
            let frac = max(0, min(0.999, s.timestamp.timeIntervalSince(windowStart) / (15 * 60)))
            let idx = Int(frac * 6)
            buckets[idx] += abs(s.powerW)
            counts[idx] += 1
        }
        var result = (0..<6).map { i in
            counts[i] > 0 ? buckets[i] / Double(counts[i]) : 0.0
        }
        result[5] = abs(currentW)
        // Backfill leading empty buckets from nearest known value so the sparkline looks balanced
        if let firstNonZero = result.first(where: { $0 > 0 }) {
            for i in 0..<5 where result[i] == 0 {
                result[i] = firstNonZero
            }
        }
        return result
    }

    /// Rolling 7-day median discharge wattage (excludes plugged-in & sleep gaps > 12 min).
    /// Requires >= 2 hours of historical unplugged data.
    var baselineDischargeW: Double? {
        let cutoff = Date().addingTimeInterval(-7 * 86400)
        let unplugged = samples.filter { !$0.isPluggedIn && $0.timestamp >= cutoff }
        guard unplugged.count >= 2 else { return nil }

        var awakeSeconds: TimeInterval = 0
        var drawValues: [Double] = []
        let maxGap: TimeInterval = 720 // 12 min sleep-gap cutoff

        for i in 1..<unplugged.count {
            let prev = unplugged[i - 1]
            let cur = unplugged[i]
            let dt = cur.timestamp.timeIntervalSince(prev.timestamp)
            guard dt > 0, dt <= maxGap else { continue }
            awakeSeconds += dt
            let mag = abs(cur.powerW)
            if mag >= 0.5 && mag <= 200.0 {
                drawValues.append(mag)
            }
        }

        guard awakeSeconds >= 7200, !drawValues.isEmpty else { return nil }
        drawValues.sort()
        let mid = drawValues.count / 2
        if drawValues.count % 2 == 0 {
            return (drawValues[mid - 1] + drawValues[mid]) / 2.0
        }
        return drawValues[mid]
    }

    /// Average discharge wattage over the last 15 minutes while unplugged.
    func recent15mDischargeW(livePowerW: Double) -> Double? {
        let cutoff = Date().addingTimeInterval(-15 * 60)
        let vals = samples
            .filter { !$0.isPluggedIn && $0.timestamp >= cutoff }
            .map { abs($0.powerW) }
            .filter { $0 >= 0.2 && $0 <= 200.0 }
        var combined = vals
        if livePowerW < -0.15 {
            combined.append(abs(livePowerW))
        }
        guard !combined.isEmpty else { return nil }
        return combined.reduce(0, +) / Double(combined.count)
    }

    func drainInsight(isPluggedIn: Bool, livePowerW: Double) -> DrainInsight? {
        guard !isPluggedIn,
              let base = baselineDischargeW, base >= 1.0,
              let recent = recent15mDischargeW(livePowerW: livePowerW) else {
            return nil
        }
        let ratio = recent / base
        if ratio >= 1.3 {
            let text = String(format: "Draining %.1f× faster than your usual %.1fW average", ratio, base)
            return DrainInsight(text: text, tone: .high, baselineW: base, recent15mW: recent)
        }
        if ratio <= 0.85 {
            let pctLess = Int(((1.0 - ratio) * 100.0).rounded())
            let text = String(format: "Using %d%% less power than your usual %.1fW average", pctLess, base)
            return DrainInsight(text: text, tone: .efficient, baselineW: base, recent15mW: recent)
        }
        let text = String(format: "Tracking near your usual %.1fW average", base)
        return DrainInsight(text: text, tone: .normal, baselineW: base, recent15mW: recent)
    }

    /// Returns samples & summary for the current (or most recent completed) unplugged session.
    func sinceLastUnplug(isCurrentlyPluggedIn: Bool, sleepSessions: [SleepSession]) -> UnpluggedSessionSummary? {
        guard !samples.isEmpty else { return nil }

        var unplugIdx: Int?
        var endIdx: Int = samples.count - 1

        if isCurrentlyPluggedIn {
            // Find the last unplugged sample, then walk back to its `true -> false` transition
            guard let lastUnplugged = samples.lastIndex(where: { !$0.isPluggedIn }) else { return nil }
            endIdx = lastUnplugged
            var i = lastUnplugged
            while i > 0 && !samples[i - 1].isPluggedIn {
                i -= 1
            }
            unplugIdx = i
        } else {
            var i = samples.count - 1
            while i > 0 && !samples[i - 1].isPluggedIn {
                i -= 1
            }
            unplugIdx = i
        }

        guard let startIdx = unplugIdx, endIdx >= startIdx else { return nil }
        let slice = Array(samples[startIdx...endIdx])
        guard let first = slice.first, let last = slice.last else { return nil }

        let maxGap: TimeInterval = 720 // 12 min
        var activeSeconds: TimeInterval = 0
        var sleepSeconds: TimeInterval = 0
        var energyWh: Double = 0
        var weightedWattSum: Double = 0

        for i in 1..<slice.count {
            let prev = slice[i - 1]
            let cur = slice[i]
            let dt = cur.timestamp.timeIntervalSince(prev.timestamp)
            guard dt > 0 else { continue }

            let overlapsSleep = sleepSessions.contains { s in
                s.sleepStart < cur.timestamp && s.wakeTime > prev.timestamp
            }
            if dt > maxGap || overlapsSleep {
                sleepSeconds += dt
            } else {
                activeSeconds += dt
                let w = abs(prev.powerW)
                if w > 0.1 && w <= 200.0 {
                    energyWh += w * (dt / 3600.0)
                    weightedWattSum += w * dt
                }
            }
        }

        let avgW = activeSeconds > 0 ? (weightedWattSum / activeSeconds) : (slice.map { abs($0.powerW) }.reduce(0, +) / Double(slice.count))

        return UnpluggedSessionSummary(
            samples: slice,
            startDate: first.timestamp,
            endDate: isCurrentlyPluggedIn ? last.timestamp : max(last.timestamp, Date()),
            isCompleted: isCurrentlyPluggedIn,
            activeSeconds: activeSeconds,
            sleepSeconds: sleepSeconds,
            energyWh: energyWh,
            averageWatts: avgW
        )
    }

    func clearAll() {
        samples.removeAll()
        careScore = nil
        lastSampleDate = nil
        lastPercent = nil
        lastPlugged = nil
        lastCareScoreDayKey = nil
        calStage = .idle
        if let fileURL {
            try? FileManager.default.removeItem(at: fileURL)
        }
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

    private func advanceCalibration(with sample: HistorySample, settings: AppSettings?) {
        switch calStage {
        case .idle:
            if sample.percent >= 98 { calStage = .seenFull }
        case .seenFull:
            if sample.percent <= 15 { calStage = .seenLow }
        case .seenLow:
            if sample.percent >= 98 {
                calStage = .seenFull
                let ts = sample.timestamp.timeIntervalSince1970
                UserDefaults.standard.set(ts, forKey: "vb.lastCalibrationTimestamp")
                if let settings {
                    DispatchQueue.main.async {
                        settings.lastCalibrationTimestamp = ts
                    }
                }
            }
        }
    }

    private func load() {
        guard let fileURL, let raw = try? String(contentsOf: fileURL, encoding: .utf8) else { return }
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
        // One-time scan on launch to detect most recent calibration cycle
        var latestCal: Date? = nil
        for s in loaded {
            switch calStage {
            case .idle: if s.percent >= 98 { calStage = .seenFull }
            case .seenFull: if s.percent <= 15 { calStage = .seenLow }
            case .seenLow:
                if s.percent >= 98 {
                    calStage = .seenFull
                    latestCal = s.timestamp
                }
            }
        }
        if let latestCal {
            let existing = UserDefaults.standard.double(forKey: "vb.lastCalibrationTimestamp")
            if latestCal.timeIntervalSince1970 > existing {
                UserDefaults.standard.set(latestCal.timeIntervalSince1970, forKey: "vb.lastCalibrationTimestamp")
            }
        }
    }

    private func appendToDisk(_ sample: HistorySample) {
        guard let fileURL, var data = try? encoder.encode(sample) else { return }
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
