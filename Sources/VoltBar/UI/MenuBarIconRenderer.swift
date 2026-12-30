import AppKit
import Foundation

enum PrismPowerState: Int, Hashable {
    case battery
    case charging
    case onHold
    case critical
}

/// Draws crisp 18×18 pt Retina template icons (and cached semantic-color Prism Bolt) centered cleanly for menu bars.
enum MenuBarIconRenderer {
    private struct PrismCacheKey: Hashable {
        let chargePercent: Int
        let powerArcBucket: Int // 0...12
        let powerState: PrismPowerState
        let useColor: Bool
        let isDarkMenuBar: Bool
    }

    private static var prismCache: [PrismCacheKey: NSImage] = [:]
    private static let prismLock = NSLock()
    private static let maxPrismCacheEntries = 64

    static func render(
        style: MenuBarIconStyle,
        snapshot: BatterySnapshot,
        menuBarMode: MenuBarDisplayMode,
        sparklineWatts: [Double] = [],
        prismSemanticColor: Bool = true,
        criticalThreshold: Int = 5,
        isDarkMenuBar: Bool = true,
        tripOverBudget: Bool = false
    ) -> NSImage {
        if style == .prismBolt {
            return renderPrismBolt(
                snapshot: snapshot,
                useColor: prismSemanticColor,
                criticalThreshold: criticalThreshold,
                isDarkMenuBar: isDarkMenuBar,
                tripOverBudget: tripOverBudget
            )
        }
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: false) { rect in
            let progress: CGFloat
            if (menuBarMode == .watts && !snapshot.isCharging) || !snapshot.hasBattery {
                let w = snapshot.smcSystemPowerW ?? abs(snapshot.batteryPowerW)
                let denom = max(30.0, Double(snapshot.adapter?.watts ?? 60))
                progress = CGFloat(max(0.0, min(1.0, w / denom)))
            } else {
                progress = CGFloat(max(0, min(100, snapshot.percent))) / 100.0
            }

            switch style {
            case .voltRing:
                drawVoltRing(in: rect, progress: progress, snapshot: snapshot)
            case .voltBolt:
                drawVoltBolt(in: rect, snapshot: snapshot)
            case .powerGauge:
                drawPowerGauge(in: rect, progress: progress, snapshot: snapshot)
            case .sparkline:
                drawSparkline(in: rect, watts: sparklineWatts, snapshot: snapshot)
            case .prismBolt:
                break
            }
            return true
        }
        image.isTemplate = true
        return image
    }

    /// Direct quantized-state renderer for Prism Bolt (used by menu bar + verification preview).
    static func renderPrismBolt(
        snapshot: BatterySnapshot,
        useColor: Bool,
        criticalThreshold: Int = 5,
        isDarkMenuBar: Bool = true,
        tripOverBudget: Bool = false
    ) -> NSImage {
        let baseState = prismState(for: snapshot, criticalThreshold: criticalThreshold)
        let state: PrismPowerState = (tripOverBudget && baseState == .battery) ? .onHold : baseState
        let pct = snapshot.hasBattery ? max(0, min(100, snapshot.percent)) : 100
        let arcFrac = prismArcFraction(for: snapshot, state: state)
        let bucket = max(0, min(12, Int((arcFrac * 12.0).rounded())))

        return renderPrismBolt(
            chargePercent: pct,
            powerArcBucket: bucket,
            state: state,
            useColor: useColor,
            isDarkMenuBar: isDarkMenuBar
        )
    }

    static func renderPrismBolt(
        chargePercent: Int,
        powerArcBucket: Int,
        state: PrismPowerState,
        useColor: Bool,
        isDarkMenuBar: Bool
    ) -> NSImage {
        let pct = max(0, min(100, chargePercent))
        let bucket = max(0, min(12, powerArcBucket))
        let key = PrismCacheKey(
            chargePercent: pct,
            powerArcBucket: bucket,
            powerState: state,
            useColor: useColor,
            isDarkMenuBar: isDarkMenuBar
        )

        prismLock.lock()
        if let cached = prismCache[key] {
            prismLock.unlock()
            return cached
        }
        prismLock.unlock()

        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: false) { _ in
            drawPrismBolt(
                chargePercent: pct,
                powerFraction: CGFloat(bucket) / 12.0,
                state: state,
                useColor: useColor,
                isDarkMenuBar: isDarkMenuBar
            )
            return true
        }
        image.isTemplate = !useColor

        prismLock.lock()
        if prismCache.count >= maxPrismCacheEntries {
            prismCache.removeAll(keepingCapacity: true)
        }
        prismCache[key] = image
        prismLock.unlock()
        return image
    }

    static func prismState(for snapshot: BatterySnapshot, criticalThreshold: Int) -> PrismPowerState {
        if snapshot.hasBattery && !snapshot.isPluggedIn && snapshot.percent <= criticalThreshold {
            return .critical
        }
        if snapshot.isCharging && snapshot.batteryPowerW > 0.15 {
            return .charging
        }
        if snapshot.isOnHold || (snapshot.isPluggedIn && !snapshot.isCharging) {
            return .onHold
        }
        return .battery
    }

    private static func prismArcFraction(for snapshot: BatterySnapshot, state: PrismPowerState) -> CGFloat {
        if state == .charging {
            let w = max(0.0, snapshot.batteryPowerW)
            return CGFloat(max(0.08, min(1.0, w / 100.0)))
        }
        let sysW = snapshot.smcSystemPowerW ?? abs(snapshot.batteryPowerW)
        return CGFloat(max(0.08, min(1.0, sysW / 60.0)))
    }

    // MARK: - 5. Prism Bolt (Faceted Crystalline Bolt + Level Fill + Side Load Arc + Spark Dot)

    private static func drawPrismBolt(
        chargePercent: Int,
        powerFraction: CGFloat,
        state: PrismPowerState,
        useColor: Bool,
        isDarkMenuBar: Bool
    ) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.setShouldAntialias(true)
        ctx.setAllowsAntialiasing(true)

        // Color palette (semantic color mode vs. template monochrome mode)
        let primaryColor: NSColor
        let highlightColor: NSColor
        if !useColor {
            primaryColor = .black
            highlightColor = NSColor.black.withAlphaComponent(0.32)
        } else {
            switch state {
            case .charging:
                primaryColor = isDarkMenuBar
                    ? NSColor(srgbRed: 0.16, green: 0.87, blue: 0.49, alpha: 1.0)
                    : NSColor(srgbRed: 0.06, green: 0.65, blue: 0.34, alpha: 1.0)
                highlightColor = isDarkMenuBar
                    ? NSColor(srgbRed: 0.80, green: 1.00, blue: 0.88, alpha: 0.68)
                    : NSColor(srgbRed: 0.90, green: 1.00, blue: 0.93, alpha: 0.65)
            case .onHold:
                primaryColor = isDarkMenuBar
                    ? NSColor(srgbRed: 0.98, green: 0.72, blue: 0.18, alpha: 1.0)
                    : NSColor(srgbRed: 0.85, green: 0.50, blue: 0.03, alpha: 1.0)
                highlightColor = isDarkMenuBar
                    ? NSColor(srgbRed: 1.00, green: 0.95, blue: 0.76, alpha: 0.70)
                    : NSColor(srgbRed: 1.00, green: 0.96, blue: 0.82, alpha: 0.65)
            case .critical:
                primaryColor = isDarkMenuBar
                    ? NSColor(srgbRed: 1.00, green: 0.35, blue: 0.31, alpha: 1.0)
                    : NSColor(srgbRed: 0.86, green: 0.15, blue: 0.15, alpha: 1.0)
                highlightColor = isDarkMenuBar
                    ? NSColor(srgbRed: 1.00, green: 0.80, blue: 0.78, alpha: 0.62)
                    : NSColor(srgbRed: 1.00, green: 0.85, blue: 0.84, alpha: 0.55)
            case .battery:
                primaryColor = isDarkMenuBar
                    ? NSColor(srgbRed: 0.95, green: 0.97, blue: 1.00, alpha: 1.0)
                    : NSColor(srgbRed: 0.12, green: 0.16, blue: 0.22, alpha: 1.0)
                highlightColor = isDarkMenuBar
                    ? NSColor(srgbRed: 1.00, green: 1.00, blue: 1.00, alpha: 0.72)
                    : NSColor(srgbRed: 1.00, green: 1.00, blue: 1.00, alpha: 0.52)
            }
        }

        // Bolt geometry shifted left-of-center for clean upper/lower-right indicator breathing room
        let top = CGPoint(x: 9.0, y: 16.4)
        let innerRight = CGPoint(x: 7.5, y: 10.4)
        let midRight = CGPoint(x: 11.7, y: 10.4)
        let bottom = CGPoint(x: 4.8, y: 1.6)
        let innerLeft = CGPoint(x: 6.3, y: 7.6)
        let midLeft = CGPoint(x: 2.1, y: 7.6)
        let core = CGPoint(x: 6.9, y: 9.0)

        let boltPath = CGMutablePath()
        boltPath.move(to: top)
        boltPath.addLine(to: midLeft)
        boltPath.addLine(to: innerLeft)
        boltPath.addLine(to: bottom)
        boltPath.addLine(to: midRight)
        boltPath.addLine(to: innerRight)
        boltPath.closeSubpath()

        // 6 strictly star-convex triangular facets sharing `core`
        let facets: [([CGPoint], CGFloat)] = [
            ([top, midLeft, core], 0.86),
            ([top, core, innerRight], 0.72),
            ([innerRight, core, midRight], 0.94),
            ([midRight, core, bottom], 0.76),
            ([bottom, core, innerLeft], 1.00),
            ([innerLeft, core, midLeft], 0.82)
        ]

        // 1. Unfilled upper portion: faint frosted internal facet wireframe
        ctx.saveGState()
        ctx.addPath(boltPath)
        ctx.clip()
        ctx.setStrokeColor(primaryColor.withAlphaComponent(0.32).cgColor)
        ctx.setLineWidth(0.55)
        ctx.setLineCap(.round)
        for pt in [top, innerRight, midRight, bottom, innerLeft, midLeft] {
            ctx.move(to: core)
            ctx.addLine(to: pt)
        }
        ctx.strokePath()
        ctx.restoreGState()

        // 2. Filled crystalline facets clipped bottom-to-top to live charge %
        let fillFraction: CGFloat
        if state == .critical {
            // Mostly hollow red wireframe with only the bottom tip lit solid
            fillFraction = max(0.18, min(0.24, CGFloat(chargePercent) / 100.0 + 0.16))
        } else {
            fillFraction = CGFloat(chargePercent) / 100.0
        }

        if fillFraction > 0.01 {
            let minY: CGFloat = 1.6
            let maxY: CGFloat = 16.4
            let fillTopY = minY + (maxY - minY) * fillFraction

            ctx.saveGState()
            ctx.clip(to: CGRect(x: 0, y: 0, width: 18, height: fillTopY))
            ctx.addPath(boltPath)
            ctx.clip()

            for (pts, alpha) in facets {
                ctx.beginPath()
                ctx.move(to: pts[0])
                ctx.addLine(to: pts[1])
                ctx.addLine(to: pts[2])
                ctx.closePath()
                let effectiveAlpha = useColor ? alpha : (0.58 + (alpha - 0.72) * 1.45)
                ctx.setFillColor(primaryColor.withAlphaComponent(min(1.0, max(0.45, effectiveAlpha))).cgColor)
                ctx.fillPath()
            }

            // Crisp internal specular facet creases inside filled portion
            ctx.setStrokeColor(useColor ? highlightColor.cgColor : NSColor.black.withAlphaComponent(0.28).cgColor)
            ctx.setLineWidth(0.55)
            ctx.setLineCap(.round)
            for pt in [top, innerRight, midRight, bottom, innerLeft, midLeft] {
                ctx.move(to: core)
                ctx.addLine(to: pt)
            }
            ctx.strokePath()
            ctx.restoreGState()
        }

        // 3. Crisp outer bolt wireframe (1.15 pt for sharp legibility on transparent macOS 26/27 menu bars)
        ctx.saveGState()
        ctx.addPath(boltPath)
        ctx.setStrokeColor(primaryColor.withAlphaComponent(useColor ? 0.96 : 1.0).cgColor)
        ctx.setLineWidth(1.15)
        ctx.setLineJoin(.round)
        ctx.setLineCap(.round)
        ctx.strokePath()
        ctx.restoreGState()

        // 4. Side Load Arc (live wattage) hugging the lower-right contour (~1.8–2.1 pt offset)
        let arcStart = CGPoint(x: 13.7, y: 9.7)
        let arcCtrl = CGPoint(x: 14.3, y: 7.4)
        let arcEnd = CGPoint(x: 8.1, y: 2.1)

        // Subtle track (20% opacity)
        ctx.saveGState()
        ctx.beginPath()
        ctx.move(to: arcStart)
        ctx.addQuadCurve(to: arcEnd, control: arcCtrl)
        ctx.setStrokeColor(primaryColor.withAlphaComponent(0.20).cgColor)
        ctx.setLineWidth(1.25)
        ctx.setLineCap(.round)
        ctx.strokePath()

        // Dynamic active segment scaled by live powerFraction (from bottom tip upward along curve)
        let clampedPwr = max(0.08, min(1.0, powerFraction))
        let steps = 20
        let activePath = CGMutablePath()
        for i in 0...steps {
            let t = CGFloat(i) / CGFloat(steps) * clampedPwr
            // Parameterize from arcEnd (t=0) up to arcStart (t=1)
            let p = quadPoint(p0: arcEnd, ctrl: arcCtrl, p1: arcStart, t: t)
            if i == 0 {
                activePath.move(to: p)
            } else {
                activePath.addLine(to: p)
            }
        }
        ctx.addPath(activePath)
        ctx.setStrokeColor(primaryColor.cgColor)
        ctx.setLineWidth(1.25)
        ctx.setLineCap(.round)
        ctx.strokePath()
        ctx.restoreGState()

        // 5. State Spark Dot in upper-right negative space beside bolt apex
        let dotCenter = CGPoint(x: 13.9, y: 13.7)
        switch state {
        case .battery:
            break // Hidden on normal battery for minimal silhouette
        case .charging, .critical:
            let d: CGFloat = 2.5
            ctx.saveGState()
            ctx.setFillColor(primaryColor.cgColor)
            ctx.fillEllipse(in: CGRect(x: dotCenter.x - d / 2, y: dotCenter.y - d / 2, width: d, height: d))
            ctx.restoreGState()
        case .onHold:
            let d: CGFloat = 2.8
            ctx.saveGState()
            ctx.setStrokeColor(primaryColor.cgColor)
            ctx.setLineWidth(1.0)
            ctx.strokeEllipse(in: CGRect(x: dotCenter.x - d / 2, y: dotCenter.y - d / 2, width: d, height: d))
            ctx.restoreGState()
        }
    }

    private static func quadPoint(p0: CGPoint, ctrl: CGPoint, p1: CGPoint, t: CGFloat) -> CGPoint {
        let mt = 1.0 - t
        let x = mt * mt * p0.x + 2.0 * mt * t * ctrl.x + t * t * p1.x
        let y = mt * mt * p0.y + 2.0 * mt * t * ctrl.y + t * t * p1.y
        return CGPoint(x: x, y: y)
    }

    /// Renders a crisp 2× Retina two-line vertically stacked menu bar template image (22 pt height).
    static func renderStacked(top: String, bottom: String) -> NSImage {
        let topFont = NSFont.monospacedDigitSystemFont(ofSize: 8.5, weight: .semibold)
        let botFont = NSFont.monospacedDigitSystemFont(ofSize: 8.2, weight: .medium)
        let topAttrs: [NSAttributedString.Key: Any] = [.font: topFont, .foregroundColor: NSColor.black]
        let botAttrs: [NSAttributedString.Key: Any] = [.font: botFont, .foregroundColor: NSColor.black.withAlphaComponent(0.78)]
        let topStr = NSAttributedString(string: top, attributes: topAttrs)
        let botStr = NSAttributedString(string: bottom, attributes: botAttrs)
        let width = ceil(max(topStr.size().width, botStr.size().width)) + 2
        let height: CGFloat = 22
        let img = NSImage(size: NSSize(width: max(24, width), height: height), flipped: false) { rect in
            let ts = topStr.size()
            let bs = botStr.size()
            topStr.draw(at: NSPoint(x: rect.width - ts.width - 1, y: 10.6))
            botStr.draw(at: NSPoint(x: rect.width - bs.width - 1, y: 1.6))
            return true
        }
        img.isTemplate = true
        return img
    }

    // MARK: - 4. Live Mini-Sparkline (6 rounded vertical bars)

    private static func drawSparkline(in rect: NSRect, watts: [Double], snapshot: BatterySnapshot) {
        let barCount = 6
        let barWidth: CGFloat = 1.75
        let spacing: CGFloat = 0.9
        let totalW = CGFloat(barCount) * barWidth + CGFloat(barCount - 1) * spacing // 15.0 pt
        let startX = rect.midX - totalW / 2.0
        let baseY: CGFloat = rect.midY - 5.2
        let maxBarH: CGFloat = snapshot.isCharging ? 9.2 : 11.0

        var samples = watts
        if samples.count != barCount {
            let cur = abs(snapshot.smcSystemPowerW ?? snapshot.batteryPowerW)
            samples = [cur * 0.65, cur * 0.8, cur * 0.72, cur * 0.9, cur * 0.85, cur]
        }
        let peak = max(15.0, samples.max() ?? 15.0)

        for i in 0..<barCount {
            let norm = CGFloat(max(0.14, min(1.0, samples[i] / peak)))
            let h = max(2.0, norm * maxBarH)
            let x = startX + CGFloat(i) * (barWidth + spacing)
            let barRect = NSRect(x: x, y: baseY, width: barWidth, height: h)
            let path = NSBezierPath(roundedRect: barRect, xRadius: barWidth / 2.0, yRadius: barWidth / 2.0)
            let alpha: CGFloat = (i == barCount - 1) ? 1.0 : (0.45 + 0.09 * CGFloat(i))
            NSColor.black.withAlphaComponent(alpha).setFill()
            path.fill()

            if i == barCount - 1 && snapshot.isCharging && snapshot.batteryPowerW > 0.15 {
                let dot = NSBezierPath(ovalIn: NSRect(x: x - 0.15, y: baseY + h + 1.2, width: 2.05, height: 2.05))
                NSColor.black.setFill()
                dot.fill()
            }
        }
    }

    // MARK: - 1. Volt Ring (Default)

    private static func drawVoltRing(in rect: NSRect, progress: CGFloat, snapshot: BatterySnapshot) {
        let center = NSPoint(x: rect.midX, y: rect.midY)
        // 14.5 pt outer diameter with 1.55 pt stroke (crisp on transparent macOS 26/27 menu bars)
        let radius: CGFloat = 6.5
        let stroke: CGFloat = 1.55

        // Track circle (28% opacity)
        let track = NSBezierPath()
        track.appendArc(withCenter: center, radius: radius, startAngle: 0, endAngle: 360, clockwise: false)
        track.lineWidth = stroke
        NSColor.black.withAlphaComponent(0.28).setStroke()
        track.stroke()

        // Clockwise progress arc starting at 12 o'clock (90 deg)
        let isLow = snapshot.hasBattery && snapshot.percent <= 15 && !snapshot.isCharging
        let effectiveProgress = isLow ? max(0.08, progress) : progress
        if effectiveProgress > 0.005 {
            let startAngle: CGFloat = 90
            let endAngle: CGFloat = startAngle - 360.0 * min(1.0, effectiveProgress)
            let arc = NSBezierPath()
            arc.appendArc(withCenter: center, radius: radius, startAngle: startAngle, endAngle: endAngle, clockwise: true)
            arc.lineWidth = stroke
            arc.lineCapStyle = .round
            NSColor.black.setStroke()
            arc.stroke()
        }

        // Centered inner glyph
        if isLow {
            // Crisp '!' glyph
            let bar = NSBezierPath()
            bar.move(to: NSPoint(x: center.x, y: center.y + 3.2))
            bar.line(to: NSPoint(x: center.x, y: center.y - 0.3))
            bar.lineWidth = 1.5
            bar.lineCapStyle = .round
            NSColor.black.setStroke()
            bar.stroke()

            let dot = NSBezierPath(ovalIn: NSRect(x: center.x - 0.9, y: center.y - 3.7, width: 1.8, height: 1.8))
            NSColor.black.setFill()
            dot.fill()
        } else {
            let bolt = makeMiniBolt(center: center, height: 7.4, width: 5.0)
            if snapshot.isCharging {
                NSColor.black.setFill()
                bolt.fill()
            } else {
                bolt.lineWidth = 0.95
                bolt.lineJoinStyle = .round
                bolt.lineCapStyle = .round
                NSColor.black.setStroke()
                bolt.stroke()
            }
        }
    }

    // MARK: - 2. Volt Bolt (Minimalist V-shaped bolt)

    private static func drawVoltBolt(in rect: NSRect, snapshot: BatterySnapshot) {
        let cx = rect.midX
        let cy = rect.midY
        // Sleek V-shaped geometric lightning bolt centered in 15×15 pt optical bounds
        let bolt = NSBezierPath()
        bolt.move(to: NSPoint(x: cx - 3.6, y: cy + 6.4))
        bolt.line(to: NSPoint(x: cx + 1.2, y: cy + 6.4))
        bolt.line(to: NSPoint(x: cx - 0.6, y: cy + 1.1))
        bolt.line(to: NSPoint(x: cx + 3.6, y: cy + 1.1))
        bolt.line(to: NSPoint(x: cx - 1.6, y: cy - 6.2))
        bolt.line(to: NSPoint(x: cx - 0.4, y: cy - 0.5))
        bolt.line(to: NSPoint(x: cx - 4.0, y: cy - 0.5))
        bolt.close()

        bolt.lineJoinStyle = .round
        bolt.lineCapStyle = .round

        if snapshot.isCharging {
            NSColor.black.setFill()
            bolt.fill()
        } else {
            bolt.lineWidth = 1.55
            NSColor.black.setStroke()
            bolt.stroke()

            if snapshot.isPluggedIn {
                let dot = NSBezierPath(ovalIn: NSRect(x: cx + 2.8, y: cy - 6.0, width: 2.2, height: 2.2))
                NSColor.black.setFill()
                dot.fill()
            }
        }
    }

    // MARK: - 3. Power Gauge (240° open-bottom tachometer)

    private static func drawPowerGauge(in rect: NSRect, progress: CGFloat, snapshot: BatterySnapshot) {
        let center = NSPoint(x: rect.midX, y: rect.midY - 0.5)
        let radius: CGFloat = 6.5
        let stroke: CGFloat = 1.55
        let startAngle: CGFloat = 210
        let trackEndAngle: CGFloat = -30 // 240° sweep clockwise

        // Faint 240° track
        let track = NSBezierPath()
        track.appendArc(withCenter: center, radius: radius, startAngle: startAngle, endAngle: trackEndAngle, clockwise: true)
        track.lineWidth = stroke
        track.lineCapStyle = .round
        NSColor.black.withAlphaComponent(0.28).setStroke()
        track.stroke()

        // Active sweep arc
        let clamped = max(0.0, min(1.0, progress))
        if clamped > 0.01 {
            let fillEnd: CGFloat = startAngle - 240.0 * clamped
            let arc = NSBezierPath()
            arc.appendArc(withCenter: center, radius: radius, startAngle: startAngle, endAngle: fillEnd, clockwise: true)
            arc.lineWidth = stroke
            arc.lineCapStyle = .round
            NSColor.black.setStroke()
            arc.stroke()
        }

        // Small bolt nested cleanly inside the bottom opening within the 15×15 optical frame
        let bolt = makeMiniBolt(center: NSPoint(x: center.x, y: center.y - 2.3), height: 5.6, width: 3.9)
        if snapshot.isCharging {
            NSColor.black.setFill()
            bolt.fill()
        } else {
            bolt.lineWidth = 0.9
            bolt.lineJoinStyle = .round
            bolt.lineCapStyle = .round
            NSColor.black.setStroke()
            bolt.stroke()
        }
    }

    private static func makeMiniBolt(center: NSPoint, height: CGFloat, width: CGFloat) -> NSBezierPath {
        let h2 = height / 2.0
        let w2 = width / 2.0
        let p = NSBezierPath()
        p.move(to: NSPoint(x: center.x + w2 * 0.18, y: center.y + h2))
        p.line(to: NSPoint(x: center.x - w2 * 0.92, y: center.y - h2 * 0.10))
        p.line(to: NSPoint(x: center.x - w2 * 0.05, y: center.y - h2 * 0.10))
        p.line(to: NSPoint(x: center.x - w2 * 0.22, y: center.y - h2))
        p.line(to: NSPoint(x: center.x + w2 * 0.92, y: center.y + h2 * 0.12))
        p.line(to: NSPoint(x: center.x + w2 * 0.06, y: center.y + h2 * 0.12))
        p.close()
        return p
    }
}
