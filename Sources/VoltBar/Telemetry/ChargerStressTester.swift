import Foundation

/// On-demand 3-minute charger & cable stress test.
/// Runs a 1s coalesced timer only while active; automatically tears down on completion, Stop, or unplug.
final class ChargerStressTester: ObservableObject {
    @Published private(set) var isRunning: Bool = false
    @Published private(set) var elapsedSeconds: Int = 0
    @Published private(set) var lastResult: ChargerStressResult? = nil
    @Published private(set) var livePeakWatts: Double = 0

    let totalSeconds: Int = 180
    private var timer: Timer?
    private var snapshotProvider: (() -> BatterySnapshot)?
    private var onSavePeak: ((BatterySnapshot, Double) -> Void)?

    private var peakW: Double = 0
    private var voltSum: Double = 0
    private var voltCount: Int = 0
    private var minVolt: Double = .infinity
    private var maxVolt: Double = 0
    private var startTempC: Double?
    private var maxTempC: Double?
    private var wattsHistory: [Double] = []
    private var lastPluggedSnapshot: BatterySnapshot?

    deinit {
        timer?.invalidate()
        timer = nil
    }

    var progress: Double {
        guard totalSeconds > 0 else { return 0 }
        return min(1.0, Double(elapsedSeconds) / Double(totalSeconds))
    }

    func start(
        snapshotProvider: @escaping () -> BatterySnapshot,
        onSavePeak: @escaping (BatterySnapshot, Double) -> Void
    ) {
        stop(savePartial: false)
        let initial = snapshotProvider()
        guard initial.isPluggedIn else { return }

        self.snapshotProvider = snapshotProvider
        self.onSavePeak = onSavePeak
        self.isRunning = true
        self.elapsedSeconds = 0
        self.lastResult = nil
        self.peakW = 0
        self.livePeakWatts = 0
        self.voltSum = 0
        self.voltCount = 0
        self.minVolt = .infinity
        self.maxVolt = 0
        self.startTempC = initial.effectiveTemperatureC
        self.maxTempC = initial.effectiveTemperatureC
        self.wattsHistory = []
        self.lastPluggedSnapshot = initial

        recordSample(initial)

        let t = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.tick()
        }
        t.tolerance = 0.2
        timer = t
    }

    func stop(savePartial: Bool = false) {
        timer?.invalidate()
        timer = nil
        let wasRunning = isRunning
        isRunning = false

        if savePartial && wasRunning && elapsedSeconds >= 5 {
            finalizeResult()
        }
        snapshotProvider = nil
    }

    func savePeakToProfiles() {
        guard let result = lastResult, let snap = lastPluggedSnapshot, result.peakWatts > 0.5 else { return }
        onSavePeak?(snap, result.peakWatts)
    }

    private func tick() {
        guard let snap = snapshotProvider?() else {
            stop(savePartial: false)
            return
        }
        // Automatically abort if cable is unplugged
        guard snap.isPluggedIn else {
            stop(savePartial: true)
            return
        }
        elapsedSeconds += 1
        lastPluggedSnapshot = snap
        recordSample(snap)

        if elapsedSeconds >= totalSeconds {
            timer?.invalidate()
            timer = nil
            isRunning = false
            finalizeResult()
            snapshotProvider = nil
        }
    }

    private func recordSample(_ snap: BatterySnapshot) {
        let inputW = snap.powerTelemetry?.negotiatedInputW
            ?? max(0, snap.batteryPowerW) + (snap.smcSystemPowerW ?? 0)
        if inputW > 0 && inputW < 300 {
            peakW = max(peakW, inputW)
            livePeakWatts = peakW
            wattsHistory.append(inputW)
            if wattsHistory.count > 200 {
                wattsHistory.removeFirst(wattsHistory.count - 200)
            }
        }

        if let vIn = snap.powerTelemetry?.systemVoltageInV, vIn > 4.0 && vIn < 60.0 {
            voltSum += vIn
            voltCount += 1
            minVolt = min(minVolt, vIn)
            maxVolt = max(maxVolt, vIn)
        }

        if let t = snap.effectiveTemperatureC {
            if startTempC == nil { startTempC = t }
            maxTempC = max(maxTempC ?? t, t)
        }
    }

    private func finalizeResult() {
        let avgV = voltCount > 0 ? (voltSum / Double(voltCount)) : 0
        let loV = minVolt.isFinite ? minVolt : 0
        let hiV = maxVolt
        let tempRise: Double? = {
            guard let s = startTempC, let m = maxTempC else { return nil }
            return max(0, m - s)
        }()

        var note: String? = nil
        let ratedW = lastPluggedSnapshot?.adapter?.watts ?? 0
        if ratedW >= 90 && peakW >= 55 && peakW <= 63 {
            note = "Capped near 60W — check USB-C cable rating"
        } else if wattsHistory.count >= 30 {
            let earlyAvg = wattsHistory.prefix(15).reduce(0, +) / 15.0
            let lateAvg = wattsHistory.suffix(15).reduce(0, +) / 15.0
            if earlyAvg > 25 && lateAvg < earlyAvg * 0.72 && (maxTempC ?? 0) >= 38.0 {
                note = "Thermal throttling observed during test"
            }
        }

        lastResult = ChargerStressResult(
            peakWatts: peakW,
            avgVoltageV: avgV,
            minVoltageV: loV,
            maxVoltageV: hiV,
            tempRiseC: tempRise,
            throttledNote: note,
            durationSeconds: elapsedSeconds,
            completedAt: Date()
        )
    }
}
