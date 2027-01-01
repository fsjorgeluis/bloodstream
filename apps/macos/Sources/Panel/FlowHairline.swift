import AppKit
import QuartzCore

/// 1 pt flow hairline with an accent gradient (55% -> 0% left to right), using the error tone
/// when the engine error state is shown. Decorative and hidden from accessibility.
final class FlowHairlineView: NSView {
    private let gradient = CAGradientLayer()
    private var theme: PanelTheme
    private var isError = false

    init(theme: PanelTheme) {
        self.theme = theme
        super.init(frame: .zero)
        wantsLayer = true
        gradient.startPoint = CGPoint(x: 0, y: 0.5)
        gradient.endPoint = CGPoint(x: 1, y: 0.5)
        layer?.addSublayer(gradient)
        setAccessibilityElement(false)
        apply()
    }

    required init?(coder: NSCoder) {
        self.theme = PanelTheme()
        super.init(coder: coder)
        wantsLayer = true
        layer?.addSublayer(gradient)
        setAccessibilityElement(false)
        apply()
    }

    override func layout() {
        super.layout()
        gradient.frame = bounds
    }

    func update(theme: PanelTheme, isError: Bool) {
        self.theme = theme
        self.isError = isError
        apply()
    }

    private func apply() {
        let base = isError ? theme.error : theme.accent
        gradient.colors = [
            base.withAlphaComponent(theme.hairlineStartAlpha).cgColor,
            base.withAlphaComponent(theme.hairlineEndAlpha).cgColor,
        ]
        gradient.frame = bounds
    }
}
