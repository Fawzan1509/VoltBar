import Foundation
import IOKit

public struct SMCTelemetry {
    public var available: Bool = false
    public var batteryCurrentA: Double?
    public var batteryVoltageV: Double?
    public var systemPowerW: Double?
    public var batteryTempC: Double?
    public var fanRPMs: [Int] = []
    public var fanCount: Int = 0
    public var fans: [FanReading] = []
    public var thermalSensors: [ThermalSensorReading] = []
    public init() {}
}

/// Safe, read-only AppleSMC reader for battery current/voltage, system power, battery thermistors, and fan RPMs.
public final class SMCReader {
    private static let kSMCKernelIndex: UInt32 = 2
    private static let kSMCCmdReadKeyInfo: UInt8 = 9
    private static let kSMCCmdReadBytes: UInt8 = 5
    private static let kStructSize = 80

    private static let sysPowerKeys = ["PSTR", "PDTR", "PD0R"]
    private static let tempKeys = ["TB0T", "TB1T", "TB2T"]
    private static let fanKeys = ["F0Ac", "F1Ac"]

    private let lock = NSLock()
    private var conn: io_connect_t = 0
    private var keyInfoCache: [String: (size: UInt32, type: UInt32)] = [:]
    private var consecutiveFailures: Int = 0
    private var preferredPowerKeyIndex: Int = 0
    private let maxFailures = 5

    public init() {}

    deinit {
        close()
    }

    public func read() -> SMCTelemetry {
        lock.lock()
        defer { lock.unlock() }
        var out = SMCTelemetry()
        guard consecutiveFailures < maxFailures else { return out }
        guard ensureOpenLocked() else {
            consecutiveFailures = maxFailures
            return out
        }
        out.available = true

        if let mA = readInt16(key: "B0AC", signed: true) {
            out.batteryCurrentA = Double(mA) / 1000.0
        }
        if let mV = readInt16(key: "B0AV", signed: false), mV > 0 {
            out.batteryVoltageV = Double(mV) / 1000.0
        }
        out.systemPowerW = readSystemPower()
        out.batteryTempC = readBatteryTemp()
        let fanDetails = readFanDetails()
        out.fanCount = fanDetails.count
        out.fans = fanDetails.fans
        out.fanRPMs = fanDetails.fans.map(\.rpm).filter { $0 > 0 }
        out.thermalSensors = readThermalSensors()

        if out.batteryCurrentA == nil && out.batteryVoltageV == nil && out.systemPowerW == nil && out.batteryTempC == nil {
            consecutiveFailures += 1
            if consecutiveFailures >= maxFailures {
                closeLocked()
            }
        } else {
            consecutiveFailures = 0
        }
        return out
    }

    private func ensureOpenLocked() -> Bool {
        if conn != 0 { return true }
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != 0 else { return false }
        defer { IOObjectRelease(service) }
        var newConn: io_connect_t = 0
        let kr = IOServiceOpen(service, mach_task_self_, 0, &newConn)
        guard kr == KERN_SUCCESS, newConn != 0 else { return false }
        conn = newConn
        return true
    }

    public func close() {
        lock.lock()
        defer { lock.unlock() }
        closeLocked()
    }

    private func closeLocked() {
        if conn != 0 {
            IOServiceClose(conn)
            conn = 0
        }
    }

    private func fourCC(_ s: String) -> UInt32 {
        var val: UInt32 = 0
        for b in s.utf8.prefix(4) {
            val = (val << 8) | UInt32(b)
        }
        return val
    }

