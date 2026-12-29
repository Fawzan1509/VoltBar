import AppKit
import SwiftUI

enum NotchHUDMode: Equatable {
    case compactWing
    case expandedIsland
}

enum NotchEvent: Equatable {
    case compact(id: String, icon: String, accent: Color, rightText: String, duration: TimeInterval)
    case airPods(device: PeripheralDevice)
    case alert(id: String, title: String, subtitle: String, pillText: String?, icon: String, accent: Color, duration: TimeInterval)
    case critical(percent: Int, minutesLeft: Int?)

    var mode: NotchHUDMode {
        switch self {
        case .compact: return .compactWing
        case .airPods, .alert, .critical: return .expandedIsland
        }
    }

    var isPersistentCritical: Bool {
        if case .critical = self { return true }
        return false
    }

    var autoDismissSeconds: TimeInterval? {
        switch self {
        case .compact(_, _, _, _, let d): return d
        case .airPods: return 3.5
        case .alert(_, _, _, _, _, _, let d): return d
        case .critical: return nil // persists until dismissed or plugged in
        }
    }

    var targetWidth: CGFloat {
        switch self {
        case .compact(_, _, _, let rightText, _):
            let extra = max(124, CGFloat(rightText.count) * 7.2 + 56)
            return min(220, extra)
        case .airPods: return 344
        case .alert: return 336
        case .critical: return 352
        }
    }

    var expandedContentHeight: CGFloat {
        switch self {
        case .compact: return 0
        case .airPods: return 74
        case .alert: return 68
        case .critical: return 74
        }
    }
}

final class NotchHUDViewModel: ObservableObject {
    @Published var metrics: NotchMetrics = NotchGeometry.resolve()
    @Published var event: NotchEvent? = nil
    @Published var isExpanded: Bool = false
    @Published var contentVisible: Bool = false
    @Published var isHovered: Bool = false
    @Published var reduceMotion: Bool = false
}

struct NotchIslandView: View {
    @ObservedObject var model: NotchHUDViewModel
    var onHoverChanged: (Bool) -> Void
    var onDismiss: () -> Void

    private var islandWidth: CGFloat {
        guard model.isExpanded, let ev = model.event else {
            return model.metrics.hasNotch ? model.metrics.notchWidth : 120
        }
        switch ev.mode {
        case .compactWing:
            let earAllowance: CGFloat = model.metrics.hasNotch ? 22 : 0
            return min(model.metrics.hostWidth - 16, model.metrics.notchWidth + ev.targetWidth + earAllowance)
        case .expandedIsland:
            return min(model.metrics.hostWidth - 16, max(model.metrics.notchWidth + 96, ev.targetWidth))
        }
    }

    private var islandHeight: CGFloat {
        guard model.isExpanded, let ev = model.event else {
            return model.metrics.hasNotch ? model.metrics.notchHeight : 28
        }
        switch ev.mode {
        case .compactWing:
            return model.metrics.hasNotch ? (model.metrics.notchHeight + 2) : 34
        case .expandedIsland:
            return (model.metrics.hasNotch ? model.metrics.notchHeight : 10) + ev.expandedContentHeight
        }
    }

    private var topEar: CGFloat {
        guard model.metrics.hasNotch else { return 0 }
        return model.isExpanded ? 11 : 0
    }

    private var bottomRadius: CGFloat {
        guard model.isExpanded, let ev = model.event else { return 10 }
        if !model.metrics.hasNotch {
            return ev.mode == .compactWing ? 17 : 22
        }
        return ev.mode == .compactWing ? 12 : 22
    }

    private var isCritical: Bool {
        model.event?.isPersistentCritical == true
    }

