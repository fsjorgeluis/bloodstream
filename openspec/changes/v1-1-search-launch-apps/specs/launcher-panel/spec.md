## MODIFIED Requirements

### Requirement: Results list rendering and keyboard navigation
The panel SHALL render up to 20 result rows. Each row MUST show its title and subtitle, with a visible selection highlight, and app rows MUST show the app icon. The user MUST be able to move the selection with the up and down arrow keys and invoke the selected row's default action with `Enter`, which opens or activates the selected application. Extension command rows, non-app indicators, extension views, toasts, and effects are not part of the product in this slice.

#### Scenario: Results are rendered
- **WHEN** the query returns items
- **THEN** each visible row shows its title, subtitle, and the app icon, and the first item is selected

#### Scenario: Moving the selection
- **WHEN** results are visible and the user presses the down or up arrow key
- **THEN** the selection moves to the next or previous row and stays within bounds

#### Scenario: Invoking the selected result
- **WHEN** results are visible and the user presses `Enter`
- **THEN** the default action of the selected app row is invoked

#### Scenario: No matches for a non-empty query
- **WHEN** the user types a non-empty query that matches no applications
- **THEN** the panel shows an explicit no-results state and `Enter` does nothing

#### Scenario: Empty query shows an empty panel
- **WHEN** the query is empty or contains only whitespace
- **THEN** the results list is empty and no no-results message is shown

### Requirement: Interactive latency targets
In a release build of the product V1.1 bundle on the reference machine, hotkey-to-first-visible-frame latency SHALL be ≤ 50 ms p95 and keypress-to-updated-results latency SHALL be ≤ 16 ms p95 on the installed app set. Both measurements MUST be recorded with machine, macOS, Blood version, and build metadata.

#### Scenario: Latency benchmark meets targets
- **WHEN** the V1.1 benchmark runs N=100 repetitions on the reference machine against the product build
- **THEN** hotkey-to-visible p95 is ≤ 50 ms and keypress-to-results p95 is ≤ 16 ms, and the measurements are recorded with machine and build metadata

## ADDED Requirements

### Requirement: Visual design foundation
The panel SHALL implement the visual foundation defined in `docs/UI_DESIGN.md` ("pulse / stream"): a translucent native vibrancy surface in an 18 pt rounded card with a subtle border and panel shadow; a 60 pt hero search field with 24 pt search text, leading pulse glyph, and placeholder `Search applications…`; a 1 pt accent flow hairline separating search from results; 48 pt result rows with a 28 pt app icon, 14 pt semibold title, 12 pt secondary subtitle, and a selected state combining an accent-tinted 10 pt rounded fill with a 3 pt accent selection rail at the leading edge; and a 38 pt footer flow bar showing keycap hints `↑↓ Navigate`, `↵ Open`, and `Esc Close`. Visual values MUST come from the semantic design tokens in `docs/UI_DESIGN.md` (no unexplained hard-coded colors, sizes, or spacing in components), and the token layer MUST accept accent/appearance overrides so future settings change values without component redesign. In V1.1 the panel MUST follow the macOS appearance automatically (light/dark) with the default Indigo accent (`#5B5BD6` light / `#A5B4FC` dark).

#### Scenario: Default light and dark adaptation
- **WHEN** the panel is shown while macOS is in light appearance and then in dark appearance
- **THEN** it renders the corresponding light or dark token values over native vibrancy with readable text, visible selection rail/fill, and the Indigo accent

#### Scenario: Reduced transparency fallback
- **WHEN** Reduce Transparency is enabled in macOS accessibility settings
- **THEN** the panel uses the opaque surface token with unchanged layout, text contrast, and selection treatment

#### Scenario: Footer keycap hints are visible
- **WHEN** the panel is visible with results
- **THEN** the footer shows `↑↓ Navigate`, `↵ Open`, and `Esc Close` hints with keycap styling and readable labels

#### Scenario: Signature selection treatment
- **WHEN** a result row is selected
- **THEN** it shows the accent-tinted rounded fill and leading 3 pt accent selection rail, while unselected rows remain transparent

### Requirement: Panel state presentation and accessibility
The panel SHALL present the V1.1 states defined in `docs/UI_DESIGN.md` with the canonical copy: an empty query collapses the list area and shows only the search field, hairline, and footer (no suggestions); a non-empty query with no matches shows `No applications match “{query}”` with `Try a different name.` and `Enter` does nothing; an unavailable or failed engine shows the inline `Engine unavailable` state with `Bloodstream can’t reach its search engine. It will retry automatically.` while `Esc` still hides the panel. Result rows, states, search field, and footer hints MUST expose accessible roles/labels (including app title, subtitle, kind `application`, and selected state); decorative marks (icons, hairline, pulse glyph, keycap glyphs) MUST be hidden from accessibility; Reduce Motion MUST disable the reveal fade and pulse animation; and no animation or status indicator may loop while the panel is idle.

#### Scenario: Empty query presentation
- **WHEN** the panel opens with an empty query
- **THEN** only the search field, flow hairline, and footer are shown, with no suggestions, recent items, or no-results message

#### Scenario: No-results presentation
- **WHEN** the user types a non-empty query that matches no applications
- **THEN** the panel shows `No applications match “{query}”` with `Try a different name.`, `Enter` does nothing, and the footer remains visible

#### Scenario: Engine error presentation
- **WHEN** the engine is unavailable, fails to launch, or fails the handshake
- **THEN** the panel shows the inline `Engine unavailable` state with its retry message, the error tone applies, and `Esc` hides the panel

#### Scenario: VoiceOver and Reduce Motion
- **WHEN** VoiceOver is enabled and/or Reduce Motion is enabled
- **THEN** VoiceOver announces the search field, selected row title/subtitle/kind, no-results and engine-error states, and footer hint labels with key names, and Reduce Motion disables reveal/pulse animations with no idle looping

## REMOVED Requirements

### Requirement: Extension command results and execution
**Reason**: V1.1 product scope excludes Lua extensions; extension result rendering and execution were validated only in the Phase 0 disposable spike.
**Migration**: Deferred to Phase 3 (V3.1/V3.2). Until then the product panel renders and activates application results only; extension shell behavior returns with its product slice.
