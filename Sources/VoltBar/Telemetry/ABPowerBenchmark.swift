import AppKit
import Foundation

struct ABBenchmarkPhaseResult: Equatable {
    var label: String
    var avgWatts: Double
    var peakWatts: Double
    var startTempC: Double?
    var endTempC: Double?
    var durationSeconds: Int

    var tempDeltaC: Double? {
        guard let s = startTempC, let e = endTempC else { return nil }
        return e - s
    }
}

struct ABBenchmarkComparison: Equatable {
    var setupA: ABBenchmarkPhaseResult
    var setupB: ABBenchmarkPhaseResult
    var remainingWh: Double

    var wattSavings: Double { setupA.avgWatts - setupB.avgWatts }
    var savingsPercent: Double {
        guard setupA.avgWatts > 0.2 else { return 0 }
        return (wattSavings / setupA.avgWatts) * 100.0
    }

    var winnerLabel: String {
        if abs(wattSavings) < 0.2 { return "Tie" }
        return wattSavings > 0 ? setupB.label : setupA.label
    }

    var runtimeGainMinutes: Int? {
        guard remainingWh > 1.0, setupA.avgWatts > 0.5, setupB.avgWatts > 0.5 else { return nil }
        let minsA = (remainingWh / setupA.avgWatts) * 60.0
        let minsB = (remainingWh / setupB.avgWatts) * 60.0
        return Int((abs(minsB - minsA)).rounded())
    }

    var summaryText: String {
        let absSave = abs(wattSavings)
        let absPct = abs(savingsPercent)
        if absSave < 0.2 {
            return String(format: "%@ (%.1fW) ≈ %@ (%.1fW)", setupA.label, setupA.avgWatts, setupB.label, setupB.avgWatts)
        }
        let gainPart = runtimeGainMinutes.map { m -> String in
            let h = m / 60
            let rem = m % 60
            return h > 0 ? " → +\(h)h \(rem)m runtime" : " → +\(rem)m runtime"
        } ?? ""
        return String(format: "%@ saves %.1fW (−%.0f%%)%@", winnerLabel, absSave, absPct, gainPart)
    }
}

/// Interactive 30s/60s A/B power benchmark comparing two workloads/settings cleanly.
/// Invalidates its timer on completion, cancel, sleep, or deinit.
final class ABPowerBenchmark: ObservableObject {
    enum Phase: Equatable {
        case idle
        case measuringA
        case readyForB
        case measuringB
        case finished
    }

    @Published var durationSeconds: Int = 60
    @Published var labelA: String = "Setup A"
    @Published var labelB: String = "Setup B"
    @Published private(set) var phase: Phase = .idle
    @Published private(set) var elapsedSeconds: Int = 0
    @Published private(set) var liveWatts: Double = 0
    @Published private(set) var resultA: ABBenchmarkPhaseResult? = nil
    @Published private(set) var comparison: ABBenchmarkComparison? = nil

    private var timer: Timer?
    private var samples: [Double] = []
    private var startTemp: Double?
    private var lastTemp: Double?
    private var sleepObserver: NSObjectProtocol?

    var progress: Double {
        guard durationSeconds > 0 else { return 0 }
        return min(1.0, Double(elapsedSeconds) / Double(durationSeconds))
    }

    init() {
        sleepObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.willSleepNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.cancel()
        }
    }

    deinit {
        timer?.invalidate()
        if let o = sleepObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(o)
        }
    }

    func startPhaseA(snapshotProvider: @escaping () -> BatterySnapshot) {
        comparison = nil
        resultA = nil
        beginSampling(phase: .measuringA, snapshotProvider: snapshotProvider)
    }

    func startPhaseB(snapshotProvider: @escaping () -> BatterySnapshot) {
        guard resultA != nil else { return }
        beginSampling(phase: .measuringB, snapshotProvider: snapshotProvider)
    }

    func cancel() {
        timer?.invalidate()
        timer = nil
        samples.removeAll()
        elapsedSeconds = 0
        if phase == .measuringA || phase == .measuringB || phase == .readyForB {
            phase = .idle
        }
    }

    func copyResult() {
        guard let c = comparison else { return }
        let text = """
        VoltBar A/B Power Benchmark
        \(c.setupA.label): avg \(String(format: "%.1fW", c.setupA.avgWatts)), peak \(String(format: "%.1fW", c.setupA.peakWatts))
        \(c.setupB.label): avg \(String(format: "%.1fW", c.setupB.avgWatts)), peak \(String(format: "%.1fW", c.setupB.peakWatts))
        \(c.summaryText)
        """
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    private func beginSampling(phase targetPhase: Phase, snapshotProvider: @escaping () -> BatterySnapshot) {
        timer?.invalidate()
        phase = targetPhase
        elapsedSeconds = 0
        samples = []
        let initial = snapshotProvider()
        startTemp = initial.effectiveTemperatureC
        lastTemp = initial.effectiveTemperatureC

        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self else { return }
            let snap = snapshotProvider()
            let w = snap.smcSystemPowerW ?? snap.powerBudgetCurrentDrawW
            self.samples.append(max(0, w))
            self.liveWatts = w
            self.lastTemp = snap.effectiveTemperatureC
            self.elapsedSeconds += 1

            if self.elapsedSeconds >= self.durationSeconds {
                self.finishCurrentPhase(remainingWh: (Double(snap.currentChargemAh) * snap.effectiveVoltageV) / 1000.0)
            }
        }
    }

    private func finishCurrentPhase(remainingWh: Double) {
        timer?.invalidate()
        timer = nil
        let count = max(1, samples.count)
        let avg = samples.reduce(0, +) / Double(count)
        let peak = samples.max() ?? avg
        let res = ABBenchmarkPhaseResult(
            label: phase == .measuringA ? labelA : labelB,
            avgWatts: avg,
            peakWatts: peak,
            startTempC: startTemp,
            endTempC: lastTemp,
            durationSeconds: elapsedSeconds
        )

        if phase == .measuringA {
            resultA = res
            phase = .readyForB
        } else if phase == .measuringB, let a = resultA {
            comparison = ABBenchmarkComparison(setupA: a, setupB: res, remainingWh: remainingWh)
            phase = .finished
        }
    }
}
