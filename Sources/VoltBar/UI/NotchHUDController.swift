import AppKit
import SwiftUI

enum NotchHUDMode: Equatable {
    case compactWing
    case expandedIsland
}

enum NotchEvent: Equatable {
    case compact(
        id: String,
        icon: String,
        accent: Color,
        leftText: String? = nil,
        rightText: String,
        rightAccentText: String? = nil,
        duration: TimeInterval
    )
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
        case .compact(_, _, _, _, _, _, let d): return d
        case .airPods: return 3.5
        case .alert(_, _, _, _, _, _, let d): return d
        case .critical: return nil // persists until dismissed or plugged in
        }
    }

    /// Per-wing width for compact mode (tightly balanced around the real hardware notch).
    var compactWingWidth: CGFloat {
        guard case .compact(_, _, _, let leftText, let rightText, let rightAccentText, _) = self else {
            return 76
        }
        let rightCombinedCount = rightText.count + (rightAccentText.map { $0.count + 3 } ?? 0)
        let rightEstimate = CGFloat(rightCombinedCount) * 7.2 + 16
        let leftEstimate = CGFloat((leftText?.count ?? 0)) * 7.2 + 34
        return max(74, min(96, max(leftEstimate, rightEstimate)))
    }

    var expandedWidth: CGFloat {
        switch self {
        case .compact: return 340
        case .airPods: return 340
        case .alert: return 340
        case .critical: return 352
        }
    }

    var expandedContentHeight: CGFloat {
        switch self {
        case .compact: return 0
        case .airPods: return 74
        case .alert: return 70
        case .critical: return 78
        }
    }
}

final class NotchHUDViewModel: ObservableObject {
    @Published var metrics: NotchMetrics = NotchGeometry.resolve() ?? NotchGeometry.fallbackMetrics()
    @Published var event: NotchEvent? = nil
    @Published var isExpanded: Bool = false
    @Published var contentVisible: Bool = false
    @Published var isHovered: Bool = false
    @Published var reduceMotion: Bool = false
}

/// GPU-accelerated top-anchored Dynamic Island view supporting both:
/// 1. Built-in notched MacBook displays (`NotchShape` fused into physical bezel)
/// 2. External / non-notched displays (purpose-built floating pure-black pill with zero fake camera gap)
struct NotchIslandView: View {
    @ObservedObject var model: NotchHUDViewModel
    var onHoverChanged: (Bool) -> Void
    var onDismiss: () -> Void

    private var isExternal: Bool {
        model.metrics.presentationStyle == .externalFloatingIsland
    }

    private var topEar: CGFloat {
        guard !isExternal, let ev = model.event else { return 0 }
        return ev.mode == .compactWing ? 10 : 12
    }

    private var bottomRadius: CGFloat {
        guard let ev = model.event else { return isExternal ? 19 : 15 }
        if isExternal {
            return ev.mode == .compactWing ? 19 : 26
        }
        return ev.mode == .compactWing ? 15 : 24
    }

    private var targetWidth: CGFloat {
        guard let ev = model.event else {
            return isExternal ? 220 : (model.metrics.notchWidth + topEar * 2)
        }
        if isExternal {
            switch ev.mode {
            case .compactWing:
                if case .compact(_, _, _, let leftText, let rightText, let rightAccentText, _) = ev {
                    let lc = (leftText?.count ?? 0) * 7 + 28
                    let rc = (rightText.count + (rightAccentText.map { $0.count + 3 } ?? 0)) * 7 + 16
                    return max(210, min(268, CGFloat(lc + rc + 44)))
                }
                return 236
            case .expandedIsland:
                return ev.isPersistentCritical ? 360 : 342
            }
        }
        let earPair = topEar * 2
        switch ev.mode {
        case .compactWing:
            let wing = ev.compactWingWidth
            return min(model.metrics.hostWidth - 24, earPair + wing + model.metrics.notchWidth + wing)
        case .expandedIsland:
            let minNeeded = model.metrics.notchWidth + earPair + 116
            return min(model.metrics.hostWidth - 24, max(minNeeded, ev.expandedWidth))
        }
    }

