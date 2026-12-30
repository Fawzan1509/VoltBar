import Foundation
import SwiftUI
import VoltBarCore

struct CachedPluggedSpan: Identifiable, Equatable {
    var id: TimeInterval { start.timeIntervalSince1970 }
    var start: Date
    var end: Date
}

struct CachedPowerPoint: Identifiable, Equatable {
    var id: String { "\(segmentID)-\(index)" }
    var index: Int
    var segmentID: Int
    var timestamp: Date
    var value: Double
    var state: BatterySampleState
}

struct CachedPowerSegment: Identifiable, Equatable {
    var id: Int
    var state: BatterySampleState
    var points: [CachedPowerPoint]
}

struct HistoryChartPoint: Identifiable, Equatable {
    var id: Int { index }
    var index: Int
    var timestamp: Date
    var percent: Int
    var powerW: Double
    var temperatureC: Double?
    var isPluggedIn: Bool
    var isCharging: Bool
    var state: BatterySampleState
}

struct Timeline24hSegment: Identifiable, Equatable {
    var id: Int
    var startFraction: Double
    var endFraction: Double
    var startDate: Date
    var endDate: Date
    var kind: Int // 0=battery, 1=charging, 2=hold, 3=sleep
    var percent: Int
}

struct CachedPowerSourceSplit: Equatable {
    var batterySeconds: TimeInterval
    var acSeconds: TimeInterval

    var totalSeconds: TimeInterval { batterySeconds + acSeconds }
    var batteryFraction: CGFloat {
        totalSeconds > 0 ? CGFloat(batterySeconds / totalSeconds) : 0
    }

    static func format(_ seconds: TimeInterval) -> String {
        let mins = Int((seconds / 60.0).rounded())
        let h = mins / 60
        let m = mins % 60
        if h > 0 && m > 0 { return "\(h)h \(m)m" }
        if h > 0 { return "\(h)h" }
        return "\(m)m"
    }
}

struct HistoryMetricSummary: Equatable {
    var minLabel: String
    var minValue: String
    var maxLabel: String
    var maxValue: String
    var avgLabel: String
    var avgValue: String
}

/// Precomputed immutable snapshot for one History range window.
/// `chartPoints` is strictly LTTB-downsampled (`<= 180` points); summaries and CSV always use full raw data.
struct HistoryWindowSnapshot: Equatable {
    var rangeHours: Int
    var builtAt: Date
    var rawCount: Int
    var rawSamples: [HistorySample]
    var chartPoints: [HistoryChartPoint]
    var powerSegments: [CachedPowerSegment]
    var pluggedSpans: [CachedPluggedSpan]
    var timeline24hSegments: [Timeline24hSegment]
    var sourceSplit: CachedPowerSourceSplit
    var unplugSummary: UnpluggedSessionSummary?
    var chargeDomain: ClosedRange<Double>
    var powerDomain: ClosedRange<Double>
    var tempDomainC: ClosedRange<Double>
    var chargeSummary: HistoryMetricSummary?
    var powerSummary: HistoryMetricSummary?
    var tempSummaryC: (min: Double, max: Double, avg: Double)?

    static let empty = HistoryWindowSnapshot(
        rangeHours: 24,
        builtAt: .distantPast,
        rawCount: 0,
        rawSamples: [],
        chartPoints: [],
        powerSegments: [],
        pluggedSpans: [],
        timeline24hSegments: [],
        sourceSplit: CachedPowerSourceSplit(batterySeconds: 0, acSeconds: 0),
        unplugSummary: nil,
        chargeDomain: 0...100,
        powerDomain: -5...5,
        tempDomainC: 20...45,
        chargeSummary: nil,
        powerSummary: nil,
        tempSummaryC: nil
    )

    static func == (lhs: HistoryWindowSnapshot, rhs: HistoryWindowSnapshot) -> Bool {
        lhs.rangeHours == rhs.rangeHours &&
        lhs.rawCount == rhs.rawCount &&
        lhs.chartPoints.count == rhs.chartPoints.count &&
        lhs.chartPoints.last?.timestamp == rhs.chartPoints.last?.timestamp &&
        lhs.sourceSplit == rhs.sourceSplit &&
        lhs.powerSegments.count == rhs.powerSegments.count
    }

