import AppKit
import SwiftUI

// MARK: - 1. Floating "Burn Rate" Mini Overlay (~168 × 30 pt draggable Liquid Glass pill)

final class BurnRateOverlayViewModel: ObservableObject {
    @Published var text: String = "—"
    @Published var accent: Color = .secondary
    @Published var isHovered: Bool = false
    @Published var useGlass: Bool = true
}

struct BurnRateOverlayView: View {
    @ObservedObject var model: BurnRateOverlayViewModel
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    var onClose: () -> Void
    var onOpenPower: () -> Void

    var body: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(model.accent)
                .frame(width: 6, height: 6)

            Text(model.text)
                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .foregroundStyle(.primary)

            if model.isHovered {
                Button(action: onClose) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 11))
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(.secondary)
                        .frame(width: 16, height: 16)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help("Hide Burn Rate Overlay (⌘B)")
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 30)
        .background(overlayBackground)
        .overlay(
            Capsule()
                .strokeBorder(
                    contrast == .increased
                        ? Color.primary.opacity(0.45)
                        : (colorScheme == .dark ? Color.white.opacity(0.22) : Color.black.opacity(0.10)),
                    lineWidth: (contrast == .increased || reduceTransparency) ? 1.0 : 0.75
                )
        )
        .clipShape(Capsule())
        .onHover { model.isHovered = $0 }
        .onTapGesture(count: 2, perform: onOpenPower)
    }

    @ViewBuilder
    private var overlayBackground: some View {
        if reduceTransparency {
            Capsule()
                .fill(Color(nsColor: .controlBackgroundColor))
        } else if #available(macOS 26.0, *), model.useGlass {
            Capsule()
                .fill(colorScheme == .dark ? Color.clear : Color.white.opacity(0.42))
                .glassEffect(.regular.interactive(), in: .capsule)
        } else {
            Capsule()
                .fill(.ultraThinMaterial)
        }
    }
}

final class BurnRateOverlayController {
    private var panel: NSPanel?
    private let viewModel = BurnRateOverlayViewModel()
    private let settings: AppSettings
    private let onOpenPower: () -> Void
    private var moveObserver: NSObjectProtocol?
    private var lastRenderDate: Date = .distantPast

    init(settings: AppSettings, onOpenPower: @escaping () -> Void) {
        self.settings = settings
        self.onOpenPower = onOpenPower
    }

    deinit {
        if let o = moveObserver {
            NotificationCenter.default.removeObserver(o)
        }
    }

    func update(snapshot: BatterySnapshot, settings: AppSettings, forceFast: Bool = false) {
        viewModel.useGlass = settings.liquidGlassEnabled
        guard settings.burnRateOverlayVisible else {
            hide()
            return
        }
        // Throttle overlay redraws to ~4s on battery unless a Stress Test or Benchmark is running.
        let minInterval: TimeInterval = (snapshot.isPluggedIn || forceFast) ? 1.0 : 4.0
        let now = Date()
        if panel?.isVisible == true && now.timeIntervalSince(lastRenderDate) < minInterval {
            return
        }
        lastRenderDate = now

        let battW = snapshot.batteryPowerW
        let wStr: String
        let accent: Color
        if snapshot.isCharging && battW > 0.15 {
            wStr = String(format: "+%.1fW", battW)
            accent = .green
        } else if snapshot.isOnHold {
            wStr = "Hold"
            accent = VoltPalette.onHoldAmber
        } else {
            let draw = battW < -0.15 ? abs(battW) : (snapshot.smcSystemPowerW ?? 0)
            wStr = String(format: "−%.1fW", draw)
            accent = draw >= 25 ? .orange : .blue
        }
        let tempStr = snapshot.effectiveTemperatureC.map { " · \(settings.tempUnit.format($0, decimals: 0))" } ?? ""
        let timeStr = snapshot.compactTimeText(mode: settings.timeEstimateMode).map { " · \($0)" } ?? ""
        viewModel.text = "\(wStr)\(tempStr)\(timeStr)"
        viewModel.accent = accent

        ensurePanelShown()
    }

    func toggle() {
        settings.burnRateOverlayVisible.toggle()
        if !settings.burnRateOverlayVisible {
            hide()
        }
    }

