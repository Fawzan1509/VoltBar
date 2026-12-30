import AppKit
import CoreAudio
import CoreMediaIO
import Foundation

struct SpikeExplanation: Equatable {
    var deltaWatts: Double
    var appName: String
    var detail: String
    var detectedAt: Date

    var label: String {
        String(format: "Spike (+%.1fW): %@ · %@", deltaWatts, appName, detail)
    }
}

struct DisplayPowerBadge: Identifiable, Equatable {
    var id: String
    var label: String
    var systemImage: String
    var tooltip: String
    var isWarning: Bool
}

/// Zero-permission, one-shot spike explainer using public CoreAudio / CoreMediaIO / NSScreen APIs.
/// Triggers ONLY when live system wattage exceeds rolling 5-min EWMA baseline + 12W (>= 22W) for 2 consecutive ticks.
final class SpikeExplainer: ObservableObject {
    @Published private(set) var activeExplanation: SpikeExplanation? = nil
    @Published private(set) var displayBadges: [DisplayPowerBadge] = []
    @Published private(set) var hasProMotion120Hz: Bool = false

    private var ewmaBaselineW: Double?
    private var consecutiveSpikeTicks = 0
    private var dismissedAt: Date? = nil
    private var screenObserver: NSObjectProtocol?
    private var lastPluggedIn: Bool = false
    private var lastHybridDrain: Bool = false

