import AppKit
import SwiftUI

private struct PlugHUDView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var accessibility: AccessibilityMonitor
    @Environment(\.colorScheme) private var colorScheme
    var icon: String
    var text: String
    var accent: Color
    var onDismiss: () -> Void

    var body: some View {
        Button(action: onDismiss) {
            HStack(spacing: 9) {
                Image(systemName: icon)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(accent)
                    .frame(width: 22, height: 22)
                    .background(accent.opacity(0.16), in: Circle())

                Text(text)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .monospacedDigit()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background {
                if accessibility.reduceTransparency || !settings.liquidGlassEnabled {
                    Capsule().fill(Color(nsColor: .windowBackgroundColor))
                } else {
                    NativeGlassBackground(
                        cornerRadius: 20,
                        variant: settings.liquidGlassVariant,
                        nsTintColor: nil,
                        interactive: false
                    )
                }
            }
            .overlay {
                Capsule()
                    .strokeBorder(
                        accessibility.increaseContrast
                            ? Color.primary.opacity(0.45)
                            : (colorScheme == .dark ? Color.white.opacity(0.24) : Color.black.opacity(0.10)),
                        lineWidth: accessibility.increaseContrast ? 1.0 : 0.75
                    )
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(text)
        .help("Click to dismiss")
    }
}

/// Notch-anchored Plug-In / Unplug Liquid Glass pill debounced 0.8s so USB-PD negotiation settles.
final class PlugHUDController {
    private let settings: AppSettings
    private let accessibility: AccessibilityMonitor
    private let notchHUD: NotchHUDController
    private var lastPluggedIn: Bool?
    private var pendingWorkItem: DispatchWorkItem?
    private var dismissWorkItem: DispatchWorkItem?
    private var panel: NSPanel?

    init(settings: AppSettings, accessibility: AccessibilityMonitor, notchHUD: NotchHUDController) {
        self.settings = settings
        self.accessibility = accessibility
        self.notchHUD = notchHUD
    }

    func observe(snapshot: BatterySnapshot) {
        guard snapshot.hasBattery else { return }
        guard let prev = lastPluggedIn else {
            lastPluggedIn = snapshot.isPluggedIn
            return
        }
        guard prev != snapshot.isPluggedIn else { return }
        lastPluggedIn = snapshot.isPluggedIn

        guard settings.plugHudEnabled else { return }
        pendingWorkItem?.cancel()
        let isPlugged = snapshot.isPluggedIn
        let work = DispatchWorkItem { [weak self] in
            self?.present(pluggedIn: isPlugged, snapshot: snapshot)
        }
        pendingWorkItem = work
        // Wait 0.8s for USB-PD negotiation & charging status to settle
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: work)
    }

    func updateAndPresent(snapshotProvider: @escaping () -> BatterySnapshot) {
        let snap = snapshotProvider()
        guard snap.hasBattery else { return }
        guard let prev = lastPluggedIn else {
            lastPluggedIn = snap.isPluggedIn
            return
        }
        guard prev != snap.isPluggedIn else { return }
        lastPluggedIn = snap.isPluggedIn

        guard settings.plugHudEnabled else { return }
        pendingWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            let settled = snapshotProvider()
            self?.present(pluggedIn: settled.isPluggedIn, snapshot: settled)
        }
        pendingWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: work)
    }

    func dismiss() {
        dismissWorkItem?.cancel()
        dismissWorkItem = nil
        guard let p = panel else { return }
        if accessibility.reduceMotion {
            p.orderOut(nil)
            if self.panel === p { self.panel = nil }
            return
        }
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.18
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            p.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            p.orderOut(nil)
            if self?.panel === p { self?.panel = nil }
        })
    }

    private func present(pluggedIn: Bool, snapshot: BatterySnapshot) {
        dismissWorkItem?.cancel()
        panel?.orderOut(nil)

        let icon: String
        let text: String
        let accent: Color

        if pluggedIn {
            let phase = snapshot.chargePhase?.rawValue ?? (snapshot.isCharging ? "Charging" : "Connected")
            let shortPhase = phase == "Fast Charge" ? "Fast" : (phase == "On Hold" ? "On Hold" : phase)
            if let adapter = snapshot.adapter, adapter.watts > 0 {
                text = "\(adapter.watts)W · \(shortPhase)"
            } else {
                text = shortPhase
            }
            icon = snapshot.isCharging && snapshot.batteryPowerW > 0.15 ? "bolt.fill" : "powerplug.fill"
            accent = snapshot.isCharging && snapshot.batteryPowerW > 0.15 ? .green : VoltPalette.onHoldAmber
        } else {
            if let est = snapshot.effectiveTimeEstimateText(mode: settings.timeEstimateMode) {
                let short = est.replacingOccurrences(of: " remaining", with: "")
                text = "~\(short)"
            } else {
                text = "\(snapshot.percent)%"
            }
            icon = snapshot.percent <= 20 ? "battery.25percent" : "battery.75percent"
            accent = snapshot.percent <= 20 ? .orange : VoltPalette.fullTeal
        }

        if settings.hudStyle == .notch {
            let leftPct = "\(snapshot.percent)%"
            let rightMain: String
            let rightAcc: String?
            if pluggedIn {
                let phase = snapshot.chargePhase?.rawValue ?? (snapshot.isCharging ? "Charging" : "AC")
                let shortPhase = phase == "Fast Charge" ? "Fast" : (phase == "On Hold" ? "Hold" : (phase == "Charging" ? "Charge" : phase))
                if let adapter = snapshot.adapter, adapter.watts > 0 {
                    rightMain = "\(adapter.watts)W"
                    rightAcc = shortPhase
                } else {
                    rightMain = shortPhase
                    rightAcc = nil
                }
            } else {
                if let est = snapshot.effectiveTimeEstimateText(mode: settings.timeEstimateMode) {
                    rightMain = "~\(est.replacingOccurrences(of: " remaining", with: ""))"
                } else {
                    rightMain = "Battery"
                }
                rightAcc = nil
            }
            notchHUD.show(.compact(
                id: pluggedIn ? "vb.plug.in" : "vb.plug.out",
                icon: icon,
                accent: accent,
                leftText: leftPct,
                rightText: rightMain,
                rightAccentText: rightAcc,
                duration: 2.5
            ))
            return
        }

        let view = PlugHUDView(icon: icon, text: text, accent: accent) { [weak self] in
            self?.dismiss()
        }
        .environmentObject(settings)
        .environmentObject(accessibility)

        let hosting = NSHostingView(rootView: view)
        hosting.wantsLayer = true
        hosting.layer?.backgroundColor = NSColor.clear.cgColor
        let fit = hosting.fittingSize
        let width = max(180, min(380, fit.width))
        let height = max(38, fit.height)

        let screen = NSScreen.main ?? NSScreen.screens.first
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let originX = visible.midX - width / 2.0
        let targetY = visible.maxY - height - 10.0

        let startY = accessibility.reduceMotion ? targetY : (targetY + 12.0)
        let p = NSPanel(
            contentRect: NSRect(x: originX, y: startY, width: width, height: height),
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
        p.alphaValue = accessibility.reduceMotion ? 1.0 : 0.0
        p.orderFrontRegardless()
        self.panel = p

        if !accessibility.reduceMotion {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.22
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                p.animator().alphaValue = 1.0
                p.animator().setFrameOrigin(NSPoint(x: originX, y: targetY))
            }
        }

        let work = DispatchWorkItem { [weak self] in
            self?.dismiss()
        }
        dismissWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5, execute: work)
    }
}