    func hide() {
        guard let panel else { return }
        panel.orderOut(nil)
        // Detach SwiftUI hosting view when hidden so idle Metal VRAM drops to zero.
        panel.contentView = nil
    }

    private func makeHostingView() -> NSView {
        let root = BurnRateOverlayView(
            model: viewModel,
            onClose: { [weak self] in
                self?.settings.burnRateOverlayVisible = false
                self?.hide()
            },
            onOpenPower: { [weak self] in
                self?.onOpenPower()
            }
        )
        .contextMenu {
            Button("Open Power Tab") { [weak self] in
                self?.onOpenPower()
            }
            Button(settings.hideHudFromScreenCapture ? "Allow in Screen Share" : "Hide from Screen Share") { [weak self] in
                guard let self else { return }
                self.settings.hideHudFromScreenCapture.toggle()
                self.panel?.sharingType = self.settings.hideHudFromScreenCapture ? .none : .readOnly
            }
            Divider()
            Button("Hide Overlay") { [weak self] in
                self?.settings.burnRateOverlayVisible = false
                self?.hide()
            }
        }
        let hosting = NSHostingView(rootView: root)
        hosting.wantsLayer = true
        hosting.layer?.backgroundColor = NSColor.clear.cgColor
        return hosting
    }

    private func ensurePanelShown() {
        if panel == nil {
            let p = NSPanel(
                contentRect: NSRect(x: 0, y: 0, width: 174, height: 30),
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            p.isOpaque = false
            p.backgroundColor = .clear
            p.hasShadow = true
            p.level = .floating
            p.isMovableByWindowBackground = true
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
            p.sharingType = settings.hideHudFromScreenCapture ? .none : .readOnly
            p.contentView = makeHostingView()
            p.setFrameOrigin(restoreOrigin())

            moveObserver = NotificationCenter.default.addObserver(
                forName: NSWindow.didMoveNotification,
                object: p,
                queue: .main
            ) { [weak self, weak p] _ in
                guard let self, let origin = p?.frame.origin else { return }
                self.settings.burnRateOverlayOrigin = "\(Int(origin.x)),\(Int(origin.y))"
            }

            panel = p
        } else if panel?.contentView == nil {
            panel?.contentView = makeHostingView()
        }

        panel?.sharingType = settings.hideHudFromScreenCapture ? .none : .readOnly
        if panel?.isVisible == false {
            panel?.orderFrontRegardless()
        }
    }

    private func restoreOrigin() -> NSPoint {
        let parts = settings.burnRateOverlayOrigin.split(separator: ",").compactMap { Double($0) }
        if parts.count == 2 {
            let pt = NSPoint(x: parts[0], y: parts[1])
            if NSScreen.screens.contains(where: { $0.visibleFrame.insetBy(dx: -40, dy: -20).contains(pt) }) {
                return pt
            }
        }
        let vis = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        return NSPoint(x: vis.maxX - 196, y: vis.maxY - 46)
    }
}

// MARK: - 2. Pinned Micro-Activity Pill (Keep Awake / Stress Test / Fast Charging >= 45W)

final class PinnedActivityPillViewModel: ObservableObject {
    @Published var leftText: String = ""
    @Published var rightText: String = ""
    @Published var icon: String = "bolt.fill"
    @Published var accent: Color = .green
    @Published var hasNotch: Bool = false
    @Published var notchWidth: CGFloat = 0
    @Published var notchHeight: CGFloat = 38
}

struct PinnedActivityPillView: View {
    @ObservedObject var model: PinnedActivityPillViewModel
    var onTap: () -> Void
    var onStopOrHide: () -> Void

