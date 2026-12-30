import AppKit
import Foundation
import IOKit
import UniformTypeIdentifiers
import VoltBarCore

/// Privacy-safe diagnostic exporter with serial/UUID/webhook redaction and an in-memory error ring buffer.
enum DiagnosticsExporter {
    private static var recentErrors: [String] = []
    private static let lock = NSLock()
    private static let maxErrors = 30

    private static let redactedKeys: Set<String> = [
        "serial", "batteryserialnumber", "serialstring", "devicename", "uuid",
        "guid", "address", "deviceaddress", "uniqueid", "barcode", "kioplatformuuid"
    ]

    static func recordWarning(_ message: String) {
        lock.lock()
        let ts = ISO8601DateFormatter().string(from: Date())
        recentErrors.append("[\(ts)] \(message)")
        if recentErrors.count > maxErrors {
            recentErrors.removeFirst(recentErrors.count - maxErrors)
        }
        lock.unlock()
    }

    static func copyAnonymizedMarkdown(snapshot: BatterySnapshot, settings: AppSettings, nvmeReadable: Bool) {
        let ver = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? VoltBarVersion.marketing
        let build = (Bundle.main.infoDictionary?["CFBundleVersion"] as? String) ?? VoltBarVersion.build
        let model = hardwareModel()
        let osVer = ProcessInfo.processInfo.operatingSystemVersionString
        let chip = chipBrand()
        let fullmAh = snapshot.rawMaxCapacitymAh > 0 ? snapshot.rawMaxCapacitymAh : snapshot.nominalCapacitymAh
        let adp = snapshot.isPluggedIn
            ? snapshot.adapter.map { "\($0.watts)W / \(String(format: "%.1fV", $0.voltageV)) / \(String(format: "%.2fA", $0.amperageA))" } ?? "Connected"
            : "Unplugged"
        let md = """
        ### VoltBar Diagnostics
        - **App:** VoltBar v\(ver) (build \(build)) · Mode: `\(settings.interfaceMode.rawValue)` · Style: `\(settings.menuBarIconStyle.rawValue)`
        - **System:** `\(model)` · \(chip) · macOS \(osVer)
        - **Battery:** \(snapshot.percent)% · \(snapshot.statusLabel) · Health: \(snapshot.headlineHealthPercent.map { "\($0)%" } ?? "—") · Cycles: \(snapshot.cycleCount) · Capacity: \(fullmAh)/\(snapshot.designCapacitymAh) mAh
        - **Adapter & PDOs:** \(adp) · Negotiated PDOs: \(snapshot.usbPDRails.count)
        - **Hardware:** Fans: \(snapshot.fanCount > 0 ? "\(snapshot.fanCount)" : "\(snapshot.fanRPMs.count)") · SMC Readable: \(snapshot.smcAvailable ? "Yes" : "No") · NVMe SMART Readable: \(nvmeReadable ? "Yes" : "No") · External Displays: \(max(0, NSScreen.screens.count - 1))
        - *No serials, UUIDs, usernames, hostnames, IPs, SSIDs, device names, or webhook tokens included.*
        """
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(md, forType: .string)
    }

    private static func chipBrand() -> String {
        var size = 0
        sysctlbyname("machdep.cpu.brand_string", nil, &size, nil, 0)
        guard size > 0 else { return "Apple Silicon" }
        var buf = [CChar](repeating: 0, count: size)
        sysctlbyname("machdep.cpu.brand_string", &buf, &size, nil, 0)
        return String(cString: buf)
    }

    static func exportInteractive(snapshot: BatterySnapshot, completion: @escaping (String) -> Void) {
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd"
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "VoltBar-Diagnostics-\(df.string(from: Date())).txt"
        panel.allowedContentTypes = [.plainText]
        guard panel.runModal() == .OK, let url = panel.url else { return }

        let report = generateReport(snapshot: snapshot)
        do {
            try report.write(to: url, atomically: true, encoding: .utf8)
            completion("Saved \(url.lastPathComponent)")
        } catch {
            completion("Export failed")
        }
    }

