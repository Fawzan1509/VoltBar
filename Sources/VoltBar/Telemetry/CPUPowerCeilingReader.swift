import Foundation
import IOKit.pwr_mgt

struct CPUCeilingStatus: Equatable {
    /// 0–100% when reported by IOPMCopyCPUPowerStatus (Intel/supported Macs); nil on Apple Silicon fallback.
    var speedLimitPercent: Int?
    var schedulerTimePercent: Int?
    var thermalState: ProcessInfo.ThermalState

    var isThrottling: Bool {
        if let limit = speedLimitPercent, limit < 85 { return true }
        return thermalState == .serious || thermalState == .critical
    }

    var displayText: String {
        if let limit = speedLimitPercent {
            return "\(limit)% ceiling"
        }
        return VoltPalette.thermalStateLabel(thermalState)
    }
}

/// Public-API CPU performance ceiling reader (`IOPMCopyCPUPowerStatus`) with seamless Apple Silicon fallback.
enum CPUPowerCeilingReader {
    static func read(thermalState: ProcessInfo.ThermalState = ProcessInfo.processInfo.thermalState) -> CPUCeilingStatus {
        var unmanagedDict: Unmanaged<CFDictionary>?
        let kr = IOPMCopyCPUPowerStatus(&unmanagedDict)
        if kr == kIOReturnSuccess, let dict = unmanagedDict?.takeRetainedValue() as? [String: Any] {
            let speed = (dict[kIOPMCPUPowerLimitProcessorSpeedKey as String] as? NSNumber)?.intValue
            let sched = (dict[kIOPMCPUPowerLimitSchedulerTimeKey as String] as? NSNumber)?.intValue
            if speed != nil || sched != nil {
                return CPUCeilingStatus(
                    speedLimitPercent: speed.map { max(0, min(100, $0)) },
                    schedulerTimePercent: sched.map { max(0, min(100, $0)) },
                    thermalState: thermalState
                )
            }
        }
        // Apple Silicon returns kIOReturnNotFound / kIOReturnUnsupported — fall back quietly.
        return CPUCeilingStatus(speedLimitPercent: nil, schedulerTimePercent: nil, thermalState: thermalState)
    }
}
