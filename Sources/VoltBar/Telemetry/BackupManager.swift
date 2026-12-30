import AppKit
import Foundation
import UniformTypeIdentifiers

/// Exports and restores VoltBar preferences, daily health logs, charger profiles, and automation rules.
enum BackupManager {
    struct BackupPayload: Codable {
        var schemaVersion: Int
        var exportedAt: Date
        var preferences: [String: CodableValue]
        var healthLog: [HealthLogEntry]
        var adapterProfiles: [AdapterProfile]
        var webhookRules: [WebhookRule]

        enum CodingKeys: String, CodingKey {
            case schemaVersion = "schema_version"
            case exportedAt = "exported_at"
            case preferences
            case healthLog = "health_log"
            case adapterProfiles = "adapter_profiles"
            case webhookRules = "webhook_rules"
        }
    }

    enum CodableValue: Codable {
        case bool(Bool)
        case int(Int)
        case double(Double)
        case string(String)
        case stringArray([String])

        init?(any value: Any) {
            if let b = value as? Bool { self = .bool(b); return }
            // Distinguish CFBoolean from NSNumber before checking numeric types
            if let n = value as? NSNumber {
                if CFGetTypeID(n) == CFBooleanGetTypeID() {
                    self = .bool(n.boolValue)
                } else if floor(n.doubleValue) == n.doubleValue {
                    self = .int(n.intValue)
                } else {
                    self = .double(n.doubleValue)
                }
                return
            }
            if let s = value as? String { self = .string(s); return }
            if let arr = value as? [String] { self = .stringArray(arr); return }
            return nil
        }

        var foundationValue: Any {
            switch self {
            case .bool(let b): return b
            case .int(let i): return i
            case .double(let d): return d
            case .string(let s): return s
            case .stringArray(let a): return a
            }
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.singleValueContainer()
            if let b = try? c.decode(Bool.self) { self = .bool(b); return }
            if let i = try? c.decode(Int.self) { self = .int(i); return }
            if let d = try? c.decode(Double.self) { self = .double(d); return }
            if let s = try? c.decode(String.self) { self = .string(s); return }
            if let a = try? c.decode([String].self) { self = .stringArray(a); return }
            throw DecodingError.dataCorruptedError(in: c, debugDescription: "Unsupported preference value")
        }

        func encode(to encoder: Encoder) throws {
            var c = encoder.singleValueContainer()
            switch self {
            case .bool(let b): try c.encode(b)
            case .int(let i): try c.encode(i)
            case .double(let d): try c.encode(d)
            case .string(let s): try c.encode(s)
            case .stringArray(let a): try c.encode(a)
            }
        }
    }

    static func exportBackup(
        healthLog: HealthLogStore,
        adapterProfiles: AdapterProfileStore,
        webhooks: WebhookManager,
        includeCredentials: Bool = false,
        completion: @escaping (String) -> Void
    ) {
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd"
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "VoltBar-Preset-\(df.string(from: Date())).json"
        panel.allowedContentTypes = [.json]
        let checkBox = NSButton(checkboxWithTitle: "Include webhook tokens, URLs & Companion PIN", target: nil, action: nil)
        checkBox.state = includeCredentials ? .on : .off
        panel.accessoryView = checkBox
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let keepSecrets = checkBox.state == .on

        var prefs: [String: CodableValue] = [:]
        let secretKeys: Set<String> = [
            "vb.pushToken", "vb.pushEndpointOrTopic", "vb.pushChatOrUserID",
            "vb.companionServerPin", "vb.smartPlugOffTarget", "vb.smartPlugOnTarget"
        ]
        for (k, v) in UserDefaults.standard.dictionaryRepresentation() where k.hasPrefix("vb.") {
            // Skip transient internal snapshots
            if k == "vb.pendingSleepSnapshot" || k == "vb.localSyncInstanceID" || k == "vb.calibrationState" { continue }
            if !keepSecrets && secretKeys.contains(k) { continue }
            if let cv = CodableValue(any: v) {
                prefs[k] = cv
            }
        }

        let configuredHooks = keepSecrets ? webhooks.rules.filter {
            $0.enabled || !$0.url.trimmingCharacters(in: .whitespaces).isEmpty || !$0.scriptPath.trimmingCharacters(in: .whitespaces).isEmpty
        } : []

        let payload = BackupPayload(
            schemaVersion: 1,
            exportedAt: Date(),
            preferences: prefs,
            healthLog: healthLog.entries,
            adapterProfiles: adapterProfiles.profiles,
            webhookRules: configuredHooks
        )

        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]

        do {
            let data = try enc.encode(payload)
            try data.write(to: url, options: .atomic)
            completion("Exported backup (\(healthLog.entries.count) health records)")
        } catch {
            completion("Export failed")
        }
    }

    static func importBackup(
        settings: AppSettings,
        healthLog: HealthLogStore,
        adapterProfiles: AdapterProfileStore,
        webhooks: WebhookManager,
        completion: @escaping (String) -> Void
    ) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }

        do {
            let data = try Data(contentsOf: url)
            let dec = JSONDecoder()
            dec.dateDecodingStrategy = .iso8601
            let payload = try dec.decode(BackupPayload.self, from: data)
            guard payload.schemaVersion == 1 else {
                completion("Unsupported backup version")
                return
            }

            let defaults = UserDefaults.standard
            for (k, v) in payload.preferences where k.hasPrefix("vb.") {
                defaults.set(v.foundationValue, forKey: k)
            }
            settings.reloadFromDefaults()

            let mergedCount = healthLog.mergeEntries(payload.healthLog)
            if !payload.adapterProfiles.isEmpty {
                adapterProfiles.replaceProfiles(payload.adapterProfiles)
            }
            if !payload.webhookRules.isEmpty {
                webhooks.replaceRules(payload.webhookRules)
            }
            completion("Restored settings + \(mergedCount) health records")
        } catch {
            completion("Invalid backup file")
        }
    }
}
