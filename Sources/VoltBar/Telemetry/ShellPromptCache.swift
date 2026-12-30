import Foundation

/// Zero-latency terminal prompt cache (`~/Library/Caches/VoltBar/status.json` + `prompt.txt`).
/// Strictly OFF by default (`vb.shellCacheEnabled`). Writes atomically with `0600` permissions — never uses `/tmp`.
enum ShellPromptCache {
    private static var lastWrittenPercent: Int = -1
    private static var lastWrittenPlugged: Bool? = nil
    private static var lastWrittenCharging: Bool? = nil
    private static var lastWrittenOnHold: Bool? = nil
    private static var lastWrittenWatts: Double = -999
    private static var lastWrittenKeepAwake: Bool? = nil

    static var cacheDir: URL {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first!
        return base.appendingPathComponent("VoltBar", isDirectory: true)
    }

    static var statusJSONURL: URL { cacheDir.appendingPathComponent("status.json") }
    static var promptTextURL: URL { cacheDir.appendingPathComponent("prompt.txt") }

    static func write(snapshot: BatterySnapshot, settings: AppSettings, keepAwakeActive: Bool) {
        guard settings.shellCacheEnabled else { return }
        let drawW = snapshot.isCharging ? snapshot.batteryPowerW : -(snapshot.smcSystemPowerW ?? abs(snapshot.batteryPowerW))
        let unchanged = snapshot.percent == lastWrittenPercent
            && snapshot.isPluggedIn == lastWrittenPlugged
            && snapshot.isCharging == lastWrittenCharging
            && snapshot.isOnHold == lastWrittenOnHold
            && keepAwakeActive == lastWrittenKeepAwake
            && abs(drawW - lastWrittenWatts) < 0.2
        guard !unchanged else { return }

        lastWrittenPercent = snapshot.percent
        lastWrittenPlugged = snapshot.isPluggedIn
        lastWrittenCharging = snapshot.isCharging
        lastWrittenOnHold = snapshot.isOnHold
        lastWrittenWatts = drawW
        lastWrittenKeepAwake = keepAwakeActive

        let dir = cacheDir
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])

        let symbol = snapshot.isCharging ? "⚡" : (snapshot.isOnHold ? "⏸" : "🔋")
        let prompt = String(format: "%@%d%% %.1fW", symbol, snapshot.percent, abs(drawW))
        let dict: [String: Any] = [
            "percent": snapshot.percent,
            "isPluggedIn": snapshot.isPluggedIn,
            "isCharging": snapshot.isCharging,
            "isOnHold": snapshot.isOnHold,
            "watts": (drawW * 10).rounded() / 10,
            "tempC": ((snapshot.effectiveTemperatureC ?? 0) * 10).rounded() / 10,
            "keepAwake": keepAwakeActive,
            "prompt": prompt
        ]

        if let json = try? JSONSerialization.data(withJSONObject: dict) {
            writeAtomicSecure(data: json, to: statusJSONURL)
        }
        writeAtomicSecure(data: Data(prompt.utf8), to: promptTextURL)
    }

    static func cleanup() {
        lastWrittenPercent = -1
        lastWrittenWatts = -999
        try? FileManager.default.removeItem(at: statusJSONURL)
        try? FileManager.default.removeItem(at: promptTextURL)
    }

    private static func writeAtomicSecure(data: Data, to url: URL) {
        try? data.write(to: url, options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
}
