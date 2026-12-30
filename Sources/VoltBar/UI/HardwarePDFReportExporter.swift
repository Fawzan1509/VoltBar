import AppKit
import Charts
import SwiftUI
import UniformTypeIdentifiers

/// Exports a clean, vector-sharp 1-page printable US Letter PDF hardware report.
/// Strictly omits serial numbers, hardware UUIDs, local usernames, and hostnames.
@MainActor
enum HardwarePDFReportExporter {
    static func exportInteractive(
        snapshot: BatterySnapshot,
        careScore: BatteryCareScore?,
        healthEntries: [HealthLogEntry],
        ssdInfo: NVMeSMARTInfo?,
        tempUnit: TempUnit
    ) {
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd"
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "VoltBar-Hardware-Report-\(df.string(from: Date())).pdf"
        panel.allowedContentTypes = [.pdf]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        _ = writePDF(
            to: url,
            snapshot: snapshot,
            careScore: careScore,
            healthEntries: healthEntries,
            ssdInfo: ssdInfo,
            tempUnit: tempUnit
        )
    }

    static func writePDF(
        to url: URL,
        snapshot: BatterySnapshot,
        careScore: BatteryCareScore?,
        healthEntries: [HealthLogEntry],
        ssdInfo: NVMeSMARTInfo?,
        tempUnit: TempUnit
    ) -> Bool {
        let data = BatteryPassportExporter.buildData(snapshot: snapshot, careScore: careScore)
        let chip = chipBrandString()
        let osVer = ProcessInfo.processInfo.operatingSystemVersionString
        let recentEntries = Array(healthEntries.suffix(30))

        let reportView = HardwarePDFPageView(
            data: data,
            chipName: chip,
            osVersion: osVer,
            healthEntries: recentEntries,
            ssdInfo: ssdInfo,
            tempText: snapshot.effectiveTemperatureC.map { tempUnit.format($0, decimals: 1) } ?? "—"
        )

        var mediaBox = CGRect(x: 0, y: 0, width: 612, height: 792) // US Letter
        guard let consumer = CGDataConsumer(url: url as CFURL),
              let ctx = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else {
            return false
        }

        let renderer = ImageRenderer(content: reportView)
        renderer.render { _, renderContent in
            ctx.beginPDFPage(nil)
            renderContent(ctx)
            ctx.endPDFPage()
        }
        ctx.closePDF()
        return true
    }

    private static func chipBrandString() -> String {
        var size = 0
        sysctlbyname("machdep.cpu.brand_string", nil, &size, nil, 0)
        guard size > 0 else { return "Apple Silicon" }
        var buf = [CChar](repeating: 0, count: size)
        sysctlbyname("machdep.cpu.brand_string", &buf, &size, nil, 0)
        return String(cString: buf)
    }
}

private struct HardwarePDFPageView: View {
    var data: BatteryPassportExporter.PassportData
    var chipName: String
    var osVersion: String
    var healthEntries: [HealthLogEntry]
    var ssdInfo: NVMeSMARTInfo?
    var tempText: String

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("VoltBar Hardware Report")
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .foregroundStyle(.black)
                    Text("\(data.modelName) · \(chipName) · macOS \(osVersion)")
                        .font(.system(size: 11))
                        .foregroundStyle(.gray)
                }
                Spacer()
                Text(data.generatedDate.formatted(date: .long, time: .omitted))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.gray)
            }

            Divider()

            Text("BATTERY HEALTH SUMMARY")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.gray)

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                pdfCell("macOS Health", data.macosHealth.map { "\($0)%" } ?? "—")
                pdfCell("Raw Health", data.rawHealth.map { "\($0)%" } ?? "—")
                pdfCell("Cycle Count", "\(data.cycleCount.formatted()) / \(data.designCycles.formatted())")
                pdfCell("Full / Design (mAh)", "\(data.fullCapacitymAh.formatted()) / \(data.designCapacitymAh.formatted())")
                pdfCell("Full / Design (Wh)", String(format: "%.1f / %.1f Wh", data.fullCapacityWh, data.designCapacityWh))
                pdfCell("Battery Age", data.batteryAge)
                pdfCell("Cell Spread", data.cellDeltaMV.map { "Δ \($0) mV" } ?? "—")
                pdfCell("7-Day Care Score", data.careScore.map { "\($0) / 100" } ?? "—")
                pdfCell("Temperature", tempText)
            }

            if healthEntries.count >= 2 {
                VStack(alignment: .leading, spacing: 8) {
                    Text("30-DAY HEALTH TREND")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.gray)
                    let pts = healthEntries.compactMap { e -> (String, Int)? in
                        guard let h = e.displayHealth else { return nil }
                        return (e.date, h)
                    }
                    let lo = max(50, (pts.map(\.1).min() ?? 80) - 3)
                    let hi = min(100, (pts.map(\.1).max() ?? 100) + 1)
                    Chart(pts, id: \.0) { item in
                        LineMark(x: .value("Date", item.0), y: .value("Health", item.1))
                            .foregroundStyle(Color(red: 0.08, green: 0.65, blue: 0.34))
                            .lineStyle(StrokeStyle(lineWidth: 2))
                    }
                    .chartYScale(domain: lo...max(lo + 2, hi))
                    .chartXAxis(.hidden)
                    .frame(height: 120)
                    .padding(10)
                    .background(Color(white: 0.96), in: RoundedRectangle(cornerRadius: 8))
                }
            }

            if let ssd = ssdInfo {
                VStack(alignment: .leading, spacing: 8) {
                    Text("INTERNAL NVME SSD HEALTH")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.gray)
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        pdfCell("Life Remaining", "\(ssd.remainingHealthPercent)%")
                        pdfCell("Total Written (TBW)", String(format: "%.1f TB", ssd.totalWrittenTB))
                        pdfCell("Power-On Hours", "\(ssd.powerOnHours.formatted()) hrs")
                    }
                }
            }

            Spacer()
            Divider()
            Text("Privacy-safe report generated locally by VoltBar. Serial numbers, hardware UUIDs, hostnames, and usernames are omitted.")
                .font(.system(size: 9))
                .foregroundStyle(.gray)
        }
        .padding(44)
        .frame(width: 612, height: 792)
        .background(Color.white)
    }

    private func pdfCell(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(.gray)
            Text(value)
                .font(.system(size: 13.5, weight: .bold, design: .rounded))
                .foregroundStyle(.black)
                .monospacedDigit()
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(white: 0.95), in: RoundedRectangle(cornerRadius: 8))
    }
}
