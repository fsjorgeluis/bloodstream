import XCTest
import AppKit
@testable import Bloodstream

final class PanelThemeTests: XCTestCase {
    func testCalculatorFooterShowsCopyOnlyForSuccessfulSelectedResult() {
        let resultHints = FlowBarModel.hints(for: .calculatorResult)
        XCTAssertEqual(resultHints[1].label, "Copy")
        XCTAssertTrue(resultHints[1].isEnabled)
        XCTAssertEqual(resultHints[1].accessibilityLabel, "Copy result, Return")

        let errorHints = FlowBarModel.hints(for: .calculatorError)
        XCTAssertEqual(errorHints[1].label, "Open")
        XCTAssertFalse(errorHints[1].isEnabled)
    }

    private func assertColor(
        _ color: NSColor,
        r: CGFloat,
        g: CGFloat,
        b: CGFloat,
        a: CGFloat = 1.0,
        accuracy: CGFloat = 0.01,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let rgba = color.panelRGBA
        XCTAssertEqual(rgba.r, r, accuracy: accuracy, file: file, line: line)
        XCTAssertEqual(rgba.g, g, accuracy: accuracy, file: file, line: line)
        XCTAssertEqual(rgba.b, b, accuracy: accuracy, file: file, line: line)
        XCTAssertEqual(rgba.a, a, accuracy: accuracy, file: file, line: line)
    }

    private func hex(_ value: UInt32, alpha: CGFloat = 1.0) -> (CGFloat, CGFloat, CGFloat) {
        (
            CGFloat((value >> 16) & 0xFF) / 255.0,
            CGFloat((value >> 8) & 0xFF) / 255.0,
            CGFloat(value & 0xFF) / 255.0
        )
    }

    func testLightAndDarkTokensResolveFromAppearance() {
        let light = PanelTheme(appearance: .system, systemIsDark: false)
        XCTAssertFalse(light.isDark)
        XCTAssertFalse(light.usesOpaqueSurface)
        let lt = hex(0xFBF7F6)
        assertColor(light.surfaceTint, r: lt.0, g: lt.1, b: lt.2, a: 0.72)
        let lp = hex(0xF7F2F1)
        assertColor(light.surfaceOpaque, r: lp.0, g: lp.1, b: lp.2)
        let ltp = hex(0x1E1B1C)
        assertColor(light.textPrimary, r: ltp.0, g: ltp.1, b: ltp.2)
        let lts = hex(0x625B5C)
        assertColor(light.textSecondary, r: lts.0, g: lts.1, b: lts.2)
        let lac = hex(0x5B5BD6)
        assertColor(light.accent, r: lac.0, g: lac.1, b: lac.2)
        assertColor(light.accentSubtle, r: lac.0, g: lac.1, b: lac.2, a: 0.12)
        assertColor(light.accentGlow, r: lac.0, g: lac.1, b: lac.2, a: 0.20)

        let dark = PanelTheme(appearance: .system, systemIsDark: true)
        XCTAssertTrue(dark.isDark)
        let dt = hex(0x1B181A)
        assertColor(dark.surfaceTint, r: dt.0, g: dt.1, b: dt.2, a: 0.72)
        let dp = hex(0x1C191B)
        assertColor(dark.surfaceOpaque, r: dp.0, g: dp.1, b: dp.2)
        let dtp = hex(0xF7F2F1)
        assertColor(dark.textPrimary, r: dtp.0, g: dtp.1, b: dtp.2)
        let dac = hex(0xA5B4FC)
        assertColor(dark.accent, r: dac.0, g: dac.1, b: dac.2)
        assertColor(dark.accentSubtle, r: dac.0, g: dac.1, b: dac.2, a: 0.18)
        assertColor(dark.accentGlow, r: dac.0, g: dac.1, b: dac.2, a: 0.24)
    }

    func testAppearanceOverridesTakePrecedenceOverSystem() {
        let forcedLight = PanelTheme(appearance: .light, systemIsDark: true)
        XCTAssertFalse(forcedLight.isDark)
        XCTAssertEqual(forcedLight.accentPreference, .indigo)

        let forcedDark = PanelTheme(appearance: .dark, systemIsDark: false)
        XCTAssertTrue(forcedDark.isDark)
    }

