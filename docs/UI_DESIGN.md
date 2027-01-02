# Bloodstream UI design system — "pulse / stream"

> **Purpose:** Single source of truth for Bloodstream's visual language: tokens, panel anatomy,
> components, states, copy, appearance preferences, and verification of the native macOS shell.
> **Read when:** you design or implement views, panel chrome, tokens, themes, or UX changes in
> `apps/macos/`.
> **Status:** V1.2 calculator presentation implemented in product `apps/macos/`; V1.1 design
> foundation implemented in product `apps/macos/` (change `v1-1-search-launch-apps`), with
> automated checks and human visual/VoiceOver sign-off complete
> (2027-01-01): tokens, vibrancy panel, hero search, flow hairline, result rows
> with selection rail, flow bar, pulse glyph, states/copy, accessibility, and adaptation. Accent/
> V1.3 settings are in progress: live appearance, accent, and transparency preferences now feed the
> runtime token layer; the wider themes/accessibility QA remains in V6.2.
> **Related:** [DESIGN.md](DESIGN.md) · [ROADMAP.md](ROADMAP.md) · [FEATURES.md](FEATURES.md) ·
> [apps/macos/README.md](../apps/macos/README.md) ·
> [ADR-0006](adr/0006-panel-ui.md) · [ADR-0009](adr/0009-vertical-slices.md)

## 1. Principles and product rules

- **A launcher, not a dashboard.** The panel exists to turn a keystroke into one action. Every
  visual element must help find, choose, or act; no decorative chrome, mascots, illustrations, or
  idle animation.
- **Calm surface, one living line.** Bloodstream's identity is flow and pulse: a quiet translucent
  macOS surface with a single warm accent expressed through a *flow hairline*, a *selection rail*,
  a *pulse glyph*, and a keyboard *flow bar*. It must read as its own product, not as a clone of
  any system or third-party launcher.
- **Keyboard first.** The search field is focused on open; arrows, `Tab`, `Enter`, and `Esc` cover
  every V1.1 flow. Footer keycaps advertise the available keys and update when future actions are
  added.
- **Speed is a visual property.** No visual effect may break the NFR budgets (panel show ≤ 50 ms
  p95, keypress → results ≤ 16 ms p95, first frame ≤ 500 ms, idle RSS ≤ 80 MB, idle CPU < 1%).
  Use one native `NSVisualEffectView`; no stacked blurs, full-screen overlays, large image assets,
  or continuous animations.
- **System-native typography and accessibility.** Use SF Pro / system fonts and SF Symbols or
  simple custom vector marks; preserve VoiceOver roles/labels, full keyboard operation, contrast
  targets, Reduce Motion, and Reduce Transparency.
- **Color = semantics + shape or text.** The accent marks focus/selection/activity; errors use
  the error tone plus readable text; never communicate state by color alone.
- **Own assets only.** No third-party code, icons, fonts, images, or text copied; no product names
  of other launchers in UI strings, comments, or docs.
- **English UI copy.** Copy is centralized in one Swift file (for example
  `Panel/PanelStrings.swift`) so wording and accessibility labels stay consistent and future
  localization remains possible.

## 2. Visual direction

**Concept:** *pulse / stream* — blood as circulation and flow, not as literal imagery. A
Bloodstream panel feels like a calm translucent card with a single warm current running through
it. The signature elements are deliberately cheap to draw and easy to keep consistent:

| Element | What it is | Where it appears |
|---|---|---|
| **Flow hairline** | 1 pt horizontal rule with a warm accent gradient that starts at ~55% opacity on the leading side and fades to 0% toward the trailing side | Separates the search field from the results/state area |
| **Selection rail** | 3 pt wide rounded vertical bar in the accent, inside the selected row's leading edge | Marks the selected result |
| **Pulse glyph** | Original 16 pt vector mark: a 4 pt solid accent dot inside an open 12 pt ring (270° arc, 1.5 pt stroke, rounded caps, opening toward trailing edge) | Leading side of the search field; trailing end of the footer; mutates once on query activity |
| **Flow bar** | 38 pt footer with keycap chips (`↑↓ Navigate`, `↵ Open`, `Esc Close`) | Bottom of the panel |

