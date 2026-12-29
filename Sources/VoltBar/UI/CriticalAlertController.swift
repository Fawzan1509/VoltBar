import AppKit
import SwiftUI

private struct CriticalAlertBannerView: View {
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.colorScheme) private var colorScheme
    var percent: Int
    var minutesLeft: Int?
    var onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "battery.0percent")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 34, height: 34)
                .background(Color.red.gradient, in: Circle())

            VStack(alignment: .leading, spacing: 2) {
                Text("Critical Battery — \(percent)%")
                    .font(.system(size: 13.5, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)
                let est = minutesLeft.map { "~\($0) min left — plug in now" } ?? "Plug in immediately to avoid losing work"
                Text(est)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }

            Spacer(minLength: 8)

            Button(action: onDismiss) {
                Text("Dismiss")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 5)
                    .background(Color.red, in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background {
            if settings.liquidGlassEnabled {
                NativeGlassBackground(
                    cornerRadius: 18,
                    variant: settings.liquidGlassVariant,
                    nsTintColor: NSColor.systemRed.withAlphaComponent(0.18),
                    interactive: true
                )
            } else {
                let bg = colorScheme == .dark
                    ? Color(nsColor: NSColor(calibratedRed: 0.22, green: 0.08, blue: 0.08, alpha: 1.0))
                    : Color(nsColor: NSColor(calibratedRed: 1.0, green: 0.94, blue: 0.94, alpha: 1.0))
                RoundedRectangle(cornerRadius: 18, style: .continuous).fill(bg)
            }
        }
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.red.opacity(0.65), lineWidth: 1.2)
        }
    }
}

/// High-contrast floating Liquid Glass critical battery warning banner (3%–5%).
/// Non-activating so full-screen games/apps stay intact; auto-dismisses on plug-in or after 10 s.
final class CriticalAlertController {
    private let settings: AppSettings
    private var panel: NSPanel?
    private var dismissWorkItem: DispatchWorkItem?

    init(settings: AppSettings) {
        self.settings = settings
    }

    func show(percent: Int, minutesLeft: Int?) {
        DispatchQueue.main.async { [weak self] in
            self?.presentOnMain(percent: percent, minutesLeft: minutesLeft)
        }
    }

    func dismiss() {
        dismissWorkItem?.cancel()
        dismissWorkItem = nil
        guard let p = panel else { return }
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.18
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            p.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            p.orderOut(nil)
            if self?.panel === p {
                self?.panel = nil
            }
        })
    }

    private func presentOnMain(percent: Int, minutesLeft: Int?) {
        dismissWorkItem?.cancel()
        panel?.orderOut(nil)

        NSSound(named: NSSound.Name("Sosumi"))?.play()

        let view = CriticalAlertBannerView(percent: percent, minutesLeft: minutesLeft) { [weak self] in
            self?.dismiss()
        }
        .environmentObject(settings)

        let hosting = NSHostingView(rootView: view)
        hosting.wantsLayer = true
        hosting.layer?.backgroundColor = NSColor.clear.cgColor
        let fit = hosting.fittingSize
        let width = max(320, min(460, fit.width))
        let height = max(56, fit.height)

        let screen = NSScreen.main ?? NSScreen.screens.first
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let originX = visible.midX - width / 2.0
        let originY = visible.maxY - height - 14.0

        let p = NSPanel(
            contentRect: NSRect(x: originX, y: originY, width: width, height: height),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.level = .floating
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary]
        p.appearance = settings.appearanceMode.nsAppearance
        p.contentView = hosting
        p.alphaValue = 0
        p.orderFrontRegardless()
        self.panel = p

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.22
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            p.animator().alphaValue = 1
        }

        let work = DispatchWorkItem { [weak self] in
            self?.dismiss()
        }
        dismissWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 10.0, execute: work)
    }
}
