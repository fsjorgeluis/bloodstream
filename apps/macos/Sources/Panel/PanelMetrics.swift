import CoreGraphics

/// Geometry, spacing, and cadence tokens from docs/UI_DESIGN.md §3.
enum PanelMetrics {
    static let space1: CGFloat = 4
    static let space2: CGFloat = 8
    static let space3: CGFloat = 12
    static let space4: CGFloat = 16
    static let space5: CGFloat = 20
    static let space6: CGFloat = 24

    static let radiusPanel: CGFloat = 18
    static let radiusRow: CGFloat = 10
    static let radiusKeycap: CGFloat = 6
    static let radiusRail: CGFloat = 1.5

    static let panelWidth: CGFloat = 680
    static let minPanelWidth: CGFloat = 520
    static let panelWidthMargin: CGFloat = 48

    static let topOffsetMin: CGFloat = 72
    static let topOffsetFraction: CGFloat = 0.20

    static let searchHeight: CGFloat = 60
    static let hairlineHeight: CGFloat = 1
    static let rowHeight: CGFloat = 48
    static let iconSize: CGFloat = 28
    static let listViewportMax: CGFloat = 384
    static let listVisibleRows: Int = 8
    static let listPaddingHorizontal: CGFloat = 6
    static let listPaddingVertical: CGFloat = 4
    static let footerHeight: CGFloat = 38
    static let focusRingWidth: CGFloat = 2
    static let focusHaloWidth: CGFloat = 4
    static let shadowInsetHorizontal: CGFloat = 24
    static let shadowInsetVertical: CGFloat = 32

    static let searchHorizontalPadding: CGFloat = 16
    static let searchGlyphSize: CGFloat = 16
    static let searchGlyphGap: CGFloat = 12
    static let searchFocusInset: CGFloat = 8

    static let rowContentInset: CGFloat = 10
    static let rowTextGap: CGFloat = 12
    static let rowTrailingPadding: CGFloat = 12
    static let rowTitleHeight: CGFloat = 18
    static let rowSubtitleHeight: CGFloat = 15
    static let rowTextSpacing: CGFloat = 1
    static let selectionFillInsetHorizontal: CGFloat = 6
    static let selectionFillInsetVertical: CGFloat = 2
    static let selectionRailWidth: CGFloat = 3
    static let selectionRailInset: CGFloat = 3
    static let selectionRailHeightRatio: CGFloat = 0.6

    static let footerHorizontalPadding: CGFloat = 14
    static let footerGroupSpacing: CGFloat = 14
    static let keycapHeight: CGFloat = 18
    static let keycapHorizontalPadding: CGFloat = 5
    static let keycapLabelSpacing: CGFloat = 5
    static let keycapBorderWidth: CGFloat = 1
    static let footerGlyphSize: CGFloat = 16

    static let stateMinHeight: CGFloat = 120
    static let stateHorizontalPadding: CGFloat = 24
    static let stateTitleHeight: CGFloat = 20
    static let stateBodyHeight: CGFloat = 18
    static let stateSpacing: CGFloat = 6
    static let stateVerticalPadding: CGFloat = 20
    static let errorGlyphSize: CGFloat = 24
    static let errorGlyphToTitle: CGFloat = 8
    static let errorTitleToBody: CGFloat = 4

    // Original 16 pt pulse glyph proportions (ring diameter 12 pt, 1.5 pt stroke, 4 pt dot).
    static let pulseRingRadiusRatio: CGFloat = 0.375
    static let pulseStrokeWidthRatio: CGFloat = 0.09375
    static let pulseDotRadiusRatio: CGFloat = 0.125
    static let pulseArcStartDegrees: CGFloat = 45
    static let pulseArcEndDegrees: CGFloat = 315

    static let borderWidth: CGFloat = 1
    static let hairlineSeparatorHeight: CGFloat = 1
    static let clearAlpha: CGFloat = 0

    static func resolvedPanelWidth(forVisibleWidth visibleWidth: CGFloat) -> CGFloat {
        max(minPanelWidth, min(panelWidth, visibleWidth - panelWidthMargin))
    }

    static func resolvedTopOffset(forVisibleHeight visibleHeight: CGFloat) -> CGFloat {
        max(topOffsetMin, visibleHeight * topOffsetFraction)
    }

    static func listHeight(forRowCount count: Int) -> CGFloat {
        guard count > 0 else { return 0 }
        return min(listViewportMax, CGFloat(count) * rowHeight)
    }
}
