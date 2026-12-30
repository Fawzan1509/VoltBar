import AppKit
import Charts
import SwiftUI
import UniformTypeIdentifiers
import VoltBarCore

/// Isolated hover/scrub observable state so 1-pixel mouse motion never invalidates the static Chart view.
private final class HistoryScrubState: ObservableObject {
    @Published var point: HistoryChartPoint? = nil
    @Published var normalizedX: CGFloat? = nil
    var lastPointIndex: Int? = nil

    func clear() {
        if point != nil { point = nil }
        if normalizedX != nil { normalizedX = nil }
        lastPointIndex = nil
    }
}

/// Pure value-type Swift Charts surface — completely decoupled from `BatteryMonitor`, `HistoryStore`,
/// and hover state. Uses `.equatable()` and disables implicit path-vertex animations.
private struct HistoryChartSurface: View, Equatable {
    let chartPoints: [HistoryChartPoint]
    let powerSegments: [CachedPowerSegment]
    let pluggedSpans: [CachedPluggedSpan]
    let yDomain: ClosedRange<Double>
    let metric: HistoryMetric
    let tempUnit: TempUnit
    let rangeHours: Int
    let colorScheme: ColorScheme

    private var metricColor: Color {
        switch metric {
        case .charge: return .green
        case .power: return .blue
        case .temp: return .orange
        }
    }

    private func color(for state: BatterySampleState) -> Color {
        switch state {
        case .charging: return .green
        case .onHold: return VoltPalette.onHoldAmber
        case .discharging: return .blue
        case .deficit: return .red
        }
    }

    private func yAxisText(_ v: Double) -> String {
        switch metric {
        case .charge: return "\(Int(v.rounded()))%"
        case .power: return HistoryWindowBuilder.formatSignedWatts(v).replacingOccurrences(of: ".0W", with: "W")
        case .temp: return String(format: "%.0f%@", v, tempUnit.title)
        }
    }

