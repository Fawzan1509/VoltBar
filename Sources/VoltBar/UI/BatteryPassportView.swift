import AppKit
import SwiftUI
import UniformTypeIdentifiers
import VoltBarCore

/// Generates a privacy-safe, shareable "Battery Passport" card (2× Retina PNG or Markdown).
/// Strictly omits serial numbers, UUIDs, hostnames, and usernames.
enum BatteryPassportExporter {
    struct PassportData {
        var modelName: String
        var batteryAge: String
        var cycleCount: Int
        var designCycles: Int
        var macosHealth: Int?
        var rawHealth: Int?
        var fullCapacitymAh: Int
        var designCapacitymAh: Int
        var fullCapacityWh: Double
        var designCapacityWh: Double
        var cellDeltaMV: Int?
        var careScore: Int?
        var generatedDate: Date
    }

    static func buildData(snapshot: BatterySnapshot, careScore: BatteryCareScore?) -> PassportData {
        let model = friendlyModelName(rawHardwareModel())
        let fullmAh = snapshot.rawMaxCapacitymAh > 0 ? snapshot.rawMaxCapacitymAh : snapshot.nominalCapacitymAh
        let volt = snapshot.effectiveVoltageV > 5.0 ? snapshot.effectiveVoltageV : 11.4
        return PassportData(
            modelName: model,
            batteryAge: snapshot.batteryAgeText ?? "Unknown",
            cycleCount: snapshot.cycleCount,
            designCycles: snapshot.designCycleCount,
            macosHealth: snapshot.appleHealthPercent,
            rawHealth: snapshot.rawHealthPercent,
            fullCapacitymAh: fullmAh,
            designCapacitymAh: snapshot.designCapacitymAh,
            fullCapacityWh: (Double(fullmAh) * volt) / 1000.0,
            designCapacityWh: (Double(snapshot.designCapacitymAh) * volt) / 1000.0,
            cellDeltaMV: snapshot.cellVoltages?.deltaMV,
            careScore: careScore?.score,
            generatedDate: Date()
        )
    }

    static func markdown(for data: PassportData) -> String {
        let df = DateFormatter()
        df.dateStyle = .medium
        let macH = data.macosHealth.map { "\($0)%" } ?? "—"
        let rawH = data.rawHealth.map { "\($0)%" } ?? "—"
        let deltaStr = data.cellDeltaMV.map { "\($0) mV" } ?? "—"
        let scoreStr = data.careScore.map { "\($0)/100" } ?? "—"
        return """
        # Battery Passport — \(data.modelName)
        - **Date:** \(df.string(from: data.generatedDate))
        - **Battery Age:** \(data.batteryAge)
        - **Cycles:** \(data.cycleCount.formatted()) / \(data.designCycles.formatted())
        - **macOS Health:** \(macH)
        - **Raw Health:** \(rawH)
        - **Full / Design:** \(data.fullCapacitymAh.formatted()) / \(data.designCapacitymAh.formatted()) mAh (\(String(format: "%.1f / %.1f Wh", data.fullCapacityWh, data.designCapacityWh)))
        - **Cell Voltage Spread:** \(deltaStr)
        - **7-Day Care Score:** \(scoreStr)
        """
    }

    @MainActor
    static func renderPNG(for data: PassportData) -> NSImage? {
        let card = BatteryPassportCardView(data: data)
        let renderer = ImageRenderer(content: card)
        renderer.scale = 2.0
        return renderer.nsImage
    }

    @MainActor
    static func copyImage(snapshot: BatterySnapshot, careScore: BatteryCareScore?) {
        let data = buildData(snapshot: snapshot, careScore: careScore)
        guard let image = renderPNG(for: data) else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects([image])
    }

    static func copyMarkdown(snapshot: BatterySnapshot, careScore: BatteryCareScore?) {
        let data = buildData(snapshot: snapshot, careScore: careScore)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(markdown(for: data), forType: .string)
    }

