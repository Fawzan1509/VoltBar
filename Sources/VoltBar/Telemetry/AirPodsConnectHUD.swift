import AppKit
import CoreBluetooth
import Foundation
import IOBluetooth
import SwiftUI

private struct AirPodsHUDView: View {
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.colorScheme) private var colorScheme
    var device: PeripheralDevice
    var onDismiss: () -> Void

    var body: some View {
        Button(action: onDismiss) {
            HStack(spacing: 14) {
                Image(systemName: device.kind == .headphones ? "headphones" : "airpodspro")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(.primary)
                    .frame(width: 28)

                VStack(alignment: .leading, spacing: 5) {
                    Text(device.name)
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    HStack(spacing: 10) {
                        if let l = device.leftPercent {
                            miniRing(label: "L", percent: l, charging: device.leftCharging)
                        }
                        if let r = device.rightPercent {
                            miniRing(label: "R", percent: r, charging: device.rightCharging)
                        }
                        if let c = device.casePercent {
                            miniRing(label: "Case", percent: c, charging: device.caseCharging)
                        }
                        if device.leftPercent == nil && device.rightPercent == nil && device.casePercent == nil,
                           let p = device.batteryPercent {
                            miniRing(label: "Batt", percent: p, charging: false)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background {
                if settings.liquidGlassEnabled {
                    NativeGlassBackground(
                        cornerRadius: 22,
                        variant: settings.liquidGlassVariant,
                        nsTintColor: nil,
                        interactive: false
                    )
                } else {
                    let bg = colorScheme == .dark
                        ? Color(nsColor: NSColor(calibratedWhite: 0.14, alpha: 1.0))
                        : Color(nsColor: NSColor(calibratedWhite: 0.97, alpha: 1.0))
                    RoundedRectangle(cornerRadius: 22, style: .continuous).fill(bg)
                }
            }
            .overlay {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(
                        colorScheme == .dark ? Color.white.opacity(0.24) : Color.black.opacity(0.10),
                        lineWidth: 0.85
                    )
            }
            .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func miniRing(label: String, percent: Int, charging: Bool) -> some View {
        let color: Color = charging ? .green : (percent <= 20 ? .red : .green)
        return HStack(spacing: 4) {
            ZStack {
                Circle()
                    .stroke(color.opacity(0.22), lineWidth: 2.5)
                Circle()
                    .trim(from: 0, to: CGFloat(max(0, min(100, percent))) / 100.0)
                    .stroke(color, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                if charging {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 5.5, weight: .bold))
                        .foregroundStyle(.green)
                }
            }
            .frame(width: 15, height: 15)

            Text("\(label) \(percent)%")
                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.primary)
        }
    }
}

/// Passive Bluetooth-connect observer that triggers a single bounded 6-second BLE proximity read
/// ONLY when an AirPods/Beats/Apple audio device connects. Zero continuous background BLE scanning.
final class AirPodsConnectHUD: NSObject, CBCentralManagerDelegate {
    private let settings: AppSettings
    private let notchHUD: NotchHUDController
    private var btNotification: IOBluetoothUserNotification?
    private var central: CBCentralManager?
    private var scanTimeoutItem: DispatchWorkItem?
    private var targetName: String = "AirPods"
    private var isBoundedScanning = false
    private var lastShownByDevice: [String: Date] = [:]

    private var hudPanel: NSPanel?
    private var dismissItem: DispatchWorkItem?

    init(settings: AppSettings, notchHUD: NotchHUDController) {
        self.settings = settings
        self.notchHUD = notchHUD
        super.init()
        setEnabled(settings.airpodsConnectHudEnabled)
    }

    deinit {
        btNotification?.unregister()
        stopBoundedScan()
    }

    func setEnabled(_ enabled: Bool) {
        if enabled {
            if btNotification == nil {
                btNotification = IOBluetoothDevice.register(
                    forConnectNotifications: self,
                    selector: #selector(handleBluetoothConnect(_:device:))
                )
            }
        } else {
            btNotification?.unregister()
            btNotification = nil
            stopBoundedScan()
        }
    }

    @objc private func handleBluetoothConnect(_ notification: IOBluetoothUserNotification?, device: IOBluetoothDevice?) {
        guard settings.airpodsConnectHudEnabled, let device else { return }
        let name = device.name ?? ""
        let lower = name.lowercased()
        let isAudioMatch = lower.contains("airpods") || lower.contains("beats") || lower.contains("powerbeats")
        guard isAudioMatch else { return }

        let key = device.addressString ?? lower
        if let last = lastShownByDevice[key], Date().timeIntervalSince(last) < 30.0 {
            return
        }
        lastShownByDevice[key] = Date()
        targetName = name.isEmpty ? "AirPods" : name
        startBoundedScan()
    }

    private func startBoundedScan() {
        stopBoundedScan()
        isBoundedScanning = true
        central = CBCentralManager(delegate: self, queue: .main, options: [CBCentralManagerOptionShowPowerAlertKey: false])

        let timeout = DispatchWorkItem { [weak self] in
            self?.stopBoundedScan()
        }
        scanTimeoutItem = timeout
        DispatchQueue.main.asyncAfter(deadline: .now() + 6.0, execute: timeout)
    }

    private func stopBoundedScan() {
        scanTimeoutItem?.cancel()
        scanTimeoutItem = nil
        isBoundedScanning = false
        central?.stopScan()
        central = nil
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        guard isBoundedScanning, central.state == .poweredOn else { return }
        central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any], rssi RSSI: NSNumber) {
        guard isBoundedScanning,
              let mfg = advertisementData[CBAdvertisementDataManufacturerDataKey] as? Data,
              let parsed = Self.parseAirPodsPacket(data: mfg, name: targetName) else {
            return
        }
        stopBoundedScan()
        showHUD(device: parsed)
    }

    private func showHUD(device: PeripheralDevice) {
        if settings.hudStyle == .notch {
            notchHUD.show(.airPods(device: device))
            return
        }
        dismissItem?.cancel()
        hudPanel?.orderOut(nil)

        let view = AirPodsHUDView(device: device) { [weak self] in
            self?.dismissHUD()
        }
        .environmentObject(settings)

        let hosting = NSHostingView(rootView: view)
        hosting.wantsLayer = true
        hosting.layer?.backgroundColor = NSColor.clear.cgColor
        let fit = hosting.fittingSize
        let width = max(210, min(380, fit.width))
        let height = max(54, fit.height)

        let screen = NSScreen.main ?? NSScreen.screens.first
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let originX = visible.midX - width / 2.0
        let targetY = visible.maxY - height - 12.0

        let p = NSPanel(
            contentRect: NSRect(x: originX, y: targetY + 14.0, width: width, height: height),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.level = .statusBar
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary]
        p.appearance = settings.appearanceMode.nsAppearance
        p.contentView = hosting
        p.alphaValue = 0
        p.orderFrontRegardless()
        hudPanel = p

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.24
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            p.animator().alphaValue = 1
            p.animator().setFrameOrigin(NSPoint(x: originX, y: targetY))
        }

        let work = DispatchWorkItem { [weak self] in
            self?.dismissHUD()
        }
        dismissItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.5, execute: work)
    }

    private func dismissHUD() {
        dismissItem?.cancel()
        dismissItem = nil
        guard let p = hudPanel else { return }
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.2
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            p.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            p.orderOut(nil)
            if self?.hudPanel === p {
                self?.hudPanel = nil
            }
        })
    }

    /// Reuses Apple Continuity 0x004C type 0x07 AirPods proximity payload format.
    static func parseAirPodsPacket(data: Data, name: String) -> PeripheralDevice? {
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
            if b14 != 0xFF && (b14 & 0x7F) <= 100 { left = Int(b14 & 0x7F); leftChg = (b14 & 0x80) != 0 }
            if b15 != 0xFF && (b15 & 0x7F) <= 100 { right = Int(b15 & 0x7F); rightChg = (b15 & 0x80) != 0 }
            if b16 != 0xFF && (b16 & 0x7F) <= 100 { caseLvl = Int(b16 & 0x7F); caseChg = (b16 & 0x80) != 0 }
        }

        guard left != nil || right != nil || caseLvl != nil else { return nil }
        return PeripheralDevice(
            id: String(format: "airpods-hud-%04x-%@", modelID, name),
            name: name,
            kind: name.lowercased().contains("beats") ? .headphones : .airPods,
            batteryPercent: nil,
            leftPercent: left,
            rightPercent: right,
            casePercent: caseLvl,
            leftCharging: leftChg,
            rightCharging: rightChg,
            caseCharging: caseChg,
            source: "Connected"
        )
    }
}
