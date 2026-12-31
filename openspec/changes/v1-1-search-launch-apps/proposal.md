## Why

Phase 0 validated the Swift ↔ Blood walking skeleton only as disposable code under
`.local/spikes/`. The roadmap's next vertical slice, **V1.1 Search & launch apps (product)**,
turns that validated capability into the real product: a buildable, ad-hoc signed
`Bloodstream.app` in `apps/macos/` backed by a hexagonal Blood engine in `engine/`, with
product packaging, tests, measurements, and documentation.

## What Changes

- Promote the V0.1 walking-skeleton capability (app catalog over the three Applications roots,
  fuzzy ranking, panel with hotkey/IME/keyboard navigation, open or activate an app, persistent
  usage in SQLite, engine supervision/restart) into the product paths `engine/` and
  `apps/macos/`.
- Scope the product to the V1.1 capability only: port app search, ranking, launch, usage
  persistence, and the four product RPC methods (`system.hello`, `system.ping`, `query`,
  `action.run`). V0.2 Lua/extension code and V0.3 AI code remain in `.local/spikes/` for Phase 3
  and Phase 4 and are not ported; extension commands, `extension.run`, and `ai.*` are not part
  of the product yet. **BREAKING** relative to the archived Phase 0 spike specs: product search,
  panel, and RPC behavior no longer include extension/AI capabilities.
- Structure `engine/` as a single Blood package with the hexagonal folder/namespace layout
  (`core/{domain,ports,usecases}`, `adapters/inbound/rpc`, `adapters/outbound/{index,search,sqlite}`,
  `app`, `tests`) and only the ports/adapters this slice uses. Struct/interface/plugin extension
  support is not added until Phase 3; Lua extensions remain runtime plugins that never modify core.
- Adopt calendar product versioning `YYYY.MDD.P` / `YYYY.MDD.P-beta.N` (UTC date of the build,
  middle slot `MDD`, e.g. `2026.1231.0-beta.0` for this slice) for the app bundle, `engineVersion`
  in `system.hello`, tags, and changelog, while keeping the SQLite `schema_version` an independent
  integer that starts at `1` for the product database (`meta` + `usage`; no migration from the
  disposable spike database).
- Add product build/packaging scripts under `scripts/`, product `Info.plist` and resources under
  `apps/macos/Resources/`, product bundle identity, and development instructions in the READMEs.
  Keep the benchmark-mode panel hook in the product shell behind its existing flag so NFRs can be
  re-measured on the product build.
- Add the V1.1 product visual foundation documented in `docs/UI_DESIGN.md` ("pulse / stream"):
  translucent vibrating panel, hero search field, flow hairline, app result rows with a selection
  rail, footer keycap hints, original pulse glyph, empty/no-results/engine-error states, automatic
  light/dark adaptation and Reduce Motion/Transparency support. The token layer accepts future
  accent/appearance overrides, but the settings window to configure accent (`Indigo`/`Neutral`/
  `System`) and appearance (`System`/`Light`/`Dark`) is deferred to V1.3/V6.2.
- Add product tests: Blood unit tests for domain/usecases/adapters, RPC contract fixtures in
  `engine/tests/` (request → response/error goldens and stdout purity), and Swift tests for the
  engine client, panel/session model, and shell behavior.
- Re-point the reusable `bench/` harness to the product build and re-record release-build
  measurements for the affected NFRs in `bench/results/`.
- Update `docs/ROADMAP.md` (keep V1.1 in progress with automated-complete/human-signoff-pending notes until the human demo and visual sign-off pass, Phase 1 in progress), `docs/FEATURES.md`
  (L-02, L-03, L-04 statuses reflecting automated-complete/human-signoff-pending), `docs/DESIGN.md` (final package layout/versioning/schema details),
  `README.md`, `AGENTS.md` current-state notes, and `CHANGELOG.md`.
- Leave `.local/spikes/` untouched as local-only historical evidence; all Phase 0 demo scripts and
  evidence remain in `.local/` and are not committed.

## Capabilities

### New Capabilities

- `product-packaging`: product app build/assembly/signing, bundle identity and calendar versioning,
  engine bundling, and development build/run entry points.

### Modified Capabilities

- `engine-rpc`: report the product CalVer engine version (protocol stays 1) and limit the product
  RPC surface to `system.hello`, `system.ping`, `query`, and `action.run`; remove spike-only
  extension/AI RPC requirements from the product.
- `app-search`: search and rank applications only (no extension command results) with the
  validated V0.1 fuzzy rules and response shape.
- `app-launch`: product SQLite schema starts at integer `schema_version` 1 with `meta` and
  `usage`; usage persistence, permissions, and non-ranking semantics remain.
- `launcher-panel`: panel renders and activates application results only (no extension rows,
  effects, views, or `extension.run`), and applies the `docs/UI_DESIGN.md` visual foundation
  (panel chrome, hero search, rows/selection, footer hints, empty/no-results/error states,
  light/dark and accessibility adaptation).
- `lua-extensions`: remove the Phase 0 spike requirements from the product V1.1 baseline; product
  extension support returns with its Phase 3 slice.
- `ai-bridge`: remove the Phase 0 spike requirements from the product V1.1 baseline; product AI
  support returns with its Phase 4 slice.

## Impact

- Code: `engine/` (new Blood package), `apps/macos/` (new SwiftPM package, resources, plist),
  `scripts/` (product build/run/verify scripts), `bench/` (product paths), `.gitkeep` placeholders
  removed where files land.
- Behavior: product `Bloodstream.app` replaces the spike app; product RPC drops spike-only
  extension/AI methods; query results are app-only; product database starts at `schema_version` 1.
- Docs/specs: ROADMAP, FEATURES, DESIGN, `docs/UI_DESIGN.md` (visual source of truth), READMEs,
  AGENTS.md, CHANGELOG, OpenSpec specs for the capabilities above, and a new `bench/results/`
  aggregate for V1.1.
- Dependencies: existing pinned Blood `0.0.26` packages `fuzzy` and `bsqlite` only (`pkg/lua` is
  not a product dependency in this slice); SwiftPM platform macOS 15, AppKit/Carbon frameworks.
- Out of scope: Lua extensions, AI providers, calculator, settings/hotkey configuration (including
  the accent/appearance settings UI planned for V1.3/V6.2), usage-aware ranking, Developer ID
  signing/notarization, updater.