The accent is **calm indigo** by default, restrained to those four elements and active selection
marks; it deliberately stays distinct from the error tone. Everything else uses neutral light/dark tones over native vibrancy.

Default appearance in V1.1 follows the macOS appearance automatically (light or dark) and respects
Reduce Transparency (opaque fallback) and Reduce Motion (no pulse animation). V1.3 Settings exposes
the accent and explicit appearance preferences in §8; full theme and accessibility QA remains in
V6.2.

## 3. Design tokens

Tokens are semantic Swift values (for example a `PanelTheme` struct resolved from the system
appearance and the persisted appearance preference). Components consume tokens only: no hard-coded
hex colors, font sizes, or spacing outside the token definition, except layout math derived from
tokens. The token names below are the canonical contract; concrete Swift property names may
mirror them in `Panel/PanelTheme.swift`.

### 3.1 Color (default appearance: System; accent: Indigo)

| Token | Light | Dark | Use |
|---|---|---|---|
| `surface.tint` | `#FBF7F6` at 72% over vibrancy | `#1B181A` at 72% over vibrancy | Tint overlay above the `NSVisualEffectView` to warm/calm the material; opaque fallback uses the same base at 100% |
| `surface.opaque` | `#F7F2F1` | `#1C191B` | Fallback when Reduce Transparency is on or window is inactive |
| `text.primary` | `#1E1B1C` | `#F7F2F1` | Search text, result titles, state titles |
| `text.secondary` | `#625B5C` | `#B8ADAE` | Subtitles, placeholder, footer labels |
| `text.tertiary` | `#857D7E` | `#8D8283` | Keycap glyphs, quiet metadata |
| `accent` | `#5B5BD6` | `#A5B4FC` | Selection rail, flow hairline, pulse glyph, active controls |
| `accent.subtle` | `accent` at 12% | `accent` at 18% | Selected row fill |
| `accent.glow` | `accent` at 20% | `accent` at 24% | Halo for future keyboard focus-visible controls (not drawn around the search field in V1.1) |
| `border.panel` | `#FFFFFF` at 60% | `#FFFFFF` at 14% | 1 pt panel outer rim |
| `border.hairline` | `#1E1B1C` at 10% | `#FFFFFF` at 12% | Footer separator, subtle dividers |
| `keycap.fill` | `#1E1B1C` at 6% | `#FFFFFF` at 10% | Keycap chip background |
| `keycap.border` | `#1E1B1C` at 10% | `#FFFFFF` at 16% | Keycap chip border |
| `error` | `#B3261E` | `#FF9B95` | Engine error title, error glyph |
| `error.subtle` | `#B3261E` at 8% | `#FF9B95` at 14% | Error state fill if a surface is needed |
| `shadow.panel` | `0 18px 48px rgba(30,20,18,0.18)`, `0 2px 8px rgba(30,20,18,0.10)` | `0 20px 56px rgba(0,0,0,0.55)`, `0 2px 10px rgba(0,0,0,0.35)` | Panel elevation only; no shadows inside the panel |

Contrast rule: `text.primary` and `text.secondary` on the effective surface (tint over vibrancy or
opaque fallback) MUST meet WCAG AA (≥ 4.5:1 for normal text; large search text ≥ 3:1); `accent` is
used for non-text indicators and large/active marks; any accent-colored text must meet 4.5:1 in
the shipping build and be adjusted at the token layer if it does not.

### 3.2 Typography

Use system fonts (`NSFont.systemFont` / `monospacedDigitSystemFont` for keycaps). No bundled fonts.

