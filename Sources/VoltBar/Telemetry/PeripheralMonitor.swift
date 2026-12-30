import CoreBluetooth
import Foundation
import IOKit

/// Discovers Bluetooth HID, BLE GATT Battery Service (180F/2A19), AirPods Continuity broadcasts,
/// and optional USB iOS/iPadOS devices (via public IOKit + optional libimobiledevice `ideviceinfo`).
final class PeripheralMonitor: NSObject, ObservableObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    @Published private(set) var devices: [PeripheralDevice] = []
    @Published private(set) var isScanning: Bool = false
    @Published private(set) var bluetoothState: CBManagerState = .unknown
    @Published private(set) var usbStatusNote: String? = nil

    private var central: CBCentralManager?
    private var connectedPeripherals: [UUID: CBPeripheral] = [:]
    private var hidTimer: Timer?
    private var active = false
    private var usbCheckEnabled = true

    private let batteryServiceUUID = CBUUID(string: "180F")
    private let batteryLevelUUID = CBUUID(string: "2A19")

    override init() {
        super.init()
    }

    init(previewDevices: [PeripheralDevice]) {
        super.init()
        self.devices = previewDevices
        self.bluetoothState = .poweredOn
    }

    func setUSBCheckEnabled(_ enabled: Bool) {
        usbCheckEnabled = enabled
        if !enabled {
            usbStatusNote = nil
            devices.removeAll { $0.id.hasPrefix("usb-ios-") }
        }
    }

    func start() {
        guard !active else { return }
        active = true
        scanHIDDevices()
        if usbCheckEnabled {
            scanUSBiOSDevicesAsync()
        }
        hidTimer = Timer.scheduledTimer(withTimeInterval: 15.0, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.scanHIDDevices()
            if self.usbCheckEnabled {
                self.scanUSBiOSDevicesAsync()
            }
        }
        hidTimer?.tolerance = 3.75
        if central == nil {
            central = CBCentralManager(delegate: self, queue: .main, options: [CBCentralManagerOptionShowPowerAlertKey: false])
        } else if central?.state == .poweredOn {
            startBLEScan()
        }
    }

    func stop() {
        active = false
        hidTimer?.invalidate()
        hidTimer = nil
        central?.stopScan()
        isScanning = false
        for p in connectedPeripherals.values {
            central?.cancelPeripheralConnection(p)
        }
        connectedPeripherals.removeAll()
    }

    func refreshNow() {
        scanHIDDevices()
        if usbCheckEnabled {
            scanUSBiOSDevicesAsync()
        }
        if active && central?.state == .poweredOn {
            startBLEScan()
        }
    }

    /// Passive IOKit HID-only check safe to run during existing adaptive ticks (zero BLE scanning).
    func readPassiveHIDDevices() -> [PeripheralDevice] {
        var found: [PeripheralDevice] = []
        let classes = ["AppleDeviceManagementHIDEventService", "AppleHSBluetoothDevice"]
        for cls in classes {
            var iterator: io_iterator_t = 0
            guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching(cls), &iterator) == KERN_SUCCESS else { continue }
            defer { IOObjectRelease(iterator) }

            var entry = IOIteratorNext(iterator)
            while entry != 0 {
                defer {
                    IOObjectRelease(entry)
                    entry = IOIteratorNext(iterator)
                }
                var propsRef: Unmanaged<CFMutableDictionary>?
                guard IORegistryEntryCreateCFProperties(entry, &propsRef, kCFAllocatorDefault, 0) == KERN_SUCCESS,
                      let dict = propsRef?.takeRetainedValue() as? [String: Any],
                      let pct = (dict["BatteryPercent"] as? NSNumber)?.intValue,
                      pct >= 0 && pct <= 100 else { continue }

                let name = (dict["Product"] as? String) ?? "Bluetooth Accessory"
                let serial = (dict["SerialNumber"] as? String) ?? (dict["DeviceAddress"] as? String) ?? name
                found.append(PeripheralDevice(
                    id: "hid-\(serial)",
                    name: name,
                    kind: classifyKind(name),
                    batteryPercent: pct,
                    source: "Bluetooth HID"
                ))
            }
        }
        return found
    }

    private func startBLEScan() {
        guard let central, central.state == .poweredOn, active else { return }
        isScanning = true
        central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])

        let existing = central.retrieveConnectedPeripherals(withServices: [batteryServiceUUID])
        for p in existing where connectedPeripherals[p.identifier] == nil {
            connectedPeripherals[p.identifier] = p
            p.delegate = self
            central.connect(p, options: nil)
        }
    }

    // MARK: - CBCentralManagerDelegate

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        bluetoothState = central.state
        if central.state == .poweredOn && active {
            startBLEScan()
        } else {
            isScanning = false
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any], rssi RSSI: NSNumber) {
        if let mfg = advertisementData[CBAdvertisementDataManufacturerDataKey] as? Data {
            if let airPods = parseAirPodsBroadcast(data: mfg, name: peripheral.name ?? (advertisementData[CBAdvertisementDataLocalNameKey] as? String)) {
                upsert(airPods)
            }
        }
        if let uuids = advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID],
           uuids.contains(batteryServiceUUID),
           connectedPeripherals[peripheral.identifier] == nil {
            connectedPeripherals[peripheral.identifier] = peripheral
            peripheral.delegate = self
            central.connect(peripheral, options: nil)
        }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        peripheral.discoverServices([batteryServiceUUID])
    }

    // MARK: - CBPeripheralDelegate

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard let services = peripheral.services else { return }
        for s in services where s.uuid == batteryServiceUUID {
            peripheral.discoverCharacteristics([batteryLevelUUID], for: s)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard let chars = service.characteristics else { return }
        for c in chars where c.uuid == batteryLevelUUID {
            peripheral.readValue(for: c)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard characteristic.uuid == batteryLevelUUID,
              let data = characteristic.value,
              let level = data.first, level <= 100 else { return }
        let name = peripheral.name ?? "Bluetooth Device"
        let dev = PeripheralDevice(
            id: "ble-\(peripheral.identifier.uuidString)",
            name: name,
            kind: classifyKind(name),
            batteryPercent: Int(level),
            source: "BLE GATT"
        )
        upsert(dev)
    }

    // MARK: - AirPods Proximity Pairing Broadcast (Apple 0x004C, Type 0x07)

    private func parseAirPodsBroadcast(data: Data, name: String?) -> PeripheralDevice? {
        let bytes = [UInt8](data)
        guard bytes.count >= 11,
              bytes[0] == 0x4C, bytes[1] == 0x00,
              bytes[2] == 0x07, bytes[4] == 0x01 else {
            return nil
        }

        let modelID = UInt16(bytes[5]) | (UInt16(bytes[6]) << 8)
        let flipped = (bytes[7] & 0x20) != 0
        let nibbleHi = Int((bytes[8] >> 4) & 0x0F)
        let nibbleLo = Int(bytes[8] & 0x0F)
        let caseNibble = Int(bytes[9] & 0x0F)
        let cFlagA = (bytes[9] & 0x10) != 0
        let cFlagB = (bytes[9] & 0x20) != 0
        let caseCharging = (bytes[9] & 0x40) != 0

        var left = flipped ? (nibbleLo <= 10 ? nibbleLo * 10 : nil) : (nibbleHi <= 10 ? nibbleHi * 10 : nil)
        var right = flipped ? (nibbleHi <= 10 ? nibbleHi * 10 : nil) : (nibbleLo <= 10 ? nibbleLo * 10 : nil)
        var caseLvl: Int? = caseNibble <= 10 ? caseNibble * 10 : nil
        var leftChg = flipped ? cFlagB : cFlagA
        var rightChg = flipped ? cFlagA : cFlagB
        var caseChg = caseCharging

        if bytes.count >= 17 {
            let b14 = bytes[14], b15 = bytes[15], b16 = bytes[16]
            if b14 != 0xFF && (b14 & 0x7F) <= 100 {
                left = Int(b14 & 0x7F)
                leftChg = (b14 & 0x80) != 0
            }
            if b15 != 0xFF && (b15 & 0x7F) <= 100 {
                right = Int(b15 & 0x7F)
                rightChg = (b15 & 0x80) != 0
            }
            if b16 != 0xFF && (b16 & 0x7F) <= 100 {
                caseLvl = Int(b16 & 0x7F)
                caseChg = (b16 & 0x80) != 0
            }
        }

        guard left != nil || right != nil || caseLvl != nil else { return nil }
        let resolvedName = (name?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 } ?? "AirPods"

        return PeripheralDevice(
            id: String(format: "airpods-%04x-%@", modelID, resolvedName),
            name: resolvedName,
            kind: .airPods,
            batteryPercent: nil,
            leftPercent: left,
            rightPercent: right,
            casePercent: caseLvl,
            leftCharging: leftChg,
            rightCharging: rightChg,
            caseCharging: caseChg,
            source: "Nearby Broadcast"
        )
    }

    // MARK: - IOKit Bluetooth HID Devices

    private func scanHIDDevices() {
        let found = readPassiveHIDDevices()
        DispatchQueue.main.async {
            for dev in found {
                self.upsert(dev)
            }
        }
    }

    // MARK: - Phase 5: Optional USB iOS/iPadOS via Public IOKit + Optional `ideviceinfo`

    private func scanUSBiOSDevicesAsync() {
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let self, self.active else { return }
            let hasAppleUSB = Self.detectAppleUSBDevice()
            guard hasAppleUSB else {
                DispatchQueue.main.async {
                    self.usbStatusNote = nil
                    self.devices.removeAll { $0.id.hasPrefix("usb-ios-") }
                }
                return
            }

            let candidates = ["/opt/homebrew/bin/ideviceinfo", "/usr/local/bin/ideviceinfo"]
            guard let tool = candidates.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) else {
                DispatchQueue.main.async {
                    self.usbStatusNote = "Apple USB device detected. Install libimobiledevice (brew install libimobiledevice) for USB iOS battery health."
                }
                return
            }

            let nameOut = Self.runTool(tool, args: ["-k", "DeviceName"])?.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let batteryOut = Self.runTool(tool, args: ["-q", "com.apple.mobile.battery"]) else {
                DispatchQueue.main.async {
                    self.usbStatusNote = "Trust this Mac on your iPhone/iPad to read USB battery health."
                }
                return
            }

            var kv: [String: String] = [:]
            for line in batteryOut.split(separator: "\n") {
                let parts = line.split(separator: ":", maxSplits: 1)
                if parts.count == 2 {
                    kv[parts[0].trimmingCharacters(in: .whitespaces)] = parts[1].trimmingCharacters(in: .whitespaces)
                }
            }

            guard let pctStr = kv["BatteryCurrentCapacity"], let pct = Int(pctStr) else {
                DispatchQueue.main.async {
                    self.usbStatusNote = "Trust this Mac on your iPhone/iPad to read USB battery health."
                }
                return
            }

            let isCharging = (kv["BatteryIsCharging"]?.lowercased() == "true")
            let cycles = kv["CycleCount"].flatMap(Int.init)
            let nomCap = kv["NominalChargeCapacity"].flatMap(Int.init)
            let designCap = kv["DesignCapacity"].flatMap(Int.init)
            var healthDetail = isCharging ? "USB · Charging" : "USB"
            if let nomCap, let designCap, designCap > 0 {
                let h = min(100, Int((Double(nomCap) / Double(designCap) * 100.0).rounded()))
                healthDetail += " · Health \(h)%"
            }
            if let cycles {
                healthDetail += " · \(cycles) cyc"
            }

            let devName = (nameOut?.isEmpty == false ? nameOut! : "iPhone / iPad")
            let dev = PeripheralDevice(
                id: "usb-ios-\(devName)",
                name: devName,
                kind: .other,
                batteryPercent: pct,
                source: healthDetail
            )
            DispatchQueue.main.async {
                self.usbStatusNote = nil
                self.upsert(dev)
            }
        }
    }

    private static func detectAppleUSBDevice() -> Bool {
        var iterator: io_iterator_t = 0
        guard let matching = IOServiceMatching("IOUSBDevice") else { return false }
        guard IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS else { return false }
        defer { IOObjectRelease(iterator) }

        var entry = IOIteratorNext(iterator)
        while entry != 0 {
            defer {
                IOObjectRelease(entry)
                entry = IOIteratorNext(iterator)
            }
            if let vid = IORegistryEntryCreateCFProperty(entry, "idVendor" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? NSNumber,
               vid.intValue == 0x05AC {
                if let pname = IORegistryEntryCreateCFProperty(entry, "USB Product Name" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? String {
                    let lower = pname.lowercased()
                    if lower.contains("iphone") || lower.contains("ipad") || lower.contains("ipod") {
                        return true
                    }
                }
            }
        }
        return false
    }

    private static func runTool(_ path: String, args: [String]) -> String? {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: path)
        proc.arguments = args
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = Pipe()
        do {
            try proc.run()
        } catch {
            return nil
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        proc.waitUntilExit()
        guard proc.terminationStatus == 0 else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private func upsert(_ device: PeripheralDevice) {
        if let idx = devices.firstIndex(where: { $0.id == device.id }) {
            devices[idx] = device
        } else {
            devices.append(device)
        }
    }

    private func classifyKind(_ name: String) -> PeripheralKind {
        let lower = name.lowercased()
        if lower.contains("airpods") { return .airPods }
        if lower.contains("beats") || lower.contains("headphone") || lower.contains("sony") || lower.contains("bose") { return .headphones }
        if lower.contains("mouse") { return .mouse }
        if lower.contains("keyboard") { return .keyboard }
        if lower.contains("trackpad") { return .trackpad }
        return .other
    }
}