    /// O(log n) binary search for the nearest downsampled chart point.
    func nearestPoint(to targetDate: Date) -> HistoryChartPoint? {
        guard !chartPoints.isEmpty else { return nil }
        let target = targetDate.timeIntervalSince1970
        var lo = 0
        var hi = chartPoints.count - 1
        while lo < hi {
            let mid = (lo + hi) / 2
            if chartPoints[mid].timestamp.timeIntervalSince1970 < target {
                lo = mid + 1
            } else {
                hi = mid
            }
        }
        if lo == 0 { return chartPoints[0] }
        let prev = chartPoints[lo - 1]
        let cur = chartPoints[lo]
        return abs(prev.timestamp.timeIntervalSince1970 - target) <= abs(cur.timestamp.timeIntervalSince1970 - target) ? prev : cur
    }
}

/// Pure background computation + LRU-style cache for History windows.
/// Never touches `@MainActor`; cancels cleanly when users switch ranges rapidly.
final class HistoryWindowCache: ObservableObject {
    @Published private(set) var snapshot: HistoryWindowSnapshot = .empty
    @Published private(set) var isLoading: Bool = false

    private struct CacheKey: Hashable {
        var rangeHours: Int
        var rawCount: Int
        var lastTimestampSec: Int
        var pluggedNow: Bool
    }

    private var cache: [CacheKey: HistoryWindowSnapshot] = [:]
    private var activeTask: Task<Void, Never>?
    private var lastBuildByRange: [Int: Date] = [:]
    private let maxCachedEntries = 8

    init() {}

    init(previewSnapshot: HistoryWindowSnapshot) {
        self.snapshot = previewSnapshot
    }

    func request(
        rangeHours: Int,
        allSamples: [HistorySample],
        sleepSessions: [SleepSession],
        isCurrentlyPluggedIn: Bool,
        force: Bool = false
    ) {
        let lastSec = Int(allSamples.last?.timestamp.timeIntervalSince1970 ?? 0)
        let key = CacheKey(
            rangeHours: rangeHours,
            rawCount: allSamples.count,
            lastTimestampSec: lastSec,
            pluggedNow: rangeHours == -1 ? isCurrentlyPluggedIn : false
        )

        // Instant 0 ms cache hit
        if !force, let hit = cache[key] {
            if snapshot != hit {
                snapshot = hit
            }
            return
        }

        // Throttle 7d / 30d rebuilds to at most once every 60 seconds unless forced or switching range
        if !force && snapshot.rangeHours == rangeHours && rangeHours >= 24 * 7,
           let lastBuilt = lastBuildByRange[rangeHours],
           Date().timeIntervalSince(lastBuilt) < 60.0 {
            return
        }

        activeTask?.cancel()
        if snapshot.rawCount == 0 && allSamples.count > 200 {
            isLoading = true
        }

        activeTask = Task { @MainActor [weak self] in
            let built = await Task.detached(priority: .userInitiated) {
                HistoryWindowBuilder.build(
                    rangeHours: rangeHours,
                    allSamples: allSamples,
                    sleepSessions: sleepSessions,
                    isCurrentlyPluggedIn: isCurrentlyPluggedIn
                )
            }.value
            guard let self, !Task.isCancelled else { return }
            if self.cache.count >= self.maxCachedEntries {
                self.cache.removeAll(keepingCapacity: true)
            }
            self.cache[key] = built
            self.lastBuildByRange[rangeHours] = built.builtAt
            self.snapshot = built
            self.isLoading = false
        }
    }

    func invalidate() {
        activeTask?.cancel()
        cache.removeAll()
        lastBuildByRange.removeAll()
        snapshot = .empty
    }
}

enum HistoryWindowBuilder {
    static let maxChartPoints = 180

    static func signedPowerW(for s: HistorySample) -> Double {
        let w = s.powerW
        if abs(w) < 0.15 { return 0.0 }
        if !s.isPluggedIn && w > 0 { return -w }
        return w
    }

    static func formatSignedWatts(_ w: Double) -> String {
        if abs(w) < 0.15 { return "0.0W" }
        return w > 0 ? String(format: "+%.1fW", w) : String(format: "−%.1fW", abs(w))
    }

