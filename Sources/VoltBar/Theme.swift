import AppKit
import SwiftUI

/// Centralized concentric corner radii: `innerRadius = max(4, outerRadius - padding)`.
enum VoltBarMetrics {
    static let panelWidth: CGFloat = 356
    static let panelHeight: CGFloat = 532
    static let panelRadius: CGFloat = 20
    static let outerPadding: CGFloat = 12
    static let cardRadius: CGFloat = 12
    static let cardPadding: CGFloat = 12
    static let innerRadius: CGFloat = 8
    static let tabBarInset: CGFloat = 4
    static let screenEdgeMargin: CGFloat = 8
}

enum VoltPalette {
    /// Warm amber (#F59E0B) used for On Hold / AC Idle states so it contrasts sharply against green plugged-in shading.
    static let onHoldAmber = Color(red: 0.96, green: 0.62, blue: 0.04)
    static let fullTeal = Color(red: 0.25, green: 0.68, blue: 0.85)
    static let coolCyan = Color(red: 0.20, green: 0.72, blue: 0.82)
    static let coralRed = Color(red: 0.96, green: 0.36, blue: 0.34)

    static func batteryAccent(for snapshot: BatterySnapshot, colorScheme: ColorScheme = .dark) -> Color {
        if !snapshot.hasBattery { return fullTeal }
        if snapshot.isCharging && snapshot.batteryPowerW > 0.15 { return .green }
        if snapshot.isFullyCharged && snapshot.isPluggedIn { return fullTeal }
        if snapshot.holdReason == .thermalHold { return coralRed }
        if snapshot.isOnHold { return onHoldAmber }
        if snapshot.isPluggedIn { return fullTeal }
        if snapshot.percent <= 15 { return .red }
        if snapshot.percent <= 25 { return .orange }
        return colorScheme == .dark
            ? Color(nsColor: NSColor(calibratedWhite: 0.86, alpha: 1.0))
            : Color(red: 0.28, green: 0.45, blue: 0.56)
    }

    static func temperatureColor(_ celsius: Double) -> Color {
        if celsius >= 40.0 { return coralRed }
        if celsius >= 33.0 { return onHoldAmber }
        return coolCyan
    }

    static func secondaryCaption(colorScheme: ColorScheme, increaseContrast: Bool = false) -> Color {
        if increaseContrast {
            return Color.primary.opacity(colorScheme == .dark ? 0.88 : 0.82)
        }
        return Color.primary.opacity(colorScheme == .dark ? 0.72 : 0.66)
    }

    static func selectedChipFill(colorScheme: ColorScheme) -> Color {
        Color.accentColor.opacity(colorScheme == .dark ? 0.22 : 0.16)
    }

    static func selectedChipStroke() -> Color {
        Color.accentColor.opacity(0.45)
    }

    static func healthColor(_ percent: Int) -> Color {
        if percent >= 85 { return .green }
        if percent >= 75 { return .orange }
        return .red
    }

    static func thermalStateLabel(_ state: ProcessInfo.ThermalState) -> String {
        switch state {
        case .nominal: return "Nominal"
        case .fair: return "Fair"
        case .serious: return "Serious"
        case .critical: return "Critical"
        @unknown default: return "Unknown"
        }
    }

    static func thermalStateColor(_ state: ProcessInfo.ThermalState) -> Color {
        switch state {
        case .nominal: return .green
        case .fair: return .yellow
        case .serious: return .orange
        case .critical: return .red
        @unknown default: return .secondary
        }
    }

    /// Blends an accent color heavily toward neutral so adaptive Liquid Glass tinting never looks washed out green.
    static func subtleGlassTint(_ color: Color, colorScheme: ColorScheme) -> NSColor {
        let base = NSColor(color).usingColorSpace(.sRGB) ?? NSColor.controlAccentColor
        let neutral: NSColor = colorScheme == .dark ? NSColor(calibratedWhite: 0.72, alpha: 1.0) : NSColor(calibratedWhite: 0.90, alpha: 1.0)
        let blended = base.blended(withFraction: 0.65, of: neutral) ?? neutral
        let alpha: CGFloat = colorScheme == .dark ? 0.06 : 0.07
        return blended.withAlphaComponent(alpha)
    }
}