    private func callSMC(_ input: [UInt8]) -> [UInt8]? {
        for attempt in 0..<2 {
            var outBuf = [UInt8](repeating: 0, count: Self.kStructSize)
            var outSize = Self.kStructSize
            let kr = input.withUnsafeBytes { inPtr in
                outBuf.withUnsafeMutableBytes { outPtr in
                    IOConnectCallStructMethod(
                        conn,
                        Self.kSMCKernelIndex,
                        inPtr.baseAddress,
                        Self.kStructSize,
                        outPtr.baseAddress,
                        &outSize
                    )
                }
            }
            if kr == KERN_SUCCESS {
                return outBuf[40] == 0 ? outBuf : nil
            }
            // Recover once from an invalidated/stale port after sleep or SMC reset.
            if attempt == 0 && (kr == kIOReturnNotOpen || kr == kIOReturnInvalid || kr == kIOReturnNotAttached || kr == kIOReturnBadArgument) {
                closeLocked()
                guard ensureOpenLocked() else { return nil }
                continue
            }
            return nil
        }
        return nil
    }

    private func writeUInt32(_ buf: inout [UInt8], offset: Int, value: UInt32) {
        buf[offset + 0] = UInt8(truncatingIfNeeded: value)
        buf[offset + 1] = UInt8(truncatingIfNeeded: value >> 8)
        buf[offset + 2] = UInt8(truncatingIfNeeded: value >> 16)
        buf[offset + 3] = UInt8(truncatingIfNeeded: value >> 24)
    }

    private func readUInt32(_ buf: [UInt8], offset: Int) -> UInt32 {
        UInt32(buf[offset + 0]) |
        (UInt32(buf[offset + 1]) << 8) |
        (UInt32(buf[offset + 2]) << 16) |
        (UInt32(buf[offset + 3]) << 24)
    }

    private func getKeyInfo(_ key: String) -> (size: UInt32, type: UInt32)? {
        if let cached = keyInfoCache[key] { return cached }
        var inBuf = [UInt8](repeating: 0, count: Self.kStructSize)
        writeUInt32(&inBuf, offset: 0, value: fourCC(key))
        inBuf[42] = Self.kSMCCmdReadKeyInfo
        guard let outBuf = callSMC(inBuf) else { return nil }
        let size = readUInt32(outBuf, offset: 28)
        let type = readUInt32(outBuf, offset: 32)
        guard size > 0 && size <= 32 else { return nil }
        let info = (size, type)
        keyInfoCache[key] = info
        return info
    }

    private func readRawBytes(_ key: String) -> (bytes: [UInt8], type: UInt32)? {
        guard let info = getKeyInfo(key) else { return nil }
        var inBuf = [UInt8](repeating: 0, count: Self.kStructSize)
        writeUInt32(&inBuf, offset: 0, value: fourCC(key))
        writeUInt32(&inBuf, offset: 28, value: info.size)
        inBuf[42] = Self.kSMCCmdReadBytes
        guard let outBuf = callSMC(inBuf) else { return nil }
        let end = 48 + Int(info.size)
        guard end <= outBuf.count else { return nil }
        return (Array(outBuf[48..<end]), info.type)
    }

    private func readInt16(key: String, signed: Bool) -> Int? {
        guard let res = readRawBytes(key), res.bytes.count >= 2 else { return nil }
        let expected = fourCC(signed ? "si16" : "ui16")
        guard res.type == expected else { return nil }
        let raw = UInt16(res.bytes[0]) | (UInt16(res.bytes[1]) << 8)
        return signed ? Int(Int16(bitPattern: raw)) : Int(raw)
    }

    private func readNumeric(key: String) -> Double? {
        guard let res = readRawBytes(key) else { return nil }
        let fltType = fourCC("flt ")
        let ioftType = fourCC("ioft")
        let sp78Type = fourCC("sp78")
        let fpe2Type = fourCC("fpe2")
        let ui16Type = fourCC("ui16")

        if res.type == fltType, res.bytes.count >= 4 {
            let bits = UInt32(res.bytes[0]) |
                       (UInt32(res.bytes[1]) << 8) |
                       (UInt32(res.bytes[2]) << 16) |
                       (UInt32(res.bytes[3]) << 24)
            let val = Double(Float(bitPattern: bits))
            return val.isFinite ? val : nil
        }
        if res.type == ioftType, res.bytes.count >= 8 {
            var val: UInt64 = 0
            for i in 0..<8 {
                val |= UInt64(res.bytes[i]) << (UInt64(i) * 8)
            }
            return Double(val) / 65536.0
        }
        if res.type == sp78Type, res.bytes.count >= 2 {
            let raw = (UInt16(res.bytes[0]) << 8) | UInt16(res.bytes[1])
            return Double(Int16(bitPattern: raw)) / 256.0
        }
        if res.type == fpe2Type, res.bytes.count >= 2 {
            let raw = (UInt16(res.bytes[0]) << 8) | UInt16(res.bytes[1])
            return Double(raw) / 4.0
        }
        if res.type == ui16Type, res.bytes.count >= 2 {
            let raw = UInt16(res.bytes[0]) | (UInt16(res.bytes[1]) << 8)
            return Double(raw)
        }
        let ui8Type = fourCC("ui8 ")
        if res.type == ui8Type, let first = res.bytes.first {
            return Double(first)
        }
        return nil
    }

