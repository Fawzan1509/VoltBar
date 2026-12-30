import Foundation

final class HistoryStore: ObservableObject {
    @Published private(set) var samples: [HistorySample] = []
    @Published private(set) var careScore: BatteryCareScore? = nil

    /// Bounded 24-hour in-memory ring buffer serving History -> 24h & Timeline Strip with zero disk I/O.
    private(set) var recent24h: [HistorySample] = []
    private let ringWindowSeconds: TimeInterval = 24 * 3600
    private let compactionIntervalSeconds: TimeInterval = 24 * 3600
    private let compactionKey = "vb.lastHistoryCompactionDate"
    private var compactionInFlight = false
    private let fileIOQueue = DispatchQueue(label: "local.voltbar.historyio", qos: .utility)

    private let fileURL: URL?
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()
    private var lastSampleDate: Date?
    private var lastPercent: Int?
    private var lastPlugged: Bool?
    private var lastCareScoreDayKey: String?
    private var cachedBaselineW: Double?
    private var cachedBaselineAt: Date = .distantPast
    private var cachedBaselineCount: Int = -1

    // Incremental calibration tracker (avoids re-scanning history on every 3s tick)
    private enum CalibrationStage: Int { case idle = 0, seenFull = 1, seenLow = 2 }
    private var calStage: CalibrationStage = .idle

    init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent("VoltBar", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        self.fileURL = dir.appendingPathComponent("history.jsonl")
        loadInBackground()
    }

    init(previewSamples: [HistorySample], careScore: BatteryCareScore? = nil) {
        self.fileURL = nil
        self.samples = previewSamples
        let cutoff24 = Date().addingTimeInterval(-24 * 3600)
        self.recent24h = previewSamples.filter { $0.timestamp >= cutoff24 }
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
        recent24h.append(sample)
        let ringCutoff = now.addingTimeInterval(-ringWindowSeconds)
        if let firstValid = recent24h.firstIndex(where: { $0.timestamp >= ringCutoff }), firstValid > 0 {
            recent24h.removeFirst(firstValid)
        }
        let cutoff = now.addingTimeInterval(-30 * 86400)
        if samples.count > 25000 {
            samples.removeAll { $0.timestamp < cutoff }
        }
        appendToDisk(sample)
        advanceCalibration(with: sample, settings: settings)
    }