    @MainActor
    static func savePNG(snapshot: BatterySnapshot, careScore: BatteryCareScore?) {
        let data = buildData(snapshot: snapshot, careScore: careScore)
        guard let image = renderPNG(for: data),
              let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else {
            return
        }
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd"
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "VoltBar-Battery-Passport-\(df.string(from: Date())).png"
        panel.allowedContentTypes = [.png]
        if panel.runModal() == .OK, let url = panel.url {
            try? png.write(to: url, options: .atomic)
        }
    }

    private static func rawHardwareModel() -> String {
        var size = 0
        sysctlbyname("hw.model", nil, &size, nil, 0)
        guard size > 0 else { return "MacBook" }
        var buf = [CChar](repeating: 0, count: size)
        sysctlbyname("hw.model", &buf, &size, nil, 0)
        return String(cString: buf)
    }

    private static func friendlyModelName(_ identifier: String) -> String {
        if identifier.hasPrefix("MacBookPro") { return "MacBook Pro (\(identifier))" }
        if identifier.hasPrefix("MacBookAir") { return "MacBook Air (\(identifier))" }
        if identifier.hasPrefix("Mac") { return "Mac (\(identifier))" }
        return identifier
    }
}

struct BatteryPassportCardView: View {
    var data: BatteryPassportExporter.PassportData

    private var headlineHealth: Int {
        data.macosHealth ?? data.rawHealth ?? 100
    }

    private var accentColor: Color {
        if headlineHealth >= 85 { return Color(red: 0.16, green: 0.80, blue: 0.44) }
        if headlineHealth >= 75 { return Color(red: 0.96, green: 0.62, blue: 0.04) }
        return Color(red: 0.96, green: 0.36, blue: 0.34)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: "bolt.fill")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background(accentColor.gradient, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Battery Passport")
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text(data.modelName)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.68))
                }
                Spacer()
                Text(data.generatedDate.formatted(date: .abbreviated, time: .omitted))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.55))
            }

            HStack(spacing: 12) {
                passportMetric("macOS Health", data.macosHealth.map { "\($0)%" } ?? "—", accent: accentColor)
                passportMetric("Raw Health", data.rawHealth.map { "\($0)%" } ?? "—", accent: .white)
                passportMetric("Cycles", "\(data.cycleCount.formatted()) / \(data.designCycles.formatted())", accent: .white)
            }

            HStack(spacing: 12) {
                passportMetric("Capacity", "\(data.fullCapacitymAh.formatted()) / \(data.designCapacitymAh.formatted()) mAh", accent: .white)
                passportMetric("Energy", String(format: "%.1f / %.1f Wh", data.fullCapacityWh, data.designCapacityWh), accent: .white)
            }

            HStack(spacing: 12) {
                passportMetric("Battery Age", data.batteryAge, accent: .white)
                passportMetric("Cell Spread", data.cellDeltaMV.map { "Δ \($0) mV" } ?? "—", accent: (data.cellDeltaMV ?? 0) < 20 ? Color(red: 0.16, green: 0.80, blue: 0.44) : Color(red: 0.96, green: 0.62, blue: 0.04))
                passportMetric("Care Score", data.careScore.map { "\($0)/100" } ?? "—", accent: .white)
            }

            HStack {
                Text("Generated locally by VoltBar · No serials or identifiers included")
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.45))
                Spacer()
            }
        }
        .padding(24)
        .frame(width: 480)
        .background(
            LinearGradient(
                colors: [Color(red: 0.09, green: 0.12, blue: 0.18), Color(red: 0.05, green: 0.07, blue: 0.11)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(0.24), Color.white.opacity(0.06)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        )
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func passportMetric(_ label: String, _ value: String, accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label.uppercased())
                .font(.system(size: 9, weight: .semibold))
                .tracking(0.5)
                .foregroundStyle(.white.opacity(0.52))
            Text(value)
                .font(.system(size: 13.5, weight: .bold, design: .rounded))
                .foregroundStyle(accent)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}
