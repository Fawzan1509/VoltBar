import AppKit
import Charts
import SwiftUI
import UniformTypeIdentifiers
import VoltBarCore

private struct PluggedSpan: Identifiable {
    var id: Date { start }
    var start: Date
    var end: Date
}

private struct PowerSegment: Identifiable {
    var id: Int
    var state: BatterySampleState
    var points: [PowerSegmentPoint]
}

private struct PowerSegmentPoint: Identifiable {
    var id: String { "\(segmentID)-\(sampleID.uuidString)" }
    var sampleID: UUID
    var segmentID: Int
    var timestamp: Date
    var value: Double
    var state: BatterySampleState
}

private struct PowerSourceSplit {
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

struct HistoryTab: View {
    @EnvironmentObject private var history: HistoryStore
    @EnvironmentObject private var monitor: BatteryMonitor
    @EnvironmentObject private var sleepTracker: SleepDrainTracker
    @EnvironmentObject private var appWattage: AppWattageTracker
    @EnvironmentObject private var chargingJournal: ChargingJournalStore
    @EnvironmentObject private var sessionApps: SessionAppTracker
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var uiState: UIState
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var rangeNamespace
    @Namespace private var metricNamespace

    private var unplugSummary: UnpluggedSessionSummary? {
        guard settings.historyRangeHours == -1 else { return nil }
        return history.sinceLastUnplug(
            isCurrentlyPluggedIn: monitor.snapshot.isPluggedIn,
            sleepSessions: sleepTracker.sessions
        )
    }

    private var samples: [HistorySample] {
        if settings.historyRangeHours == -1 {
            return unplugSummary?.samples ?? []
        }
        return history.filtered(hours: settings.historyRangeHours)
    }

    private var drainInsight: DrainInsight? {
        history.drainInsight(
            isPluggedIn: monitor.snapshot.isPluggedIn,
            livePowerW: monitor.snapshot.batteryPowerW
        )
    }

    private var scrubbedSample: HistorySample? {
        guard let id = uiState.scrubbedSampleID else { return nil }
        return samples.first(where: { $0.id == id })
    }

    private var pluggedSpans: [PluggedSpan] {
        var spans: [PluggedSpan] = []
        var openStart: Date? = nil
        for s in samples {
            if s.isPluggedIn {
                if openStart == nil { openStart = s.timestamp }
            } else if let start = openStart {
                spans.append(PluggedSpan(start: start, end: s.timestamp))
                openStart = nil
            }
        }
        if let start = openStart, let last = samples.last {
            spans.append(PluggedSpan(start: start, end: last.timestamp))
        }
        return spans
    }

    /// Computes total awake time on battery vs AC, ignoring large sleep gaps (> 15 min).
    private var sourceSplit: PowerSourceSplit {
        var batt: TimeInterval = 0
        var ac: TimeInterval = 0
        let maxGap: TimeInterval = 900 // 15 min sleep-gap cutoff
        guard samples.count >= 2 else { return PowerSourceSplit(batterySeconds: 0, acSeconds: 0) }
        for i in 1..<samples.count {
            let prev = samples[i - 1]
            let cur = samples[i]
            let dt = cur.timestamp.timeIntervalSince(prev.timestamp)
            guard dt > 0, dt <= maxGap else { continue }
            if prev.isPluggedIn {
                ac += dt
            } else {
                batt += dt
            }
        }
        return PowerSourceSplit(batterySeconds: batt, acSeconds: ac)
    }