| Token | Size / weight | Line height | Use |
|---|---|---|---|
| `type.search` | 24 pt / regular (system) | 30 pt | Search input and placeholder; the hero of the panel |
| `type.rowTitle` | 14 pt / semibold | 18 pt | Application title |
| `type.rowSubtitle` | 12 pt / regular | 15 pt | Application subtitle (parent folder) |
| `type.footerLabel` | 11 pt / medium | 14 pt | Keycap action labels (`Navigate`, `Open`, `Close`) |
| `type.keycap` | 11 pt / medium SF Mono | 14 pt | Key glyphs (`↑`, `↓`, `↵`, `Esc`) |
| `type.stateTitle` | 15 pt / semibold | 20 pt | Empty/no-results/error title (only where a state has a title) |
| `type.stateBody` | 13 pt / regular | 18 pt | State message copy |

Titles and subtitles truncate at the tail; the selected row's full title/subtitle remain available
to VoiceOver.

### 3.3 Spacing, shape, and layout

| Token | Value | Use |
|---|---|---|
| `space.1/2/3/4/5/6` | 4 / 8 / 12 / 16 / 20 / 24 pt | Base-4 scale; 16 pt panel horizontal padding |
| `radius.panel` | 18 pt | Panel corners |
| `radius.row` | 10 pt | Selected row fill inset |
| `radius.keycap` | 6 pt | Keycap chip |
| `radius.rail` | 1.5 pt | Selection rail caps |
| `layout.panelWidth` | 680 pt default; `min(680, screenVisibleWidth - 48)` min 520 pt | Panel width on the pointer's display |
| `layout.topOffset` | `max(72, 20% of screen visible height)` pt | Panel top edge from the display's visible top |
| `layout.searchHeight` | 60 pt | Search area (text vertically centered, 16 pt horizontal padding) |
| `layout.hairline` | 1 pt | Flow hairline, full panel width |
| `layout.rowHeight` | 48 pt | Every result row |
| `layout.icon` | 28 pt square | App icon (`NSWorkspace` icon, cached) |
| `layout.listViewportMax` | 384 pt (8 rows) | List scrolls for up to 20 results; no horizontal scroll |
| `layout.listPadding` | 6 pt horizontal, 4 pt vertical | Inset around rows |
| `layout.footerHeight` | 38 pt | Flow bar |
| `layout.focusRing` | 2 pt ring + 4 pt halo | Focus-visible on search field/future controls |
| `layout.panelRadiusShadowInsets` | — | Native window shadow outside the panel bounds in V1.1; no transparent padding around the card |

Panel hierarchy (search → hairline → list/state → footer):

```
┌──────────────────────────────────────────────────────────┐
│  ◉  Search applications…                                 │  60 pt; type.search 24 pt
│  ═══════════════════════════════════════════════════════ │  1 pt flow hairline
│  ┌────────────────────────────────────────────────────┐  │
│  │ [icon] Terminal                                    │  │  48 pt row; 3 pt rail on selected
│  │        Utilities                                   │  │
│  │ [icon] Calculator                                  │  │
│  │        System                                      │  │
│  │ [icon] Notes                                       │  │
│  │                                                    │  │
├──────────────────────────────────────────────────────────┤
│  ↑↓ Navigate    ↵ Open    Esc Close               ◉      │  38 pt flow bar
└──────────────────────────────────────────────────────────┘
```

### 3.4 Motion

| Token | Value | Use |
|---|---|---|
| `motion.reveal` | Content fades in over 120 ms (`ease-out`) after the first visible frame; the panel itself is immediately visible | Panel show; first-frame timing must not wait for the fade |
| `motion.pulse` | One 220 ms opacity/arc-highlight cycle on panel open or when a non-empty query is submitted | Pulse glyph only; no looping |
| `motion.selection` | Instant (no animation) or ≤ 100 ms opacity only | Selection rail/fill changes as the user navigates quickly |

With Reduce Motion enabled, `motion.reveal` and `motion.pulse` are disabled (instant state);
selection is instant in all cases. No animation runs while the panel is idle.

## 4. Component anatomy and states

Icons: app icons come from `NSWorkspace.shared.icon(forFile:)`, cached per path, displayed at
28 pt with no custom mask. The pulse glyph is a small original vector drawn with `NSBezierPath` or
an asset; decorative instances are hidden from accessibility. No other icon library is added for
V1.1.

