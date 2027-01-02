import AppKit

enum PanelAccent: Equatable {
    case indigo
    case neutral
    case system
}

enum PanelAppearance: Equatable {
    case system
    case light
    case dark
}

struct PanelShadowToken {
    let color: NSColor
    let opacity: Float
    let radius: CGFloat
    let offset: CGSize

    func appliedOffset() -> CGSize {
        // Tokens express CSS-style y-down offsets; AppKit layer coordinates are y-up.
        CGSize(width: offset.width, height: -offset.height)
    }
}

extension NSColor {
    var panelRGBA: (r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat) {
        let resolved = usingColorSpace(.sRGB) ?? self
        return (resolved.redComponent, resolved.greenComponent, resolved.blueComponent, resolved.alphaComponent)
    }
}

/// Semantic design tokens for the "pulse / stream" visual system (docs/UI_DESIGN.md §3).
/// Components consume these tokens only; accent/appearance overrides are accepted so the
/// future settings window can change values without changing component structure.
struct PanelTheme {
    let appearance: PanelAppearance
    let accentPreference: PanelAccent
    let isDark: Bool
    let usesOpaqueSurface: Bool
    let reduceMotion: Bool

    let surfaceTint: NSColor
    let surfaceOpaque: NSColor
    let surfaceEffective: NSColor
    let textPrimary: NSColor
    let textSecondary: NSColor
    let textTertiary: NSColor
    let accent: NSColor
    let accentSubtle: NSColor
    let accentGlow: NSColor
    let borderPanel: NSColor
    let borderHairline: NSColor
    let keycapFill: NSColor
    let keycapBorder: NSColor
    let rowHover: NSColor
    let error: NSColor
    let errorSubtle: NSColor

    let shadowPrimary: PanelShadowToken
    let shadowSecondary: PanelShadowToken

    let searchFont: NSFont
    let rowTitleFont: NSFont
    let rowSubtitleFont: NSFont
    let footerLabelFont: NSFont
    let keycapFont: NSFont
    let stateTitleFont: NSFont
    let stateBodyFont: NSFont

    let revealDuration: Double
    let pulseDuration: Double
    let hairlineStartAlpha: CGFloat
    let hairlineEndAlpha: CGFloat
    let footerGlyphOpacity: CGFloat
    let disabledOpacity: CGFloat

    var motionEnabled: Bool { !reduceMotion }

    init(
        appearance: PanelAppearance = .system,
        systemIsDark: Bool = false,
        reduceTransparency: Bool = false,
        reduceMotion: Bool = false,
        accent: PanelAccent = .indigo,
        systemAccent: NSColor? = nil,
        forceSolid: Bool = false
    ) {
        self.appearance = appearance
        self.accentPreference = accent
        let dark: Bool
        switch appearance {
        case .system: dark = systemIsDark
        case .light: dark = false
        case .dark: dark = true
        }
        self.isDark = dark
        self.usesOpaqueSurface = reduceTransparency || forceSolid
        self.reduceMotion = reduceMotion

        func rgb(_ hex: UInt32, alpha: CGFloat = 1.0) -> NSColor {
            NSColor(
                srgbRed: CGFloat((hex >> 16) & 0xFF) / 255.0,
                green: CGFloat((hex >> 8) & 0xFF) / 255.0,
                blue: CGFloat(hex & 0xFF) / 255.0,
                alpha: alpha
            )
        }

        let tintBase = dark ? rgb(0x1B181A) : rgb(0xFBF7F6)
        surfaceTint = tintBase.withAlphaComponent(0.72)
        surfaceOpaque = dark ? rgb(0x1C191B) : rgb(0xF7F2F1)
        surfaceEffective = usesOpaqueSurface ? surfaceOpaque : surfaceTint

        textPrimary = dark ? rgb(0xF7F2F1) : rgb(0x1E1B1C)
        textSecondary = dark ? rgb(0xB8ADAE) : rgb(0x625B5C)
        textTertiary = dark ? rgb(0x8D8283) : rgb(0x857D7E)

        let resolvedAccent: NSColor
        switch accent {
        case .indigo:
            resolvedAccent = dark ? rgb(0xA5B4FC) : rgb(0x5B5BD6)
        case .neutral:
            resolvedAccent = dark ? rgb(0xEFE9E8) : rgb(0x2B2728)
        case .system:
            resolvedAccent = (systemAccent ?? NSColor.controlAccentColor).usingColorSpace(.sRGB)
                ?? (systemAccent ?? NSColor.controlAccentColor)
        }
        self.accent = resolvedAccent
        self.accentSubtle = resolvedAccent.withAlphaComponent(dark ? 0.18 : 0.12)
        self.accentGlow = resolvedAccent.withAlphaComponent(dark ? 0.24 : 0.20)

        borderPanel = NSColor(srgbRed: 1, green: 1, blue: 1, alpha: dark ? 0.14 : 0.60)
        let hairlineBase = dark ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 1) : rgb(0x1E1B1C)
        borderHairline = hairlineBase.withAlphaComponent(dark ? 0.12 : 0.10)
        keycapFill = hairlineBase.withAlphaComponent(dark ? 0.10 : 0.06)
        keycapBorder = hairlineBase.withAlphaComponent(dark ? 0.16 : 0.10)
        rowHover = keycapFill

        error = dark ? rgb(0xFF9B95) : rgb(0xB3261E)
        errorSubtle = error.withAlphaComponent(dark ? 0.14 : 0.08)

        if dark {
            let shadowBase = NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 1)
            shadowPrimary = PanelShadowToken(color: shadowBase, opacity: 0.55, radius: 56, offset: CGSize(width: 0, height: 20))
            shadowSecondary = PanelShadowToken(color: shadowBase, opacity: 0.35, radius: 10, offset: CGSize(width: 0, height: 2))
        } else {
            let shadowBase = rgb(0x1E1412)
            shadowPrimary = PanelShadowToken(color: shadowBase, opacity: 0.18, radius: 48, offset: CGSize(width: 0, height: 18))
            shadowSecondary = PanelShadowToken(color: shadowBase, opacity: 0.10, radius: 8, offset: CGSize(width: 0, height: 2))
        }

        searchFont = NSFont.systemFont(ofSize: 24, weight: .regular)
        rowTitleFont = NSFont.systemFont(ofSize: 14, weight: .semibold)
        rowSubtitleFont = NSFont.systemFont(ofSize: 12, weight: .regular)
        footerLabelFont = NSFont.systemFont(ofSize: 11, weight: .medium)
        keycapFont = NSFont.monospacedSystemFont(ofSize: 11, weight: .medium)
        stateTitleFont = NSFont.systemFont(ofSize: 15, weight: .semibold)
        stateBodyFont = NSFont.systemFont(ofSize: 13, weight: .regular)

        revealDuration = reduceMotion ? 0 : 0.12
        pulseDuration = reduceMotion ? 0 : 0.22
        hairlineStartAlpha = 0.55
        hairlineEndAlpha = 0.0
        footerGlyphOpacity = 0.6
        disabledOpacity = 0.35
    }

    static func current(
        accent: PanelAccent = .indigo,
        appearance: PanelAppearance = .system,
        forceSolid: Bool = false
    ) -> PanelTheme {
        let match = NSApp?.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua])
        let systemIsDark = match == .darkAqua
        let reduceTransparency = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        return PanelTheme(
            appearance: appearance,
            systemIsDark: systemIsDark,
            reduceTransparency: reduceTransparency,
            reduceMotion: reduceMotion,
            accent: accent,
            systemAccent: NSColor.controlAccentColor,
            forceSolid: forceSolid
        )
    }
}