    static func generateReport(snapshot: BatterySnapshot) -> String {
        let ver = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? VoltBarVersion.marketing
        let build = (Bundle.main.infoDictionary?["CFBundleVersion"] as? String) ?? VoltBarVersion.build
        let model = hardwareModel()
        let osVer = ProcessInfo.processInfo.operatingSystemVersionString
        let arch = "arm64"

        var lines: [String] = []
        lines.append("=== VoltBar Diagnostics (Privacy-Redacted) ===")
        lines.append("Generated: \(ISO8601DateFormatter().string(from: Date()))")
        lines.append("VoltBar: v\(ver) (build \(build))")
        lines.append("macOS: \(osVer)")
        lines.append("Hardware: \(model) (\(arch))")
        lines.append("")

        lines.append("--- Active Preferences (vb.*, webhooks & secrets excluded) ---")
        let prefs = UserDefaults.standard.dictionaryRepresentation()
        for key in prefs.keys.sorted() where key.hasPrefix("vb.") {
            let lower = key.lowercased()
            if lower.contains("webhook") || lower.contains("script") || lower.contains("pending") || lower.contains("instance") {
                continue
            }
            lines.append("\(key) = \(prefs[key] ?? "")")
        }
        lines.append("")

        lines.append("--- AppleSMC Status ---")
        lines.append("SMC Available: \(snapshot.smcAvailable)")
        lines.append("B0AC (current): \(snapshot.smcAmperageA != nil ? "readable" : "unavailable")")
        lines.append("B0AV (voltage): \(snapshot.smcVoltageV != nil ? "readable" : "unavailable")")
        lines.append("System Power (PSTR/PDTR/PD0R): \(snapshot.smcSystemPowerW != nil ? "readable" : "unavailable")")
        lines.append("Thermistors (TB0T-TB2T): \(snapshot.smcTemperatureC != nil ? "readable" : "unavailable")")
        lines.append("Fans (F0Ac/F1Ac): \(snapshot.fanRPMs.isEmpty ? "none / 0 RPM" : "\(snapshot.fanRPMs.count) active")")
        lines.append("")

        lines.append("--- AppleSmartBattery (Redacted) ---")
        if let dump = redactedSmartBatteryDump() {
            lines.append(dump)
        } else {
            lines.append("(unavailable)")
        }
        lines.append("")

        lines.append("--- Recent Warnings / Errors (last \(maxErrors)) ---")
        lock.lock()
        let errs = recentErrors
        lock.unlock()
        if errs.isEmpty {
            lines.append("(none)")
        } else {
            lines.append(contentsOf: errs)
        }

        return lines.joined(separator: "\n")
    }

    static func redactedSmartBatteryDump() -> String? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        var propsRef: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(service, &propsRef, kCFAllocatorDefault, 0) == KERN_SUCCESS,
              let dict = propsRef?.takeRetainedValue() as? [String: Any] else {
            return nil
        }
        let cleaned = redact(dict)
        return "\(cleaned)"
    }

    static func redact(_ value: Any) -> Any {
        if let dict = value as? [String: Any] {
            var out: [String: Any] = [:]
            for (k, v) in dict {
                let lower = k.lowercased()
                if redactedKeys.contains(lower) || lower.contains("serial") || lower.contains("uuid") || lower.contains("devicename") {
                    out[k] = "<REDACTED>"
                } else {
                    out[k] = redact(v)
                }
            }
            return out
        }
        if let arr = value as? [Any] {
            return arr.map { redact($0) }
        }
        if value is Data {
            return "<DATA>"
        }
        return value
    }

    private static func hardwareModel() -> String {
        var size: Int = 0
        sysctlbyname("hw.model", nil, &size, nil, 0)
        guard size > 0 else { return "Mac" }
        var buf = [CChar](repeating: 0, count: size)
        sysctlbyname("hw.model", &buf, &size, nil, 0)
        return String(cString: buf)
    }
}
