# launcher-panel Specification

## Purpose
Lets a person summon a lightweight launcher overlay from any app, type a query, and act on results from the keyboard without leaving the current app.

## Requirements

### Requirement: Global hotkey toggles the launcher panel
The app SHALL register a fixed global `⌥Space` hotkey that toggles the launcher panel from any application, Space, or display. The panel MUST receive keyboard input without making Bloodstream the active application in the menu bar.

#### Scenario: Open the panel from another app
- **WHEN** the panel is hidden and the user presses `⌥Space` while another app is active
- **THEN** the panel becomes visible, receives keyboard focus, and the other app remains the active application

#### Scenario: Hide the panel with the hotkey
- **WHEN** the panel is visible and the user presses `⌥Space`
- **THEN** the panel hides and keyboard focus returns to the previously active app

#### Scenario: Hide the panel with Escape
- **WHEN** the panel is visible and the user presses `Esc`
- **THEN** the panel hides without opening any result and focus returns to the previously active app

### Requirement: Panel presentation across Spaces and displays
The panel SHALL appear on the display containing the pointer at invocation time, centered horizontally near the top of that display. It MUST be visible above full-screen apps and on every Space, and it MUST hide when it loses key focus or the user clicks outside it.

#### Scenario: Invoked on a chosen display
- **WHEN** the user invokes the panel with the pointer on a given display
- **THEN** the panel appears on that display and accepts keyboard input there

#### Scenario: Invoked over a full-screen app or another Space
- **WHEN** the user invokes the panel while a full-screen app is active or while on another Space
- **THEN** the panel appears above the current content and remains usable

#### Scenario: Focus loss hides the panel
- **WHEN** the panel is visible and loses key focus or the user clicks outside it
- **THEN** the panel hides

### Requirement: Search input supports Unicode and paste
The focused search field SHALL accept Unicode text including composed accents, emoji, and paste via `⌘V` without breaking normal text editing, and it MUST NOT crash or misbehave on accented or non-ASCII queries.

#### Scenario: Typing accents and emoji
- **WHEN** the user types accented characters or emoji into the search field
- **THEN** the field shows the exact text and the query updates normally

#### Scenario: Pasting text
- **WHEN** the user pastes text into the search field with `⌘V`
- **THEN** the field inserts the pasted text and the query updates normally

### Requirement: Results list rendering and keyboard navigation
The panel SHALL render up to 20 result rows. Each row MUST show its title and subtitle, with a visible selection highlight, and app rows MUST show the app icon upright in its natural orientation. The user MUST be able to move the selection with the up and down arrow keys and invoke the selected row's default action with `Enter`, which opens or activates the selected application. Extension command rows, non-app indicators, extension views, toasts, and effects are not part of the product in this slice.

#### Scenario: Results are rendered
- **WHEN** the query returns items
- **THEN** each visible row shows its title, subtitle, and the app icon, and the first item is selected

#### Scenario: App icon renders upright
- **WHEN** a result row displays an application icon with asymmetric top and bottom halves
- **THEN** the icon's top half appears above its bottom half, matching the icon's natural orientation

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

### Requirement: Results always reflect the latest query
The panel SHALL display results only for the most recent query text. Responses that arrive for an earlier query text MUST be discarded and MUST NOT replace the current results.

#### Scenario: Fast typing with out-of-order responses
- **WHEN** the user types successive queries and a response for an older query arrives after a newer response
- **THEN** the panel keeps showing the results for the latest query text

### Requirement: Accessibility and VoiceOver smoke behavior
The search field and result rows SHALL expose native accessible roles and labels so VoiceOver can focus the search field, announce the selected result's title and subtitle, and activate the default action.

#### Scenario: VoiceOver announces search and selection
- **WHEN** VoiceOver is enabled and the user opens the panel, types a query, and moves the selection with the arrow keys
- **THEN** VoiceOver focuses the search field, announces the selected result, and the user can invoke it with `Enter`

### Requirement: Menu bar presence
The app SHALL show a status item with a menu that can show the panel and quit the app. Quitting MUST terminate the engine child process cleanly.

#### Scenario: Quit from the status item
- **WHEN** the user chooses Quit from the status item menu
- **THEN** the app exits and the engine child process is terminated

### Requirement: Interactive latency targets
In a release build of the product V1.1 bundle on the reference machine, hotkey-to-first-visible-frame latency SHALL be ≤ 50 ms p95 and keypress-to-updated-results latency SHALL be ≤ 16 ms p95 on the installed app set. Both measurements MUST be recorded with machine, macOS, Blood version, and build metadata.

#### Scenario: Latency benchmark meets targets
- **WHEN** the V1.1 benchmark runs N=100 repetitions on the reference machine against the product build
- **THEN** hotkey-to-visible p95 is ≤ 50 ms and keypress-to-results p95 is ≤ 16 ms, and the measurements are recorded with machine and build metadata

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
