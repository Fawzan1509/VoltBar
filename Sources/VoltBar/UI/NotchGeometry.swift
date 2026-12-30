import AppKit
import CoreGraphics
import Foundation

enum NotchPresentationStyle: Equatable {
    case builtInNotch
    case externalFloatingIsland
}

struct NotchMetrics: Equatable {
    var screenFrame: NSRect
    var visibleFrame: NSRect
    var hasNotch: Bool
    var isBuiltin: Bool
    var presentationStyle: NotchPresentationStyle
    var notchWidth: CGFloat
    var notchHeight: CGFloat
    var hostWidth: CGFloat
    var hostHeight: CGFloat

    /// Top Y coordinate in Cocoa screen space where the panel's top edge should be pinned.
    var panelTopY: CGFloat {
        if presentationStyle == .builtInNotch {
            return screenFrame.maxY
        }
        let menuBarHeight = max(0, screenFrame.maxY - visibleFrame.maxY)
        return menuBarHeight > 0 ? (visibleFrame.maxY - 8.0) : (screenFrame.maxY - 12.0)
    }

    var panelFrame: NSRect {
        let originX = screenFrame.midX - hostWidth / 2.0
        let originY = panelTopY - hostHeight
        return NSRect(x: originX, y: originY, width: hostWidth, height: hostHeight)
    }
}

/// Computes built-in MacBook notch bounds or external monitor floating Dynamic Island bounds
/// using strictly public `AppKit` + `CoreGraphics` APIs. Never caches stale `NSScreen` references.
enum NotchGeometry {
    static let horizontalShadowPadding: CGFloat = 44
    static let bottomShadowPadding: CGFloat = 34
    static let maxIslandWidth: CGFloat = 392
    static let maxIslandHeight: CGFloat = 132
    static let maxHostWidth: CGFloat = maxIslandWidth + horizontalShadowPadding * 2 // 480 pt
    static let maxHostHeight: CGFloat = maxIslandHeight + bottomShadowPadding // 166 pt
    static let fallbackNotchWidth: CGFloat = 185

    static func isBuiltinDisplay(_ screen: NSScreen) -> Bool {
        guard let num = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
            return screen.safeAreaInsets.top > 0
        }
        return CGDisplayIsBuiltin(CGDirectDisplayID(num.uint32Value)) != 0
    }

    /// Resolves the target screen metrics for presenting a HUD right now.
    /// Returns `nil` when external monitor HUD is disabled and no built-in display is online (clamshell mode).
    static func resolve(allowExternal: Bool = true) -> NotchMetrics? {
        let screens = NSScreen.screens
        guard !screens.isEmpty else {
            return fallbackMetrics()
        }

        let mouse = NSEvent.mouseLocation
        let activeScreen = screens.first(where: { $0.frame.contains(mouse) })
            ?? NSScreen.main
            ?? screens[0]

        let target: NSScreen
        if allowExternal {
            target = activeScreen
        } else {
            if isBuiltinDisplay(activeScreen) {
                target = activeScreen
            } else if let builtIn = screens.first(where: { isBuiltinDisplay($0) }) {
                target = builtIn
            } else {
                // Clamshell mode with external display(s) only and external HUD disabled
                return nil
            }
        }

        return metrics(for: target)
    }

    static func metrics(for screen: NSScreen) -> NotchMetrics {
        let frame = screen.frame
        let visible = screen.visibleFrame
        let topInset = screen.safeAreaInsets.top
        let builtin = isBuiltinDisplay(screen)

        if builtin && topInset > 0 {
            let computedWidth: CGFloat
            if let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
                let raw = frame.width - left.width - right.width
                computedWidth = (raw >= 120 && raw <= 320) ? raw : fallbackNotchWidth
            } else {
                computedWidth = fallbackNotchWidth
            }
            return NotchMetrics(
                screenFrame: frame,
                visibleFrame: visible,
                hasNotch: true,
                isBuiltin: true,
                presentationStyle: .builtInNotch,
                notchWidth: computedWidth,
                notchHeight: topInset,
                hostWidth: min(max(maxHostWidth, computedWidth + 240), frame.width),
                hostHeight: maxHostHeight
            )
        }

        // External or non-notched display: purpose-built Floating Dynamic Island Pill (no fake camera gap)
        return NotchMetrics(
            screenFrame: frame,
            visibleFrame: visible,
            hasNotch: false,
            isBuiltin: builtin,
            presentationStyle: .externalFloatingIsland,
            notchWidth: 0,
            notchHeight: 0,
            hostWidth: min(maxHostWidth, frame.width),
            hostHeight: 140
        )
    }

    static func fallbackMetrics() -> NotchMetrics {
        NotchMetrics(
            screenFrame: NSRect(x: 0, y: 0, width: 1512, height: 982),
            visibleFrame: NSRect(x: 0, y: 0, width: 1512, height: 944),
            hasNotch: true,
            isBuiltin: true,
            presentationStyle: .builtInNotch,
            notchWidth: fallbackNotchWidth,
            notchHeight: 38,
            hostWidth: maxHostWidth,
            hostHeight: maxHostHeight
        )
    }
}