    func testReduceTransparencyForcesOpaqueSurface() {
        let translucent = PanelTheme(appearance: .light, reduceTransparency: false)
        XCTAssertFalse(translucent.usesOpaqueSurface)
        assertColor(translucent.surfaceEffective, r: hex(0xFBF7F6).0, g: hex(0xFBF7F6).1, b: hex(0xFBF7F6).2, a: 0.72)

        let solid = PanelTheme(appearance: .light, reduceTransparency: true)
        XCTAssertTrue(solid.usesOpaqueSurface)
        assertColor(solid.surfaceEffective, r: hex(0xF7F2F1).0, g: hex(0xF7F2F1).1, b: hex(0xF7F2F1).2)
    }

    func testSolidPreferenceUsesOpaqueSurfaceWithoutAccessibilityOverride() {
        let theme = PanelTheme(appearance: .dark, reduceTransparency: false, forceSolid: true)
        XCTAssertTrue(theme.usesOpaqueSurface)
        XCTAssertTrue(theme.surfaceEffective.isEqual(theme.surfaceOpaque))
    }

    func testReduceMotionDisablesRevealAndPulse() {
        let motion = PanelTheme(reduceMotion: false)
        XCTAssertTrue(motion.motionEnabled)
        XCTAssertEqual(motion.revealDuration, 0.12, accuracy: 0.0001)
        XCTAssertEqual(motion.pulseDuration, 0.22, accuracy: 0.0001)

        let reduced = PanelTheme(reduceMotion: true)
        XCTAssertFalse(reduced.motionEnabled)
        XCTAssertEqual(reduced.revealDuration, 0)
        XCTAssertEqual(reduced.pulseDuration, 0)
    }

    func testAccentOverridesIndigoNeutralAndSystem() {
        let lightNeutral = PanelTheme(appearance: .light, accent: .neutral)
        XCTAssertEqual(lightNeutral.accentPreference, .neutral)
        assertColor(lightNeutral.accent, r: hex(0x2B2728).0, g: hex(0x2B2728).1, b: hex(0x2B2728).2)
        let darkNeutral = PanelTheme(appearance: .dark, accent: .neutral)
        assertColor(darkNeutral.accent, r: hex(0xEFE9E8).0, g: hex(0xEFE9E8).1, b: hex(0xEFE9E8).2)

        let systemColor = NSColor(srgbRed: 0.2, green: 0.4, blue: 0.6, alpha: 1.0)
        let systemTheme = PanelTheme(appearance: .light, accent: .system, systemAccent: systemColor)
        XCTAssertEqual(systemTheme.accentPreference, .system)
        assertColor(systemTheme.accent, r: 0.2, g: 0.4, b: 0.6)
        assertColor(systemTheme.accentSubtle, r: 0.2, g: 0.4, b: 0.6, a: 0.12)
    }

    func testMetricsTokensAndPanelGeometry() {
        XCTAssertEqual(PanelMetrics.radiusPanel, 18)
        XCTAssertEqual(PanelMetrics.radiusRow, 10)
        XCTAssertEqual(PanelMetrics.searchHeight, 60)
        XCTAssertEqual(PanelMetrics.rowHeight, 48)
        XCTAssertEqual(PanelMetrics.listViewportMax, 384)
        XCTAssertEqual(PanelMetrics.footerHeight, 38)
        XCTAssertEqual(PanelMetrics.resolvedPanelWidth(forVisibleWidth: 900), 680)
        XCTAssertEqual(PanelMetrics.resolvedPanelWidth(forVisibleWidth: 600), 552)
        XCTAssertEqual(PanelMetrics.resolvedPanelWidth(forVisibleWidth: 400), 520)
        XCTAssertEqual(PanelMetrics.resolvedTopOffset(forVisibleHeight: 1000), 200)
        XCTAssertEqual(PanelMetrics.resolvedTopOffset(forVisibleHeight: 200), 72)
        XCTAssertEqual(PanelMetrics.listHeight(forRowCount: 8), 384)
        XCTAssertEqual(PanelMetrics.listHeight(forRowCount: 20), 384)
        XCTAssertEqual(PanelMetrics.listHeight(forRowCount: 2), 96)
        XCTAssertEqual(PanelMetrics.listHeight(forRowCount: 0), 0)
    }
}
