import AppKit
import Foundation

/// Draws crisp 18×18 pt Retina template icons centered inside a 15×15 pt optical frame.
enum MenuBarIconRenderer {
    static func render(
        style: MenuBarIconStyle,
        snapshot: BatterySnapshot,
        menuBarMode: MenuBarDisplayMode,
        sparklineWatts: [Double] = []
    ) -> NSImage {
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
            }
            return true
        }
        image.isTemplate = true
        return image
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
