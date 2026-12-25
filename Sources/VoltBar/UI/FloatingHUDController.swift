import AppKit
import SwiftUI

private struct HUDAlertView: View {
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.colorScheme) private var colorScheme
    var title: String
    var bodyText: String
    var icon: String
    var accent: Color
    var onDismiss: () -> Void

    var body: some View {
        Button(action: onDismiss) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(accent)
                    .frame(width: 24, height: 24)
                    .background(accent.opacity(0.16), in: Circle())

                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(bodyText)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background {
                if settings.liquidGlassEnabled {
                    NativeGlassBackground(
                        cornerRadius: 22,
                        variant: settings.liquidGlassVariant,
                        nsTintColor: settings.dynamicGlassTint
                            ? VoltPalette.subtleGlassTint(accent, colorScheme: colorScheme)
                            : nil,
                        interactive: false
                    )
                } else {
                    let bg = colorScheme == .dark
                        ? Color(nsColor: NSColor(calibratedWhite: 0.14, alpha: 1.0))
                        : Color(nsColor: NSColor(calibratedWhite: 0.97, alpha: 1.0))
                    Capsule().fill(bg)
                }
            }
            .overlay {
                Capsule()
                    .strokeBorder(
                        colorScheme == .dark ? Color.white.opacity(0.22) : Color.black.opacity(0.10),
                        lineWidth: 0.75
                    )
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// Optional borderless, non-activating floating Liquid Glass HUD alert pill anchored below the menu bar/notch.
final class FloatingHUDController {
    private let settings: AppSettings
    private var panel: NSPanel?
    private var dismissWorkItem: DispatchWorkItem?

    init(settings: AppSettings) {
        self.settings = settings
    }

    func show(title: String, body: String, icon: String = "bolt.fill", accent: Color = .orange) {
        DispatchQueue.main.async { [weak self] in
            self?.presentOnMain(title: title, body: body, icon: icon, accent: accent)
        }
    }

    func dismiss() {
        dismissWorkItem?.cancel()
        dismissWorkItem = nil
        guard let p = panel else { return }
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.2
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            p.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            p.orderOut(nil)
            if self?.panel === p {
                self?.panel = nil
            }
        })
    }

    private func presentOnMain(title: String, body: String, icon: String, accent: Color) {
        dismissWorkItem?.cancel()
        panel?.orderOut(nil)

        let view = HUDAlertView(title: title, bodyText: body, icon: icon, accent: accent) { [weak self] in
            self?.dismiss()
        }
        .environmentObject(settings)

        let hosting = NSHostingView(rootView: view)
        hosting.wantsLayer = true
        hosting.layer?.backgroundColor = NSColor.clear.cgColor
        let fit = hosting.fittingSize
        let width = max(220, min(420, fit.width))
        let height = max(42, fit.height)

        let screen = NSScreen.main ?? NSScreen.screens.first
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let originX = visible.midX - width / 2.0
        let originY = visible.maxY - height - 10.0

        let p = NSPanel(
            contentRect: NSRect(x: originX, y: originY, width: width, height: height),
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
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.5, execute: work)
    }
}