/// Native macOS 26+ Liquid Glass surface strictly for the outer popover shell & floating HUD pills.
struct NativeGlassBackground: NSViewRepresentable {
    var cornerRadius: CGFloat
    var variant: LiquidGlassVariant
    var nsTintColor: NSColor?
    var interactive: Bool = false

    func makeNSView(context: Context) -> NSView {
        if #available(macOS 26.0, *) {
            let glass = NSGlassEffectView()
            glass.cornerRadius = cornerRadius
            glass.style = variant == .clear ? .clear : .regular
            glass.tintColor = nsTintColor
            if #available(macOS 27.0, *) {
                glass.effectIsInteractive = interactive
            }
            return glass
        } else {
            let fx = NSVisualEffectView()
            fx.blendingMode = .behindWindow
            fx.material = variant == .clear ? .hudWindow : .popover
            fx.state = .active
            fx.wantsLayer = true
            fx.layer?.cornerRadius = cornerRadius
            fx.layer?.masksToBounds = true
            return fx
        }
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        if #available(macOS 26.0, *), let glass = nsView as? NSGlassEffectView {
            glass.cornerRadius = cornerRadius
            glass.style = variant == .clear ? .clear : .regular
            glass.tintColor = nsTintColor
            if #available(macOS 27.0, *) {
                glass.effectIsInteractive = interactive
            }
        } else if let fx = nsView as? NSVisualEffectView {
            fx.material = variant == .clear ? .hudWindow : .popover
            fx.layer?.cornerRadius = cornerRadius
        }
    }
}