    private var metricColor: Color {
        switch uiState.historyMetric {
        case .charge: return .green
        case .power: return .blue
        case .temp: return .orange
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            if let insight = drainInsight {
                insightBanner(insight)
            }

            if history.filtered(hours: 24).count >= 2 {
                timeline24hStrip
            }

            HStack(spacing: 6) {
                Text("Timeline")
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                pillSwitcher(
                    items: [(1, "1h"), (6, "6h"), (24, "24h"), (24 * 7, "7d"), (-1, "Unplug")],
                    selected: settings.historyRangeHours,
                    idPrefix: "hrng"
                ) { newVal in
                    settings.historyRangeHours = newVal
                    uiState.scrubbedSampleID = nil
                }
                .frame(width: 214)
            }

            if let summary = unplugSummary, summary.isCompleted {
                HStack(spacing: 5) {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                    Text("Last Unplugged Session")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 2)
            }

            // Multi-metric picker
            pillSwitcher(
                items: HistoryMetric.allCases.map { ($0, $0.title) },
                selected: uiState.historyMetric,
                idPrefix: "hmet"
            ) { newVal in
                withAnimation(.easeInOut(duration: 0.2)) {
                    uiState.historyMetric = newVal
                }
            }

            VoltCard(cornerRadius: 14, padding: 12) {
                if samples.count < 2 {
                    VStack(spacing: 8) {
                        ZStack {
                            VStack(spacing: 24) {
                                ForEach(0..<4, id: \.self) { _ in
                                    Rectangle()
                                        .fill(Color.primary.opacity(0.08))
                                        .frame(height: 1)
                                }
                            }
                            VStack(spacing: 6) {
                                Image(systemName: "chart.xyaxis.line")
                                    .font(.system(size: 22))
                                    .foregroundStyle(.secondary)
                                Text("Collecting samples…")
                                    .font(.system(size: 12, weight: .semibold))
                                Text("Logging started — your trend will appear after 2 samples.")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(.secondary)
                                    .multilineTextAlignment(.center)
                            }
                            .padding(.horizontal, 14)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 164)
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            if let s = scrubbedSample {
                                scrubCallout(s)
                            } else {
                                Text(chartHeaderLabel)
                                    .font(.system(size: 10.5, weight: .medium))
                                    .foregroundStyle(.secondary)
                                Spacer()
                                HStack(spacing: 4) {
                                    RoundedRectangle(cornerRadius: 2)
                                        .fill(Color.green.opacity(0.22))
                                        .frame(width: 8, height: 8)
                                    Text("Plugged in")
                                        .font(.system(size: 9.5))
                                        .foregroundStyle(.tertiary)
                                }
                            }
                        }
                        .frame(height: 18)

                        chartView
                            .frame(height: 146)
                            .padding(.trailing, 8)

                        if uiState.historyMetric == .power {
                            powerLegendRow
                        }
                    }
                    .contextMenu {
                        Button("Copy Chart as PNG") {
                            copyChartPNG()
                        }
                        Button("Export Visible Range as CSV…") {
                            exportVisibleCSV()
                        }
                    }
                }
            }

            if let summary = unplugSummary {
                unplugSummaryStrip(summary)
            }

            if !samples.isEmpty {
                summaryRow
            }

            if sourceSplit.totalSeconds >= 60 {
                sourceSplitBar(sourceSplit)
            }

            if let lastSleep = sleepTracker.lastSession {
                lastSleepReportCard(lastSleep)
            }

            if !chargingJournal.entries.isEmpty {
                recentChargesCard
                if chargingJournal.entries.contains(where: { ($0.curve?.count ?? 0) >= 2 }) {
                    chargingCurvesCard
                }
                energyCostCard
            }

            if !appWattage.leaderboard(limit: 6, minMinutes: 5.0).isEmpty {
                wattsPerAppCard
            }

            VoltCard(cornerRadius: 13, padding: 11) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Local History")
                            .font(.system(size: 12, weight: .semibold))
                        Text(settings.exportMessage ?? "\(history.samples.count) total sample(s) saved locally")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        exportCSV()
                    } label: {
                        let hovered = uiState.hoveredControl == "hist.export"
                        Text("Export CSV")
                            .font(.system(size: 11, weight: .semibold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(
                                Color.primary.opacity(hovered ? 0.14 : 0.08),
                                in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                            )
                            .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .onHover { uiState.hoveredControl = $0 ? "hist.export" : (uiState.hoveredControl == "hist.export" ? nil : uiState.hoveredControl) }
                }
            }
        }
    }

    private var chartHeaderLabel: String {
        switch uiState.historyMetric {
        case .charge: return "Charge Level (%)"
        case .power: return "Battery Power (W)"
        case .temp: return "Temperature (\(settings.tempUnit.title))"
        }
    }

    /// Normalizes legacy unsigned unplugged entries (power_w > 0 while on battery) without mutating disk logs.
    private func signedPowerW(for sample: HistorySample) -> Double {
        let w = sample.powerW
        if abs(w) < 0.15 { return 0.0 }
        if !sample.isPluggedIn && w > 0 { return -w }
        return w
    }

    private func formatSignedWatts(_ w: Double) -> String {
        if abs(w) < 0.15 { return "0.0W" }
        return w > 0 ? String(format: "+%.1fW", w) : String(format: "−%.1fW", abs(w))
    }

    private func metricValue(for sample: HistorySample) -> Double? {
        switch uiState.historyMetric {
        case .charge: return Double(sample.percent)
        case .power: return signedPowerW(for: sample)
        case .temp: return sample.temperatureC.map { settings.tempUnit.value($0) }
        }
    }

    private var yDomain: ClosedRange<Double> {
        switch uiState.historyMetric {
        case .charge:
            return 0...100
        case .power:
            let vals = samples.map { signedPowerW(for: $0) }
            let rawMin = vals.min() ?? 0.0
            let rawMax = vals.max() ?? 0.0
            let lo = min(0.0, rawMin * 1.15)
            let hi = max(0.0, rawMax * 1.15)
            if hi - lo < 6.0 {
                let pad = (6.0 - (hi - lo)) / 2.0
                return (lo - pad)...(hi + pad)
            }
            return lo...hi
        case .temp:
            let vals = samples.compactMap { $0.temperatureC.map { settings.tempUnit.value($0) } }
            let lo = (vals.min() ?? settings.tempUnit.value(20)) - 2
            let hi = (vals.max() ?? settings.tempUnit.value(45)) + 2
            return lo...max(lo + 5, hi)
        }
    }