    private func readSystemPower() -> Double? {
        var order = [preferredPowerKeyIndex]
        for i in 0..<Self.sysPowerKeys.count where i != preferredPowerKeyIndex {
            order.append(i)
        }
        var fallback: Double?
        for idx in order {
            if let w = readNumeric(key: Self.sysPowerKeys[idx]), w >= 0, w < 2000 {
                if w > 0 {
                    preferredPowerKeyIndex = idx
                    return w
                }
                if fallback == nil { fallback = w }
            }
        }
        return fallback
    }

    private func readBatteryTemp() -> Double? {
        var vals: [Double] = []
        for k in Self.tempKeys {
            if let t = readNumeric(key: k), t > 0, t < 80 {
                vals.append(t)
            }
        }
        guard !vals.isEmpty else { return nil }
        return vals.reduce(0, +) / Double(vals.count)
    }

    private func readFanDetails() -> (count: Int, fans: [FanReading]) {
        let reportedCount = readNumeric(key: "FNum").map { Int($0.rounded()) }
        if reportedCount == 0 {
            return (0, [])
        }
        let maxToProbe = max(0, min(4, reportedCount ?? 2))
        var result: [FanReading] = []
        for idx in 0..<maxToProbe {
            let curKey = "F\(idx)Ac"
            let maxKey = "F\(idx)Mx"
            if let rpm = readNumeric(key: curKey), rpm >= 0, rpm < 15000 {
                let maxRPM = readNumeric(key: maxKey).flatMap { $0 > 500 && $0 < 20000 ? Int($0.rounded()) : nil }
                result.append(FanReading(index: idx, rpm: Int(rpm.rounded()), maxRPM: maxRPM))
            }
        }
        return (reportedCount ?? result.count, result)
    }

    private func readThermalSensors() -> [ThermalSensorReading] {
        // Known read-only Apple Silicon SMC thermal keys (defensively ignoring missing/0°C/out-of-range values).
        let candidates: [(key: String, label: String)] = [
            ("Tp09", "SoC / CPU"),
            ("Tp01", "SoC Core"),
            ("Tp05", "CPU Cluster"),
            ("Tc0P", "CPU Proximity"),
            ("Tg05", "GPU Cluster"),
            ("TH0x", "NAND / SSD"),
            ("TH0A", "SSD Flash"),
            ("TB0T", "Battery 1"),
            ("TB1T", "Battery 2"),
            ("Ts0P", "Palm Rest"),
            ("Tm0P", "Enclosure")
        ]
        var seenLabels = Set<String>()
        var readings: [ThermalSensorReading] = []
        for item in candidates {
            if let t = readNumeric(key: item.key), t > 5.0, t < 115.0 {
                // Keep first valid representative for duplicate families like Battery / SoC
                let group = item.label.components(separatedBy: " ").first ?? item.label
                if group == "SoC" || group == "CPU" || group == "SSD" || group == "NAND" {
                    let normGroup = (group == "NAND" ? "SSD" : (group == "CPU" ? "SoC" : group))
                    if seenLabels.contains(normGroup) { continue }
                    seenLabels.insert(normGroup)
                }
                readings.append(ThermalSensorReading(key: item.key, label: item.label, celsius: t))
            }
        }
        return readings
    }
}
