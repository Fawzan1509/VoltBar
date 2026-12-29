import SwiftUI

/// Seamless concave-shoulder notch silhouette that fuses flush into the physical MacBook top bezel.
/// Animates `topEarRadius` and `bottomCornerRadius` smoothly during expand/morph/collapse transitions.
struct NotchShape: InsettableShape {
    var topEarRadius: CGFloat
    var bottomCornerRadius: CGFloat
    var isFloating: Bool = false
    var insetAmount: CGFloat = 0

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(topEarRadius, bottomCornerRadius) }
        set {
            topEarRadius = newValue.first
            bottomCornerRadius = newValue.second
        }
    }

    func inset(by amount: CGFloat) -> some InsettableShape {
        var copy = self
        copy.insetAmount += amount
        return copy
    }

    func path(in originalRect: CGRect) -> Path {
        let rect = isFloating
            ? originalRect.insetBy(dx: insetAmount, dy: insetAmount)
            : CGRect(
                x: originalRect.minX + insetAmount,
                y: originalRect.minY,
                width: max(0, originalRect.width - insetAmount * 2),
                height: max(0, originalRect.height - insetAmount)
            )
        if isFloating {
            let r = min(bottomCornerRadius, min(rect.width, rect.height) / 2.0)
            return RoundedRectangle(cornerRadius: r, style: .continuous).path(in: rect)
        }

        let ear = max(0, min(topEarRadius, rect.width / 4.0, rect.height / 2.0))
        let bot = max(0, min(bottomCornerRadius, (rect.width - ear * 2.0) / 2.0, rect.height - ear))

        var p = Path()
        // Start at top-left outer ear tip flush against y = 0
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        // Flat top edge flush against the physical top bezel
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))

        // Top-right concave shoulder fillet curving inward/downward
        p.addQuadCurve(
            to: CGPoint(x: rect.maxX - ear, y: rect.minY + ear),
            control: CGPoint(x: rect.maxX - ear, y: rect.minY)
        )

        // Right vertical edge
        p.addLine(to: CGPoint(x: rect.maxX - ear, y: rect.maxY - bot))

        // Bottom-right rounded corner
        p.addQuadCurve(
            to: CGPoint(x: rect.maxX - ear - bot, y: rect.maxY),
            control: CGPoint(x: rect.maxX - ear, y: rect.maxY)
        )

        // Bottom edge
        p.addLine(to: CGPoint(x: rect.minX + ear + bot, y: rect.maxY))

        // Bottom-left rounded corner
        p.addQuadCurve(
            to: CGPoint(x: rect.minX + ear, y: rect.maxY - bot),
            control: CGPoint(x: rect.minX + ear, y: rect.maxY)
        )

        // Left vertical edge
        p.addLine(to: CGPoint(x: rect.minX + ear, y: rect.minY + ear))

        // Top-left concave shoulder fillet flaring outward to the top bezel
        p.addQuadCurve(
            to: CGPoint(x: rect.minX, y: rect.minY),
            control: CGPoint(x: rect.minX + ear, y: rect.minY)
        )

        p.closeSubpath()
        return p
    }
}
