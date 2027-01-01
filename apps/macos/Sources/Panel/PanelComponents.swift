import AppKit

final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}

final class ThemeAwareRootView: NSView {
    var onEffectiveAppearanceChange: (() -> Void)?

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        onEffectiveAppearanceChange?()
    }
}

/// Borderless hero search field with a leading pulse glyph (caret-only focus, no boxed ring).
final class SearchAreaView: NSView {
    let glyph: PulseGlyphView
    let textField: NSTextField
    private var theme: PanelTheme

    init(theme: PanelTheme) {
        self.theme = theme
        self.glyph = PulseGlyphView(color: theme.accent, size: PanelMetrics.searchGlyphSize)
        self.textField = NSTextField()
        super.init(frame: .zero)
        setAccessibilityElement(false)

        glyph.translatesAutoresizingMaskIntoConstraints = true
        addSubview(glyph)

        textField.translatesAutoresizingMaskIntoConstraints = true
        textField.isBordered = false
        textField.isBezeled = false
        textField.drawsBackground = false
        textField.focusRingType = .none
        textField.cell?.focusRingType = .none
        textField.isEditable = true
        textField.isSelectable = true
        textField.usesSingleLineMode = true
        textField.cell?.wraps = false
        textField.cell?.isScrollable = true
        textField.cell?.truncatesLastVisibleLine = true
        textField.setAccessibilityLabel(PanelStrings.searchAccessibilityLabel)
        addSubview(textField)

        apply(theme: theme)
    }

    required init?(coder: NSCoder) {
        self.theme = PanelTheme()
        self.glyph = PulseGlyphView(color: self.theme.accent, size: PanelMetrics.searchGlyphSize)
        self.textField = NSTextField()
        super.init(coder: coder)
        setAccessibilityElement(false)
        addSubview(glyph)
        addSubview(textField)
        apply(theme: self.theme)
    }

    override var isOpaque: Bool { false }

    override func layout() {
        super.layout()
        let glyphSize = PanelMetrics.searchGlyphSize
        glyph.frame = NSRect(
            x: PanelMetrics.searchHorizontalPadding,
            y: (bounds.height - glyphSize) / 2,
            width: glyphSize,
            height: glyphSize
        )
        let fieldX = PanelMetrics.searchHorizontalPadding + glyphSize + PanelMetrics.searchGlyphGap
        let fieldHeight = ceil(theme.searchFont.ascender - theme.searchFont.descender + theme.searchFont.leading)
        let width = max(0, bounds.width - fieldX - PanelMetrics.searchHorizontalPadding)
        textField.frame = NSRect(
            x: fieldX,
            y: (bounds.height - fieldHeight) / 2,
            width: width,
            height: fieldHeight
        )
    }

    func update(theme: PanelTheme, glyphColor: NSColor) {
        self.theme = theme
        glyph.update(color: glyphColor)
        apply(theme: theme)
        needsDisplay = true
    }

    private func apply(theme: PanelTheme) {
        textField.font = theme.searchFont
        textField.textColor = theme.textPrimary
        textField.placeholderAttributedString = NSAttributedString(
            string: PanelStrings.searchPlaceholder,
            attributes: [
                .font: theme.searchFont,
                .foregroundColor: theme.textSecondary,
            ]
        )
        needsLayout = true
    }
}

final class ResultsTableView: NSTableView {
    var onActivate: (() -> Void)?
    var onCancel: (() -> Void)?

    override func keyDown(with event: NSEvent) {
        // Return / keypad Enter activate the selected row even when Tab moved focus to the table.
        if event.keyCode == 36 || event.keyCode == 76 {
            onActivate?()
            return
        }
        if event.keyCode == 53 {
            onCancel?()
            return
        }
        super.keyDown(with: event)
    }
}

