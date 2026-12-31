# ADR-0006 — Panel UI: Swift/AppKit vs `pkg/ui`

- **Status:** Accepted (Option A: Swift/AppKit, decided from V0.1 evidence)
- **Date:** 2026-12-30
- **Evidence updated:** 2026-12-31
- **Phase:** 0
- **Related:** [ADR-0001](0001-hybrid-swift-blood-architecture.md), [DESIGN.md §4](../DESIGN.md#4-swift-shell-appsmacos)

## Context

The launcher panel is the most latency-sensitive surface and the most sensitive to macOS behavior.
It must:

- appear as a **non-activating** panel without stealing focus from the active app, across all Spaces
  and monitors, above the menu bar;
- accept text with full IME support (accents, Spanish, emoji, paste, autocomplete);
- support keyboard navigation (arrows, `↵`, `Tab`, `Esc`, `⌘K`) and the mouse;
- render virtualized lists (thousands of results), icons, rich text, and declarative extension views;
- be accessible (VoiceOver) and visually native (light/dark theme, transparency/glass);
- meet keypress→result latency ≤ 16 ms p95 and hotkey→visible ≤ 50 ms p95.

Two options:

- **A. Swift/AppKit (or SwiftUI inside AppKit):** the current Bloodstream shell. Full control over
  `NSPanel`, focus, IME, accessibility, and proven performance. UI written in Swift.
- **B. Blood's `pkg/ui`:** the language's own GPU native UI. More Blood purity and a single codebase
  for the panel, but non-activating `NSPanel`, focus/keyboard, IME, accessibility, and latency on
  macOS must be verified, with a package that is pre-alpha.

## Decision

**Accepted: Option A — Swift/AppKit.**

V0.1 built the real panel as a Swift/AppKit `NSPanel` (SwiftPM executable, no Xcode project) and
measured the core latency/resource criteria while keeping the panel in Swift/AppKit:
`hotkey-handler→visible` p95 `8.62 ms` (target ≤ 50 ms), text-change→results-applied p95
`12.03 ms` (target ≤ 16 ms), first frame `130.69 ms` (target ≤ 500 ms), and total idle
shell+engine `58.31 MiB total, 0.000% CPU over 300 s (app 44.95 MiB, engine 13.36 MiB)` (target ≤ 80 MB, CPU < 1%). The panel is designed as a non-activating `NSPanel` across Spaces/full-screen (window layer 25,
above main-menu layer 24) and uses a standard `NSTextField` for IME/accents/emoji/paste,
native table rows with cached `NSWorkspace` icons, and explicit accessibility labels. The human demo checklist passed completely, including hotkey/focus/IME/VoiceOver and
full-screen/Spaces/second-monitor behavior; detailed evidence and method limitations live in
[`docs/spikes/poc-report.md`](../spikes/poc-report.md) and
[`bench/results/2026-12-30-v0-1-walking-skeleton.md`](../../bench/results/2026-12-30-v0-1-walking-skeleton.md).

`pkg/ui` remains a possible toolkit for utilities later, but is not used for the launcher panel;
reopening this decision requires concrete V0.1-style evidence for criteria 1–3.

Decision criteria, in order:

1. Non-activating behavior + focus + IME/accents + VoiceOver without blocking bugs.
2. Hotkey→visible and keypress→frame latency within RNF-01/RNF-02.
3. Perceived stability and effort to maintain the macOS integration.
4. Value of keeping more surface in Blood (project goal).

## Alternatives considered

| Alternative | Why not (yet) |
|-------------|---------------|
| Pure SwiftUI for the panel | Non-activating `NSPanel`, focus, and floating multi-Space window control is more fragile than AppKit; SwiftUI can still be used inside AppKit views. |
| `pkg/ui` (Option B) | Pre-alpha panel toolkit; non-activating panel, focus/keyboard, IME, VoiceOver, and latency on macOS were not proven against Option A in V0.1. |
| WebView/HTML | Weight and latency; breaks the lightweight and native-integration goals. |

## Consequences

- UI stays in Swift/AppKit; `pkg/ui` is not used for the panel (could still be used for utilities).
- The shell remains deliberately not fully hexagonal (protocol seams only where tests need them),
  while the Blood engine remains portable with no FFI.
- Declarative extension views in later slices will be rendered by native Swift components.
- V0.1's Swift/AppKit module boundaries (`App/`, `EngineClient/`, `Hotkey/`, `Panel/`) are the
  promotion path for V1.1; spike-only benchmark hooks are dropped or moved to `bench/` when promoted.

## Validation

V0.1 prototype and measurements are recorded in
[`docs/spikes/poc-report.md`](../spikes/poc-report.md) and
[`bench/results/2026-12-30-v0-1-walking-skeleton.md`](../../bench/results/2026-12-30-v0-1-walking-skeleton.md).
Human checklist results (including VoiceOver/second-monitor items) are recorded in the spike report.
