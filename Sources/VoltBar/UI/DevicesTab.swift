import SwiftUI

struct DevicesTab: View {
    @EnvironmentObject private var monitor: BatteryMonitor
    @EnvironmentObject private var peripherals: PeripheralMonitor
    @EnvironmentObject private var peripheralHistory: PeripheralHistoryStore
    @EnvironmentObject private var localSync: LocalSyncManager
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var uiState: UIState
    @Environment(\.colorScheme) private var colorScheme

    private var hiddenSet: Set<String> { Set(settings.hiddenDeviceIDs) }
    private var pinnedSet: Set<String> { Set(settings.pinnedDeviceIDs) }

    private var visibleDevices: [PeripheralDevice] {
        let filtered = uiState.showHiddenDevices
            ? peripherals.devices
            : peripherals.devices.filter { !hiddenSet.contains($0.id) }
        return filtered.sorted { a, b in
            let aPin = pinnedSet.contains(a.id)
            let bPin = pinnedSet.contains(b.id)
            if aPin != bPin { return aPin }
            return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
        }
    }

    private var hiddenCount: Int {
        settings.hiddenDeviceIDs.count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Connected & Nearby")
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                if peripherals.isScanning {
                    HStack(spacing: 4) {
                        ProgressView()
                            .controlSize(.mini)
                        Text("Scanning")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                }
                Button {
                    peripherals.refreshNow()
                } label: {
                    let hovered = uiState.hoveredControl == "dev.refresh"
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(hovered ? Color.primary : Color.secondary)
                        .frame(width: 24, height: 24)
                        .background(
                            colorScheme == .dark ? Color.white.opacity(hovered ? 0.14 : 0.06) : Color.black.opacity(hovered ? 0.10 : 0.04),
                            in: Circle()
                        )
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .onHover { uiState.hoveredControl = $0 ? "dev.refresh" : (uiState.hoveredControl == "dev.refresh" ? nil : uiState.hoveredControl) }
                .help("Rescan devices")
                .accessibilityLabel("Rescan devices")
            }

            // Mac itself
            VoltCard(cornerRadius: 13, padding: 12) {
                HStack(spacing: 10) {
                    Image(systemName: "laptopcomputer")
                        .font(.system(size: 20))
                        .foregroundStyle(VoltPalette.batteryAccent(for: monitor.snapshot, colorScheme: colorScheme))
                        .frame(width: 30)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("This Mac")
                            .font(.system(size: 12.5, weight: .semibold))
                        Text(monitor.snapshot.statusLabel)
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    levelBadge(percent: monitor.snapshot.hasBattery ? monitor.snapshot.percent : nil, charging: monitor.snapshot.isCharging)
                }
            }

            if !monitor.snapshot.upsDevices.isEmpty {
                SectionLabel(text: "UPS Backup")
                ForEach(monitor.snapshot.upsDevices) { ups in
                    VoltCard(cornerRadius: 13, padding: 12) {
                        HStack(spacing: 10) {
                            Image(systemName: ups.isOnBatteryBackup ? "bolt.batteryblock.fill" : "powerplug.fill")
                                .font(.system(size: 18))
                                .foregroundStyle(ups.isOnBatteryBackup ? .red : .green)
                                .frame(width: 28)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(ups.name)
                                    .font(.system(size: 12.5, weight: .semibold))
                                let stateText = ups.isOnBatteryBackup
                                    ? "Battery Backup\(ups.timeToEmptyMinutes.map { " · \($0)m left" } ?? "")"
                                    : "AC Power"
                                Text(stateText)
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(ups.isOnBatteryBackup ? .red : .secondary)
                            }
                            Spacer()
                            levelBadge(percent: ups.percent, charging: !ups.isOnBatteryBackup)
                        }
                    }
                }
            }

            if let usbNote = peripherals.usbStatusNote {
                VoltCard(cornerRadius: 12, padding: 10) {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "cable.connector")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .padding(.top, 1)
                        Text(usbNote)
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            if visibleDevices.isEmpty {
                VoltCard(cornerRadius: 13, padding: 16) {
                    VStack(spacing: 6) {
                        Image(systemName: "airpodspro")
                            .font(.system(size: 24))
                            .foregroundStyle(.secondary)
                        Text(emptyTitle)
                            .font(.system(size: 12, weight: .semibold))
                        Text("Pair Magic accessories or open your AirPods case nearby. VoltBar listens only while this tab is open.")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                        if peripherals.bluetoothState == .unauthorized {
                            Button {
                                if let url = URL(string: "x-apple.systempreferences:com.apple.BluetoothSettings") {
                                    NSWorkspace.shared.open(url)
                                }
                            } label: {
                                Text("Open Bluetooth Settings")
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(Color.accentColor)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(VoltPalette.selectedChipFill(colorScheme: colorScheme), in: Capsule())
                                    .overlay(Capsule().strokeBorder(VoltPalette.selectedChipStroke(), lineWidth: 1))
                                    .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                            .padding(.top, 4)
                            .help("Grant Bluetooth access in System Settings")
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            } else {
                ForEach(visibleDevices) { device in
                    deviceCard(device)
                }
                Text("Right-click a device to pin or hide it.")
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
                    .padding(.horizontal, 4)
            }

            if settings.localSyncEnabled && !localSync.nearbyMacs.isEmpty {
                SectionLabel(text: "Nearby Macs")
                ForEach(Array(localSync.nearbyMacs.enumerated()), id: \.element.id) { idx, mac in
                    nearbyMacCard(mac, demoIndex: idx)
                }
            }

            if hiddenCount > 0 {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        uiState.showHiddenDevices.toggle()
                    }
                } label: {
                    let hovered = uiState.hoveredControl == "dev.hidden"
                    HStack(spacing: 5) {
                        Image(systemName: uiState.showHiddenDevices ? "eye.slash" : "eye")
                            .font(.system(size: 10.5))
                        Text(uiState.showHiddenDevices ? "Hide \(hiddenCount) Hidden" : "Show \(hiddenCount) Hidden")
                            .font(.system(size: 11, weight: .medium))
                    }
                    .foregroundStyle(hovered ? Color.primary : Color.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(
                        Color.primary.opacity(hovered ? 0.08 : 0.04),
                        in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)
                .onHover { uiState.hoveredControl = $0 ? "dev.hidden" : (uiState.hoveredControl == "dev.hidden" ? nil : uiState.hoveredControl) }
            }
        }
    }

    private func nearbyMacCard(_ mac: NearbyMac, demoIndex: Int = 0) -> some View {
        let demoNames = ["MacBook Air", "Mac Studio", "Mac mini"]
        let shownName = settings.demoModeEnabled ? demoNames[demoIndex % demoNames.count] : mac.name
        return VoltCard(cornerRadius: 13, padding: 12) {
            HStack(spacing: 10) {
                Image(systemName: mac.modelClass == "Desktop" ? "desktopcomputer" : "laptopcomputer")
                    .font(.system(size: 18))
                    .foregroundStyle(mac.isCharging ? .green : (mac.isOnHold ? VoltPalette.onHoldAmber : .primary))
                    .frame(width: 28)
                VStack(alignment: .leading, spacing: 1) {
                    Text(shownName)
                        .font(.system(size: 12.5, weight: .semibold))
                        .lineLimit(1)
                    let stateText = mac.isCharging ? "Charging" : (mac.isOnHold ? "On Hold" : (mac.isPluggedIn ? "AC" : "Battery"))
                    let wattText = abs(mac.watts) >= 0.15 ? String(format: " · %.1fW", abs(mac.watts)) : ""
                    let ageSec = max(0, Int(Date().timeIntervalSince(mac.lastUpdated)))
                    let freshText = ageSec < 60 ? "now" : "\(ageSec / 60)m ago"
                    Text("\(stateText)\(wattText) · \(freshText)")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                Spacer()
                levelBadge(percent: mac.modelClass == "Desktop" ? nil : mac.percent, charging: mac.isCharging)
            }
        }
    }

    private var emptyTitle: String {
        switch peripherals.bluetoothState {
        case .poweredOff: return "Bluetooth is Off"
        case .unauthorized: return "Bluetooth Access Needed"
        default: return "No Accessories Found Yet"
        }
    }

    private func demoDisplayName(for device: PeripheralDevice) -> String {
        guard settings.demoModeEnabled else { return device.name }
        switch device.kind {
        case .airPods: return "AirPods Pro"
        case .headphones: return "Headphones"
        case .mouse: return "Magic Mouse"
        case .keyboard: return "Magic Keyboard"
        case .trackpad: return "Magic Trackpad"
        case .other: return "Bluetooth Accessory"
        }
    }

    private func deviceCard(_ device: PeripheralDevice) -> some View {
        let isPinned = pinnedSet.contains(device.id)
        let isHidden = hiddenSet.contains(device.id)
        let displayName = demoDisplayName(for: device)

        return VoltCard(cornerRadius: 13, padding: 12) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    Image(systemName: device.kind.systemImage)
                        .font(.system(size: 18))
                        .foregroundStyle(isHidden ? .tertiary : .primary)
                        .frame(width: 28)
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 4) {
                            if isPinned {
                                Image(systemName: "pin.fill")
                                    .font(.system(size: 9))
                                    .foregroundStyle(Color.accentColor)
                            }
                            Text(displayName)
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(isHidden ? .secondary : .primary)
                        }
                        Text(isHidden ? "\(device.source) · Hidden" : device.source)
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                        if let forecast = peripheralHistory.forecastText(for: device.id) {
                            let isLow = (peripheralHistory.daysRemaining(for: device.id) ?? 99) <= 1
                            Text(forecast)
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(isLow ? Color.orange : Color.secondary)
                                .monospacedDigit()
                        }
                    }
                    Spacer()
                    if let pct = device.batteryPercent {
                        levelBadge(percent: pct, charging: false)
                    }
                }

                if device.leftPercent != nil || device.rightPercent != nil || device.casePercent != nil {
                    HStack(spacing: 8) {
                        if let l = device.leftPercent {
                            miniPodBadge(label: "L", percent: l, charging: device.leftCharging)
                        }
                        if let r = device.rightPercent {
                            miniPodBadge(label: "R", percent: r, charging: device.rightCharging)
                        }
                        if let c = device.casePercent {
                            miniPodBadge(label: "Case", percent: c, charging: device.caseCharging)
                        }
                    }
                }
            }
        }
        .opacity(isHidden ? 0.65 : 1.0)
        .contextMenu {
            Button(isPinned ? "Unpin" : "Pin to Top") {
                togglePin(device.id)
            }
            Button(isHidden ? "Unhide Device" : "Hide Device") {
                toggleHide(device.id)
            }
        }
    }