    var body: some View {
        let shape = NotchShape(
            topEarRadius: topEar,
            bottomCornerRadius: bottomRadius,
            isFloating: !model.metrics.hasNotch
        )

        ZStack(alignment: .top) {
            Color.clear
            ZStack(alignment: .top) {
                shape
                    .fill(Color.black)
                    .shadow(
                        color: model.isExpanded ? Color.black.opacity(0.45) : .clear,
                        radius: model.isExpanded ? 14 : 0,
                        y: model.isExpanded ? 6 : 0
                    )

                // Subtle bottom specular hairline (or high-contrast red edge on critical)
                if model.isExpanded {
                    if isCritical {
                        shape
                            .strokeBorder(Color.red.opacity(0.85), lineWidth: 1.25)
                    } else {
                        shape
                            .strokeBorder(
                                LinearGradient(
                                    colors: [
                                        .clear,
                                        Color.white.opacity(model.event?.mode == .expandedIsland ? 0.09 : 0.06)
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ),
                                lineWidth: 0.75
                            )
                    }
                }

                if let ev = model.event {
                    contentView(for: ev)
                        .opacity(model.contentVisible ? 1 : 0)
                        .blur(radius: model.contentVisible ? 0 : 4)
                }
            }
            .frame(width: islandWidth, height: islandHeight)
            .clipShape(shape)
            .contentShape(shape)
            .onTapGesture {
                Haptics.alignment()
                onDismiss()
            }
            .onHover { hovering in
                onHoverChanged(hovering)
            }
        }
        .frame(width: model.metrics.hostWidth, height: model.metrics.hostHeight, alignment: .top)
        .ignoresSafeArea()
    }

    @ViewBuilder
    private func contentView(for ev: NotchEvent) -> some View {
        switch ev {
        case .compact(_, let icon, let accent, let rightText, _):
            let sidePad: CGFloat = model.metrics.hasNotch ? 16 : 12
            let centerReserve: CGFloat = model.metrics.hasNotch ? (model.metrics.notchWidth + 12) : 14
            HStack(spacing: 0) {
                HStack(spacing: 5) {
                    Image(systemName: icon)
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundStyle(accent)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Spacer().frame(width: centerReserve)

                Text(rightText)
                    .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .padding(.horizontal, sidePad)
            .frame(height: model.metrics.hasNotch ? (model.metrics.notchHeight + 2) : 34)

        case .airPods(let device):
            VStack(spacing: 0) {
                Spacer().frame(height: model.metrics.hasNotch ? model.metrics.notchHeight : 8)
                HStack(spacing: 12) {
                    HStack(spacing: 8) {
                        Image(systemName: device.kind == .headphones ? "headphones" : "airpodspro")
                            .font(.system(size: 19, weight: .medium))
                            .foregroundStyle(.white)
                            .frame(width: 26)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(device.name)
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                            Text("Connected")
                                .font(.system(size: 9.5, weight: .medium))
                                .foregroundStyle(.white.opacity(0.62))
                        }
                    }
                    Spacer(minLength: 8)
                    HStack(spacing: 8) {
                        if let l = device.leftPercent { miniRing("L", l, charging: device.leftCharging) }
                        if let r = device.rightPercent { miniRing("R", r, charging: device.rightCharging) }
                        if let c = device.casePercent { miniRing("Case", c, charging: device.caseCharging) }
                        if device.leftPercent == nil && device.rightPercent == nil && device.casePercent == nil,
                           let p = device.batteryPercent {
                            miniRing("Batt", p, charging: false)
                        }
                    }
                }
                .padding(.horizontal, 20)
                .frame(maxHeight: .infinity)
            }

        case .alert(_, let title, let subtitle, let pillText, let icon, let accent, _):
            VStack(spacing: 0) {
                Spacer().frame(height: model.metrics.hasNotch ? model.metrics.notchHeight : 8)
                HStack(spacing: 10) {
                    Image(systemName: icon)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(accent)
                        .frame(width: 30, height: 30)
                        .background(accent.opacity(0.18), in: Circle())

                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(.system(size: 12.5, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text(subtitle)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.white.opacity(0.72))
                            .lineLimit(1)
                    }

                    Spacer(minLength: 6)

                    if let pillText {
                        Text(pillText)
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundStyle(accent)
                            .monospacedDigit()
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(accent.opacity(0.18), in: Capsule())
                    }
                }
                .padding(.horizontal, 20)
                .frame(maxHeight: .infinity)
            }

        case .critical(let percent, let minutesLeft):
            VStack(spacing: 0) {
                Spacer().frame(height: model.metrics.hasNotch ? model.metrics.notchHeight : 8)
                HStack(spacing: 10) {
                    Image(systemName: "battery.0percent")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 32, height: 32)
                        .background(Color.red, in: Circle())

                    VStack(alignment: .leading, spacing: 1) {
                        Text("Critical Battery — \(percent)%")
                            .font(.system(size: 12.5, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                        let est = minutesLeft.map { "~\($0) min left — plug in now" } ?? "Plug in immediately"
                        Text(est)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.white.opacity(0.76))
                            .monospacedDigit()
                    }

                    Spacer(minLength: 6)

                    Button {
                        Haptics.alignment()
                        onDismiss()
                    } label: {
                        Text("Dismiss")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 5)
                            .background(Color.red, in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 20)
                .frame(maxHeight: .infinity)
            }
        }
    }

    private func miniRing(_ label: String, _ percent: Int, charging: Bool) -> some View {
        let ringColor: Color = percent <= 20 && !charging ? .red : .green
        return VStack(spacing: 2) {
            ZStack {
                Circle()
                    .stroke(ringColor.opacity(0.25), lineWidth: 2.8)
                Circle()
                    .trim(from: 0, to: CGFloat(max(0, min(100, percent))) / 100.0)
                    .stroke(ringColor, style: StrokeStyle(lineWidth: 2.8, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                if charging {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 7.5, weight: .bold))
                        .foregroundStyle(.green)
                } else {
                    Text("\(percent)")
                        .font(.system(size: 8.5, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .monospacedDigit()
                }
            }
            .frame(width: 24, height: 24)
            Text(label)
                .font(.system(size: 8.5, weight: .semibold))
                .foregroundStyle(.white.opacity(0.68))
        }
    }
}

/// Reusable borderless above-menu-bar Dynamic Island HUD controller.
/// Orders its NSPanel out completely with zero timers/animations when idle.
final class NotchHUDController: ObservableObject {
    private let model = NotchHUDViewModel()
    private let accessibility: AccessibilityMonitor
    private var panel: NSPanel?
    private var dismissWorkItem: DispatchWorkItem?
    private var collapseWorkItem: DispatchWorkItem?
    private var screenObserver: NSObjectProtocol?
    private var previewStep = 0

    init(accessibility: AccessibilityMonitor) {
        self.accessibility = accessibility
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.updateGeometry()
        }
    }

    deinit {
        if let obs = screenObserver {
            NotificationCenter.default.removeObserver(obs)
        }
        dismissWorkItem?.cancel()
        collapseWorkItem?.cancel()
    }

    func show(_ event: NotchEvent) {
        DispatchQueue.main.async { [weak self] in
            self?.presentOnMain(event)
        }
    }

    func dismissCriticalIfShowing() {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.model.event?.isPersistentCritical == true else { return }
            self.dismiss()
        }
    }

    func dismiss() {
        DispatchQueue.main.async { [weak self] in
            self?.collapseAndOrderOut()
        }
    }

    /// Cycles between Compact Wing (Plug-In), Expanded Island (AirPods), and Expanded Island (Alert) previews for testing camera clearance.
    func previewCycle() {
        let step = previewStep % 3
        previewStep += 1
        switch step {
        case 0:
            show(.compact(id: "preview.plug", icon: "bolt.fill", accent: .green, rightText: "96W · Fast", duration: 3.0))
        case 1:
            let demoPods = PeripheralDevice(
                id: "preview-pods",
                name: "AirPods Pro",
                kind: .airPods,
                batteryPercent: nil,
                leftPercent: 92,
                rightPercent: 88,
                casePercent: 74,
                leftCharging: true,
                rightCharging: false,
                caseCharging: false,
                source: "Preview"
            )
            show(.airPods(device: demoPods))
        default:
            show(.alert(
                id: "preview.heat",
                title: "Warm Battery — 42.5°C",
                subtitle: "Top: mediaanalysisd · 84% CPU",
                pillText: "42.5°C",
                icon: "thermometer.high",
                accent: .orange,
                duration: 4.0
            ))
        }
    }

    private func ensurePanel() -> NSPanel {
        if let panel { return panel }
        let metrics = NotchGeometry.resolve()
        model.metrics = metrics
        let view = NotchIslandView(
            model: model,
            onHoverChanged: { [weak self] hovering in
                self?.handleHover(hovering)
            },
            onDismiss: { [weak self] in
                self?.collapseAndOrderOut()
            }
        )
        let hosting = NSHostingView(rootView: view)
        hosting.wantsLayer = true
        hosting.layer?.backgroundColor = NSColor.clear.cgColor

        let p = NSPanel(
            contentRect: metrics.panelFrame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) + 3)
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        p.hidesOnDeactivate = false
        p.contentView = hosting
        self.panel = p
        return p
    }

    private func updateGeometry() {
        let metrics = NotchGeometry.resolve()
        model.metrics = metrics
        panel?.setFrame(metrics.panelFrame, display: true)
    }

    private func presentOnMain(_ event: NotchEvent) {
        dismissWorkItem?.cancel()
        collapseWorkItem?.cancel()
        updateGeometry()

        let p = ensurePanel()
        model.reduceMotion = accessibility.reduceMotion

        if case .critical = event {
            NSSound(named: NSSound.Name("Sosumi"))?.play()
        }

        let alreadyVisible = p.isVisible && model.isExpanded
        if !alreadyVisible {
            model.event = event
            model.isExpanded = false
            model.contentVisible = false
            p.orderFrontRegardless()

            if accessibility.reduceMotion {
                model.isExpanded = true
                withAnimation(.easeOut(duration: 0.14)) {
                    model.contentVisible = true
                }
            } else {
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    withAnimation(.spring(response: 0.38, dampingFraction: 0.78)) {
                        self.model.isExpanded = true
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) { [weak self] in
                        guard let self, self.model.isExpanded else { return }
                        withAnimation(.easeOut(duration: 0.18)) {
                            self.model.contentVisible = true
                        }
                    }
                }
            }
        } else {
            // In-place morph between states without closing and re-opening
            if accessibility.reduceMotion {
                model.event = event
                model.contentVisible = true
            } else {
                withAnimation(.spring(response: 0.38, dampingFraction: 0.78)) {
                    model.event = event
                    model.contentVisible = true
                }
            }
        }

        scheduleDismissIfNeeded(for: event)
    }

    private func handleHover(_ hovering: Bool) {
        model.isHovered = hovering
        if hovering {
            dismissWorkItem?.cancel()
            dismissWorkItem = nil
        } else if let ev = model.event, ev.autoDismissSeconds != nil, model.isExpanded {
            // Resume with a 1.2s grace period after mouse leaves
            scheduleDismiss(after: 1.2)
        }
    }

    private func scheduleDismissIfNeeded(for event: NotchEvent) {
        guard let seconds = event.autoDismissSeconds else { return }
        if !model.isHovered {
            scheduleDismiss(after: seconds)
        }
    }

    private func scheduleDismiss(after delay: TimeInterval) {
        dismissWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.collapseAndOrderOut()
        }
        dismissWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func collapseAndOrderOut() {
        dismissWorkItem?.cancel()
        dismissWorkItem = nil
        collapseWorkItem?.cancel()
        guard let p = panel, p.isVisible else { return }

        if accessibility.reduceMotion {
            withAnimation(.easeIn(duration: 0.12)) {
                model.contentVisible = false
            }
            let done = DispatchWorkItem { [weak self] in
                self?.model.isExpanded = false
                self?.model.event = nil
                self?.model.isHovered = false
                p.orderOut(nil)
            }
            collapseWorkItem = done
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.13, execute: done)
            return
        }

        withAnimation(.easeOut(duration: 0.14)) {
            model.contentVisible = false
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) { [weak self] in
            guard let self else { return }
            withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                self.model.isExpanded = false
            }
        }
        let done = DispatchWorkItem { [weak self] in
            self?.model.event = nil
            self?.model.isHovered = false
            p.orderOut(nil)
        }
        collapseWorkItem = done
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.34, execute: done)
    }
}
