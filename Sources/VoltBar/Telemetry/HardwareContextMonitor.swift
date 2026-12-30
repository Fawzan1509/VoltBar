import AppKit
import Foundation
import IOKit
import IOKit.graphics

struct USBPowerDevice: Identifiable, Equatable {
    var id: String
    var name: String
    var vendor: String?
    var currentmA: Int
    var extraCurrentInWakeMA: Int?
    var devicePowerState: Int?

    var estimatedWattsAt5V: Double {
        (Double(currentmA) * 5.0) / 1000.0
    }

    var currentLabel: String {
        if currentmA > 0 { return "\(currentmA) mA" }
        return "Bus-Powered"
    }
}

/// On-demand hardware context reader (USB bus draw + display brightness/refresh rate).
/// Strictly zero background polling — refreshed only when the Power tab is open.
final class HardwareContextMonitor: ObservableObject {
    @Published private(set) var usbDevices: [USBPowerDevice] = []
    @Published private(set) var displayRefreshHz: Int? = nil
    @Published private(set) var displayBrightnessPercent: Int? = nil

    var totalUSBmA: Int {
        usbDevices.reduce(0) { $0 + $1.currentmA }
    }

    var totalUSBWattsAt5V: Double {
        (Double(totalUSBmA) * 5.0) / 1000.0
    }

    func refresh() {
        let hz = NSScreen.main?.maximumFramesPerSecond
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let devices = Self.readExternalUSBDevices()
            let brightness = Self.readDisplayBrightnessPercent()
            DispatchQueue.main.async {
                guard let self else { return }
                self.usbDevices = devices
                self.displayRefreshHz = (hz ?? 0) > 0 ? hz : nil
                self.displayBrightnessPercent = brightness
            }
        }
    }

    private static func readExternalUSBDevices() -> [USBPowerDevice] {
        var found: [USBPowerDevice] = []
        var seen = Set<String>()

        for className in ["IOUSBHostDevice", "IOUSBDevice"] {
            var iterator: io_iterator_t = 0
            guard let matching = IOServiceMatching(className),
                  IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS else {
                continue
            }
            defer { IOObjectRelease(iterator) }

            var entry = IOIteratorNext(iterator)
            while entry != 0 {
                defer {
                    IOObjectRelease(entry)
                    entry = IOIteratorNext(iterator)
                }
                var propsRef: Unmanaged<CFMutableDictionary>?
                guard IORegistryEntryCreateCFProperties(entry, &propsRef, kCFAllocatorDefault, 0) == KERN_SUCCESS,
                      let dict = propsRef?.takeRetainedValue() as? [String: Any] else {
                    continue
                }

                // Filter out internal controllers and root hubs
                if (dict["BuiltIn"] as? Bool) == true { continue }
                let name = (dict["USB Product Name"] as? String)
                    ?? (dict["kUSBProductString"] as? String)
                    ?? (dict["Product"] as? String)
                    ?? ""
                let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else { continue }
                let lower = trimmed.lowercased()
                if lower.contains("root hub") || lower.contains("usbxhci") || lower.contains("controller") {
                    continue
                }

                let vendorRaw = (dict["kUSBVendorString"] as? String)
                    ?? (dict["USB Vendor Name"] as? String)
                    ?? ""
                let vendor = vendorRaw.trimmingCharacters(in: .whitespacesAndNewlines)

                let mA = (dict["PortCurrent"] as? NSNumber)?.intValue
                    ?? (dict["kUSBDeviceCurrent"] as? NSNumber)?.intValue
                    ?? (dict["DeviceCurrent"] as? NSNumber)?.intValue
                    ?? (dict["CurrentAvailable"] as? NSNumber)?.intValue
                    ?? (dict["BusPowerAvailable"] as? NSNumber)?.intValue
                    ?? 0
                let clampedMA = max(0, min(5000, mA))
                let wakeMA = (dict["ExtraCurrentInWake"] as? NSNumber)?.intValue
                let pwrState = (dict["DevicePowerState"] as? NSNumber)?.intValue

                let locID = (dict["locationID"] as? NSNumber)?.int64Value ?? 0
                let key = "\(trimmed)|\(locID)"
                guard !seen.contains(key) else { continue }
                seen.insert(key)

                found.append(USBPowerDevice(
                    id: key,
                    name: trimmed,
                    vendor: vendor.isEmpty ? nil : vendor,
                    currentmA: clampedMA,
                    extraCurrentInWakeMA: wakeMA,
                    devicePowerState: pwrState
                ))
            }
            if !found.isEmpty { break }
        }

        return found.sorted { $0.currentmA > $1.currentmA }
    }

    private static func readDisplayBrightnessPercent() -> Int? {
        var iterator: io_iterator_t = 0
        guard let matching = IOServiceMatching("IODisplayConnect"),
              IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS else {
            return nil
        }
        defer { IOObjectRelease(iterator) }

        var service = IOIteratorNext(iterator)
        while service != 0 {
            defer {
                IOObjectRelease(service)
                service = IOIteratorNext(iterator)
            }
            var brightness: Float = 0
            if IODisplayGetFloatParameter(service, 0, kIODisplayBrightnessKey as CFString, &brightness) == KERN_SUCCESS {
                if brightness.isFinite && brightness >= 0.0 && brightness <= 1.0 {
                    return Int((brightness * 100.0).rounded())
                }
            }
        }
        return nil
    }
}
