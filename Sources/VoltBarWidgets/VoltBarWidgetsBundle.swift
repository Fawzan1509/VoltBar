import AppIntents
import Foundation
import SwiftUI
import VoltBarCore
import WidgetKit

// MARK: - Timeline Entry & Provider

struct VoltBarWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
}

struct VoltBarTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> VoltBarWidgetEntry {
        VoltBarWidgetEntry(
            date: Date(),
            snapshot: WidgetSnapshot(
                percent: 80,
                isPluggedIn: true,
                isCharging: false,
                isOnHold: true,
                statusLabel: "On Hold",
                healthPercent: 98,
                temperatureC: 31.5,
                powerW: 0.0,
                systemPowerW: 11.4,
                timeRemainingMinutes: nil
            )
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (VoltBarWidgetEntry) -> Void) {
        let snap = WidgetSnapshotStore.read() ?? placeholder(in: context).snapshot
        completion(VoltBarWidgetEntry(date: Date(), snapshot: snap))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<VoltBarWidgetEntry>) -> Void) {
        let snap = WidgetSnapshotStore.read() ?? placeholder(in: context).snapshot
        let entry = VoltBarWidgetEntry(date: Date(), snapshot: snap)
        let next = Date().addingTimeInterval(15 * 60)
        completion(Timeline(entries: [entry], policy: .after(next)))
    }
}

// MARK: - Desktop Widget Views

struct VoltBarWidgetRing: View {
    var percent: Int
    var color: Color
    var lineWidth: CGFloat
    var diameter: CGFloat
    var symbol: String?

    var body: some View {
        ZStack {
            Circle()
                .stroke(color.opacity(0.22), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: CGFloat(max(0, min(100, percent))) / 100.0)
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .widgetAccentable()
            VStack(spacing: 1) {
                if let symbol {
                    Image(systemName: symbol)
                        .font(.system(size: diameter * 0.16, weight: .bold))
                        .foregroundStyle(color)
                        .widgetAccentable()
                }
                Text("\(percent)%")
                    .font(.system(size: diameter * 0.25, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .widgetAccentable()
            }
        }
        .frame(width: diameter, height: diameter)
    }
}

struct VoltBarWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: VoltBarWidgetEntry

    private var snap: WidgetSnapshot { entry.snapshot }

    private var ringColor: Color {
        if snap.isCharging { return .green }
        if snap.isOnHold { return .orange }
        if snap.percent <= 15 { return .red }
        return .blue
    }

    private var ringSymbol: String? {
        if snap.isCharging { return "bolt.fill" }
        if snap.isOnHold { return "pause.fill" }
        return nil
    }

    private var shortStatus: String {
        if snap.isCharging { return "Charging" }
        if snap.isOnHold { return "On Hold" }
        if snap.isPluggedIn { return "AC Power" }
        return "Battery"
    }

    private var detailText: String {
        if let mins = snap.timeRemainingMinutes, mins > 0, !snap.isOnHold {
            let h = mins / 60, m = mins % 60
            return h > 0 ? "\(h)h \(m)m" : "\(m)m"
        }
        if let sysW = snap.systemPowerW {
            return String(format: "%.1fW", sysW)
        }
        return String(format: "%.1fW", abs(snap.powerW))
    }

    var body: some View {
        Group {
            if family == .systemSmall {
                VStack(spacing: 8) {
                    VoltBarWidgetRing(
                        percent: snap.percent,
                        color: ringColor,
                        lineWidth: 7,
                        diameter: 76,
                        symbol: ringSymbol
                    )
                    VStack(spacing: 1) {
                        Text(shortStatus)
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                        Text(detailText)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
            } else {
                HStack(spacing: 14) {
                    VoltBarWidgetRing(
                        percent: snap.percent,
                        color: ringColor,
                        lineWidth: 8,
                        diameter: 86,
                        symbol: ringSymbol
                    )
                    VStack(alignment: .leading, spacing: 6) {
                        Text(shortStatus)
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                        HStack(spacing: 10) {
                            metric("Health", snap.healthPercent.map { "\($0)%" } ?? "—")
                            metric("Temp", snap.temperatureC.map { String(format: "%.0f°", $0) } ?? "—")
                            metric("Power", detailText)
                        }
                        if !snap.peripherals.isEmpty || (snap.nearbyMacName != nil && snap.nearbyMacPercent != nil) {
                            HStack(spacing: 6) {
                                ForEach(snap.peripherals.prefix(2)) { dev in
                                    HStack(spacing: 4) {
                                        Circle()
                                            .fill(dev.percent <= 20 ? Color.red : Color.green)
                                            .frame(width: 6, height: 6)
                                        Text("\(dev.name) \(dev.percent)%")
                                            .font(.system(size: 10, weight: .medium))
                                            .lineLimit(1)
                                            .monospacedDigit()
                                    }
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 3)
                                    .background(Color.primary.opacity(0.08), in: Capsule())
                                }
                                if snap.peripherals.count < 2, let mName = snap.nearbyMacName, let mPct = snap.nearbyMacPercent {
                                    HStack(spacing: 4) {
                                        Image(systemName: snap.nearbyMacCharging == true ? "bolt.fill" : "laptopcomputer")
                                            .font(.system(size: 8.5))
                                            .foregroundStyle(snap.nearbyMacCharging == true ? Color.green : Color.secondary)
                                        Text("\(mName) \(mPct)%")
                                            .font(.system(size: 10, weight: .medium))
                                            .lineLimit(1)
                                            .monospacedDigit()
                                    }
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 3)
                                    .background(Color.primary.opacity(0.08), in: Capsule())
                                }
                            }
                        }
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 4)
            }
        }
        .containerBackground(for: .widget) {
            if #available(macOS 26.0, *) {
                Color.clear
            } else {
                Rectangle().fill(.ultraThinMaterial)
            }
        }
    }

    private func metric(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label)
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .monospacedDigit()
        }
    }
}

