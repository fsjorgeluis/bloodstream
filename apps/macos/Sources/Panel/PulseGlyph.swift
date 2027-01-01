import AppKit

/// Original 16 pt vector mark: a solid dot inside an open 270° ring, opening toward the
/// trailing edge. Decorative and hidden from accessibility.
enum PulseGlyphDrawing {
    static func draw(in rect: NSRect, color: NSColor) {
        guard let context = NSGraphicsContext.current else { return }
        let side = min(rect.width, rect.height)
        guard side > 0 else { return }
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let ringRadius = side * PanelMetrics.pulseRingRadiusRatio
        let strokeWidth = side * PanelMetrics.pulseStrokeWidthRatio
        let dotRadius = side * PanelMetrics.pulseDotRadiusRatio

        context.saveGraphicsState()
        context.shouldAntialias = true

        let ring = NSBezierPath()
        ring.appendArc(
            withCenter: center,
            radius: ringRadius,
            startAngle: PanelMetrics.pulseArcStartDegrees,
            endAngle: PanelMetrics.pulseArcEndDegrees,
            clockwise: false
        )
        ring.lineWidth = strokeWidth
        ring.lineCapStyle = .round
        color.setStroke()
        ring.stroke()

        let dotRect = NSRect(
            x: center.x - dotRadius,
            y: center.y - dotRadius,
            width: dotRadius * 2,
            height: dotRadius * 2
        )
        color.setFill()
        NSBezierPath(ovalIn: dotRect).fill()
        context.restoreGraphicsState()
    }
}

final class PulseGlyphView: NSView {
    private var color: NSColor
    private let glyphSize: CGFloat

    init(color: NSColor, size: CGFloat = PanelMetrics.searchGlyphSize) {
        self.color = color
        self.glyphSize = size
        super.init(frame: NSRect(x: 0, y: 0, width: size, height: size))
        setAccessibilityElement(false)
        wantsLayer = true
    }

    required init?(coder: NSCoder) {
        self.color = .controlAccentColor
        self.glyphSize = PanelMetrics.searchGlyphSize
        super.init(coder: coder)
        setAccessibilityElement(false)
        wantsLayer = true
    }

    override var isOpaque: Bool { false }

    override var intrinsicContentSize: NSSize {
        NSSize(width: glyphSize, height: glyphSize)
    }

    func update(color: NSColor) {
        if self.color != color {
            self.color = color
            needsDisplay = true
        }
    }

    func pulseOnce(theme: PanelTheme) {
        guard theme.motionEnabled, theme.pulseDuration > 0 else { return }
        let animation = CAKeyframeAnimation(keyPath: "opacity")
        animation.values = [1.0, 0.45, 1.0]
        animation.duration = theme.pulseDuration
        animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        animation.isRemovedOnCompletion = true
        layer?.add(animation, forKey: "bloodstream.pulse")
    }

    override func draw(_ dirtyRect: NSRect) {
        let side = min(bounds.width, bounds.height)
        let rect = NSRect(
            x: bounds.midX - side / 2,
            y: bounds.midY - side / 2,
            width: side,
            height: side
        )
        PulseGlyphDrawing.draw(in: rect, color: color)
    }
}
