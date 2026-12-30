import Foundation

/// Persists opportunistically observed charger & cable profiles (zero extra timers).
final class AdapterProfileStore: ObservableObject {
    @Published private(set) var profiles: [AdapterProfile] = []

    private let fileURL: URL
    private var lastPluggedIn: Bool = false
    private var lastAdapterID: String? = nil

    init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent("VoltBar", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        self.fileURL = dir.appendingPathComponent("adapter_profiles.json")
        load()
    }

    init(previewProfiles: [AdapterProfile]) {
        self.fileURL = URL(fileURLWithPath: "/dev/null")
        self.profiles = previewProfiles
    }

    func clearAll() {
        profiles.removeAll()
        lastAdapterID = nil
        try? FileManager.default.removeItem(at: fileURL)
    }

    func record(snapshot: BatterySnapshot) {
        guard snapshot.isPluggedIn, let adapter = snapshot.adapter, (adapter.watts > 0 || !adapter.name.isEmpty) else {
            lastPluggedIn = false
            lastAdapterID = nil
            return
        }

        let id = Self.profileID(for: adapter)
        let isNewSession = !lastPluggedIn || lastAdapterID != id
        lastPluggedIn = true
        lastAdapterID = id

        let observedInputW = snapshot.powerTelemetry?.negotiatedInputW
            ?? (snapshot.batteryPowerW > 0.15 ? (max(0, snapshot.smcSystemPowerW ?? 0) + snapshot.batteryPowerW) : 0)

        var changed = false
        if let idx = profiles.firstIndex(where: { $0.id == id }) {
            var p = profiles[idx]
            if isNewSession {
                p.sessionCount += 1
                changed = true
            }
            if observedInputW > p.peakObservedW + 0.1 && observedInputW <= 250.0 {
                p.peakObservedW = observedInputW
                changed = true
            }
            if snapshot.isCharging, snapshot.batteryPowerW > 0.5, let t = snapshot.effectiveTemperatureC {
                p.avgChargeTempSumC += t
                p.avgChargeTempCount += 1
                changed = true
            }
            if let vIn = snapshot.powerTelemetry?.systemVoltageInV, vIn > 4.0, vIn < 55.0 {
                p.minVoltageV = min(p.minVoltageV ?? vIn, vIn)
                p.avgVoltageSumV = (p.avgVoltageSumV ?? 0) + vIn
                p.avgVoltageCount = (p.avgVoltageCount ?? 0) + 1
                changed = true
            }
            if snapshot.isPowerDeficit || (snapshot.isCharging && snapshot.percent < 75 && adapter.watts >= 60 && observedInputW > 0 && observedInputW < Double(adapter.watts) * 0.4) {
                p.throttleDipCount = (p.throttleDipCount ?? 0) + 1
                changed = true
            }
            if snapshot.timestamp.timeIntervalSince(p.lastUsed) >= 60.0 || isNewSession {
                p.lastUsed = snapshot.timestamp
                changed = true
            }
            profiles[idx] = p
        } else {
            let cleanName = adapter.name.trimmingCharacters(in: .whitespacesAndNewlines)
            let fallbackName = adapter.watts > 0 ? "\(adapter.watts)W Adapter" : "Power Adapter"
            let label = cleanName.isEmpty ? fallbackName : cleanName
            let p = AdapterProfile(
                id: id,
                displayName: label,
                originalName: label,
                manufacturer: adapter.manufacturer,
                modelID: adapter.modelID,
                ratedWatts: adapter.watts,
                peakObservedW: (observedInputW > 0 && observedInputW <= 250.0) ? observedInputW : 0,
                avgChargeTempSumC: (snapshot.isCharging && snapshot.batteryPowerW > 0.5 ? snapshot.effectiveTemperatureC ?? 0 : 0),
                avgChargeTempCount: (snapshot.isCharging && snapshot.batteryPowerW > 0.5 && snapshot.effectiveTemperatureC != nil ? 1 : 0),
                sessionCount: 1,
                lastUsed: snapshot.timestamp
            )
            profiles.append(p)
            changed = true
        }

        if changed {
            profiles.sort { $0.lastUsed > $1.lastUsed }
            save()
        }
    }

    func rename(id: String, to newName: String) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let idx = profiles.firstIndex(where: { $0.id == id }) else { return }
        profiles[idx].displayName = trimmed
        save()
    }

    func remove(id: String) {
        profiles.removeAll { $0.id == id }
        save()
    }

    func recordPeakWatts(for adapter: PowerAdapterInfo, peakWatts: Double) {
        let id = Self.profileID(for: adapter)
        if let idx = profiles.firstIndex(where: { $0.id == id }) {
            profiles[idx].peakObservedW = max(profiles[idx].peakObservedW, peakWatts)
            profiles[idx].lastUsed = Date()
            save()
        }
    }

    func replaceProfiles(_ incoming: [AdapterProfile]) {
        var byID: [String: AdapterProfile] = [:]
        for p in incoming { byID[p.id] = p }
        for p in profiles { byID[p.id] = p }
        profiles = byID.values.sorted { $0.lastUsed > $1.lastUsed }
        save()
    }

    private static func profileID(for adapter: PowerAdapterInfo) -> String {
        let parts = [
            adapter.manufacturer ?? "",
            adapter.modelID ?? "",
            adapter.name,
            "\(adapter.watts)W"
        ]
        return parts.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            .filter { !$0.isEmpty }
            .joined(separator: "|")
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        if let decoded = try? dec.decode([AdapterProfile].self, from: data) {
            profiles = decoded.sorted { $0.lastUsed > $1.lastUsed }
        }
    }

    private func save() {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        enc.outputFormatting = [.sortedKeys]
        if let data = try? enc.encode(profiles) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }
}