| Component | Slice | Anatomy / metrics | States | Rules and accessibility |
|---|---|---|---|---|
| `LauncherPanel` | V1.1 | Borderless non-activating `NSPanel`; content view = vibrancy (`NSVisualEffectView`, material matching the system HUD/popover look, behind-window) + tint overlay + rounded 18 pt card with 1 pt panel border and panel shadow; 680 pt wide; positioned on pointer display at `layout.topOffset`; content = `SearchField` → `FlowHairline` → `ResultsList`/state → `FlowBar` | hidden; visible-empty; visible-results; visible-no-results; visible-error | Borderless/non-activating behavior and focus rules belong to `specs/launcher-panel/spec.md`; Reduce Transparency switches to opaque surface; panel never steals active-app status |
| `SearchField` | V1.1 | Full-width borderless `NSTextField` (standard AppKit text editing for IME/accents/emoji/paste), 24 pt regular, placeholder in `text.secondary`, leading 16 pt pulse glyph, 12 pt gap, 16 pt trailing padding, 60 pt tall; borderless with caret and flow hairline only (no boxed input/focus rectangle) | empty with placeholder; typing; composing/IME; caret focus | Accessibility role text field, label `Search applications`; standard editing shortcuts preserved; no custom field editor |
| `FlowHairline` | V1.1 | 1 pt horizontal line, full width; accent gradient 55% → 0% left to right; uses `accent` token (neutral in Neutral accent mode) | default; error (uses error tone) | Decorative (`isAccessibilityElement = false`); no animation |
| `PulseGlyph` | V1.1 | 16 pt box: 12 pt open ring arc (270°, 1.5 pt stroke, rounded caps, opening trailing) + 4 pt solid center dot, accent-colored | idle; pulse-once on open/query; error (error color); disabled when Reduce Motion | Decorative; hidden from VoiceOver; no continuous animation; never the only error signal |
| `ResultsList` + `ResultRow` | V1.1 | Scroll view (`overlay` scroller, autohide), list padding 6/4 pt, each row 48 pt tall: 28 pt app icon, 12 pt gap, title 14 pt semibold + subtitle 12 pt regular stacked; selected row has 10 pt rounded `accent.subtle` fill inset 2 pt vertically/6 pt horizontally and a 3 pt `accent` selection rail at the leading edge (3 pt inside the fill, height 60% of row centered); unselected rows transparent | default; selected; hover (optional faint neutral fill); scrolled-out/into view; loading/warm catalog (rows appear when ready) | Row is an accessibility element with label `"<title>, <subtitle>, application"` and selected state; arrow keys move selection and keep it visible; up to 20 rows exist with 8 visible without scrolling; app icon is decorative next to the title |
| `CalculatorResultRow` | V1.2 | Reuses the 48 pt result row anatomy and selection rail; SF Symbol `function` for a result and `exclamationmark.triangle` for an error; result title uses locale separators while subtitle stays the normalized expression | selected success; unselected success; selected error; unselected error | Success copies canonical engine `copyValue` with Enter and keeps the panel open; error has no numeric value and Enter is a no-op; VoiceOver announces result plus expression or the error reason |
| `FlowBar` | V1.1 / V1.2 | 38 pt tall footer above a 1 pt `border.hairline`; horizontal 14 pt padding; keycap chips: key glyph in `type.keycap` inside 18 pt-high rounded keycap + label in `type.footerLabel`; groups `↑↓ Navigate`, `↵ Open` or `↵ Copy`, `Esc Close` separated by 14 pt; trailing `PulseGlyph` at 60% opacity | app results; calculator success (`↵ Copy`); calculator error (`↵` disabled); empty query; no-results; engine error | Each hint is one accessibility element; calculator copy is canonical and leaves the panel open |
| `NoResultsState` | V1.1 | Centered block in list viewport area (min height 120 pt): `type.stateTitle` `No applications match “{query}”` plus optional `type.stateBody` `Try a different name.`; no illustration | visible only for non-empty query with zero results | Announced via `NSAccessibility` live region/status; `Enter` does nothing (spec); query text included verbatim with typographic quotes |
| `EngineErrorState` | V1.1 | Inline state replacing the list: error-colored pulse glyph, `type.stateTitle` `Engine unavailable`, `type.stateBody` `Bloodstream can’t reach its search engine. It will retry automatically.`; error tone on hairline/pulse; footer keeps `Esc Close` | shown when engine is unavailable/handshake fails; clears when engine recovers | `NSAccessibility` role/status with error text; repeated launch failures also surface the shell's visible alert; panel remains dismissible with `Esc`; no raw stderr/JSON shown to the user |