/// Interior card surface obeying Apple's "No Glass on Glass" hierarchy:
/// flat translucent surface tint + top-lit specular hairline stroke (never nests NSGlassEffectView).
struct VoltCard<Content: View>: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var accessibility: AccessibilityMonitor
    @Environment(\.colorScheme) private var colorScheme
    var cornerRadius: CGFloat = VoltBarMetrics.cardRadius
    var padding: CGFloat = VoltBarMetrics.cardPadding
    var tint: Color? = nil
    var interactive: Bool = false
    @ViewBuilder var content: () -> Content

    var body: some View {
        let resolvedRadius = VoltBarMetrics.cardRadius
        let baseFill: Color = {
            if accessibility.reduceTransparency {
                return colorScheme == .dark
                    ? Color(nsColor: NSColor(calibratedWhite: 0.16, alpha: 1.0))
                    : Color(nsColor: NSColor(calibratedWhite: 0.99, alpha: 1.0))
            }
            if settings.liquidGlassEnabled {
                return colorScheme == .dark
                    ? Color.white.opacity(settings.liquidGlassVariant == .clear ? 0.065 : 0.085)
                    : Color.white.opacity(settings.liquidGlassVariant == .clear ? 0.34 : 0.56)
            }
            return colorScheme == .dark ? Color.white.opacity(0.065) : Color.black.opacity(0.038)
        }()

        let tintOverlay: Color = {
            if settings.dynamicGlassTint, let tint {
                return tint.opacity(colorScheme == .dark ? 0.05 : 0.06)
            }
            return .clear
        }()

        let strokeWidth: CGFloat = accessibility.increaseContrast ? 1.0 : 0.85

        VStack(alignment: .leading, spacing: 0) {
            content()
        }
        .padding(padding)
        .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                ZStack {
                    RoundedRectangle(cornerRadius: resolvedRadius, style: .continuous)
                        .fill(baseFill)
                    if tintOverlay != .clear {
                        RoundedRectangle(cornerRadius: resolvedRadius, style: .continuous)
                            .fill(tintOverlay)
                    }
                }
            }
            .overlay {
                RoundedRectangle(cornerRadius: resolvedRadius, style: .continuous)
                    .strokeBorder(
                        accessibility.increaseContrast
                            ? LinearGradient(
                                colors: [Color.primary.opacity(0.45), Color.primary.opacity(0.32)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                            : LinearGradient(
                                colors: settings.liquidGlassEnabled
                                    ? (colorScheme == .dark
                                        ? [Color.white.opacity(0.22), Color.white.opacity(0.05)]
                                        : [Color.white.opacity(0.75), Color.black.opacity(0.08)])
                                    : (colorScheme == .dark
                                        ? [Color.white.opacity(0.14), Color.white.opacity(0.04)]
                                        : [Color.black.opacity(0.09), Color.black.opacity(0.04)]),
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                        lineWidth: strokeWidth
                    )
            }
            .clipShape(RoundedRectangle(cornerRadius: resolvedRadius, style: .continuous))
    }
}

/// Outer popover shell surface: hosts the single `NSGlassEffectView` pass (falling back to opaque windowBackgroundColor when Reduce Transparency is on).
/// Keeps a stable view identity across Glass/Solid toggles using `.glassEffect(.identity)` on macOS 26+.
struct PanelShellBackground: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var accessibility: AccessibilityMonitor
    @Environment(\.colorScheme) private var colorScheme
    var accentTint: Color

    var body: some View {
        let radius = VoltBarMetrics.panelRadius
        let useGlass = settings.liquidGlassEnabled && !accessibility.reduceTransparency
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let resolvedTint: NSColor? = (useGlass && settings.dynamicGlassTint)
            ? VoltPalette.subtleGlassTint(accentTint, colorScheme: colorScheme)
            : nil
        let overlayFill: Color = {
            if useGlass {
                return colorScheme == .dark
                    ? Color.black.opacity(settings.liquidGlassVariant == .clear ? 0.14 : 0.24)
                    : Color.white.opacity(settings.liquidGlassVariant == .clear ? 0.12 : 0.26)
            }
            if accessibility.reduceTransparency {
                return Color(nsColor: .windowBackgroundColor)
            }
            return colorScheme == .dark
                ? Color(nsColor: NSColor(calibratedWhite: 0.12, alpha: 1.0))
                : Color(nsColor: NSColor(calibratedWhite: 0.97, alpha: 1.0))
        }()

        ZStack {
            if #available(macOS 26.0, *) {
                shape
                    .fill(overlayFill)
                    .glassEffect(
                        useGlass
                            ? (settings.liquidGlassVariant == .clear ? .clear : .regular)
                            : .identity,
                        in: shape
                    )
                if let resolvedTint {
                    shape.fill(Color(nsColor: resolvedTint))
                }
            } else {
                NativeGlassBackground(
                    cornerRadius: radius,
                    variant: settings.liquidGlassVariant,
                    nsTintColor: resolvedTint,
                    interactive: false
                )
                .opacity(useGlass ? 1 : 0)
                shape.fill(overlayFill)
            }
        }
        .overlay {
            shape
                .strokeBorder(
                    accessibility.increaseContrast
                        ? LinearGradient(
                            colors: [Color.primary.opacity(0.55), Color.primary.opacity(0.42)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                        : (useGlass
                            ? LinearGradient(
                                colors: colorScheme == .dark
                                    ? [Color.white.opacity(0.32), Color.white.opacity(0.08)]
                                    : [Color.white.opacity(0.85), Color.black.opacity(0.08)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                            : LinearGradient(
                                colors: colorScheme == .dark
                                    ? [Color.white.opacity(0.14), Color.white.opacity(0.08)]
                                    : [Color.black.opacity(0.09), Color.black.opacity(0.09)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )),
                    lineWidth: 1.0
                )
        }
        .clipShape(shape)
    }
}

struct SectionLabel: View {
    var text: String

    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 10, weight: .semibold, design: .default))
            .tracking(0.6)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 2)
    }
}

/// Native soft scroll edge feathering on macOS 26+, lightweight gradient mask fallback on macOS 14–25.
struct BottomScrollFadeMask: ViewModifier {
    var fadeHeight: CGFloat = 14

    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            content.scrollEdgeEffectStyle(.soft, for: .vertical)
        } else {
            content.mask(
                VStack(spacing: 0) {
                    Rectangle().fill(Color.black)
                    LinearGradient(
                        colors: [Color.black, Color.black.opacity(0.0)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: fadeHeight)
                }
            )
        }
    }
}

/// Borderless translucent row highlight for hover states (no extra strokes or nested glass).
struct BorderlessHoverRow: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    var isHovered: Bool
    var cornerRadius: CGFloat = VoltBarMetrics.innerRadius

    func body(content: Content) -> some View {
        content.background(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(
                    isHovered
                        ? Color.primary.opacity(colorScheme == .dark ? 0.06 : 0.05)
                        : Color.clear
                )
        )
    }
}

extension View {
    func hoverRowHighlight(_ isHovered: Bool, cornerRadius: CGFloat = VoltBarMetrics.innerRadius) -> some View {
        modifier(BorderlessHoverRow(isHovered: isHovered, cornerRadius: cornerRadius))
    }
}