    static func build(
        rangeHours: Int,
        allSamples: [HistorySample],
        sleepSessions: [SleepSession],
        isCurrentlyPluggedIn: Bool
    ) -> HistoryWindowSnapshot {
        let now = Date()
        var unplugSummary: UnpluggedSessionSummary? = nil
        let slice: [HistorySample]

        if rangeHours == -1 {
            unplugSummary = computeSinceLastUnplug(samples: allSamples, isCurrentlyPluggedIn: isCurrentlyPluggedIn, sleepSessions: sleepSessions, now: now)
            slice = unplugSummary?.samples ?? []
        } else {
            let cutoff = now.addingTimeInterval(TimeInterval(-rangeHours * 3600))
            // Binary search start index since `allSamples` is sorted by timestamp
            var lo = 0
            var hi = allSamples.count
            while lo < hi {
                let mid = (lo + hi) / 2
                if allSamples[mid].timestamp < cutoff {
                    lo = mid + 1
                } else {
                    hi = mid
                }
            }
            slice = lo < allSamples.count ? Array(allSamples[lo...]) : []
        }

        if Task.isCancelled { return .empty }

        // 1. Exact summaries & source split from FULL raw slice
        var battSec: TimeInterval = 0
        var acSec: TimeInterval = 0
        var minPct = 100
        var maxPct = 0
        var sumW = 0.0
        var minW = Double.greatestFiniteMagnitude
        var maxW = -Double.greatestFiniteMagnitude
        var sumT = 0.0
        var countT = 0
        var minT = Double.greatestFiniteMagnitude
        var maxT = -Double.greatestFiniteMagnitude
        var spans: [CachedPluggedSpan] = []
        var openStart: Date? = nil

        for i in 0..<slice.count {
            let s = slice[i]
            let w = signedPowerW(for: s)
            if s.percent < minPct { minPct = s.percent }
            if s.percent > maxPct { maxPct = s.percent }
            sumW += w
            if w < minW { minW = w }
            if w > maxW { maxW = w }
            if let t = s.temperatureC {
                sumT += t
                countT += 1
                if t < minT { minT = t }
                if t > maxT { maxT = t }
            }
            if s.isPluggedIn {
                if openStart == nil { openStart = s.timestamp }
            } else if let st = openStart {
                spans.append(CachedPluggedSpan(start: st, end: s.timestamp))
                openStart = nil
            }
            if i > 0 {
                let prev = slice[i - 1]
                let dt = s.timestamp.timeIntervalSince(prev.timestamp)
                if dt > 0 && dt <= 900 {
                    if prev.isPluggedIn { acSec += dt } else { battSec += dt }
                }
            }
        }
        if let st = openStart, let last = slice.last {
            spans.append(CachedPluggedSpan(start: st, end: last.timestamp))
        }

        // Coalesce adjacent short plugged spans so RectangleMark count stays tiny even on noisy 30d logs
        if spans.count > 48 {
            var merged: [CachedPluggedSpan] = []
            for sp in spans {
                if let last = merged.last, sp.start.timeIntervalSince(last.end) < 600 {
                    merged[merged.count - 1].end = sp.end
                } else {
                    merged.append(sp)
                }
            }
            spans = merged
        }

        let avgW = slice.isEmpty ? 0 : sumW / Double(slice.count)
        let loPower = min(0.0, (slice.isEmpty ? 0 : minW) * 1.15)
        let hiPower = max(0.0, (slice.isEmpty ? 0 : maxW) * 1.15)
        let powerDomain: ClosedRange<Double> = (hiPower - loPower) < 6.0
            ? (loPower - (6.0 - (hiPower - loPower)) / 2.0)...(hiPower + (6.0 - (hiPower - loPower)) / 2.0)
            : loPower...hiPower

        let tempStats: (Double, Double, Double)? = countT > 0 ? (minT, maxT, sumT / Double(countT)) : nil
        let tempDomainC: ClosedRange<Double> = countT > 0 ? (minT - 2.0)...max(minT + 3.0, maxT + 2.0) : 20...45

        let chargeSum = slice.isEmpty ? nil : HistoryMetricSummary(
            minLabel: "Min", minValue: "\(minPct)%",
            maxLabel: "Max", maxValue: "\(maxPct)%",
            avgLabel: "Avg Power", avgValue: formatSignedWatts(avgW)
        )
        let powerSum = slice.isEmpty ? nil : HistoryMetricSummary(
            minLabel: "Min W", minValue: formatSignedWatts(minW),
            maxLabel: "Max W", maxValue: formatSignedWatts(maxW),
            avgLabel: "Avg W", avgValue: formatSignedWatts(avgW)
        )

        if Task.isCancelled { return .empty }

        // 2. Downsample to <= 180 points using LTTB (preserves sharp spikes, dips, and peaks)
        let reduced = slice.count > maxChartPoints ? downsampleLTTB(slice, target: maxChartPoints) : slice
        let chartPoints: [HistoryChartPoint] = reduced.enumerated().map { idx, s in
            let w = signedPowerW(for: s)
            return HistoryChartPoint(
                index: idx,
                timestamp: s.timestamp,
                percent: s.percent,
                powerW: w,
                temperatureC: s.temperatureC,
                isPluggedIn: s.isPluggedIn,
                isCharging: s.isCharging,
                state: BatterySampleState.classify(pluggedIn: s.isPluggedIn, charging: s.isCharging, powerW: w)
            )
        }

        // 3. Build contiguous Power state segments on the downsampled array (<= 180 pts)
        var segments: [CachedPowerSegment] = []
        if !chartPoints.isEmpty {
            var segID = 0
            var prevPt = chartPoints[0]
            var curPts: [CachedPowerPoint] = [
                CachedPowerPoint(index: 0, segmentID: segID, timestamp: prevPt.timestamp, value: prevPt.powerW, state: prevPt.state)
            ]
            for i in 1..<chartPoints.count {
                let pt = chartPoints[i]
                if pt.state != prevPt.state {
                    segments.append(CachedPowerSegment(id: segID, state: prevPt.state, points: curPts))
                    segID += 1
                    curPts = [
                        CachedPowerPoint(index: prevPt.index, segmentID: segID, timestamp: prevPt.timestamp, value: prevPt.powerW, state: pt.state)
                    ]
                }
                curPts.append(CachedPowerPoint(index: pt.index, segmentID: segID, timestamp: pt.timestamp, value: pt.powerW, state: pt.state))
                prevPt = pt
            }
            segments.append(CachedPowerSegment(id: segID, state: prevPt.state, points: curPts))
        }

        // 4. Build coalesced 24-hour activity strip segments once on background thread
        let timeline24h = build24hStrip(allSamples: allSamples, sleepSessions: sleepSessions, now: now)

        return HistoryWindowSnapshot(
            rangeHours: rangeHours,
            builtAt: now,
            rawCount: allSamples.count,
            rawSamples: slice,
            chartPoints: chartPoints,
            powerSegments: segments,
            pluggedSpans: spans,
            timeline24hSegments: timeline24h,
            sourceSplit: CachedPowerSourceSplit(batterySeconds: battSec, acSeconds: acSec),
            unplugSummary: unplugSummary,
            chargeDomain: 0...100,
            powerDomain: powerDomain,
            tempDomainC: tempDomainC,
            chargeSummary: chargeSum,
            powerSummary: powerSum,
            tempSummaryC: tempStats
        )
    }