    private var timeline24hStrip: some View {
        let daySamples = history.filtered(hours: 24)
        let now = Date()
        let start24 = now.addingTimeInterval(-24 * 3600)
        let totalDur = 24.0 * 3600.0

        return VoltCard(cornerRadius: 11, padding: 8) {
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text("24-Hour Activity")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    HStack(spacing: 7) {
                        legendDot(color: .blue, label: "Battery")
                        legendDot(color: .green, label: "Charging")
                        legendDot(color: VoltPalette.onHoldAmber, label: "Hold")
                        legendDot(color: .indigo.opacity(0.75), label: "Sleep")
                    }
                }
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(Color.primary.opacity(0.08))
                        ForEach(Array(daySamples.enumerated()), id: \.offset) { idx, s in
                            let xStart = max(0, s.timestamp.timeIntervalSince(start24) / totalDur)
                            let nextDate = idx + 1 < daySamples.count ? daySamples[idx + 1].timestamp : now
                            let xEnd = min(1, nextDate.timeIntervalSince(start24) / totalDur)
                            let gap = nextDate.timeIntervalSince(s.timestamp)
                            let inSleepSession = sleepTracker.sessions.contains { s.timestamp >= $0.sleepStart && s.timestamp <= $0.wakeTime }
                            let segColor: Color = {
                                if inSleepSession || gap > 35 * 60 { return .indigo.opacity(0.70) }
                                if s.isCharging && s.powerW > 0.15 { return .green }
                                if s.isPluggedIn { return VoltPalette.onHoldAmber }
                                return .blue
                            }()
                            let stateLabel = inSleepSession || gap > 35 * 60 ? "Sleep" : (s.isCharging && s.powerW > 0.15 ? "Charging" : (s.isPluggedIn ? "On Hold" : "On Battery"))
                            let w = max(2, CGFloat(max(0, xEnd - xStart)) * geo.size.width)
                            Rectangle()
                                .fill(segColor)
                                .frame(width: w, height: 10)
                                .offset(x: CGFloat(xStart) * geo.size.width)
                                .help("\(s.timestamp.formatted(.dateTime.hour().minute())) – \(nextDate.formatted(.dateTime.hour().minute())) · \(stateLabel) · \(s.percent)%")
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                }
                .frame(height: 10)
            }
        }
    }

    private var powerLegendRow: some View {
        HStack(spacing: 10) {
            legendDot(color: .green, label: "Charging")
            legendDot(color: VoltPalette.onHoldAmber, label: "On Hold")
            legendDot(color: .blue, label: "Battery")
            if samples.contains(where: { sampleState(for: $0) == .deficit }) {
                legendDot(color: .red, label: "Deficit")
            }
            Spacer(minLength: 0)
        }
        .padding(.top, 1)
    }

    private func legendDot(color: Color, label: String) -> some View {
        HStack(spacing: 3.5) {
            Circle()
                .fill(color)
                .frame(width: 6, height: 6)
            Text(label)
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(.secondary)
        }
    }

    private func sampleState(for sample: HistorySample) -> BatterySampleState {
        BatterySampleState.classify(
            pluggedIn: sample.isPluggedIn,
            charging: sample.isCharging,
            powerW: signedPowerW(for: sample)
        )
    }

    private func color(for state: BatterySampleState) -> Color {
        switch state {
        case .charging: return .green
        case .onHold: return VoltPalette.onHoldAmber
        case .discharging: return .blue
        case .deficit: return .red
        }
    }

    /// Splits consecutive samples into contiguous state segments sharing each transition boundary point
    /// so Swift Charts changes line color seamlessly at state transitions without gaps.
    private var powerSegments: [PowerSegment] {
        guard !samples.isEmpty else { return [] }
        var result: [PowerSegment] = []
        var segID = 0
        var prevState = sampleState(for: samples[0])
        var prevSample = samples[0]
        var prevValue = signedPowerW(for: prevSample)
        var currentPoints: [PowerSegmentPoint] = [
            PowerSegmentPoint(
                sampleID: prevSample.id,
                segmentID: segID,
                timestamp: prevSample.timestamp,
                value: prevValue,
                state: prevState
            )
        ]

        for i in 1..<samples.count {
            let s = samples[i]
            let st = sampleState(for: s)
            let v = signedPowerW(for: s)
            if st != prevState {
                result.append(PowerSegment(id: segID, state: prevState, points: currentPoints))
                segID += 1
                // Share the transition boundary sample so adjacent segments meet cleanly with no gap.
                currentPoints = [
                    PowerSegmentPoint(
                        sampleID: prevSample.id,
                        segmentID: segID,
                        timestamp: prevSample.timestamp,
                        value: prevValue,
                        state: st
                    )
                ]
            }
            currentPoints.append(PowerSegmentPoint(
                sampleID: s.id,
                segmentID: segID,
                timestamp: s.timestamp,
                value: v,
                state: st
            ))
            prevState = st
            prevSample = s
            prevValue = v
        }
        result.append(PowerSegment(id: segID, state: prevState, points: currentPoints))
        return result
    }

    private var chartView: some View {
        let domain = yDomain
        let plotted = samples.compactMap { s -> (sample: HistorySample, value: Double)? in
            guard let v = metricValue(for: s) else { return nil }
            return (s, v)
        }
        let segments = uiState.historyMetric == .power ? powerSegments : []

        return Chart {
            // Green background shading is driven strictly by sample.isPluggedIn == true
            // so it stays continuous across active charging and On Hold periods.
            ForEach(pluggedSpans) { span in
                RectangleMark(
                    xStart: .value("Start", span.start),
                    xEnd: .value("End", span.end),
                    yStart: .value("Min", domain.lowerBound),
                    yEnd: .value("Max", domain.upperBound)
                )
                .foregroundStyle(Color.green.opacity(colorScheme == .dark ? 0.10 : 0.07))
            }

            if uiState.historyMetric == .power {
                RuleMark(y: .value("Zero", 0.0))
                    .foregroundStyle(Color.primary.opacity(0.35))
                    .lineStyle(StrokeStyle(lineWidth: 0.9, dash: [3, 3]))

                ForEach(segments) { seg in
                    let segColor = color(for: seg.state)
                    let isPositive = seg.state == .charging || seg.state == .onHold
                    ForEach(seg.points) { pt in
                        AreaMark(
                            x: .value("Time", pt.timestamp),
                            yStart: .value("Base", 0.0),
                            yEnd: .value("Value", pt.value),
                            series: .value("Segment", seg.id)
                        )
                        .foregroundStyle(
                            LinearGradient(
                                colors: [segColor.opacity(0.24), segColor.opacity(0.03)],
                                startPoint: isPositive ? .top : .bottom,
                                endPoint: isPositive ? .bottom : .top
                            )
                        )
                        LineMark(
                            x: .value("Time", pt.timestamp),
                            y: .value("Value", pt.value),
                            series: .value("Segment", seg.id)
                        )
                        .foregroundStyle(segColor)
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    }
                }
            } else {
                ForEach(plotted, id: \.sample.id) { item in
                    AreaMark(
                        x: .value("Time", item.sample.timestamp),
                        yStart: .value("Base", domain.lowerBound),
                        yEnd: .value("Value", item.value)
                    )
                    .foregroundStyle(
                        LinearGradient(
                            colors: [metricColor.opacity(0.28), metricColor.opacity(0.02)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    LineMark(
                        x: .value("Time", item.sample.timestamp),
                        y: .value("Value", item.value)
                    )
                    .foregroundStyle(metricColor)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    .interpolationMethod(.catmullRom)
                }
            }

            if let sel = scrubbedSample, let val = metricValue(for: sel) {
                let pointColor: Color = uiState.historyMetric == .power
                    ? color(for: sampleState(for: sel))
                    : metricColor
                RuleMark(x: .value("Selected", sel.timestamp))
                    .foregroundStyle(Color.primary.opacity(0.45))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                PointMark(
                    x: .value("Selected", sel.timestamp),
                    y: .value("Value", val)
                )
                .foregroundStyle(pointColor)
                .symbolSize(46)
            }
        }
        .chartYScale(domain: domain)
        .chartYAxis {
            AxisMarks(position: .leading) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [3, 3]))
                AxisValueLabel {
                    if let v = value.as(Double.self) {
                        Text(yAxisText(v))
                            .font(.system(size: 8.5).monospacedDigit())
                    }
                }
            }
        }
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) {
                if settings.historyRangeHours <= 24 {
                    AxisValueLabel(format: .dateTime.hour().minute())
                        .font(.system(size: 8.5).monospacedDigit())
                } else {
                    AxisValueLabel(format: .dateTime.weekday(.abbreviated).day())
                        .font(.system(size: 8.5).monospacedDigit())
                }
            }
        }
        .chartOverlay { proxy in
            GeometryReader { geo in
                Rectangle()
                    .fill(.clear)
                    .contentShape(Rectangle())
                    .onContinuousHover { phase in
                        switch phase {
                        case .active(let loc):
                            selectNearestSample(at: loc, proxy: proxy, geo: geo)
                        case .ended:
                            uiState.scrubbedSampleID = nil
                            uiState.lastHapticSampleID = nil
                        }
                    }
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                selectNearestSample(at: value.location, proxy: proxy, geo: geo)
                            }
                            .onEnded { _ in
                                uiState.scrubbedSampleID = nil
                                uiState.lastHapticSampleID = nil
                            }
                    )
            }
        }
    }

    private func selectNearestSample(at location: CGPoint, proxy: ChartProxy, geo: GeometryProxy) {
        guard let plotFrame = proxy.plotFrame else { return }
        let xPos = location.x - geo[plotFrame].origin.x
        guard xPos >= 0, xPos <= geo[plotFrame].width,
              let targetDate: Date = proxy.value(atX: xPos) else {
            return
        }
        if let nearest = samples.min(by: { abs($0.timestamp.timeIntervalSince(targetDate)) < abs($1.timestamp.timeIntervalSince(targetDate)) }) {
            if uiState.lastHapticSampleID != nearest.id {
                uiState.lastHapticSampleID = nearest.id
                Haptics.throttledAlignment()
            }
            uiState.scrubbedSampleID = nearest.id
        }
    }

    private func yAxisText(_ v: Double) -> String {
        switch uiState.historyMetric {
        case .charge: return "\(Int(v.rounded()))%"
        case .power: return formatSignedWatts(v).replacingOccurrences(of: ".0W", with: "W")
        case .temp: return String(format: "%.0f%@", v, settings.tempUnit.title)
        }
    }

    /// Displays ONLY timestamp + selected metric; holding ⌥ Option expands all metrics.
    private func scrubCallout(_ s: HistorySample) -> some View {
        let timeStr: String
        if settings.historyRangeHours <= 24 {
            timeStr = s.timestamp.formatted(.dateTime.hour().minute())
        } else {
            timeStr = s.timestamp.formatted(.dateTime.month(.abbreviated).day().hour().minute())
        }
        let optionHeld = NSEvent.modifierFlags.contains(.option)
        let w = signedPowerW(for: s)
        let wFormatted = formatSignedWatts(w)

        return HStack(spacing: 4) {
            Text(timeStr)
                .font(.system(size: 9.5, weight: .semibold).monospacedDigit())
                .foregroundStyle(.secondary)
                .lineLimit(1)

            if optionHeld {
                let tempStr = s.temperatureC.map { " · \(settings.tempUnit.format($0, decimals: 1))" } ?? ""
                Text("· \(s.percent)% · \(wFormatted)\(tempStr)")
                    .font(.system(size: 9.5, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
            } else {
                switch uiState.historyMetric {
                case .charge:
                    HStack(spacing: 3) {
                        Text("· \(s.percent)%")
                            .font(.system(size: 9.5, weight: .bold, design: .rounded))
                            .monospacedDigit()
                        if s.isCharging {
                            Image(systemName: "bolt.fill")
                                .font(.system(size: 8.5, weight: .bold))
                                .foregroundStyle(.green)
                        }
                    }
                case .power:
                    switch sampleState(for: s) {
                    case .charging:
                        Text("· \(wFormatted) (Charging)")
                            .font(.system(size: 9.5, weight: .bold, design: .rounded))
                            .foregroundStyle(.green)
                            .monospacedDigit()
                            .lineLimit(1)
                    case .deficit:
                        Text("· \(wFormatted) (Deficit)")
                            .font(.system(size: 9.5, weight: .bold, design: .rounded))
                            .foregroundStyle(.red)
                            .monospacedDigit()
                            .lineLimit(1)
                    case .discharging:
                        Text("· \(wFormatted)")
                            .font(.system(size: 9.5, weight: .bold, design: .rounded))
                            .foregroundStyle(.blue)
                            .monospacedDigit()
                            .lineLimit(1)
                    case .onHold:
                        Text("· \(wFormatted)")
                            .font(.system(size: 9.5, weight: .bold, design: .rounded))
                            .foregroundStyle(VoltPalette.onHoldAmber)
                            .monospacedDigit()
                            .lineLimit(1)
                    }
                case .temp:
                    let txt = s.temperatureC.map { settings.tempUnit.format($0, decimals: 1) } ?? "—"
                    Text("· \(txt)")
                        .font(.system(size: 9.5, weight: .bold, design: .rounded))
                        .monospacedDigit()
                }
            }
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private var summaryRow: some View {
        switch uiState.historyMetric {
        case .charge:
            let minPct = samples.map(\.percent).min() ?? 0
            let maxPct = samples.map(\.percent).max() ?? 0
            let avgPower = samples.map { signedPowerW(for: $0) }.reduce(0, +) / Double(samples.count)
            HStack(spacing: 8) {
                summaryChip(label: "Min", value: "\(minPct)%")
                summaryChip(label: "Max", value: "\(maxPct)%")
                summaryChip(label: "Avg Power", value: formatSignedWatts(avgPower))
            }
        case .power:
            let powers = samples.map { signedPowerW(for: $0) }
            let minW = powers.min() ?? 0
            let maxW = powers.max() ?? 0
            let avgW = powers.reduce(0, +) / Double(powers.count)
            HStack(spacing: 8) {
                summaryChip(label: "Min W", value: formatSignedWatts(minW))
                summaryChip(label: "Max W", value: formatSignedWatts(maxW))
                summaryChip(label: "Avg W", value: formatSignedWatts(avgW))
            }
        case .temp:
            let temps = samples.compactMap(\.temperatureC)
            let minT = temps.min()
            let maxT = temps.max()
            let avgT = temps.isEmpty ? nil : temps.reduce(0, +) / Double(temps.count)
            HStack(spacing: 8) {
                summaryChip(label: "Min Temp", value: minT.map { settings.tempUnit.format($0, decimals: 1) } ?? "—")
                summaryChip(label: "Max Temp", value: maxT.map { settings.tempUnit.format($0, decimals: 1) } ?? "—")
                summaryChip(label: "Avg Temp", value: avgT.map { settings.tempUnit.format($0, decimals: 1) } ?? "—")
            }
        }
    }

    private func insightBanner(_ insight: DrainInsight) -> some View {
        let color: Color = {
            switch insight.tone {
            case .high: return VoltPalette.onHoldAmber
            case .efficient: return .green
            case .normal: return .secondary
            }
        }()
        let icon: String = {
            switch insight.tone {
            case .high: return "flame.fill"
            case .efficient: return "leaf.fill"
            case .normal: return "waveform.path.ecg"
            }
        }()
        return HStack(spacing: 7) {
            Image(systemName: icon)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(color)
            Text(insight.text)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(color.opacity(colorScheme == .dark ? 0.14 : 0.10), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(color.opacity(0.28), lineWidth: 0.75)
        )
    }

    private func unplugSummaryStrip(_ summary: UnpluggedSessionSummary) -> some View {
        let topApps = sessionApps.topApps(limit: 3)
        return VoltCard(cornerRadius: VoltBarMetrics.cardRadius, padding: 10) {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Active / Sleep")
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(.secondary)
                        Text("\(PowerSourceSplit.format(summary.activeSeconds)) / \(PowerSourceSplit.format(summary.sleepSeconds))")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                    }
                    Spacer()
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Consumed")
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(.secondary)
                        Text(String(format: "%.1f Wh", summary.energyWh))
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 1) {
                        Text("Avg Draw")
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(.secondary)
                        Text(String(format: "%.1f W", summary.averageWatts))
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                    }
                }

                if !topApps.isEmpty {
                    Divider().opacity(0.35)
                    let joined = topApps.map { "\($0.name) (\($0.percent)%)" }.joined(separator: " · ")
                    HStack(spacing: 5) {
                        Text("Most active:")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                        Text(joined)
                            .font(.system(size: 9.5))
                            .foregroundStyle(.primary.opacity(0.85))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                }
            }
        }
    }

    private func sourceSplitBar(_ split: PowerSourceSplit) -> some View {
        VoltCard(cornerRadius: 12, padding: 10) {
            VStack(alignment: .leading, spacing: 6) {
                GeometryReader { geo in
                    HStack(spacing: 2) {
                        if split.batterySeconds > 0 {
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .fill(Color.orange.opacity(0.8))
                                .frame(width: max(4, geo.size.width * split.batteryFraction))
                        }
                        if split.acSeconds > 0 {
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .fill(Color.green.opacity(0.75))
                                .frame(maxWidth: .infinity)
                        }
                    }
                }
                .frame(height: 6)
                .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 3, style: .continuous))

                HStack {
                    HStack(spacing: 4) {
                        Circle().fill(Color.orange.opacity(0.85)).frame(width: 6, height: 6)
                        Text("Battery \(PowerSourceSplit.format(split.batterySeconds))")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    Spacer()
                    HStack(spacing: 4) {
                        Circle().fill(Color.green.opacity(0.8)).frame(width: 6, height: 6)
                        Text("AC \(PowerSourceSplit.format(split.acSeconds))")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
            }
        }
    }

    private func lastSleepReportCard(_ session: SleepSession) -> some View {
        VoltCard(cornerRadius: 13, padding: 11) {
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Label("Last Sleep Report", systemImage: "bed.double.fill")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.indigo)
                    Spacer()
                    Text("−\(session.percentLost)% · \(String(format: "%.1f%%/hr", session.drainRatePerHour))")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(session.drainRatePerHour >= settings.sleepDrainAlertPercentPerHour ? .orange : .primary)
                        .monospacedDigit()
                }
                let wakePart = (session.wakeReasons?.first).map { " · Wake: \($0)" } ?? ""
                Text("\(session.formattedDuration) · −\(session.mAhLost.formatted()) mAh\(wakePart)")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .lineLimit(1)
            }
        }
    }

    private var wattsPerAppCard: some View {
        let rows = appWattage.leaderboard(limit: 6, minMinutes: 5.0)
        return VoltCard(cornerRadius: 13, padding: 11) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Label("Watts per App (7d)", systemImage: "bolt.square.fill")
                        .font(.system(size: 11.5, weight: .semibold))
                    Spacer()
                    Text("On battery")
                        .font(.system(size: 9))
                        .foregroundStyle(.tertiary)
                }
                ForEach(rows) { entry in
                    HStack(spacing: 7) {
                        if let icon = AppWattageTracker.icon(for: entry.bundleID) {
                            Image(nsImage: icon).resizable().frame(width: 16, height: 16)
                        } else {
                            Image(systemName: "app.fill").font(.system(size: 11)).foregroundStyle(.secondary).frame(width: 16)
                        }
                        Text(entry.appName)
                            .font(.system(size: 10.5, weight: .medium))
                            .lineLimit(1)
                        Spacer()
                        Text(entry.formattedActiveTime)
                            .font(.system(size: 9.5))
                            .foregroundStyle(.tertiary)
                            .monospacedDigit()
                        Text(String(format: "%.1fW avg", entry.averageWatts))
                            .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                    }
                }
            }
        }
        .contextMenu {
            Button("Reset App Wattage Stats", role: .destructive) {
                appWattage.resetAll()
            }
        }
    }

    private var chargingCurvesCard: some View {
        let withCurves = chargingJournal.entries.filter { ($0.curve?.count ?? 0) >= 2 }
        let selected: [ChargingJournalEntry] = {
            let picked = withCurves.filter { uiState.selectedCurveIDs.contains($0.id) }
            if !picked.isEmpty { return Array(picked.prefix(2)) }
            return Array(withCurves.prefix(1))
        }()
        let seriesColors: [Color] = [.green, .cyan]

        return VoltCard(cornerRadius: 13, padding: 11) {
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Label("Charging Curves (CC → CV)", systemImage: "waveform.path.ecg")
                        .font(.system(size: 11.5, weight: .semibold))
                    Spacer()
                    Text("Up to 2")
                        .font(.system(size: 9))
                        .foregroundStyle(.tertiary)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 5) {
                        ForEach(withCurves.prefix(5)) { entry in
                            let isSel = selected.contains(where: { $0.id == entry.id })
                            let label = "\(entry.adapterWatts.map { "\($0)W" } ?? "AC") · \(entry.endTime.formatted(.dateTime.month(.abbreviated).day()))"
                            Button {
                                Haptics.alignment()
                                if let idx = uiState.selectedCurveIDs.firstIndex(of: entry.id) {
                                    uiState.selectedCurveIDs.remove(at: idx)
                                } else {
                                    if uiState.selectedCurveIDs.count >= 2 {
                                        uiState.selectedCurveIDs.removeFirst()
                                    }
                                    uiState.selectedCurveIDs.append(entry.id)
                                }
                            } label: {
                                Text(label)
                                    .font(.system(size: 9, weight: .semibold))
                                    .foregroundStyle(isSel ? Color.accentColor : Color.secondary)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(isSel ? Color.accentColor.opacity(0.16) : Color.primary.opacity(0.06), in: Capsule())
                                    .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                Chart {
                    RuleMark(x: .value("CV Taper", 80))
                        .foregroundStyle(Color.orange.opacity(0.55))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    ForEach(Array(selected.enumerated()), id: \.element.id) { idx, entry in
                        let col = seriesColors[idx % seriesColors.count]
                        let pts = entry.curve ?? []
                        let label = entry.adapterWatts.map { "\($0)W" } ?? "Session \(idx + 1)"
                        ForEach(pts) { pt in
                            LineMark(
                                x: .value("Charge %", pt.pct),
                                y: .value("Watts", pt.watts),
                                series: .value("Session", label)
                            )
                            .foregroundStyle(col)
                            .lineStyle(StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
                            .interpolationMethod(.catmullRom)
                        }
                    }
                }
                .chartXScale(domain: 0...100)
                .chartYAxis {
                    AxisMarks(position: .leading) { val in
                        AxisValueLabel {
                            if let w = val.as(Double.self) {
                                Text("\(Int(w))W").font(.system(size: 8).monospacedDigit())
                            }
                        }
                    }
                }
                .chartXAxis {
                    AxisMarks(values: [0, 20, 40, 60, 80, 100]) { val in
                        AxisValueLabel {
                            if let p = val.as(Int.self) {
                                Text("\(p)%").font(.system(size: 8).monospacedDigit())
                            }
                        }
                    }
                }
                .frame(height: 112)
            }
        }
    }

    private var recentChargesCard: some View {
        VoltCard(cornerRadius: 13, padding: 11) {
            VStack(alignment: .leading, spacing: 6) {
                Button {
                    Haptics.alignment()
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                        uiState.recentChargesExpanded.toggle()
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: uiState.recentChargesExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 12)
                        Text("Recent Charges")
                            .font(.system(size: 11.5, weight: .semibold))
                        Spacer()
                        Text("\(chargingJournal.entries.count)")
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    .padding(.vertical, 2)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if uiState.recentChargesExpanded {
                    VStack(spacing: 5) {
                        ForEach(chargingJournal.entries.prefix(6)) { entry in
                            HStack {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text("\(entry.startPercent)% → \(entry.endPercent)% · \(entry.formattedDuration)")
                                        .font(.system(size: 10.5, weight: .medium))
                                        .monospacedDigit()
                                    let adp = entry.adapterWatts.map { "\($0)W · " } ?? ""
                                    Text(String(format: "%@%.1f Wh · avg %.0fW · peak %.0fW", adp, entry.whAdded, entry.avgWatts, entry.peakWatts))
                                        .font(.system(size: 9))
                                        .foregroundStyle(.tertiary)
                                        .monospacedDigit()
                                }
                                Spacer()
                                Text(entry.endTime.formatted(.dateTime.month(.abbreviated).day()))
                                    .font(.system(size: 9.5))
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.leading, 16)
                        }
                    }
                }
            }
        }
    }

    private var energyCostCard: some View {
        let sum = chargingJournal.costSummary
        let cost30 = sum.cost(for: sum.last30DaysKWh, ratePerKWh: settings.energyRatePerKWh)
        let costAll = sum.cost(for: sum.allTimeKWh, ratePerKWh: settings.energyRatePerKWh)
        let cur = settings.energyCurrency
        return VoltCard(cornerRadius: 13, padding: 11) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Label("Estimated Electricity", systemImage: "bolt.circle")
                        .font(.system(size: 11.5, weight: .semibold))
                    Spacer()
                    Text("~88% eff.")
                        .font(.system(size: 9))
                        .foregroundStyle(.tertiary)
                }
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Last 30 Days")
                            .font(.system(size: 9))
                            .foregroundStyle(.secondary)
                        Text(String(format: "%.2f kWh · %@%.2f", sum.last30DaysKWh, cur, cost30))
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 1) {
                        Text("All Logged")
                            .font(.system(size: 9))
                            .foregroundStyle(.secondary)
                        Text(String(format: "%.2f kWh · %@%.2f", sum.allTimeKWh, cur, costAll))
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                    }
                }
            }
        }
    }

    private func summaryChip(label: String, value: String) -> some View {
        VoltCard(cornerRadius: 12, padding: 9) {
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(.secondary)
                Text(value)
                    .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
        }
    }

    private func pillSwitcher<T: Hashable>(items: [(T, String)], selected: T, idPrefix: String, onSelect: @escaping (T) -> Void) -> some View {
        let ns = idPrefix == "hrng" ? rangeNamespace : metricNamespace
        return HStack(spacing: 2) {
            ForEach(Array(items.enumerated()), id: \.offset) { idx, pair in
                let isSel = pair.0 == selected
                let key = "\(idPrefix).\(idx)"
                let hovered = uiState.hoveredControl == key
                Button {
                    guard !isSel else { return }
                    Haptics.alignment()
                    if reduceMotion {
                        onSelect(pair.0)
                    } else {
                        withAnimation(.snappy(duration: 0.24, extraBounce: 0.04)) {
                            onSelect(pair.0)
                        }
                    }
                } label: {
                    Text(pair.1)
                        .font(.system(size: 10.5, weight: isSel ? .semibold : .medium))
                        .foregroundStyle(isSel ? Color.accentColor : VoltPalette.secondaryCaption(colorScheme: colorScheme))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                        .background {
                            if isSel {
                                let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
                                if reduceMotion {
                                    shape.fill(VoltPalette.selectedChipFill(colorScheme: colorScheme))
                                        .overlay(shape.strokeBorder(VoltPalette.selectedChipStroke(), lineWidth: 1))
                                } else {
                                    shape.fill(VoltPalette.selectedChipFill(colorScheme: colorScheme))
                                        .overlay(shape.strokeBorder(VoltPalette.selectedChipStroke(), lineWidth: 1))
                                        .matchedGeometryEffect(id: "pill.\(idPrefix)", in: ns)
                                }
                            } else if hovered {
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(Color.primary.opacity(0.06))
                            }
                        }
                        .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .buttonStyle(.plain)
                .onHover { uiState.hoveredControl = $0 ? key : (uiState.hoveredControl == key ? nil : uiState.hoveredControl) }
            }
        }
        .padding(2)
        .background(Color.primary.opacity(0.065), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func copyChartPNG() {
        let snapChart = VStack(alignment: .leading, spacing: 6) {
            Text("VoltBar · \(chartHeaderLabel)")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.85))
            chartView
                .frame(width: 340, height: 160)
        }
        .padding(14)
        .background(Color(red: 0.09, green: 0.12, blue: 0.18), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

        let renderer = ImageRenderer(content: snapChart)
        renderer.scale = 2.0
        if let image = renderer.nsImage {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.writeObjects([image])
            settings.exportMessage = "Copied chart as PNG"
        }
    }

    private func exportVisibleCSV() {
        var lines = ["timestamp,percent,plugged_in,charging,power_w,temp_c,health_percent"]
        let iso = ISO8601DateFormatter()
        for s in samples {
            let temp = s.temperatureC.map { String(format: "%.1f", $0) } ?? ""
            let health = s.healthPercent.map(String.init) ?? ""
            lines.append("\(iso.string(from: s.timestamp)),\(s.percent),\(s.isPluggedIn),\(s.isCharging),\(String(format: "%.2f", s.powerW)),\(temp),\(health)")
        }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "VoltBar-Visible-Range.csv"
        panel.allowedContentTypes = [.commaSeparatedText]
        if panel.runModal() == .OK, let url = panel.url {
            try? lines.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
            settings.exportMessage = "Saved \(url.lastPathComponent)"
        }
    }

    private func exportCSV() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "VoltBar-History.csv"
        panel.allowedContentTypes = [.commaSeparatedText]
        if panel.runModal() == .OK, let url = panel.url {
            do {
                try history.exportCSV().write(to: url, atomically: true, encoding: .utf8)
                settings.exportMessage = "Saved to \(url.lastPathComponent)"
            } catch {
                settings.exportMessage = "Export failed"
            }
        }
    }
}
