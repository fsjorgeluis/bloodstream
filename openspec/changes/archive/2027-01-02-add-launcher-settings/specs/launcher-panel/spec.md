## MODIFIED Requirements

### Requirement: Global hotkey toggles the launcher panel
The app SHALL register a configurable global hotkey (default `⌥Space`) that toggles the launcher panel from any application, Space, or display. The panel MUST receive keyboard input without making Bloodstream the active application in the menu bar.

#### Scenario: Open the panel from another app
- **WHEN** the panel is hidden and the user presses the active shortcut while another app is active
- **THEN** the panel becomes visible, receives keyboard focus, and the other app remains the active application

#### Scenario: Hide the panel with the hotkey
- **WHEN** the panel is visible and the user presses the active shortcut
- **THEN** the panel hides and keyboard focus returns to the previously active app

#### Scenario: Hide the panel with Escape
- **WHEN** the panel is visible and the user presses `Esc`
- **THEN** the panel hides without opening any result and focus returns to the previously active app

### Requirement: Visual design foundation
The panel SHALL implement the visual foundation defined in `docs/UI_DESIGN.md` ("pulse / stream"): a native vibrancy surface (opaque when Solid or Reduce Transparency is active) in an 18 pt rounded card with a subtle border and panel shadow; a 60 pt hero search field with 24 pt search text, leading pulse glyph, and placeholder `Search applications…`; a 1 pt accent flow hairline separating search from results; 48 pt result rows with a 28 pt app icon, 14 pt semibold title, 12 pt secondary subtitle, and a selected state combining an accent-tinted 10 pt rounded fill with a 3 pt accent selection rail at the leading edge; and a 38 pt flow bar showing keycap hints `↑↓ Navigate`, `↵ Open`, and `Esc Close`. Calculator result and error rows MUST use the same 48 pt row metrics, title/subtitle typography, selection treatment, and semantic tokens, with their own leading result/error treatment instead of the 28 pt app icon; when a calculator result row is selected the footer action hint MUST read `↵ Copy`. Visual values MUST come from the semantic design tokens in `docs/UI_DESIGN.md` (no unexplained hard-coded colors, sizes, or spacing in components), and the token layer MUST accept accent/appearance overrides so future settings change values without component redesign. The panel MUST apply launcher-settings preferences immediately, defaulting to System, Indigo and Translucent.

#### Scenario: Default light and dark adaptation
- **WHEN** default preferences apply without Reduce Transparency and the panel is shown while macOS is in light appearance and then in dark appearance
- **THEN** it renders the corresponding light or dark token values over native vibrancy with readable text, visible selection rail/fill, and the Indigo accent

#### Scenario: Reduced transparency fallback
- **WHEN** Reduce Transparency is enabled in macOS accessibility settings
- **THEN** the panel uses the opaque surface token with unchanged layout, text contrast, and selection treatment

#### Scenario: Footer keycap hints are visible
- **WHEN** the panel is visible with results
- **THEN** the footer shows `↑↓ Navigate`, `↵ Open` (or `↵ Copy` when a calculator result row is selected), and `Esc Close` hints with keycap styling and readable labels

#### Scenario: Signature selection treatment
- **WHEN** a result row is selected
- **THEN** it shows the accent-tinted rounded fill and leading 3 pt accent selection rail, while unselected rows remain transparent

#### Scenario: Calculator row visual anatomy
- **WHEN** a calculator result or error row is rendered
- **THEN** it matches the 48 pt row height, title/subtitle typography, selection treatment, and theme tokens of app rows while using its calculator lead treatment instead of an app icon