    /// Largest-Triangle-Three-Buckets downsampling preserving extrema and sharp transients.
    static func downsampleLTTB(_ data: [HistorySample], target threshold: Int) -> [HistorySample] {
        guard threshold >= 3, data.count > threshold else { return data }
        var sampled: [HistorySample] = []
        sampled.reserveCapacity(threshold)
        sampled.append(data[0])

        let bucketSize = Double(data.count - 2) / Double(threshold - 2)
        var aIndex = 0

        for i in 0..<(threshold - 2) {
            let avgRangeStart = Int(floor(Double(i + 1) * bucketSize)) + 1
            let avgRangeEnd = min(data.count, Int(floor(Double(i + 2) * bucketSize)) + 1)
            let avgCount = max(1, avgRangeEnd - avgRangeStart)
            var avgX = 0.0
            var avgY = 0.0
            for j in avgRangeStart..<avgRangeEnd {
                avgX += data[j].timestamp.timeIntervalSince1970
                avgY += abs(signedPowerW(for: data[j]))
            }
            avgX /= Double(avgCount)
            avgY /= Double(avgCount)

            let rangeOffs = Int(floor(Double(i) * bucketSize)) + 1
            let rangeTo = min(data.count - 1, Int(floor(Double(i + 1) * bucketSize)) + 1)

            let ax = data[aIndex].timestamp.timeIntervalSince1970
            let ay = abs(signedPowerW(for: data[aIndex]))

            var maxArea = -1.0
            var nextA = rangeOffs
            for j in rangeOffs..<rangeTo {
                let bx = data[j].timestamp.timeIntervalSince1970
                let by = abs(signedPowerW(for: data[j]))
                let area = abs((ax - avgX) * (by - ay) - (ax - bx) * (avgY - ay))
                if area > maxArea {
                    maxArea = area
                    nextA = j
                }
            }
            sampled.append(data[nextA])
            aIndex = nextA
        }

        sampled.append(data[data.count - 1])
        return sampled
    }