    var body: some View {
        Chart {
            ForEach(pluggedSpans) { span in
                RectangleMark(
                    xStart: .value("Start", span.start),
                    xEnd: .value("End", span.end),
                    yStart: .value("Min", yDomain.lowerBound),
                    yEnd: .value("Max", yDomain.upperBound)
                )
                .foregroundStyle(Color.green.opacity(colorScheme == .dark ? 0.10 : 0.07))
            }

            if metric == .power {
                RuleMark(y: .value("Zero", 0.0))
                    .foregroundStyle(Color.primary.opacity(0.35))
                    .lineStyle(StrokeStyle(lineWidth: 0.9, dash: [3, 3]))

                ForEach(powerSegments) { seg in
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
                ForEach(chartPoints) { pt in
                    let valueOpt: Double? = metric == .charge
                        ? Double(pt.percent)
                        : pt.temperatureC.map { tempUnit.value($0) }
                    if let val = valueOpt {
                        AreaMark(
                            x: .value("Time", pt.timestamp),
                            yStart: .value("Base", yDomain.lowerBound),
                            yEnd: .value("Value", val)
                        )
                        .foregroundStyle(
                            LinearGradient(
                                colors: [metricColor.opacity(0.28), metricColor.opacity(0.02)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        LineMark(
                            x: .value("Time", pt.timestamp),
                            y: .value("Value", val)
                        )
                        .foregroundStyle(metricColor)
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                        .interpolationMethod(.catmullRom)
                    }
                }
            }
        }
        .chartYScale(domain: yDomain)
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
                if rangeHours <= 24 {
                    AxisValueLabel(format: .dateTime.hour().minute())
                        .font(.system(size: 8.5).monospacedDigit())
                } else {
                    AxisValueLabel(format: .dateTime.weekday(.abbreviated).day())
                        .font(.system(size: 8.5).monospacedDigit())
                }
            }
        }
        .transaction { $0.animation = nil }
    }
}

/// Lightweight sibling overlay rendering ONLY the vertical hairline + callout header during hover/drag.
private struct HistoryScrubHeaderView: View {
    @ObservedObject var scrub: HistoryScrubState
    var metric: HistoryMetric
    var tempUnit: TempUnit
    var rangeHours: Int
    var headerLabel: String

    var body: some View {
        HStack {
            if let s = scrub.point {
                let timeStr = rangeHours <= 24
                    ? s.timestamp.formatted(.dateTime.hour().minute())
                    : s.timestamp.formatted(.dateTime.month(.abbreviated).day().hour().minute())
                let optionHeld = NSEvent.modifierFlags.contains(.option)
                let wFormatted = HistoryWindowBuilder.formatSignedWatts(s.powerW)

                HStack(spacing: 4) {
                    Text(timeStr)
                        .font(.system(size: 9.5, weight: .semibold).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)

                    if optionHeld {
                        let tempStr = s.temperatureC.map { " · \(tempUnit.format($0, decimals: 1))" } ?? ""
                        Text("· \(s.percent)% · \(wFormatted)\(tempStr)")
                            .font(.system(size: 9.5, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .lineLimit(1)
                    } else {
                        switch metric {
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
                            switch s.state {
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
                            let txt = s.temperatureC.map { tempUnit.format($0, decimals: 1) } ?? "—"
                            Text("· \(txt)")
                                .font(.system(size: 9.5, weight: .bold, design: .rounded))
                                .monospacedDigit()
                        }
                    }
                    Spacer(minLength: 0)
                }
            } else {
                Text(headerLabel)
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
    }
}

private struct HistoryScrubRuleOverlay: View {
    @ObservedObject var scrub: HistoryScrubState

    var body: some View {
        GeometryReader { geo in
            if let nx = scrub.normalizedX, nx >= 0, nx <= 1 {
                Rectangle()
                    .fill(Color.primary.opacity(0.42))
                    .frame(width: 1, height: max(0, geo.size.height - 20))
                    .offset(x: nx * geo.size.width)
            }
        }
        .allowsHitTesting(false)
    }
}

struct HistoryTab: View {
    @EnvironmentObject private var history: HistoryStore
    @EnvironmentObject private var historyCache: HistoryWindowCache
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

    @ObservedObject private var scrubState = HistoryScrubState()

    private var window: HistoryWindowSnapshot { historyCache.snapshot }

    private var chartHeaderLabel: String {
        switch uiState.historyMetric {
        case .charge: return "Charge Level (%)"
        case .power: return "Battery Power (W)"
        case .temp: return "Temperature (\(settings.tempUnit.title))"
        }
    }

    private var activeYDomain: ClosedRange<Double> {
        switch uiState.historyMetric {
        case .charge: return window.chargeDomain
        case .power: return window.powerDomain
        case .temp:
            let lo = settings.tempUnit.value(window.tempDomainC.lowerBound)
            let hi = settings.tempUnit.value(window.tempDomainC.upperBound)
            return lo...max(lo + 5.0, hi)
        }
    }

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 11) {
            if !window.timeline24hSegments.isEmpty {
                timeline24hStrip(window.timeline24hSegments)
            }

            HStack(spacing: 6) {
                Text("Timeline")
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                pillSwitcher(
                    items: [(1, "1h"), (6, "6h"), (24, "24h"), (24 * 7, "7d"), (24 * 30, "30d"), (-1, "Unplug")],
                    selected: settings.historyRangeHours,
                    idPrefix: "hrng"
                ) { newVal in
                    settings.historyRangeHours = newVal
                    scrubState.clear()
                    requestWindow(rangeHours: newVal, force: true)
                }
                .fixedSize(horizontal: true, vertical: false)
            }

            if let summary = window.unplugSummary, summary.isCompleted {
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

            pillSwitcher(
                items: HistoryMetric.allCases.map { ($0, $0.title) },
                selected: uiState.historyMetric,
                idPrefix: "hmet"
            ) { newVal in
                scrubState.clear()
                uiState.historyMetric = newVal
            }

            VoltCard(cornerRadius: 14, padding: 12) {
                if window.chartPoints.count < 2 {
                    VStack(spacing: 8) {
                        if historyCache.isLoading {
                            ProgressView()
                                .controlSize(.small)
                            Text("Loading history…")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.secondary)
                        } else {
                            CalmEmptyState(
                                symbol: "chart.xyaxis.line",
                                caption: "Collecting samples — trend appears after 2 readings."
                            )
                            .padding(.vertical, 6)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 164)
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        HistoryScrubHeaderView(
                            scrub: scrubState,
                            metric: uiState.historyMetric,
                            tempUnit: settings.tempUnit,
                            rangeHours: settings.historyRangeHours,
                            headerLabel: chartHeaderLabel
                        )

                        ZStack {
                            HistoryChartSurface(
                                chartPoints: window.chartPoints,
                                powerSegments: window.powerSegments,
                                pluggedSpans: window.pluggedSpans,
                                yDomain: activeYDomain,
                                metric: uiState.historyMetric,
                                tempUnit: settings.tempUnit,
                                rangeHours: settings.historyRangeHours,
                                colorScheme: colorScheme
                            )
                            .equatable()
                            .frame(height: 146)

                            HistoryScrubRuleOverlay(scrub: scrubState)
                                .padding(.leading, 32)
                                .frame(height: 146)

                            scrubHitTarget
                                .padding(.leading, 32)
                                .frame(height: 146)
                        }
                        .padding(.trailing, 8)

                        if uiState.historyMetric == .power {
                            powerLegendRow
                        }
                    }
                    .contextMenu {
                        Button("Copy Chart as PNG") { copyChartPNG() }
                        Button("Export Visible Range as CSV…") { exportVisibleCSV() }
                    }
                }
            }

            if let summary = window.unplugSummary {
                unplugSummaryStrip(summary)
            }

            if window.rawSamples.count > 0 {
                summaryRow
            }

            if window.sourceSplit.totalSeconds >= 60 {
                sourceSplitBar(window.sourceSplit)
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

            let wattageRows = appWattage.leaderboard(limit: 6, minMinutes: 5.0)
            if !wattageRows.isEmpty {
                wattsPerAppCard(wattageRows)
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
        .onAppear {
            if historyCache.snapshot.rawCount == 0 && !history.samples.isEmpty {
                requestWindow(rangeHours: settings.historyRangeHours, force: false)
            }
        }
        .onChange(of: history.samples.count) { _, _ in
            // Background-cached & throttled to <= 1 rebuild/60s on 7d/30d windows
            requestWindow(rangeHours: settings.historyRangeHours, force: false)
        }
    }

    private func requestWindow(rangeHours: Int, force: Bool) {
        let pluggedNow = history.samples.last?.isPluggedIn ?? false
        historyCache.request(
            rangeHours: rangeHours,
            allSamples: history.samples,
            sleepSessions: sleepTracker.sessions,
            isCurrentlyPluggedIn: pluggedNow,
            force: force
        )
    }

    private var scrubHitTarget: some View {
        GeometryReader { geo in
            Rectangle()
                .fill(.clear)
                .contentShape(Rectangle())
                .onContinuousHover { phase in
                    switch phase {
                    case .active(let loc):
                        handleScrub(x: loc.x, width: geo.size.width)
                    case .ended:
                        scrubState.clear()
                    }
                }
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            handleScrub(x: value.location.x, width: geo.size.width)
                        }
                        .onEnded { _ in
                            scrubState.clear()
                        }
                )
        }
    }

    private func handleScrub(x: CGFloat, width: CGFloat) {
        guard width > 0, let first = window.chartPoints.first, let last = window.chartPoints.last else { return }
        let frac = max(0, min(1, x / width))
        let span = last.timestamp.timeIntervalSince(first.timestamp)
        guard span > 0 else { return }
        let targetDate = first.timestamp.addingTimeInterval(TimeInterval(frac) * span)
        guard let nearest = window.nearestPoint(to: targetDate) else { return }
        let nx = CGFloat(nearest.timestamp.timeIntervalSince(first.timestamp) / span)
        scrubState.normalizedX = nx
        if scrubState.lastPointIndex != nearest.index {
            scrubState.lastPointIndex = nearest.index
            scrubState.point = nearest
            Haptics.throttledAlignment(minInterval: 0.05)
        }
    }

    private func timeline24hStrip(_ segments: [Timeline24hSegment]) -> some View {
        VoltCard(cornerRadius: 11, padding: 8) {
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
                        ForEach(segments) { seg in
                            let segColor: Color = {
                                switch seg.kind {
                                case 1: return .green
                                case 2: return VoltPalette.onHoldAmber
                                case 3: return .indigo.opacity(0.70)
                                default: return .blue
                                }
                            }()
                            let label: String = {
                                switch seg.kind {
                                case 1: return "Charging"
                                case 2: return "On Hold"
                                case 3: return "Sleep"
                                default: return "On Battery"
                                }
                            }()
                            let w = max(2, CGFloat(max(0, seg.endFraction - seg.startFraction)) * geo.size.width)
                            Rectangle()
                                .fill(segColor)
                                .frame(width: w, height: 10)
                                .offset(x: CGFloat(seg.startFraction) * geo.size.width)
                                .help("\(seg.startDate.formatted(.dateTime.hour().minute())) – \(seg.endDate.formatted(.dateTime.hour().minute())) · \(label) · \(seg.percent)%")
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
            if window.powerSegments.contains(where: { $0.state == .deficit }) {
                legendDot(color: .red, label: "Deficit")
            }
            Spacer(minLength: 0)
        }
        .padding(.top, 1)
    }

    private func legendDot(color: Color, label: String) -> some View {
        HStack(spacing: 3.5) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(label)
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var summaryRow: some View {
        switch uiState.historyMetric {
        case .charge:
            if let s = window.chargeSummary {
                HStack(spacing: 8) {
                    summaryChip(label: s.minLabel, value: s.minValue)
                    summaryChip(label: s.maxLabel, value: s.maxValue)
                    summaryChip(label: s.avgLabel, value: s.avgValue)
                }
            }
        case .power:
            if let s = window.powerSummary {
                HStack(spacing: 8) {
                    summaryChip(label: s.minLabel, value: s.minValue)
                    summaryChip(label: s.maxLabel, value: s.maxValue)
                    summaryChip(label: s.avgLabel, value: s.avgValue)
                }
            }
        case .temp:
            if let t = window.tempSummaryC {
                HStack(spacing: 8) {
                    summaryChip(label: "Min Temp", value: settings.tempUnit.format(t.min, decimals: 1))
                    summaryChip(label: "Max Temp", value: settings.tempUnit.format(t.max, decimals: 1))
                    summaryChip(label: "Avg Temp", value: settings.tempUnit.format(t.avg, decimals: 1))
                }
            } else {
                HStack(spacing: 8) {
                    summaryChip(label: "Min Temp", value: "—")
                    summaryChip(label: "Max Temp", value: "—")
                    summaryChip(label: "Avg Temp", value: "—")
                }
            }
        }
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
                        Text("\(CachedPowerSourceSplit.format(summary.activeSeconds)) / \(CachedPowerSourceSplit.format(summary.sleepSeconds))")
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

    private func sourceSplitBar(_ split: CachedPowerSourceSplit) -> some View {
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
                        Text("Battery \(CachedPowerSourceSplit.format(split.batterySeconds))")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    Spacer()
                    HStack(spacing: 4) {
                        Circle().fill(Color.green.opacity(0.8)).frame(width: 6, height: 6)
                        Text("AC \(CachedPowerSourceSplit.format(split.acSeconds))")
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

    private func wattsPerAppCard(_ rows: [AppWattageEntry]) -> some View {
        VoltCard(cornerRadius: 13, padding: 11) {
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
                .transaction { $0.animation = nil }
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
                        withAnimation(.snappy(duration: 0.22, extraBounce: 0.03)) {
                            onSelect(pair.0)
                        }
                    }
                } label: {
                    Text(pair.1)
                        .font(.system(size: items.count >= 5 ? 9.5 : 10, weight: isSel ? .semibold : .medium))
                        .lineLimit(1)
                        .foregroundStyle(isSel ? Color.accentColor : VoltPalette.secondaryCaption(colorScheme: colorScheme))
                        .padding(.horizontal, items.count >= 5 ? 6 : 0)
                        .frame(maxWidth: items.count >= 5 ? nil : .infinity)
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
            HistoryChartSurface(
                chartPoints: window.chartPoints,
                powerSegments: window.powerSegments,
                pluggedSpans: window.pluggedSpans,
                yDomain: activeYDomain,
                metric: uiState.historyMetric,
                tempUnit: settings.tempUnit,
                rangeHours: settings.historyRangeHours,
                colorScheme: .dark
            )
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
        for s in window.rawSamples {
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