    private func togglePin(_ id: String) {
        if let idx = settings.pinnedDeviceIDs.firstIndex(of: id) {
            settings.pinnedDeviceIDs.remove(at: idx)
        } else {
            settings.pinnedDeviceIDs.append(id)
        }
    }

    private func toggleHide(_ id: String) {
        if let idx = settings.hiddenDeviceIDs.firstIndex(of: id) {
            settings.hiddenDeviceIDs.remove(at: idx)
        } else {
            settings.hiddenDeviceIDs.append(id)
        }
    }

    private func levelBadge(percent: Int?, charging: Bool) -> some View {
        HStack(spacing: 3) {
            if charging {
                Image(systemName: "bolt.fill")
                    .font(.system(size: 9.5))
                    .foregroundStyle(.green)
            }
            Text(percent.map { "\($0)%" } ?? "AC")
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle((percent ?? 100) <= 20 ? .red : .primary)
        }
    }

    private func miniPodBadge(label: String, percent: Int, charging: Bool) -> some View {
        HStack(spacing: 4) {
            Text(label)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.secondary)
            Text("\(percent)%")
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .monospacedDigit()
            if charging {
                Image(systemName: "bolt.fill")
                    .font(.system(size: 8.5))
                    .foregroundStyle(.green)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Color.primary.opacity(0.06), in: Capsule())
    }
}