    func filtered(hours: Int) -> [HistorySample] {
        let cutoff = Date().addingTimeInterval(TimeInterval(-hours * 3600))
        if hours <= 24 && !recent24h.isEmpty {
            return recent24h.filter { $0.timestamp >= cutoff }
        }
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

    /// Rolling 7-day median discharge wattage (cached for 60s; excludes plugged-in & sleep gaps > 12 min).
    /// Requires >= 2 hours of historical unplugged data.
    var baselineDischargeW: Double? {
        if samples.count == cachedBaselineCount && Date().timeIntervalSince(cachedBaselineAt) < 60.0 {
            return cachedBaselineW
        }
        let cutoff = Date().addingTimeInterval(-7 * 86400)
        let unplugged = samples.filter { !$0.isPluggedIn && $0.timestamp >= cutoff }
        guard unplugged.count >= 2 else {
            cachedBaselineW = nil
            cachedBaselineAt = Date()
            cachedBaselineCount = samples.count
            return nil
        }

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

        guard awakeSeconds >= 7200, !drawValues.isEmpty else {
            cachedBaselineW = nil
            cachedBaselineAt = Date()
            cachedBaselineCount = samples.count
            return nil
        }
        drawValues.sort()
        let mid = drawValues.count / 2
        let result = drawValues.count % 2 == 0
            ? (drawValues[mid - 1] + drawValues[mid]) / 2.0
            : drawValues[mid]
        cachedBaselineW = result
        cachedBaselineAt = Date()
        cachedBaselineCount = samples.count
        return result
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
        recent24h.removeAll()
        careScore = nil
        lastSampleDate = nil
        lastPercent = nil
        lastPlugged = nil
        lastCareScoreDayKey = nil
        cachedBaselineW = nil
        cachedBaselineCount = -1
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

    private func loadInBackground() {
        guard let fileURL else { return }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let raw = try? String(contentsOf: fileURL, encoding: .utf8) else { return }
            let cutoff = Date().addingTimeInterval(-30 * 86400)
            let bgDecoder = JSONDecoder()
            var loaded: [HistorySample] = []
            loaded.reserveCapacity(1024)
            for line in raw.split(separator: "\n") {
                guard let data = line.data(using: .utf8),
                      let item = try? bgDecoder.decode(HistorySample.self, from: data),
                      item.timestamp >= cutoff else { continue }
                loaded.append(item)
            }
            loaded.sort { $0.timestamp < $1.timestamp }

            var stage: CalibrationStage = .idle
            var latestCal: Date? = nil
            for s in loaded {
                switch stage {
                case .idle: if s.percent >= 98 { stage = .seenFull }
                case .seenFull: if s.percent <= 15 { stage = .seenLow }
                case .seenLow:
                    if s.percent >= 98 {
                        stage = .seenFull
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

            DispatchQueue.main.async {
                guard let self else { return }
                self.samples = loaded
                let cutoff24 = Date().addingTimeInterval(-self.ringWindowSeconds)
                self.recent24h = loaded.filter { $0.timestamp >= cutoff24 }
                self.calStage = stage
                if let last = loaded.last {
                    self.lastSampleDate = last.timestamp
                    self.lastPercent = last.percent
                    self.lastPlugged = last.isPluggedIn
                }
                self.compactHistoryIfNeeded(isPluggedIn: loaded.last?.isPluggedIn ?? false)
            }
        }
    }

    /// Runs at most once every 24h in background utility priority (prefers AC).
    /// Preserves full resolution for the last 7 days; compacts older samples into 15-minute avg/min/max buckets
    /// and atomically swaps via `replaceItemAt` after validating the written temp file.
    func compactHistoryIfNeeded(isPluggedIn: Bool) {
        guard let fileURL, !compactionInFlight else { return }
        let lastRun = UserDefaults.standard.double(forKey: compactionKey)
        let nowTs = Date().timeIntervalSince1970
        if lastRun > 0 && (nowTs - lastRun) < compactionIntervalSeconds {
            return
        }
        // If we've never run before, allow running on launch; afterwards prefer AC if available.
        if lastRun > 0 && !isPluggedIn && (nowTs - lastRun) < (compactionIntervalSeconds * 2) {
            return
        }

        compactionInFlight = true
        Task.detached(priority: .utility) { [weak self] in
            let didCompact = Self.performAtomicCompaction(fileURL: fileURL)
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.compactionInFlight = false
                if didCompact {
                    UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: self.compactionKey)
                }
            }
        }
    }

    /// Pure compaction helper (also suitable for verification tests):
    /// keeps rows >= `recentCutoff` verbatim, buckets older rows into 15-minute avg/min/max samples.
    static func compactSamples(_ input: [HistorySample], now: Date = Date()) -> [HistorySample] {
        let sevenDayCutoff = now.addingTimeInterval(-7 * 86400)
        var oldRows: [HistorySample] = []
        var recentRows: [HistorySample] = []
        oldRows.reserveCapacity(input.count / 2)
        recentRows.reserveCapacity(input.count / 2)

        for s in input {
            if s.timestamp >= sevenDayCutoff {
                recentRows.append(s)
            } else {
                oldRows.append(s)
            }
        }

        guard !oldRows.isEmpty else {
            return input.sorted { $0.timestamp < $1.timestamp }
        }

        let bucketSeconds: TimeInterval = 15 * 60
        var buckets: [Int64: [HistorySample]] = [:]
        for s in oldRows {
            let key = Int64(floor(s.timestamp.timeIntervalSince1970 / bucketSeconds))
            buckets[key, default: []].append(s)
        }

        var compactedOld: [HistorySample] = []
        compactedOld.reserveCapacity(buckets.count)
        for key in buckets.keys.sorted() {
            guard let group = buckets[key], !group.isEmpty else { continue }
            if group.count == 1, let single = group.first {
                compactedOld.append(single)
                continue
            }
            let sorted = group.sorted { $0.timestamp < $1.timestamp }
            let last = sorted.last!
            let totalWeight = sorted.reduce(0) { $0 + max(1, $1.bucketSamples ?? 1) }

            let pctMin = sorted.map { $0.minPercent ?? $0.percent }.min() ?? last.percent
            let pctMax = sorted.map { $0.maxPercent ?? $0.percent }.max() ?? last.percent
            let pctAvg = Int((sorted.reduce(0.0) { $0 + Double($1.percent) * Double(max(1, $1.bucketSamples ?? 1)) } / Double(totalWeight)).rounded())

            let wMin = sorted.map { $0.minPowerW ?? $0.powerW }.min() ?? last.powerW
            let wMax = sorted.map { $0.maxPowerW ?? $0.powerW }.max() ?? last.powerW
            let wAvg = sorted.reduce(0.0) { $0 + $1.powerW * Double(max(1, $1.bucketSamples ?? 1)) } / Double(totalWeight)

            let temps = sorted.compactMap { s -> (Double, Double, Double, Int)? in
                guard let t = s.temperatureC else { return nil }
                return (t, s.minTempC ?? t, s.maxTempC ?? t, max(1, s.bucketSamples ?? 1))
            }
            let tWeight = temps.reduce(0) { $0 + $1.3 }
            let tAvg = tWeight > 0 ? temps.reduce(0.0) { $0 + $1.0 * Double($1.3) } / Double(tWeight) : nil
            let tMin = temps.map(\.1).min()
            let tMax = temps.map(\.2).max()

            let bucketDate = Date(timeIntervalSince1970: (Double(key) + 0.5) * bucketSeconds)
            compactedOld.append(HistorySample(
                id: last.id,
                timestamp: bucketDate,
                percent: pctAvg,
                isPluggedIn: last.isPluggedIn,
                isCharging: sorted.contains(where: \.isCharging),
                powerW: (wAvg * 100.0).rounded() / 100.0,
                temperatureC: tAvg.map { ($0 * 10.0).rounded() / 10.0 },
                healthPercent: last.healthPercent,
                minPercent: pctMin,
                maxPercent: pctMax,
                minPowerW: (wMin * 100.0).rounded() / 100.0,
                maxPowerW: (wMax * 100.0).rounded() / 100.0,
                minTempC: tMin.map { ($0 * 10.0).rounded() / 10.0 },
                maxTempC: tMax.map { ($0 * 10.0).rounded() / 10.0 },
                bucketSamples: totalWeight
            ))
        }

        recentRows.sort { $0.timestamp < $1.timestamp }
        return compactedOld + recentRows
    }

    private static func performAtomicCompaction(fileURL: URL) -> Bool {
        let fm = FileManager.default
        guard fm.fileExists(atPath: fileURL.path),
              let raw = try? String(contentsOf: fileURL, encoding: .utf8) else {
            return true // Nothing to compact yet
        }

        let decoder = JSONDecoder()
        let encoder = JSONEncoder()
        var parsed: [HistorySample] = []
        for line in raw.split(separator: "\n") {
            guard let data = line.data(using: .utf8),
                  let item = try? decoder.decode(HistorySample.self, from: data) else { continue }
            parsed.append(item)
        }
        guard !parsed.isEmpty else { return true }

        let compacted = compactSamples(parsed)
        guard compacted.count < parsed.count else {
            // Already compact (or all samples within 7 days) — skip rewrite.
            return true
        }

        var outData = Data()
        outData.reserveCapacity(compacted.count * 120)
        for item in compacted {
            guard var line = try? encoder.encode(item) else { return false }
            line.append(0x0A)
            outData.append(line)
        }

        let tmpURL = fileURL.deletingLastPathComponent().appendingPathComponent("history.jsonl.tmp")
        do {
            try outData.write(to: tmpURL, options: .atomic)
            // Validate temp file before atomic swap.
            let verifyStr = try String(contentsOf: tmpURL, encoding: .utf8)
            var verifiedCount = 0
            for line in verifyStr.split(separator: "\n") {
                guard let d = line.data(using: .utf8),
                      (try? decoder.decode(HistorySample.self, from: d)) != nil else {
                    try? fm.removeItem(at: tmpURL)
                    return false
                }
                verifiedCount += 1
            }
            guard verifiedCount == compacted.count, verifiedCount > 0 else {
                try? fm.removeItem(at: tmpURL)
                return false
            }
            _ = try fm.replaceItemAt(fileURL, withItemAt: tmpURL, backupItemName: nil, options: .usingNewMetadataOnly)
            return true
        } catch {
            try? fm.removeItem(at: tmpURL)
            return false
        }
    }

    private func appendToDisk(_ sample: HistorySample) {
        guard let fileURL, var data = try? encoder.encode(sample) else { return }
        data.append(0x0A)
        fileIOQueue.async {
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
}
