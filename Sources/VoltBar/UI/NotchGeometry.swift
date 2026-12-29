import AppKit
import Foundation

struct NotchMetrics: Equatable {
    var screenFrame: NSRect
    var visibleFrame: NSRect
    var hasNotch: Bool
    var notchWidth: CGFloat
    var notchHeight: CGFloat
    var hostWidth: CGFloat
    var hostHeight: CGFloat

    /// Top Y coordinate in Cocoa screen space where the panel's top edge should be pinned.
    var panelTopY: CGFloat {
        hasNotch ? screenFrame.maxY : (visibleFrame.maxY - 6.0)
    }

    var panelFrame: NSRect {
        let originX = screenFrame.midX - hostWidth / 2.0
        let originY = panelTopY - hostHeight
        return NSRect(x: originX, y: originY, width: hostWidth, height: hostHeight)
    }
}

/// Computes exact MacBook hardware notch bounds using strictly public `NSScreen` APIs.
enum NotchGeometry {
    static let maxHostWidth: CGFloat = 460
    static let maxHostHeight: CGFloat = 176
    static let fallbackNotchWidth: CGFloat = 185

    static func resolve() -> NotchMetrics {
        let screen = targetScreen()
        let frame = screen?.frame ?? NSRect(x: 0, y: 0, width: 1512, height: 982)
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1512, height: 944)
        let topInset = screen?.safeAreaInsets.top ?? 0

        if let screen, topInset > 0 {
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
                notchWidth: computedWidth,
                notchHeight: topInset,
                hostWidth: min(maxHostWidth, frame.width),
                hostHeight: maxHostHeight
            )
        }

        // Non-notched or external display fallback: sleek floating capsule anchored 6 pt below menu bar.
        return NotchMetrics(
            screenFrame: frame,
            visibleFrame: visible,
            hasNotch: false,
            notchWidth: 120,
            notchHeight: 0,
            hostWidth: min(maxHostWidth, frame.width),
            hostHeight: maxHostHeight
        )
    }

    private static func targetScreen() -> NSScreen? {
        let screens = NSScreen.screens
        guard !screens.isEmpty else { return NSScreen.main }
        // Prefer built-in notched display if active
        if let notched = screens.first(where: { $0.safeAreaInsets.top > 0 }) {
            return notched
        }
        // Otherwise pick the display currently containing the mouse cursor
        let mouse = NSEvent.mouseLocation
        if let underMouse = screens.first(where: { $0.frame.contains(mouse) }) {
            return underMouse
        }
        return NSScreen.main ?? screens.first
    }
}
