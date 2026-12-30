import AppKit
import SwiftUI

/// Shared concentric corner geometry tokens (`outerRadius = innerRadius + padding`).
enum VoltBarRadius {
    static let panel: CGFloat = 20
    static let card: CGFloat = 12
    static let inner: CGFloat = 8
    static let badge: CGFloat = 999
}

/// Centralized layout & concentric corner metrics.
enum VoltBarMetrics {
    static let panelWidth: CGFloat = 356
    static let panelHeight: CGFloat = 532
    static let panelRadius: CGFloat = VoltBarRadius.panel
    static let outerPadding: CGFloat = 10
    static let cardRadius: CGFloat = VoltBarRadius.card
    static let cardPadding: CGFloat = 12
    static let innerRadius: CGFloat = VoltBarRadius.inner
    static let tabBarInset: CGFloat = 4
    static let screenEdgeMargin: CGFloat = 8
}

enum VoltPalette {
    /// Warm amber used for On Hold / AC Idle states (darker, high-contrast in Light Mode).
    static let onHoldAmber = Color(red: 0.96, green: 0.62, blue: 0.04)
    static let fullTeal = Color(red: 0.25, green: 0.68, blue: 0.85)
    static let coolCyan = Color(red: 0.20, green: 0.72, blue: 0.82)
    static let coralRed = Color(red: 0.96, green: 0.36, blue: 0.34)

    static func emerald(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.22, green: 0.85, blue: 0.45)
            : Color(red: 0.07, green: 0.58, blue: 0.27)
    }

    static func amber(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.98, green: 0.68, blue: 0.14)
            : Color(red: 0.76, green: 0.43, blue: 0.0)
    }

    static func coral(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.98, green: 0.40, blue: 0.38)
            : Color(red: 0.78, green: 0.16, blue: 0.15)
    }

    static func batteryAccent(for snapshot: BatterySnapshot, colorScheme: ColorScheme = .dark) -> Color {
        if !snapshot.hasBattery { return fullTeal }
        if snapshot.isCharging && snapshot.batteryPowerW > 0.15 { return emerald(for: colorScheme) }
        if snapshot.isFullyCharged && snapshot.isPluggedIn { return fullTeal }
        if snapshot.holdReason == .thermalHold || snapshot.isHybridDrain { return coral(for: colorScheme) }
        if snapshot.isOnHold { return amber(for: colorScheme) }
        if snapshot.isPluggedIn { return fullTeal }
        if snapshot.percent <= 15 { return coral(for: colorScheme) }
        if snapshot.percent <= 25 { return amber(for: colorScheme) }
        return colorScheme == .dark
            ? Color(nsColor: NSColor(calibratedWhite: 0.86, alpha: 1.0))
            : Color(red: 0.26, green: 0.40, blue: 0.52)
    }

    /// Whisper-subtle top-radial ambient wash color for Overview hero (nil = neutral cool glass).
    static func ambientWashColor(for snapshot: BatterySnapshot, heatThresholdC: Double, colorScheme: ColorScheme) -> Color? {
        if !snapshot.hasBattery { return nil }
        if snapshot.percent <= 15 || snapshot.isHybridDrain || snapshot.holdReason == .thermalHold {
            return coral(for: colorScheme)
        }
        if snapshot.isCharging && snapshot.batteryPowerW > 0.15 {
            return emerald(for: colorScheme)
        }
        let elevatedTemp = (snapshot.effectiveTemperatureC ?? 0) >= max(36.0, heatThresholdC - 4.0)
        if snapshot.isOnHold || elevatedTemp {
            return amber(for: colorScheme)
        }
        return nil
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
        let resolvedRadius = VoltBarRadius.card
        let baseFill: Color = {
            if accessibility.reduceTransparency {
                return Color(nsColor: .controlBackgroundColor)
            }
            if settings.liquidGlassEnabled {
                return colorScheme == .dark
                    ? Color.primary.opacity(settings.liquidGlassVariant == .clear ? 0.045 : 0.055)
                    : Color.white.opacity(settings.liquidGlassVariant == .clear ? 0.46 : 0.68)
            }
            return colorScheme == .dark ? Color.primary.opacity(0.045) : Color.white.opacity(0.72)
        }()

        let tintOverlay: Color = {
            if settings.dynamicGlassTint, !accessibility.reduceTransparency, let tint {
                return tint.opacity(colorScheme == .dark ? 0.045 : 0.055)
            }
            return .clear
        }()

        let strokeWidth: CGFloat = (accessibility.increaseContrast || accessibility.reduceTransparency) ? 1.0 : 0.5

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
                                colors: [Color.primary.opacity(0.48), Color.primary.opacity(0.36)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                            : LinearGradient(
                                colors: colorScheme == .dark
                                    ? [Color.white.opacity(0.10), Color.white.opacity(0.07)]
                                    : [Color.black.opacity(0.08), Color.black.opacity(0.08)],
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

/// Native soft scroll edge feathering on macOS 26+, crisp top + bottom gradient mask fallback on macOS 14–25.
struct BottomScrollFadeMask: ViewModifier {
    var fadeHeight: CGFloat = 12

    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            content.scrollEdgeEffectStyle(.soft, for: .vertical)
        } else {
            content.mask(
                VStack(spacing: 0) {
                    LinearGradient(
                        colors: [Color.black.opacity(0.0), Color.black],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: fadeHeight)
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
    func hoverRowHighlight(_ isHovered: Bool, cornerRadius: CGFloat = VoltBarRadius.inner) -> some View {
        modifier(BorderlessHoverRow(isHovered: isHovered, cornerRadius: cornerRadius))
    }
}

/// Micro-tactile interactive ButtonStyle with subtle hover wash, gentle press scale (0.985),
/// Reduce Motion support, and guaranteed full-bounds hit target.
struct VoltBarTactileButtonStyle<S: InsettableShape>: ButtonStyle {
    var shape: S
    @State private var isHovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                shape.fill(isHovered ? Color.primary.opacity(0.06) : Color.clear)
            )
            .scaleEffect(reduceMotion ? 1.0 : (configuration.isPressed ? 0.985 : 1.0))
            .animation(
                reduceMotion ? nil : .spring(response: 0.18, dampingFraction: 0.85),
                value: configuration.isPressed
            )
            .contentShape(shape)
            .onHover { isHovered = $0 }
    }
}

/// Calm, centered single-symbol + single-caption empty state shared across tabs.
struct CalmEmptyState: View {
    var symbol: String
    var caption: String

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .medium))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(.secondary)
            Text(caption)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 18)
    }
}

/// Whisper-subtle top-radial ambient tint clipped inside the 20 pt panel shell behind Overview hero.
struct AmbientStateWash: View {
    var color: Color?
    var reduceTransparency: Bool
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        if let color, !reduceTransparency {
            RadialGradient(
                colors: [
                    color.opacity(colorScheme == .dark ? 0.08 : 0.065),
                    color.opacity(0.0)
                ],
                center: UnitPoint(x: 0.5, y: 0.14),
                startRadius: 8,
                endRadius: 210
            )
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}