    private var targetHeight: CGFloat {
        guard let ev = model.event else {
            return isExternal ? 38 : model.metrics.notchHeight
        }
        if isExternal {
            switch ev.mode {
            case .compactWing: return 38
            case .expandedIsland: return ev.isPersistentCritical ? 86 : 78
            }
        }
        switch ev.mode {
        case .compactWing: return model.metrics.notchHeight + 4
        case .expandedIsland: return model.metrics.notchHeight + ev.expandedContentHeight
        }
    }

    private var shellScaleX: CGFloat {
        if model.reduceMotion || model.isExpanded { return 1.0 }
        if isExternal { return 0.48 }
        let collapsedW = model.metrics.notchWidth + topEar * 2
        return max(0.25, min(1.0, collapsedW / max(1, targetWidth)))
    }

    private var shellScaleY: CGFloat {
        if model.reduceMotion || model.isExpanded { return 1.0 }
        if isExternal { return 0.58 }
        return max(0.25, min(1.0, model.metrics.notchHeight / max(1, targetHeight)))
    }

    private var isCritical: Bool {
        model.event?.isPersistentCritical == true
    }

    var body: some View {
        let shape = NotchShape(
            topEarRadius: topEar,
            bottomCornerRadius: bottomRadius,
            isFloating: isExternal
        )

        ZStack(alignment: .top) {
            Color.clear
            ZStack(alignment: .top) {
                shape
                    .fill(Color.black)
                    .overlay {
                        if isCritical {
                            shape.strokeBorder(Color.red.opacity(0.88), lineWidth: 1.25)
                        } else if isExternal {
                            shape.strokeBorder(
                                LinearGradient(
                                    colors: [Color.white.opacity(0.16), Color.white.opacity(0.06)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ),
                                lineWidth: 0.75
                            )
                        } else {
                            shape.strokeBorder(
                                LinearGradient(
                                    colors: [.clear, Color.white.opacity(0.05), Color.white.opacity(0.08)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ),
                                lineWidth: 0.5
                            )
                        }
                    }
                    .frame(width: targetWidth, height: targetHeight)
                    .scaleEffect(x: shellScaleX, y: shellScaleY, anchor: .top)
                    .opacity(isExternal || model.reduceMotion ? (model.isExpanded ? 1.0 : 0.0) : 1.0)

                if let ev = model.event {
                    contentView(for: ev)
                        .frame(width: targetWidth, height: targetHeight, alignment: isExternal ? .center : .top)
                        .clipShape(shape)
                        .scaleEffect(
                            x: model.reduceMotion ? 1.0 : (model.isExpanded ? 1.0 : 0.86),
                            y: model.reduceMotion ? 1.0 : (model.isExpanded ? 1.0 : 0.86),
                            anchor: .top
                        )
                        .opacity(model.isExpanded ? 1.0 : 0.0)
                }
            }
            .compositingGroup()
            .shadow(
                color: Color.black.opacity(model.isExpanded ? (isExternal ? 0.42 : 0.38) : 0.0),
                radius: isExternal ? 14 : 11,
                x: 0,
                y: isExternal ? 6 : 5
            )
            .frame(width: targetWidth, height: targetHeight, alignment: .top)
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
        case .compact(_, let icon, let accent, let leftText, let rightText, let rightAccentText, _):
            if isExternal {
                HStack(spacing: 12) {
                    HStack(spacing: 5) {
                        Image(systemName: icon)
                            .font(.system(size: 12.5, weight: .bold))
                            .foregroundStyle(accent)
                        if let leftText, !leftText.isEmpty {
                            Text(leftText)
                                .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                                .foregroundStyle(.white)
                                .monospacedDigit()
                                .lineLimit(1)
                        }
                    }

                    Rectangle()
                        .fill(Color.white.opacity(0.14))
                        .frame(width: 1, height: 15)

                    HStack(spacing: 3) {
                        Text(rightText)
                            .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white)
                            .monospacedDigit()
                            .lineLimit(1)
                        if let rightAccentText, !rightAccentText.isEmpty {
                            Text("·")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(.white.opacity(0.42))
                            Text(rightAccentText)
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                .foregroundStyle(accent)
                                .lineLimit(1)
                        }
                    }
                }
                .padding(.horizontal, 14)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                let earInset: CGFloat = topEar
                let centerW: CGFloat = model.metrics.notchWidth
                let wingW = ev.compactWingWidth
                let h = model.metrics.notchHeight + 4

                HStack(spacing: 0) {
                    HStack(spacing: 4) {
                        Image(systemName: icon)
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(accent)
                        if let leftText, !leftText.isEmpty {
                            Text(leftText)
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                .foregroundStyle(.white)
                                .monospacedDigit()
                                .lineLimit(1)
                        }
                    }
                    .padding(.trailing, 8)
                    .frame(width: wingW, height: h, alignment: .center)

                    Spacer().frame(width: centerW)

                    HStack(spacing: 3) {
                        Text(rightText)
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white)
                            .monospacedDigit()
                            .lineLimit(1)
                        if let rightAccentText, !rightAccentText.isEmpty {
                            Text("·")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(.white.opacity(0.42))
                            Text(rightAccentText)
                                .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                                .foregroundStyle(accent)
                                .lineLimit(1)
                        }
                    }
                    .padding(.leading, 6)
                    .frame(width: wingW, height: h, alignment: .center)
                }
                .padding(.horizontal, earInset)
                .frame(height: h, alignment: .center)
            }

        case .airPods(let device):
            VStack(spacing: 0) {
                if !isExternal {
                    Spacer().frame(height: model.metrics.notchHeight)
                }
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
                .padding(.horizontal, isExternal ? 16 : 24)
                .padding(.vertical, isExternal ? 12 : 0)
                .frame(maxHeight: .infinity)
            }

        case .alert(_, let title, let subtitle, let pillText, let icon, let accent, _):
            VStack(spacing: 0) {
                if !isExternal {
                    Spacer().frame(height: model.metrics.notchHeight)
                }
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
                .padding(.horizontal, isExternal ? 16 : 24)
                .padding(.vertical, isExternal ? 12 : 0)
                .frame(maxHeight: .infinity)
            }

        case .critical(let percent, let minutesLeft):
            VStack(spacing: 0) {
                if !isExternal {
                    Spacer().frame(height: model.metrics.notchHeight)
                }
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
                .padding(.horizontal, isExternal ? 16 : 24)
                .padding(.vertical, isExternal ? 12 : 0)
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
    private weak var settings: AppSettings?
    private var panel: NSPanel?
    private var dismissWorkItem: DispatchWorkItem?
    private var collapseWorkItem: DispatchWorkItem?
    private var screenObserver: NSObjectProtocol?
    private var previewStep = 0

    init(accessibility: AccessibilityMonitor, settings: AppSettings? = nil) {
        self.accessibility = accessibility
        self.settings = settings
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.updateGeometryIfNeeded()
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

    /// Cycles between Compact Wing (Plug-In), Expanded Island (AirPods), and Expanded Island (Alert) previews.
    /// Returns an inline status message if suppressed in clamshell mode with external HUD disabled.
    @discardableResult
    func previewCycle() -> String? {
        let allowExternal = settings?.hudExternalMonitorsEnabled ?? true
        guard NotchGeometry.resolve(allowExternal: allowExternal) != nil else {
            return "External monitor HUD is turned off"
        }
        let step = previewStep % 3
        previewStep += 1
        switch step {
        case 0:
            show(.compact(
                id: "preview.plug",
                icon: "bolt.fill",
                accent: .green,
                leftText: "80%",
                rightText: "96W",
                rightAccentText: "Fast",
                duration: 3.0
            ))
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
        return nil
    }

    private func ensurePanel(metrics: NotchMetrics) -> NSPanel {
        if let panel {
            panel.sharingType = (settings?.hideHudFromScreenCapture == true) ? .none : .readOnly
            if panel.contentView == nil {
                panel.contentView = makeHostingView()
            }
            return panel
        }
        model.metrics = metrics
        let hosting = makeHostingView()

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
        p.sharingType = (settings?.hideHudFromScreenCapture == true) ? .none : .readOnly
        p.contentView = hosting
        self.panel = p
        return p
    }

    private func makeHostingView() -> NSHostingView<NotchIslandView> {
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
        return hosting
    }

    private func updateGeometryIfNeeded() {
        let allowExternal = settings?.hudExternalMonitorsEnabled ?? true
        guard let metrics = NotchGeometry.resolve(allowExternal: allowExternal) else {
            return
        }
        guard metrics != model.metrics else { return }
        model.metrics = metrics
        panel?.setFrame(metrics.panelFrame, display: false)
    }

    private func presentOnMain(_ event: NotchEvent) {
        // Focus Filter & Display Mirroring suppression (Critical Battery ALWAYS breaks through!)
        if !event.isPersistentCritical {
            if VoltBarFocusFilterState.suppressNonCriticalHUD {
                return
            }
            if settings?.suppressHudWhenMirroring == true && CGDisplayIsInMirrorSet(CGMainDisplayID()) != 0 {
                return
            }
        }

        let allowExternal = settings?.hudExternalMonitorsEnabled ?? true
        guard let metrics = NotchGeometry.resolve(allowExternal: allowExternal) else {
            // Clamshell mode with external HUD disabled
            return
        }

        dismissWorkItem?.cancel()
        dismissWorkItem = nil
        collapseWorkItem?.cancel()
        collapseWorkItem = nil

        let p = ensurePanel(metrics: metrics)
        if metrics != model.metrics {
            model.metrics = metrics
            p.setFrame(metrics.panelFrame, display: false)
        }
        model.reduceMotion = accessibility.reduceMotion

        if case .critical = event {
            NSSound(named: NSSound.Name("Sosumi"))?.play()
        }

        let expandSpring = Animation.spring(response: 0.34, dampingFraction: 0.82, blendDuration: 0.12)

        if !p.isVisible {
            // Set collapsed state first, show window without resizing, then animate on next runloop tick
            model.event = event
            model.isExpanded = false
            model.contentVisible = false
            p.orderFrontRegardless()

            DispatchQueue.main.async { [weak self] in
                guard let self, self.panel?.isVisible == true else { return }
                if self.accessibility.reduceMotion {
                    withAnimation(.easeOut(duration: 0.14)) {
                        self.model.isExpanded = true
                        self.model.contentVisible = true
                    }
                } else {
                    withAnimation(expandSpring) {
                        self.model.isExpanded = true
                        self.model.contentVisible = true
                    }
                }
            }
        } else {
            // Panel is already visible (including mid-collapse): morph smoothly back to expanded without flickering
            if accessibility.reduceMotion {
                withAnimation(.easeOut(duration: 0.14)) {
                    model.event = event
                    model.isExpanded = true
                    model.contentVisible = true
                }
            } else {
                withAnimation(expandSpring) {
                    model.event = event
                    model.isExpanded = true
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
        collapseWorkItem = nil
        guard let p = panel, p.isVisible else { return }

        if accessibility.reduceMotion {
            withAnimation(.easeIn(duration: 0.14)) {
                model.isExpanded = false
                model.contentVisible = false
            }
            let done = DispatchWorkItem { [weak self] in
                guard let self else { return }
                self.model.event = nil
                self.model.isHovered = false
                p.orderOut(nil)
                p.contentView = nil
            }
            collapseWorkItem = done
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.16, execute: done)
            return
        }

        withAnimation(.spring(response: 0.26, dampingFraction: 0.90)) {
            model.isExpanded = false
            model.contentVisible = false
        }
        let done = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.model.event = nil
            self.model.isHovered = false
            p.orderOut(nil)
            p.contentView = nil
        }
        collapseWorkItem = done
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.30, execute: done)
    }
}