/// 48 pt application result row with cached icon, title/subtitle, hover fill, and the selected
/// accent-subtle fill plus leading selection rail.
final class ResultRowView: NSTableCellView {
    private var app: AppResult?
    private var displayTitle = ""
    private var icon: NSImage?
    private var theme: PanelTheme = PanelTheme()
    private var isSelectedRow = false
    private var isHovered = false
    private var trackingArea: NSTrackingArea?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        identifier = NSUserInterfaceItemIdentifier("AppRow")
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        identifier = NSUserInterfaceItemIdentifier("AppRow")
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
    }

    override var isFlipped: Bool { true }

    func configure(with app: AppResult, displayTitle: String, icon: NSImage, theme: PanelTheme, isSelected: Bool) {
        self.app = app
        self.displayTitle = displayTitle
        self.icon = icon
        self.theme = theme
        self.isSelectedRow = isSelected
        let accessibilityLabel = app.kind == "calculator"
            ? PanelStrings.calculatorRowAccessibilityLabel(status: app.status, title: displayTitle, expression: app.subtitle)
            : PanelStrings.rowAccessibilityLabel(title: displayTitle, subtitle: app.subtitle)
        setAccessibilityLabel(accessibilityLabel)
        setAccessibilitySelected(isSelected)
        needsDisplay = true
    }

    func setSelectedState(_ selected: Bool, theme: PanelTheme) {
        self.theme = theme
        if isSelectedRow != selected {
            isSelectedRow = selected
            setAccessibilitySelected(selected)
            needsDisplay = true
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea {
            removeTrackingArea(trackingArea)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        if !isHovered {
            isHovered = true
            needsDisplay = true
        }
    }

    override func mouseExited(with event: NSEvent) {
        if isHovered {
            isHovered = false
            needsDisplay = true
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let app, let icon else { return }

        let fillRect = bounds.insetBy(
            dx: PanelMetrics.selectionFillInsetHorizontal,
            dy: PanelMetrics.selectionFillInsetVertical
        )
        if isSelectedRow {
            let fill = NSBezierPath(
                roundedRect: fillRect,
                xRadius: PanelMetrics.radiusRow,
                yRadius: PanelMetrics.radiusRow
            )
            theme.accentSubtle.setFill()
            fill.fill()

            let railHeight = bounds.height * PanelMetrics.selectionRailHeightRatio
            let railRect = NSRect(
                x: fillRect.minX + PanelMetrics.selectionRailInset,
                y: (bounds.height - railHeight) / 2,
                width: PanelMetrics.selectionRailWidth,
                height: railHeight
            )
            let rail = NSBezierPath(
                roundedRect: railRect,
                xRadius: PanelMetrics.radiusRail,
                yRadius: PanelMetrics.radiusRail
            )
            theme.accent.setFill()
            rail.fill()
        } else if isHovered {
            let hover = NSBezierPath(
                roundedRect: fillRect,
                xRadius: PanelMetrics.radiusRow,
                yRadius: PanelMetrics.radiusRow
            )
            theme.rowHover.setFill()
            hover.fill()
        }

        let iconSize = PanelMetrics.iconSize
        let iconRect = NSRect(
            x: fillRect.minX + PanelMetrics.rowContentInset,
            y: (bounds.height - iconSize) / 2,
            width: iconSize,
            height: iconSize
        )
        icon.draw(
            in: iconRect,
            from: .zero,
            operation: .sourceOver,
            fraction: 1.0,
            respectFlipped: true,
            hints: nil
        )

        let textX = iconRect.maxX + PanelMetrics.rowTextGap
        let maxWidth = max(
            0,
            bounds.width - textX - PanelMetrics.selectionFillInsetHorizontal - PanelMetrics.rowTrailingPadding
        )
        let contentHeight = PanelMetrics.rowTitleHeight + PanelMetrics.rowTextSpacing + PanelMetrics.rowSubtitleHeight
        let textTop = (bounds.height - contentHeight) / 2
        let titleRect = NSRect(x: textX, y: textTop, width: maxWidth, height: PanelMetrics.rowTitleHeight)
        let subtitleRect = NSRect(
            x: textX,
            y: textTop + PanelMetrics.rowTitleHeight + PanelMetrics.rowTextSpacing,
            width: maxWidth,
            height: PanelMetrics.rowSubtitleHeight
        )

        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byTruncatingTail
        let titleAttrs: [NSAttributedString.Key: Any] = [
            .font: theme.rowTitleFont,
            .foregroundColor: theme.textPrimary,
            .paragraphStyle: paragraph,
        ]
        let subtitleAttrs: [NSAttributedString.Key: Any] = [
            .font: theme.rowSubtitleFont,
            .foregroundColor: theme.textSecondary,
            .paragraphStyle: paragraph,
        ]
        (displayTitle as NSString).draw(
            with: titleRect,
            options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
            attributes: titleAttrs
        )
        if !app.subtitle.isEmpty {
            (app.subtitle as NSString).draw(
                with: subtitleRect,
                options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
                attributes: subtitleAttrs
            )
        }
    }
}

/// Centered no-results block (min height 120 pt) with canonical copy.
final class NoResultsView: NSView {
    private let titleLabel = NSTextField(labelWithString: "")
    private let bodyLabel = NSTextField(labelWithString: "")
    private var theme: PanelTheme
    private var query = ""

    init(theme: PanelTheme) {
        self.theme = theme
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        configureLabels()
        addSubview(titleLabel)
        addSubview(bodyLabel)
        applyTheme()
    }

    required init?(coder: NSCoder) {
        self.theme = PanelTheme()
        super.init(coder: coder)
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        configureLabels()
        addSubview(titleLabel)
        addSubview(bodyLabel)
        applyTheme()
    }

    override var isFlipped: Bool { true }

    private func configureLabels() {
        for label in [titleLabel, bodyLabel] {
            label.alignment = .center
            label.isEditable = false
            label.isSelectable = false
            label.isBordered = false
            label.drawsBackground = false
            label.setAccessibilityElement(false)
            label.lineBreakMode = .byTruncatingTail
            label.maximumNumberOfLines = 1
        }
    }

    func configure(query: String, theme: PanelTheme) {
        self.query = query
        self.theme = theme
        titleLabel.stringValue = PanelStrings.noResultsTitle(for: query)
        bodyLabel.stringValue = PanelStrings.noResultsBody
        setAccessibilityLabel(PanelStrings.noResultsAccessibilityLabel(for: query))
        applyTheme()
        needsLayout = true
    }

    func update(theme: PanelTheme) {
        self.theme = theme
        applyTheme()
    }

    private func applyTheme() {
        titleLabel.font = theme.stateTitleFont
        titleLabel.textColor = theme.textPrimary
        bodyLabel.font = theme.stateBodyFont
        bodyLabel.textColor = theme.textSecondary
        needsDisplay = true
    }

    override func layout() {
        super.layout()
        let width = max(0, bounds.width - PanelMetrics.stateHorizontalPadding * 2)
        let totalHeight = PanelMetrics.stateTitleHeight + PanelMetrics.stateSpacing + PanelMetrics.stateBodyHeight
        let top = max(0, (bounds.height - totalHeight) / 2)
        titleLabel.frame = NSRect(
            x: PanelMetrics.stateHorizontalPadding,
            y: top,
            width: width,
            height: PanelMetrics.stateTitleHeight
        )
        bodyLabel.frame = NSRect(
            x: PanelMetrics.stateHorizontalPadding,
            y: top + PanelMetrics.stateTitleHeight + PanelMetrics.stateSpacing,
            width: width,
            height: PanelMetrics.stateBodyHeight
        )
    }
}

/// Inline engine-unavailable state with error-colored pulse glyph and canonical copy.
final class EngineErrorView: NSView {
    private let glyph: PulseGlyphView
    private let titleLabel = NSTextField(labelWithString: PanelStrings.engineErrorTitle)
    private let bodyLabel = NSTextField(labelWithString: PanelStrings.engineErrorBody)
    private var theme: PanelTheme

    init(theme: PanelTheme) {
        self.theme = theme
        self.glyph = PulseGlyphView(color: theme.error, size: PanelMetrics.errorGlyphSize)
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        setAccessibilityLabel(PanelStrings.engineErrorAccessibilityLabel)
        for label in [titleLabel, bodyLabel] {
            label.alignment = .center
            label.isEditable = false
            label.isSelectable = false
            label.isBordered = false
            label.drawsBackground = false
            label.setAccessibilityElement(false)
            label.lineBreakMode = .byTruncatingTail
            label.maximumNumberOfLines = 1
            addSubview(label)
        }
        addSubview(glyph)
        applyTheme()
    }

    required init?(coder: NSCoder) {
        self.theme = PanelTheme()
        self.glyph = PulseGlyphView(color: self.theme.error, size: PanelMetrics.errorGlyphSize)
        super.init(coder: coder)
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        setAccessibilityLabel(PanelStrings.engineErrorAccessibilityLabel)
        addSubview(titleLabel)
        addSubview(bodyLabel)
        addSubview(glyph)
        applyTheme()
    }

    override var isFlipped: Bool { true }

    func update(theme: PanelTheme) {
        self.theme = theme
        applyTheme()
        needsLayout = true
    }

    private func applyTheme() {
        glyph.update(color: theme.error)
        titleLabel.font = theme.stateTitleFont
        titleLabel.textColor = theme.error
        bodyLabel.font = theme.stateBodyFont
        bodyLabel.textColor = theme.textSecondary
        setAccessibilityLabel(PanelStrings.engineErrorAccessibilityLabel)
        needsDisplay = true
    }

    override func layout() {
        super.layout()
        let width = max(0, bounds.width - PanelMetrics.stateHorizontalPadding * 2)
        let totalHeight = PanelMetrics.errorGlyphSize
            + PanelMetrics.errorGlyphToTitle
            + PanelMetrics.stateTitleHeight
            + PanelMetrics.errorTitleToBody
            + PanelMetrics.stateBodyHeight
        let top = max(0, (bounds.height - totalHeight) / 2)
        glyph.frame = NSRect(
            x: (bounds.width - PanelMetrics.errorGlyphSize) / 2,
            y: top,
            width: PanelMetrics.errorGlyphSize,
            height: PanelMetrics.errorGlyphSize
        )
        titleLabel.frame = NSRect(
            x: PanelMetrics.stateHorizontalPadding,
            y: top + PanelMetrics.errorGlyphSize + PanelMetrics.errorGlyphToTitle,
            width: width,
            height: PanelMetrics.stateTitleHeight
        )
        bodyLabel.frame = NSRect(
            x: PanelMetrics.stateHorizontalPadding,
            y: top + PanelMetrics.errorGlyphSize + PanelMetrics.errorGlyphToTitle + PanelMetrics.stateTitleHeight + PanelMetrics.errorTitleToBody,
            width: width,
            height: PanelMetrics.stateBodyHeight
        )
    }
}