    var body: some View {
        Group {
            if model.hasNotch {
                HStack(spacing: 0) {
                    HStack(spacing: 4) {
                        Image(systemName: model.icon)
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(model.accent)
                        Text(model.leftText)
                            .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white)
                            .monospacedDigit()
                            .lineLimit(1)
                    }
                    .frame(width: 78)

                    Spacer().frame(width: model.notchWidth + 8)

                    Text(model.rightText)
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(model.accent)
                        .monospacedDigit()
                        .lineLimit(1)
                        .frame(width: 78)
                }
                .padding(.horizontal, 10)
                .frame(height: model.notchHeight + 2)
                .background(Color.black)
                .clipShape(NotchShape(topEarRadius: 9, bottomCornerRadius: 13))
            } else {
                HStack(spacing: 6) {
                    Image(systemName: model.icon)
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(model.accent)
                    Text(model.leftText)
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                        .monospacedDigit()
                    Text("·")
                        .foregroundStyle(.white.opacity(0.45))
                    Text(model.rightText)
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(model.accent)
                        .monospacedDigit()
                }
                .padding(.horizontal, 12)
                .frame(height: 26)
                .background(Color.black, in: Capsule())
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 0.75))
            }
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
        .contextMenu {
            Button("Open Power Tab", action: onTap)
            Button("Stop / Hide Activity Pill", action: onStopOrHide)
        }
    }
}

final class PinnedActivityPillController {
    private var panel: NSPanel?
    private let viewModel = PinnedActivityPillViewModel()
    private let settings: AppSettings
    private let onOpenPower: () -> Void
    private let onStop: () -> Void

    init(settings: AppSettings, onOpenPower: @escaping () -> Void, onStop: @escaping () -> Void) {
        self.settings = settings
        self.onOpenPower = onOpenPower
        self.onStop = onStop
    }

    func update(snapshot: BatterySnapshot, keepAwake: KeepAwakeManager, stressTester: ChargerStressTester) {
        guard settings.pinnedActivityPillEnabled else {
            hide()
            return
        }

        if stressTester.isRunning {
            viewModel.icon = "bolt.badge.clock.fill"
            viewModel.accent = .orange
            viewModel.leftText = "Test"
            viewModel.rightText = "\(stressTester.elapsedSeconds)s"
        } else if keepAwake.mode != .off {
            viewModel.icon = keepAwake.mode.systemImage
            viewModel.accent = VoltPalette.onHoldAmber
            viewModel.leftText = keepAwake.mode.title
            viewModel.rightText = keepAwake.remainingCompactText ?? "∞"
        } else if snapshot.isCharging && snapshot.batteryPowerW >= 45.0 {
            viewModel.icon = "bolt.fill"
            viewModel.accent = .green
            viewModel.leftText = "\(snapshot.percent)%"
            viewModel.rightText = String(format: "%.0fW Fast", snapshot.batteryPowerW)
        } else {
            hide()
            return
        }

        guard let metrics = NotchGeometry.resolve(allowExternal: settings.hudExternalMonitorsEnabled) else {
            hide()
            return
        }
        let isNotch = metrics.presentationStyle == .builtInNotch
        viewModel.hasNotch = isNotch
        viewModel.notchWidth = metrics.notchWidth
        viewModel.notchHeight = metrics.notchHeight

        let width: CGFloat = isNotch ? (metrics.notchWidth + 184) : 176
        let height: CGFloat = isNotch ? (metrics.notchHeight + 2) : 26
        let x = metrics.screenFrame.midX - width / 2.0
        let y = isNotch ? (metrics.screenFrame.maxY - height) : (metrics.visibleFrame.maxY - height - 6)

        if panel == nil {
            let p = NSPanel(
                contentRect: NSRect(x: x, y: y, width: width, height: height),
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            p.isOpaque = false
            p.backgroundColor = .clear
            p.hasShadow = false
            p.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) + 2)
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            p.sharingType = settings.hideHudFromScreenCapture ? .none : .readOnly
            p.contentView = makeHostingView()
            panel = p
        } else if panel?.contentView == nil {
            panel?.contentView = makeHostingView()
        }

        panel?.sharingType = settings.hideHudFromScreenCapture ? .none : .readOnly
        panel?.setFrame(NSRect(x: x, y: y, width: width, height: height), display: true)
        if panel?.isVisible == false {
            panel?.orderFrontRegardless()
        }
    }

    private func makeHostingView() -> NSView {
        let root = PinnedActivityPillView(
            model: viewModel,
            onTap: { [weak self] in self?.onOpenPower() },
            onStopOrHide: { [weak self] in self?.onStop() }
        )
        let hosting = NSHostingView(rootView: root)
        hosting.wantsLayer = true
        hosting.layer?.backgroundColor = NSColor.clear.cgColor
        return hosting
    }

    func hide() {
        guard let panel else { return }
        panel.orderOut(nil)
        panel.contentView = nil
    }
}