struct VoltBarDesktopWidget: Widget {
    let kind: String = "VoltBarDesktopWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: VoltBarTimelineProvider()) { entry in
            VoltBarWidgetView(entry: entry)
        }
        .configurationDisplayName("VoltBar")
        .description("Live Mac battery status, health, temperature, and pinned peripherals.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

// MARK: - Control Center Toggle (macOS 26+)

@available(macOS 26.0, *)
struct ToggleKeepAwakeControlIntent: SetValueIntent {
    static var title: LocalizedStringResource = "Toggle Keep Awake"
    static var description = IntentDescription("Toggles VoltBar Keep Awake mode from Control Center.")

    @Parameter(title: "Keep Awake")
    var value: Bool

    func perform() async throws -> some IntentResult {
        if let defaults = UserDefaults(suiteName: WidgetSnapshotStore.appGroupID) {
            defaults.set(value, forKey: WidgetSnapshotStore.keepAwakeCommandKey)
        }
        DistributedNotificationCenter.default().postNotificationName(
            WidgetSnapshotStore.keepAwakeNotificationName,
            object: nil,
            userInfo: ["enabled": value],
            deliverImmediately: true
        )
        return .result()
    }
}

@available(macOS 26.0, *)
struct KeepAwakeControlValueProvider: ControlValueProvider {
    var previewValue: Bool { false }

    func currentValue() async throws -> Bool {
        WidgetSnapshotStore.read()?.keepAwakeActive ?? false
    }
}

@available(macOS 26.0, *)
struct KeepAwakeControlWidget: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(
            kind: "local.voltbar.control.keepawake",
            provider: KeepAwakeControlValueProvider()
        ) { isOn in
            ControlWidgetToggle(
                "Keep Awake",
                isOn: isOn,
                action: ToggleKeepAwakeControlIntent()
            ) { enabled in
                Label(enabled ? "Awake" : "Keep Awake", systemImage: enabled ? "cup.and.saucer.fill" : "moon.zzz")
            }
        }
        .displayName("VoltBar Keep Awake")
        .description("Prevent your Mac from going to sleep.")
    }
}

@available(macOS 26.0, *)
struct OpenVoltBarOverviewIntent: AppIntent {
    static var title: LocalizedStringResource = "Open VoltBar Overview"
    static var description = IntentDescription("Opens VoltBar's Overview popover.")
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult {
        return .result()
    }
}

@available(macOS 26.0, *)
struct LivePowerControlValue: Equatable {
    var percent: Int
    var watts: Double
    var isCharging: Bool
}

@available(macOS 26.0, *)
struct LivePowerControlValueProvider: ControlValueProvider {
    var previewValue: LivePowerControlValue {
        LivePowerControlValue(percent: 80, watts: 12.4, isCharging: false)
    }

    func currentValue() async throws -> LivePowerControlValue {
        let s = WidgetSnapshotStore.read()
        let w = s.map { $0.isCharging ? $0.powerW : ($0.systemPowerW ?? abs($0.powerW)) } ?? 0
        return LivePowerControlValue(percent: s?.percent ?? 0, watts: w, isCharging: s?.isCharging ?? false)
    }
}

@available(macOS 26.0, *)
struct LivePowerControlWidget: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(
            kind: "local.voltbar.control.livepower",
            provider: LivePowerControlValueProvider()
        ) { value in
            ControlWidgetButton(action: OpenVoltBarOverviewIntent()) {
                Label(
                    String(format: "%d%% · %.0fW", value.percent, abs(value.watts)),
                    systemImage: value.isCharging ? "bolt.fill" : "battery.75percent"
                )
            }
        }
        .displayName("VoltBar Live Power")
        .description("Shows live battery % and system wattage.")
    }
}

@main
struct VoltBarWidgetsBundle: WidgetBundle {
    var body: some Widget {
        VoltBarDesktopWidget()
        if #available(macOS 26.0, *) {
            KeepAwakeControlWidget()
            LivePowerControlWidget()
        }
    }
}