    init() {
        refreshDisplayBadges()
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            self.refreshDisplayBadges(isPluggedIn: self.lastPluggedIn, isHybridDrain: self.lastHybridDrain)
        }
    }

    init(previewExplanation: SpikeExplanation? = nil, previewBadges: [DisplayPowerBadge] = []) {
        self.activeExplanation = previewExplanation
        self.displayBadges = previewBadges
    }

    deinit {
        if let o = screenObserver {
            NotificationCenter.default.removeObserver(o)
        }
    }

    func dismissCurrent() {
        activeExplanation = nil
        dismissedAt = Date()
    }

    func refreshDisplayBadges(isPluggedIn: Bool = false, isHybridDrain: Bool = false) {
        lastPluggedIn = isPluggedIn
        lastHybridDrain = isHybridDrain
        let screens = NSScreen.screens
        hasProMotion120Hz = screens.contains(where: { $0.maximumFramesPerSecond >= 120 })

        // Hide Overview Display Impact pills while plugged in unless Hybrid Drain is actively occurring.
        guard !isPluggedIn || isHybridDrain else {
            displayBadges = []
            return
        }

        var badges: [DisplayPowerBadge] = []

        if screens.contains(where: { $0.maximumExtendedDynamicRangeColorComponentValue > 1.15 }) {
            badges.append(DisplayPowerBadge(
                id: "hdr",
                label: "XDR / HDR Active",
                systemImage: "sun.max.fill",
                tooltip: "HDR/XDR peak brightness can add roughly +3W to +8W on built-in Liquid Retina XDR displays.",
                isWarning: true
            ))
        }

        if screens.count > 1 && !isPluggedIn {
            badges.append(DisplayPowerBadge(
                id: "ext",
                label: screens.count == 2 ? "External Display" : "\(screens.count) Displays",
                systemImage: "display.2",
                tooltip: "Driving external monitors on battery keeps the display engine and GPU active (+2W to +10W+).",
                isWarning: true
            ))
        }

        displayBadges = badges
    }

    func evaluate(snapshot: BatterySnapshot) {
        refreshDisplayBadges(isPluggedIn: snapshot.isPluggedIn, isHybridDrain: snapshot.isHybridDrain)
        let currentW = snapshot.smcSystemPowerW ?? (snapshot.batteryPowerW < -0.15 ? abs(snapshot.batteryPowerW) : 0)
        guard currentW >= 1.0 && currentW <= 200.0 else { return }

        guard let base = ewmaBaselineW else {
            ewmaBaselineW = currentW
            return
        }

        let delta = currentW - base
        if delta >= 12.0 && currentW >= 22.0 {
            consecutiveSpikeTicks += 1
            if consecutiveSpikeTicks >= 2 && activeExplanation == nil {
                if let dismissed = dismissedAt, Date().timeIntervalSince(dismissed) < 60.0 {
                    return
                }
                let exp = buildOneShotExplanation(deltaWatts: delta, snapshot: snapshot)
                activeExplanation = exp
            }
        } else {
            consecutiveSpikeTicks = 0
            if delta < 6.0 && activeExplanation != nil {
                activeExplanation = nil
            }
            // Only fold non-spike readings into the rolling baseline (~5 min window at ~30s or ~10 samples).
            ewmaBaselineW = 0.2 * currentW + 0.8 * base
        }
    }

    private func buildOneShotExplanation(deltaWatts: Double, snapshot: BatterySnapshot) -> SpikeExplanation {
        let appName = NSWorkspace.shared.frontmostApplication?.localizedName ?? "System"
        let micActive = Self.isAnyInputMicrophoneRunning()
        let camActive = Self.isAnyCameraRunning()
        let hdrActive = NSScreen.screens.contains { $0.maximumExtendedDynamicRangeColorComponentValue > 1.15 }

        var reasons: [String] = []
        if camActive && micActive {
            reasons.append("Camera & Mic active")
        } else if camActive {
            reasons.append("Camera active")
        } else if micActive {
            reasons.append("Mic active")
        }
        if hdrActive {
            reasons.append("HDR brightness")
        }
        if snapshot.thermalState == .serious || snapshot.thermalState == .critical {
            reasons.append("High thermal load")
        }
        if reasons.isEmpty {
            reasons.append("High CPU / GPU load")
        }

        return SpikeExplanation(
            deltaWatts: deltaWatts,
            appName: appName,
            detail: reasons.joined(separator: " · "),
            detectedAt: Date()
        )
    }

    // MARK: - Zero-Permission CoreAudio Microphone Active Check

    static func isAnyInputMicrophoneRunning() -> Bool {
        var propAddress = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var dataSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &propAddress, 0, nil, &dataSize) == noErr,
              dataSize > 0 else {
            return false
        }
        let count = Int(dataSize) / MemoryLayout<AudioDeviceID>.size
        var deviceIDs = [AudioDeviceID](repeating: 0, count: count)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &propAddress, 0, nil, &dataSize, &deviceIDs) == noErr else {
            return false
        }

        for deviceID in deviceIDs {
            // Confirm device has at least one input stream
            var streamsAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyStreams,
                mScope: kAudioDevicePropertyScopeInput,
                mElement: kAudioObjectPropertyElementMain
            )
            var streamsSize: UInt32 = 0
            guard AudioObjectGetPropertyDataSize(deviceID, &streamsAddr, 0, nil, &streamsSize) == noErr,
                  streamsSize > 0 else {
                continue
            }

            var runningAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyDeviceIsRunningSomewhere,
                mScope: kAudioDevicePropertyScopeInput,
                mElement: kAudioObjectPropertyElementMain
            )
            var isRunning: UInt32 = 0
            var runSize = UInt32(MemoryLayout<UInt32>.size)
            if AudioObjectGetPropertyData(deviceID, &runningAddr, 0, nil, &runSize, &isRunning) == noErr,
               isRunning != 0 {
                return true
            }
        }
        return false
    }

    // MARK: - Zero-Permission CoreMediaIO Camera Active Check

    static func isAnyCameraRunning() -> Bool {
        var propAddress = CMIOObjectPropertyAddress(
            mSelector: CMIOObjectPropertySelector(kCMIOHardwarePropertyDevices),
            mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
            mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain)
        )
        var dataSize: UInt32 = 0
        var usedSize: UInt32 = 0
        guard CMIOObjectGetPropertyDataSize(CMIOObjectID(kCMIOObjectSystemObject), &propAddress, 0, nil, &dataSize) == kCMIOHardwareNoError,
              dataSize > 0 else {
            return false
        }
        let count = Int(dataSize) / MemoryLayout<CMIODeviceID>.size
        var deviceIDs = [CMIODeviceID](repeating: 0, count: count)
        guard CMIOObjectGetPropertyData(CMIOObjectID(kCMIOObjectSystemObject), &propAddress, 0, nil, dataSize, &usedSize, &deviceIDs) == kCMIOHardwareNoError else {
            return false
        }

        for deviceID in deviceIDs {
            var runAddr = CMIOObjectPropertyAddress(
                mSelector: CMIOObjectPropertySelector(kCMIODevicePropertyDeviceIsRunningSomewhere),
                mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
                mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain)
            )
            var isRunning: UInt32 = 0
            var runUsed: UInt32 = 0
            if CMIOObjectGetPropertyData(deviceID, &runAddr, 0, nil, UInt32(MemoryLayout<UInt32>.size), &runUsed, &isRunning) == kCMIOHardwareNoError,
               isRunning != 0 {
                return true
            }
        }
        return false
    }
}
