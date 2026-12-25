import CoreBluetooth
import Foundation
import IOKit

/// Discovers Bluetooth HID, BLE GATT Battery Service (180F/2A19), and AirPods Continuity broadcasts while Devices tab is visible.
final class PeripheralMonitor: NSObject, ObservableObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    @Published private(set) var devices: [PeripheralDevice] = []
    @Published private(set) var isScanning: Bool = false
    @Published private(set) var bluetoothState: CBManagerState = .unknown

    private var central: CBCentralManager?
    private var connectedPeripherals: [UUID: CBPeripheral] = [:]
    private var hidTimer: Timer?
    private var active = false

    private let batteryServiceUUID = CBUUID(string: "180F")
    private let batteryLevelUUID = CBUUID(string: "2A19")

    func start() {
        guard !active else { return }
        active = true
        scanHIDDevices()
        hidTimer = Timer.scheduledTimer(withTimeInterval: 15.0, repeats: true) { [weak self] _ in
            self?.scanHIDDevices()
        }
        hidTimer?.tolerance = 3.0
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
        if active && central?.state == .poweredOn {
            startBLEScan()
        }
    }

    private func startBLEScan() {
        guard let central, central.state == .poweredOn, active else { return }
        isScanning = true
        central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])

        // Also query already-connected GATT Battery Service peripherals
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

        // Extended 17+ byte packets may carry 1% precision + MSB charging flag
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

    // MARK: - IOKit Bluetooth HID Devices (Magic Mouse, Keyboard, Trackpad)

    private func scanHIDDevices() {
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
                let dev = PeripheralDevice(
                    id: "hid-\(serial)",
                    name: name,
                    kind: classifyKind(name),
                    batteryPercent: pct,
                    source: "Bluetooth HID"
                )
                DispatchQueue.main.async {
                    self.upsert(dev)
                }
            }
        }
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
