import Foundation
import VoltBarCore

private let args = Array(CommandLine.arguments.dropFirst())
private let wantJSON = args.contains("--json")
private let command = args.first { !$0.hasPrefix("-") } ?? "status"

private func emitJSON<T: Encodable>(_ value: T) {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    encoder.dateEncodingStrategy = .iso8601
    if let data = try? encoder.encode(value),
       let text = String(data: data, encoding: .utf8) {
        print(text)
    }
}

private func printUsage() {
    print("""
    voltbar \(VoltBarVersion.marketing) — Read-only macOS battery & power telemetry

    Usage:
      voltbar status [--json]   Charge %, state, battery/system watts, temp, time remaining
      voltbar health [--json]   macOS/raw health %, cycles, design/full capacity, battery age
      voltbar power  [--json]   Adapter, negotiated USB-PD V/A/W, thermal state, fan RPMs
      voltbar cells  [--json]   Per-cell voltages (mV), spread delta, and lifetime stats
      voltbar --help            Show this help message
      voltbar --version         Print version
    """)
}

if args.contains("--help") || args.contains("-h") {
    printUsage()
    exit(0)
}

if args.contains("--version") || args.contains("-v") {
    print("voltbar \(VoltBarVersion.marketing)")
    exit(0)
}

let reader = HardwareTelemetryReader()
let r = reader.read()

switch command {
case "status":
    struct StatusOut: Codable {
        var percent: Int
        var plugged_in: Bool
        var charging: Bool
        var on_hold: Bool
        var power_w: Double
        var system_w: Double?
        var temp_c: Double?
        var time_remaining_min: Int?
    }
    let timeMin = r.isCharging ? r.timeToFullMinutes : (!r.isPluggedIn ? r.timeToEmptyMinutes : nil)
    let out = StatusOut(
        percent: r.percent,
        plugged_in: r.isPluggedIn,
        charging: r.isCharging,
        on_hold: r.isOnHold,
        power_w: (r.batteryPowerW * 100).rounded() / 100,
        system_w: r.smcSystemPowerW.map { ($0 * 100).rounded() / 100 },
        temp_c: r.effectiveTemperatureC.map { ($0 * 10).rounded() / 10 },
        time_remaining_min: timeMin
    )
    if wantJSON {
        emitJSON(out)
    } else {
        let stateStr = r.isOnHold ? "On Hold (AC)" : (r.isCharging ? "Charging" : (r.isPluggedIn ? "Power Adapter" : "On Battery"))
        let wStr = r.batteryPowerW > 0.15 ? String(format: "+%.1fW", r.batteryPowerW)
            : (r.batteryPowerW < -0.15 ? String(format: "-%.1fW", abs(r.batteryPowerW)) : "0.0W")
        let tStr = r.effectiveTemperatureC.map { String(format: " · %.1f°C", $0) } ?? ""
        let remStr = timeMin.map { " · \($0)m" } ?? ""
        print("\(r.percent)% · \(stateStr) · \(wStr)\(tStr)\(remStr)")
    }

case "health":
    struct HealthOut: Codable {
        var macos_health: Int?
        var raw_health: Int?
        var cycles: Int
        var design_cycle_count: Int
        var design_mah: Int
        var full_mah: Int
        var battery_age: String?
    }
    let fullMah = r.rawMaxCapacitymAh > 0 ? r.rawMaxCapacitymAh : r.nominalCapacitymAh
    let out = HealthOut(
        macos_health: r.appleHealthPercent,
        raw_health: r.rawHealthPercent,
        cycles: r.cycleCount,
        design_cycle_count: r.designCycleCount,
        design_mah: r.designCapacitymAh,
        full_mah: fullMah,
        battery_age: r.batteryAgeText
    )
    if wantJSON {
        emitJSON(out)
    } else {
        print("macOS Health: \(r.appleHealthPercent.map { "\($0)%" } ?? "—")")
        print("Raw Health:   \(r.rawHealthPercent.map { "\($0)%" } ?? "—")")
        print("Cycles:       \(r.cycleCount) / \(r.designCycleCount)")
        print("Capacity:     \(fullMah) / \(r.designCapacitymAh) mAh")
        if let age = r.batteryAgeText { print("Battery Age:  \(age)") }
    }

case "power":
    struct PowerOut: Codable {
        var adapter_name: String?
        var adapter_watts: Int?
        var negotiated_v: Double?
        var negotiated_a: Double?
        var negotiated_w: Double?
        var system_load_w: Double?
        var cable_bottleneck: Bool
        var thermal_state: String
        var fan_rpms: [Int]
    }
    let out = PowerOut(
        adapter_name: r.adapter?.name,
        adapter_watts: r.adapter?.watts,
        negotiated_v: r.powerTelemetry?.systemVoltageInV,
        negotiated_a: r.powerTelemetry?.systemCurrentInA,
        negotiated_w: r.powerTelemetry?.negotiatedInputW,
        system_load_w: r.powerTelemetry?.systemLoadW ?? r.smcSystemPowerW,
        cable_bottleneck: r.isCableBottlenecked,
        thermal_state: r.thermalStateName,
        fan_rpms: r.fanRPMs
    )
    if wantJSON {
        emitJSON(out)
    } else {
        if let a = r.adapter, r.isPluggedIn {
            print("Adapter:      \(a.name) (\(a.watts)W)")
        } else {
            print("Adapter:      Not connected")
        }
        if let v = r.powerTelemetry?.systemVoltageInV, let a = r.powerTelemetry?.systemCurrentInA {
            print(String(format: "USB-PD Input: %.1fV × %.2fA (%.1fW)", v, a, v * a))
        }
        if r.isCableBottlenecked {
            print("Hint:         Input capped at 60W — check USB-C cable rating")
        }
        print("Thermal:      \(r.thermalStateName)")
        if !r.fanRPMs.isEmpty {
            print("Fans:         \(r.fanRPMs.map { "\($0) RPM" }.joined(separator: ", "))")
        }
    }

case "cells":
    struct CellsOut: Codable {
        var cell_voltages_mv: [Int]
        var delta_mv: Int?
        var balance_status: String?
        var lifetime: LifetimeStats?
    }
    let out = CellsOut(
        cell_voltages_mv: r.cellVoltages?.millivolts ?? [],
        delta_mv: r.cellVoltages?.deltaMV,
        balance_status: r.cellVoltages?.status.rawValue,
        lifetime: r.lifetimeStats
    )
    if wantJSON {
        emitJSON(out)
    } else {
        if let cells = r.cellVoltages {
            let line = cells.millivolts.enumerated().map { "C\($0.offset + 1): \(String(format: "%.3fV", Double($0.element) / 1000.0))" }.joined(separator: "  ")
            print("Cells:        \(line)")
            print("Spread:       \(cells.deltaMV) mV (\(cells.status.rawValue))")
        } else {
            print("Cells:        Unavailable on this Mac")
        }
        if let lt = r.lifetimeStats {
            if let hrs = lt.totalOperatingHours { print("Operating:    \(hrs) hrs") }
            if let hi = lt.maxTemperatureC { print(String(format: "Max Temp:     %.1f°C", hi)) }
            if let lo = lt.minTemperatureC { print(String(format: "Min Temp:     %.1f°C", lo)) }
            if let mc = lt.maxChargeCurrentA { print(String(format: "Max Charge:   %.1f A", mc)) }
            if let md = lt.maxDischargeCurrentA { print(String(format: "Max Disch:    %.1f A", md)) }
        }
    }

default:
    printUsage()
    exit(1)
}