## 5. States and copy

All user-visible strings live in `PanelStrings` (English). Canonical copy:

| State | Title / placeholder | Body / secondary | Notes |
|---|---|---|---|
| Empty query | `Search applications…` | — | List area collapses to zero height; panel shows search, hairline, footer |
| Results | app title / app subtitle = parent folder name | — | Subtitle comes from engine `subtitle`; no invented metadata |
| Calculator result | Locale-formatted numeric result / canonical expression | — | Enter copies the canonical dot-decimal value and keeps the panel visible |
| Calculator error | Readable error reason / normalized expression | — | No numeric result; Enter is a no-op |
| No results | `No applications match “{query}”` | `Try a different name.` | `Enter` does nothing; query remains editable |
| Engine error | `Engine unavailable` | `Bloodstream can’t reach its search engine. It will retry automatically.` | `Esc` still hides the panel; recovery restores normal results |
| Footer hints | `Navigate` (`↑↓`) · `Open` (`↵`) or `Copy` (`↵`) · `Close` (`Esc`) | — | The selected calculator success row changes `Open` to `Copy`; errors disable Enter; accessible labels include the key names |

No toasts, badges, banners, status dots, or progress spinners are part of V1.1. Loading is covered
by the engine's existing warm-catalog behavior; the pulse glyph may show its single non-looping
pulse while a query is pending, with no text change. Empty query shows no suggestions or history
(that belongs to later slices).

## 6. Accessibility and adaptation

- **VoiceOver:** search field labeled `Search applications`; every result row exposes title,
  subtitle, kind `application`, and selected state; states announced as status/alert; footer hints
  have readable labels with key names; decorative elements (icons, hairline, pulse glyph, keycap
  glyphs) are hidden from accessibility.
- **Keyboard:** full keyboard flow with the existing bindings (`⌥Space`, `Esc`, arrows, `Tab`,
  `Enter`); the search field stays first responder with a visible caret and no boxed focus
  rectangle; no mouse-only affordance.
- **Reduce Motion:** disable reveal fade and pulse glyph animation; selection changes instantly.
- **Reduce Transparency:** use `surface.opaque` with the same text/accent tokens and border; do not
  drop content or change layout.
- **Contrast / color blindness:** text meets WCAG AA on the effective surface; selection is
  communicated by rail + fill + VoiceOver selected state (not color alone); error state has icon +
  title + body.
- **Inactive application:** panel remains readable while another app is active because the panel
  is non-activating; vibrancy uses `state = .active` while visible so the surface does not dim.

## 7. Verification for the V1.1 design foundation

1. **Visual review (human checklist):** light and dark macOS appearance, Reduce Transparency on/off,
   Reduce Motion on/off; empty query, results, selection changes, scrolling with >8 results, no
   results, engine unavailable state; confirm the panel does not look like a generic command
   palette clone and uses the signature flow hairline, selection rail, and pulse glyph.
2. **Accessibility:** VoiceOver run through search, result navigation, no-results, error, and
   closing; keyboard-only navigation; contrast spot-check with the token values above.
3. **Performance:** release-build benchmarks from `bench/results/` re-run after styling (RNF-01,
   RNF-02, RNF-04, RNF-05, RNF-06) with the same method/machine; any regression triggers token or
   effect simplification (for example fewer blur layers or no shadow) before merging.
