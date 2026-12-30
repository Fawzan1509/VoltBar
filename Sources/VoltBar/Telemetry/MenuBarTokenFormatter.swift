import Foundation

/// Shared formatter for custom menu bar token templates and dual-line stacked readouts.
enum MenuBarTokenFormatter {
    static func value(for metric: MenuBarTokenMetric, snapshot: BatterySnapshot, settings: AppSettings) -> String {
        switch metric {
        case .percent:
            guard snapshot.hasBattery else { return "AC" }
            if settings.menuBarDecimalPrecision, snapshot.rawMaxCapacitymAh > 0 {
                let ratio = max(0.0, min(100.0, Double(snapshot.currentChargemAh) / Double(snapshot.rawMaxCapacitymAh) * 100.0))
                return String(format: "%.1f%%", ratio)
            }
            return "\(snapshot.percent)%"
        case .watts:
            let w = snapshot.isPluggedIn && abs(snapshot.batteryPowerW) >= 0.15
                ? snapshot.batteryPowerW
                : -(snapshot.smcSystemPowerW ?? abs(snapshot.batteryPowerW))
            if abs(w) < 0.15 { return "0.0W" }
            if snapshot.isPluggedIn && w > 0 { return String(format: "+%.1fW", w) }
            return String(format: "%.1fW", abs(w))
        case .temp:
            guard let t = snapshot.effectiveTemperatureC else { return "—" }
            return settings.tempUnit.format(t, decimals: settings.menuBarDecimalPrecision ? 1 : 0)
        case .time:
            if snapshot.isPluggedIn || snapshot.isOnHold {
                return settings.menuBarHideTimeOnAC ? "" : (snapshot.compactTimeText(mode: settings.timeEstimateMode) ?? "")
            }
            return snapshot.compactTimeText(mode: settings.timeEstimateMode) ?? ""
        case .cycles:
            return "\(snapshot.cycleCount)c"
        case .health:
            return snapshot.headlineHealthPercent.map { "\($0)%" } ?? "—"
        }
    }

    static func format(template: String, snapshot: BatterySnapshot, settings: AppSettings) -> String {
        let hideTime = settings.menuBarHideTimeOnAC && (snapshot.isPluggedIn || snapshot.isOnHold)
        var out = template
        let timeStr = hideTime ? "" : value(for: .time, snapshot: snapshot, settings: settings)
        let replacements: [(String, String)] = [
            ("{percent}", value(for: .percent, snapshot: snapshot, settings: settings)),
            ("{watts}", value(for: .watts, snapshot: snapshot, settings: settings)),
            ("{temp}", value(for: .temp, snapshot: snapshot, settings: settings)),
            ("{time}", timeStr),
            ("{cycles}", value(for: .cycles, snapshot: snapshot, settings: settings)),
            ("{health}", value(for: .health, snapshot: snapshot, settings: settings))
        ]
        for (tok, val) in replacements {
            out = out.replacingOccurrences(of: tok, with: val)
        }
        // Clean orphaned separators left when {time} (or another empty token) is stripped
        let cleaned = out
            .components(separatedBy: CharacterSet(charactersIn: "·|-/"))
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        if !cleaned.isEmpty {
            return cleaned.joined(separator: " · ")
        }
        return value(for: .percent, snapshot: snapshot, settings: settings)
    }
}