    private static func build24hStrip(allSamples: [HistorySample], sleepSessions: [SleepSession], now: Date) -> [Timeline24hSegment] {
        let start24 = now.addingTimeInterval(-24 * 3600)
        let totalDur = 24.0 * 3600.0
        var lo = 0
        var hi = allSamples.count
        while lo < hi {
            let mid = (lo + hi) / 2
            if allSamples[mid].timestamp < start24 { lo = mid + 1 } else { hi = mid }
        }
        guard lo < allSamples.count else { return [] }
        let daySamples = allSamples[lo...]

        var segments: [Timeline24hSegment] = []
        var segIdx = 0
        let arr = Array(daySamples)
        for i in 0..<arr.count {
            let s = arr[i]
            let nextDate = i + 1 < arr.count ? arr[i + 1].timestamp : now
            let gap = nextDate.timeIntervalSince(s.timestamp)
            let inSleep = sleepSessions.contains { s.timestamp >= $0.sleepStart && s.timestamp <= $0.wakeTime }
            let kind: Int
            if inSleep || gap > 35 * 60 { kind = 3 }
            else if s.isCharging && s.powerW > 0.15 { kind = 1 }
            else if s.isPluggedIn { kind = 2 }
            else { kind = 0 }

            let xStart = max(0, s.timestamp.timeIntervalSince(start24) / totalDur)
            let xEnd = min(1, nextDate.timeIntervalSince(start24) / totalDur)
            if let last = segments.last, last.kind == kind {
                segments[segments.count - 1].endFraction = xEnd
                segments[segments.count - 1].endDate = nextDate
                segments[segments.count - 1].percent = s.percent
            } else {
                segments.append(Timeline24hSegment(
                    id: segIdx,
                    startFraction: xStart,
                    endFraction: xEnd,
                    startDate: s.timestamp,
                    endDate: nextDate,
                    kind: kind,
                    percent: s.percent
                ))
                segIdx += 1
            }
        }
        return segments
    }

    private static func computeSinceLastUnplug(
        samples: [HistorySample],
        isCurrentlyPluggedIn: Bool,
        sleepSessions: [SleepSession],
        now: Date
    ) -> UnpluggedSessionSummary? {
        guard !samples.isEmpty else { return nil }
        var unplugIdx: Int?
        var endIdx = samples.count - 1
        if isCurrentlyPluggedIn {
            guard let lastUnplugged = samples.lastIndex(where: { !$0.isPluggedIn }) else { return nil }
            endIdx = lastUnplugged
            var i = lastUnplugged
            while i > 0 && !samples[i - 1].isPluggedIn { i -= 1 }
            unplugIdx = i
        } else {
            var i = samples.count - 1
            while i > 0 && !samples[i - 1].isPluggedIn { i -= 1 }
            unplugIdx = i
        }
        guard let startIdx = unplugIdx, endIdx >= startIdx else { return nil }
        let slice = Array(samples[startIdx...endIdx])
        guard let first = slice.first, let last = slice.last else { return nil }

        let maxGap: TimeInterval = 720
        var activeSeconds: TimeInterval = 0
        var sleepSeconds: TimeInterval = 0
        var energyWh = 0.0
        var weightedWattSum = 0.0
        for i in 1..<slice.count {
            let prev = slice[i - 1]
            let cur = slice[i]
            let dt = cur.timestamp.timeIntervalSince(prev.timestamp)
            guard dt > 0 else { continue }
            let overlapsSleep = sleepSessions.contains { $0.sleepStart < cur.timestamp && $0.wakeTime > prev.timestamp }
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
        let avgW = activeSeconds > 0 ? (weightedWattSum / activeSeconds) : 0
        return UnpluggedSessionSummary(
            samples: slice,
            startDate: first.timestamp,
            endDate: isCurrentlyPluggedIn ? last.timestamp : max(last.timestamp, now),
            isCompleted: isCurrentlyPluggedIn,
            activeSeconds: activeSeconds,
            sleepSeconds: sleepSeconds,
            energyWh: energyWh,
            averageWatts: avgW
        )
    }
}