4. **Token discipline:** grep/review confirms panel code has no unexplained hard-coded visual
   values outside `PanelTheme.swift`/layout math; a future accent or theme preference can change
   tokens without touching component structure.

## 8. Appearance preferences (V1.3 settings; V6.2 accessibility QA)

V1.1 ships **System appearance** (automatic light/dark) and the default **Indigo** accent. The
runtime token layer must already accept overrides so these settings change values only:

| Setting | Options | Default | Behavior |
|---|---|---|---|
| Accent | `Indigo` (calm indigo), `Neutral` (graphite/monochrome), `System` (macOS control accent) | `Indigo` | `Indigo` = `accent` tokens in §3.1; `Neutral` = light `#2B2728` / dark `#EFE9E8` with the same subtle/glow percentages; `System` = `NSColor.controlAccentColor` resolved for the current appearance, same subtle/glow treatment. Focus ring and selection rail follow the chosen accent. |
| Appearance | `System`, `Light`, `Dark` | `System` | `System` follows macOS light/dark automatically; explicit overrides apply the corresponding token table. |
| Transparency | `Translucent`, `Solid` | `Translucent` | `Solid` uses `surface.opaque`; Reduce Transparency always forces solid regardless of the preference. |

These are available in the **V1.3** Settings window (Settings, hotkey & launch at login), with full
theming/accessibility QA in **V6.2**. V1.3 stores them in the shell-owned,
permission-limited preferences file described by [ADR-0012](adr/0012-shell-settings-ownership.md).

### 8.1 Settings window

Settings is a native, resizable macOS window with a compact navigation rail and a calm content
area. The rail carries the original pulse mark, the Bloodstream name, and Appearance, Startup, and
Shortcuts destinations. The selected destination uses a subtle accent wash and a narrow accent
rail, echoing the launcher's selected-result treatment. The content area uses a clear page title,
one-line description, and grouped rounded cards with hairline borders; controls align to the
trailing edge of descriptive labels. The window follows the system appearance and uses native
system typography and controls over warm neutral surfaces.

Appearance contains segmented system/light/dark, accent, and surface choices plus a live compact
launcher preview. The preview uses the same semantic tokens as the real panel and shows its pulse,
flow hairline, selected row, and keyboard hints. Startup contains the actual login-item state and
control with a native switch. Shortcuts groups the global “Show Bloodstream” action, its current modifier/key caps,
change recorder, and reset in one section, then shows the guided Spotlight handoff below it.
Shortcut conflicts are explained inline. Spotlight guidance appears after the user opens macOS
Keyboard Shortcuts. Login state is explicit: enabled, off, awaiting approval, or unavailable. An
approval-needed or unavailable state includes an action that opens the macOS Login Items pane;
registration errors show the system error and keep the actual system state in the control.

The settings window uses a 190 pt navigation rail and a 760 × 520 pt initial size, with a 720 ×
480 pt minimum. Cards use 13 pt corners and 17 pt interior padding. The pulse mark is decorative
and hidden from assistive technology; it uses the same canonical ring-and-dot drawing as the
launcher panel. Selected navigation exposes its selected state, controls retain native keyboard
and VoiceOver behavior, and error or approval state is conveyed with text in addition to color.

## 9. Slice status

| Slice | Design scope | Status |
|---|---|---|
| V1.1 | Foundation: tokens, vibrancy panel, hero search, flow hairline, result rows with selection rail, flow bar with keycaps, empty/no-results/error states, Pulse glyph, accessibility/adaptation, benchmark verification | Implemented in V1.1 (`v1-1-search-launch-apps`), human sign-off passed 2027-01-01 |
| V1.2 | Calculator result/error rows, locale display with canonical copy strings, Enter-to-copy, VoiceOver labels | Implemented; user demo passed 2027-01-01 |
| V1.3 | Settings window: live appearance, accent, transparency, launcher shortcut, Spotlight guidance, and login-item status | In progress |
| V6.2 | Full theme and accessibility QA, VoiceOver, onboarding polish | Planned |
