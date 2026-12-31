import AppKit

/// 38 pt footer flow bar with keycap hints and a trailing pulse glyph. Hints expose readable
/// accessibility labels with key names; decorative glyphs are hidden from accessibility.
final class FlowBarView: NSView {
    private var theme: PanelTheme
    private(set) var state: PanelFlowBarState = .results
    private var hintElements: [NSAccessibilityElement] = []
    private var hintRects: [NSRect] = []

    init(theme: PanelTheme) {
        self.theme = theme
        super.init(frame: .zero)
        setAccessibilityElement(false)
    }

    required init?(coder: NSCoder) {
        self.theme = PanelTheme()
        super.init(coder: coder)
        setAccessibilityElement(false)
    }

    override var isOpaque: Bool { false }

    func update(theme: PanelTheme, state: PanelFlowBarState) {
        self.theme = theme
        let stateChanged = self.state != state
        self.state = state
        if stateChanged {
            rebuildAccessibilityElements()
        }
        needsDisplay = true
    }

    private var hints: [FlowBarHint] {
        FlowBarModel.hints(for: state)
    }

    private func rebuildAccessibilityElements() {
        hintElements = hints.enumerated().map { index, hint in
            let element = NSAccessibilityElement()
            element.setAccessibilityParent(self)
            element.setAccessibilityRole(.staticText)
            element.setAccessibilityLabel(hint.accessibilityLabel)
            element.setAccessibilityIdentifier("flowbar.hint.\(index)")
            return element
        }
    }

    override func accessibilityChildren() -> [Any]? {
        if hintElements.count != hints.count {
            rebuildAccessibilityElements()
        }
        updateAccessibilityFrames()
        return hintElements
    }

    private func updateAccessibilityFrames() {
        guard let window else { return }
        for (index, element) in hintElements.enumerated() where index < hintRects.count {
            let local = hintRects[index]
            let windowRect = convert(local, to: nil)
            let screenRect = window.convertToScreen(windowRect)
            element.setAccessibilityFrame(screenRect)
        }
    }

    override func layout() {
        super.layout()
        computeHintRects()
    }

    private func keycapWidth(for hint: FlowBarHint) -> CGFloat {
        let attributes: [NSAttributedString.Key: Any] = [.font: theme.keycapFont]
        let textWidth = (hint.keyGlyph as NSString).size(withAttributes: attributes).width
        return ceil(textWidth) + PanelMetrics.keycapHorizontalPadding * 2
    }

    private func labelWidth(for hint: FlowBarHint) -> CGFloat {
        let attributes: [NSAttributedString.Key: Any] = [.font: theme.footerLabelFont]
        return ceil((hint.label as NSString).size(withAttributes: attributes).width)
    }

    private func computeHintRects() {
        let groupHeight = PanelMetrics.keycapHeight
        let contentTop = bounds.height - PanelMetrics.hairlineSeparatorHeight
        let y = (contentTop - groupHeight) / 2
        var x = PanelMetrics.footerHorizontalPadding
        var rects: [NSRect] = []
        for hint in hints {
            let keyWidth = keycapWidth(for: hint)
            let groupWidth = keyWidth + PanelMetrics.keycapLabelSpacing + labelWidth(for: hint)
            rects.append(NSRect(x: x, y: y, width: groupWidth, height: groupHeight))
            x += groupWidth + PanelMetrics.footerGroupSpacing
        }
        hintRects = rects
    }

    override func draw(_ dirtyRect: NSRect) {
        computeHintRects()
        // Top separator.
        theme.borderHairline.setFill()
        NSRect(x: 0, y: bounds.height - PanelMetrics.hairlineSeparatorHeight, width: bounds.width, height: PanelMetrics.hairlineSeparatorHeight).fill()

        let contentTop = bounds.height - PanelMetrics.hairlineSeparatorHeight
        let keycapY = (contentTop - PanelMetrics.keycapHeight) / 2
        let keyAttrs: [NSAttributedString.Key: Any] = [.font: theme.keycapFont]
        let labelAttrsBase: [NSAttributedString.Key: Any] = [.font: theme.footerLabelFont]

        for (index, hint) in hints.enumerated() where index < hintRects.count {
            let rect = hintRects[index]
            let alpha: CGFloat = hint.isEnabled ? 1.0 : theme.disabledOpacity
            let keyWidth = keycapWidth(for: hint)
            let keyRect = NSRect(x: rect.minX, y: keycapY, width: keyWidth, height: PanelMetrics.keycapHeight)

            let keycap = NSBezierPath(roundedRect: keyRect, xRadius: PanelMetrics.radiusKeycap, yRadius: PanelMetrics.radiusKeycap)
            theme.keycapFill.withAlphaComponent(theme.keycapFill.alphaComponent * alpha).setFill()
            keycap.fill()
            theme.keycapBorder.withAlphaComponent(theme.keycapBorder.alphaComponent * alpha).setStroke()
            keycap.lineWidth = PanelMetrics.keycapBorderWidth
            keycap.stroke()

            let keyColor = theme.textTertiary.withAlphaComponent(alpha)
            var keyTextAttrs = keyAttrs
            keyTextAttrs[.foregroundColor] = keyColor
            let keySize = (hint.keyGlyph as NSString).size(withAttributes: keyTextAttrs)
            let keyTextRect = NSRect(
                x: keyRect.midX - keySize.width / 2,
                y: keyRect.midY - keySize.height / 2,
                width: keySize.width,
                height: keySize.height
            )
            (hint.keyGlyph as NSString).draw(in: keyTextRect, withAttributes: keyTextAttrs)

            var labelAttrs = labelAttrsBase
            labelAttrs[.foregroundColor] = theme.textSecondary.withAlphaComponent(alpha)
            let labelSize = (hint.label as NSString).size(withAttributes: labelAttrs)
            let labelRect = NSRect(
                x: keyRect.maxX + PanelMetrics.keycapLabelSpacing,
                y: rect.midY - labelSize.height / 2,
                width: labelSize.width,
                height: labelSize.height
            )
            (hint.label as NSString).draw(in: labelRect, withAttributes: labelAttrs)
        }

        // Trailing pulse glyph at 60% opacity.
        let glyphSize = PanelMetrics.footerGlyphSize
        let glyphRect = NSRect(
            x: bounds.width - PanelMetrics.footerHorizontalPadding - glyphSize,
            y: (contentTop - glyphSize) / 2,
            width: glyphSize,
            height: glyphSize
        )
        let glyphColor = (state == .engineError ? theme.error : theme.accent)
            .withAlphaComponent(theme.footerGlyphOpacity)
        PulseGlyphDrawing.draw(in: glyphRect, color: glyphColor)
    }
}
