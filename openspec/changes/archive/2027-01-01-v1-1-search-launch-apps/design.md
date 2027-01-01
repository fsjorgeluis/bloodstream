## Context

See `proposal.md` for motivation and scope. Phase 0 validated the walking skeleton in
`.local/spikes/v0.1-walking-skeleton/` (a single Blood package plus a SwiftPM shell). That spike
later absorbed V0.2 Lua extension support and V0.3 AI provider support in the same source files:
its engine package is ~11.4k lines and its shell includes extension rendering/effects. V1.1 must
promote only the V0.1 capability into the product paths `engine/` and `apps/macos/`, which today
contain only READMEs and `.gitkeep` placeholders.

Constraints from `docs/DESIGN.md`, `docs/adr/0008-hexagonal-architecture.md`, and
`docs/adr/0009-vertical-slices.md`:

- Swift shell owns macOS APIs and panel UI; Blood engine owns indexing, search, ranking policy,
  usage storage, and the JSON-RPC side. No binaries/icons cross RPC.
- Engine is hexagonal: `core/{domain,ports,usecases}` has no I/O and imports no adapter;
  adapters are `adapters/inbound/<transport>` or `adapters/outbound/<technology>`; only `app/`
  wires them.
- Product code starts after the Phase 0 gate; `.local/` stays gitignored and local-only.
- Blood `0.0.26` is pinned; no `unsafe`, no FFI, no new dependencies beyond `fuzzy` and `bsqlite`.

## Goals / Non-Goals

**Goals**

- Product `engine/` and `apps/macos/` that build a release `Bloodstream.app` from a clean checkout
  and deliver the V1.1 capability with the behavior already validated in the spike.
- A product visual foundation ("pulse / stream") captured in `docs/UI_DESIGN.md` and implemented
  in the V1.1 shell, with future accent/appearance settings anticipated at the token layer.
- A single Blood package whose folders/namespaces express the hexagonal rings without
  workspace/multi-package overhead.
- Calendar product versioning, product bundle identity, integer SQLite schema versioning, and
  contract/measurement evidence for the slice.

**Non-Goals**

- Lua extension host, extension search rows, extension UI/effects, AI provider adapters/RPC,
  settings/hotkey configuration, calculator, usage-aware ranking, Developer ID signing,
  notarization, updater, file search.
- Migrating or preserving the disposable spike database.
- Multi-package Blood workspace; if the engine later outgrows one package, splitting into
  workspace members is a mechanical follow-up (ADR-0008 allows recording that layout decision).

## Decisions

### D1. Scope cut: port the V0.1 subset only

Only the app-search/launch behavior moves into product. Source material to port from the spike
and re-partition:

| Spike file | Product destination | Notes |
|---|---|---|
| `engine/src/domain.blood` (app types + pure query policy) | `engine/core/domain/domain.blood` | Keep `AppEntry`, `ScoredApp`, `QueryResult`, `UsageRecord`, `StoreError`, `ActionError`, `ActionOutcome`, `trim_query`, `resolve_limit`, `scored_app_items`, `finalize_query`, `DEFAULT_LIMIT`; drop extension/AI types and policies. |
| `engine/src/ports.blood` | `engine/core/ports/ports.blood` | Keep `AppCatalog`, `Ranker`, `UsageStore` only. |
| `engine/src/usecases.blood` | `engine/core/usecases/usecases.blood` | Keep `query_apps` (apps only, no `ExtensionCatalog`), `run_action`. |
| `engine/src/adapters/rpc.blood` | `engine/adapters/inbound/rpc/rpc.blood` | Keep `system.hello`, `system.ping`, `query`, `action.run`, NDJSON 2.0 framing, serialized stdout writer, concurrent request tasks; drop `extension.run`, `ai.*`, AI notifications. `ENGINE_VERSION` = `2026.1231.0-beta.0`, `BLOOD_VERSION` = `0.0.26`, `PROTOCOL_VERSION` = 1. |
| `engine/src/adapters/app_index.blood` | `engine/adapters/outbound/index/app_index.blood` | Scan `/Applications`, `/System/Applications`, `~/Applications`, recursive, skip hidden entries and symlinked directories, index symlinked `.app` bundles via canonical dedupe, missing roots ignored. |
| `engine/src/adapters/fuzzy_ranker.blood` | `engine/adapters/outbound/search/fuzzy_ranker.blood` | Unchanged V0.1 scoring/cutoff rules (85% relative, score floor 60 for 3+ chars). |
| `engine/src/adapters/sqlite_store.blood` | `engine/adapters/outbound/sqlite/sqlite_store.blood` | Keep `resolve_data_dir`, `db_path`, `initialize`, `record_usage`, permissions, `SqliteUsageStore`; drop extension storage and `ext_storage` schema. |
| `engine/src/app.blood` | `engine/app/app.blood` | Wire only `IndexedCatalog`, `FuzzyRanker`, `SqliteUsageStore`; background catalog warm while hello/ping respond; drop extensions/AI env/wiring. |
| colocated `*_tests.blood` | next to their files in `engine/` | Keep app-index, fuzzy-ranker, sqlite-store, rpc, domain, usecases tests pruned to the V0.1 subset. |
| `engine/tests/` | new | RPC contract/golden fixtures + engine integration tests (see D6). |

Not ported (stay in `.local/spikes/` for Phase 3/4 reference): `lua_extension_host.blood`,
`file_extension_catalog.blood`, `ai_config.blood`, `ai_provider_bridge.blood`,
`opencode_provider.blood`, `command_template_provider.blood`, `provider_runtime.blood` and their
tests, the extension/AI parts of the mixed files, and `pkg/lua` from `engine/package.blood`.

Swift shell: port `main.swift`, `App/AppDelegate.swift`, `EngineClient/{EngineClient,DTOs}.swift`,
`Hotkey/Hotkey.swift`, `Panel/{PanelController,QuerySession}.swift` into `apps/macos/Sources/Bloodstream/`
(or a source layout matching `apps/macos/README.md`, target path `Sources/Bloodstream` or
`Sources/` with the same modules); strip extension rows/output/effects/`activateExtension`/
`extension.run` calls/`ExtensionShellTests`. Keep `EngineClientTests` and `ShellModelTests` pruned
to behavior that still exists. Keep the benchmark-mode hook (`--benchmark-panel` /
`BLOODSTREAM_BENCH_MODE=panel`, `BLOODSTREAM_BENCH_RUNS`, `BLOODSTREAM_BENCH_SECONDS`,
`BLOODSTREAM_BENCH_INTERVAL_MS`, `BLOODSTREAM_BENCH_OUT`) as a side-effect-free path in normal use
so `bench/` can measure the product build.

Alternatives considered: porting all 11k lines (rejected: violates ADR-0009, mixes phases 3/4
into V1.1); rewriting behavior from scratch (rejected: risks regressing validated fixes such as
the fuzzy score floor, `Tab`→`Enter`, focus restoration).

### D2. Single Blood package with ring folders/namespaces

`engine/package.blood` stays one package:

```blood
Package {
    name: "bloodstream_engine"
    version: "2026.1231.0-beta.0"
    toolchain: "0.0.26"
    entry: "bloodstream_engine.app.main"
    deps: [
        Dep { name: "fuzzy", source: .Blood },
        Dep { name: "bsqlite", source: .Blood, caps: [.Clock, .Fs, .Stdio] },
    ]
}
```

Namespaces mirror rings: `bloodstream_engine.core.domain`, `bloodstream_engine.core.ports`,
`bloodstream_engine.core.usecases`, `bloodstream_engine.adapters.inbound.rpc`,
`bloodstream_engine.adapters.outbound.{index,search,sqlite}`, `bloodstream_engine.app`. Blood
0.0.26 does not require namespaces to follow folder paths (already proven by the spike's
`adapters/` subfolder), and a single package keeps one manifest/lock and simple builds. The
dependency rule stays a review rule (`blood map --deps` / `blood lint` help); no workspace or
package-level capability split is introduced in this slice. Extensions are unaffected by package
layout: when they arrive in Phase 3 they are runtime plugins loaded by an adapter behind a
permission guard, never core imports.

Alternative considered: a `workspace.blood` with separate `core`, `adapters`, and `app` packages
using `.Path` deps and per-package `caps`. It enforces `core → nothing outward` at compile time,
but adds manifests/locks, cross-package namespace/grant wiring, and build friction for a slice
whose engine subset is ~1–2k lines. Deferred until scale justifies it.

### D3. Product bundle identity, layout, and scripts

- `apps/macos/Package.swift` (swift-tools-version 6.0, platform `.macOS(.v15)`, Swift language
  mode v5 as validated), executable `Bloodstream`, test target `BloodstreamTests`, linked
  AppKit/Carbon.
- `apps/macos/Resources/Info.plist`: `CFBundleIdentifier` `com.bloodstream.app`,
  `CFBundleDisplayName`/`CFBundleName` `Bloodstream`, `CFBundleExecutable` `Bloodstream`,
  `CFBundlePackageType` `APPL`, `CFBundleShortVersionString` `2026.1231.0`,
  `CFBundleVersion` `202612310` (numeric build), `LSMinimumSystemVersion` `15.0`, `LSUIElement`
  true, `NSHighResolutionCapable` true, `NSPrincipalClass` `NSApplication`.
- `scripts/build_run.sh [--no-open]` (moved from the spike) builds release engine into
  build temp, builds release Swift shell, assembles `Bloodstream.app` with both executables in
  `Contents/MacOS/`, copies/renders Info.plist from `apps/macos/Resources/`, ad-hoc signs with
  `codesign --force --deep -s -`, and verifies with `codesign --verify --deep --strict`. It
  must not reference `.local/`. Quit/terminate logic for a previously running copy stays.
- Shell product version constant `2026.1231.0-beta.0` (full CalVer) sent as `shellVersion` in
  `system.hello`; the shell validates major protocol `1`.
- README/AGENTS dev commands updated to product paths: `(cd engine && blood check && blood test)`,
  `(cd apps/macos && swift build -c release && swift test)`, `scripts/build_run.sh`.

### D4. Calendar versioning vs SQLite schema versioning

Product version format follows the calendar/semver-compatible model validated during exploration
(details in `specs/product-packaging/spec.md`): stable `YYYY.MDD.P`, beta `YYYY.MDD.P-beta.N`,
UTC date, middle slot `MDD` (month without leading zero + two-digit day), e.g. March 3, 2026 →
`2026.303.0`; Dec 31, 2026 → `2026.1231.0`. For V1.1 the full engine/product version is
`2026.1231.0-beta.0`; `CFBundleShortVersionString` carries only numeric `2026.1231.0` because
Apple bundle versions require 1–3 period-separated integers. `engineVersion` in `system.hello` and
`app.version()` return `2026.1231.0-beta.0`. The same string is used for `package.blood` `version`
and the CHANGELOG heading; a release tag `v2026.1231.0-beta.0` may be created after merge if/when
the release is cut.

`meta.schema_version` remains an independent integer: `1` for the product database. Date-based
values are never used for migrations. No migration path is offered from the disposable spike
database (which wrote `schema_version` `2`); the product engine rejects `schema_version > 1` at
startup with a stderr diagnostic and non-zero exit so the shell surfaces a visible error rather
than silently mixing schemas. Development/tests use `BLOODSTREAM_DATA_DIR` or delete the old DB.

Durable decisions D2/D4 are recorded in a new `docs/adr/0010-product-versioning-and-engine-layout.md`
(with row in `docs/adr/README.md` and reference in `docs/DESIGN.md` §3/§5.1/§10) during apply.

### D5. SQLite product schema and failure paths

- Path: `BLOODSTREAM_DATA_DIR` if set/non-empty, else `~/Library/Application Support/Bloodstream`;
  file `bloodstream.db`. Create directory recursively `0700` (`lstat` kind must be dir), file mode
  `0600`.
- Initialization: a single `exec` creates `meta(key TEXT PRIMARY KEY, value TEXT NOT NULL)` (if
  absent), `usage(item_id TEXT PRIMARY KEY, last_used INTEGER NOT NULL, count INTEGER NOT NULL)`,
  reads existing `meta.schema_version`; if present and `> 1` fail before any update/write; if
  absent/`< 1` insert/update to `'1'`. No `ext_storage`, no `clipboard`/etc. tables.
- `usage` upsert: `INSERT ... ON CONFLICT(item_id) DO UPDATE SET count = count + 1, last_used = excluded.last_used`,
  `last_used` = Unix seconds from injected clock. Write serialization via mutex in
  `SqliteUsageStore`. Persistence claim is process-kill/restart durability via OS file cache (the
  same limitation as the spike; power-loss durability not claimed).
- Missing resolver (`HOME` absent and no override) → engine logs stderr and exits `1`.
- Missing app path on `action.run` → `-32001` `App not found`, no usage recorded; unknown action
  → `-32602`; storage failure → `-32603` `Internal error`.

### D6. RPC contract and tests

Product RPC surface: `system.hello` (`{protocol: uint, shellVersion?: string}` → `{protocol:1,
engineVersion:"2026.1231.0-beta.0", bloodVersion:"0.0.26"}`, invalid params `-32602`);
`system.ping` (`{}`/omitted/object → `{}`, non-object `-32602`); `query` (`{text: string,
limit?: int}` with limit clamped `1..20`, default `20` → `{items:[app items]}`, invalid params
`-32602`); `action.run` (`{id: string, action: string}` → `{effect:{kind:"open", value:path}}`);
everything else `-32601`. Framing/validation errors: parse `-32700`, invalid request `-32600`.
Requests dispatch concurrently with one serialized stdout writer; responses may be out of order
and carry the original id.

`engine/tests/` holds RPC contract fixtures: golden request → response/error cases for each method
(including protocol mismatch handling on the shell side is not an engine fixture; engine rejects
missing/invalid params and keeps running), an out-of-order/concurrency check (slow request then
fast ping), a stdout-purity check against the real release binary (every stdout line parses as
JSON-RPC, diagnostics only on stderr), and error codes `-32601`, `-32602`, `-32700`, `-32600`,
`-32001`, `-32603`. Fixtures use `BLOODSTREAM_DATA_DIR` temp dirs and deterministic filesystem
fakes (`provide` for unit tests). Swift tests cover `EngineClient` against a fake transport
(id correlation, handshake validation, restart/backoff, pending-request failure) and
panel/session model behavior (stale query discard, selection bounds, no-results state).

### D7. Measurement method

Reuse `bench/v0_1_rpc_bench.swift` / `scripts/bench_v0_1.sh` adapted to product paths (or
`scripts/bench_v1_1.sh`) to run release builds on the reference machine:

- `snapshot`: cold `system.hello` timing, ping p50/p95/p99 (N=100), concurrent burst, idle engine
  RSS/CPU after 5 min.
- `app`: N=100 panel-show and text-change→results-applied timings plus first frame, using the
  product shell's benchmark-mode flag.
- `idle-app`: shell+engine idle RSS/CPU over the configured window.
- `soak`: 1-hour continuous queries/pings with 0 crashes/protocol errors/stalls.
- App size (`du`/`du -sk`) for RNF-08; permissions verified via `verify_state`/stats (`0700`/`0600`).
- Aggregates + method + machine/macOS/Blood versions go to
  `bench/results/YYYY-MM-DD-v1-1-search-launch-apps.md` (date of run); raw JSONL stays under
  `.local/`. Human demo checklist (same as V0.1: hotkey, Spaces/monitors/full-screen, accents/emoji,
  ranked results/icons, arrows/Enter/Tab, Esc/outside click, kill/restart state persistence,
  VoiceOver, Quit) is executed on the product build and recorded in the result file/PR evidence.

### D8. Visual design foundation ("pulse / stream")

`docs/UI_DESIGN.md` is the single source of truth for the visual language (tokens, panel anatomy,
components, states/copy, accessibility, future appearance preferences). V1.1 implements its
foundation in the Swift shell only; engine/RPC behavior is unchanged.

- **Theme/token layer:** a small `Panel/PanelTheme.swift` resolves semantic tokens (surface tint,
  text primary/secondary/tertiary, accent, subtle/glow fills, borders, keycap fill/border, error
  tones, shadow) from the effective `NSAppearance` (light/dark) and Reduce Transparency; geometry
  tokens (`PanelMetrics`) hold width/heights/paddings/radii. Components consume tokens only. The
  theme initializer already accepts an optional accent/appearance override (Indigo default `#5B5BD6` light / `#A5B4FC` dark,
  Neutral, System; System/Light/Dark) so V1.3's settings window can change values later without
  component redesign; no settings UI or persistence is added in V1.1.
- **Panel chrome:** borderless non-activating `NSPanel` remains; content view composes an
  `NSVisualEffectView` (behind-window vibrancy, active state) + tint overlay + rounded 18 pt card
  with 1 pt border and panel shadow, positioned per `PanelMetrics` on the pointer display. Reduce
  Transparency swaps the material for the opaque surface token. Accessibility/focus behavior from
  the existing panel requirements is preserved.
- **Components:** hero borderless `NSTextField` (24 pt, leading original vector PulseGlyph: dot +
  open ring, 16 pt), 1 pt FlowHairline accent gradient, scrollable ResultsList with 48 pt
  ResultRow (28 pt cached NSWorkspace icon, 14 pt semibold title, 12 pt secondary subtitle,
  selected accent-subtle rounded fill + 3 pt leading selection rail), and 38 pt FlowBar with
  keycap hints (`↑↓ Navigate`, `↵ Open`, `Esc Close`) plus trailing PulseGlyph. No third-party UI
  libraries/assets; PulseGlyph is drawn with AppKit vector paths or an original PDF/asset.
- **States:** empty query collapses list area (search + hairline + footer only); no-results block
  with canonical copy; inline engine-unavailable state; footer hints dim `↵` where no action is
  available. Copy lives in `Panel/PanelStrings.swift` (English).
- **Motion/performance:** panel visible immediately (first frame unchanged); optional 120 ms
  content fade and one 220 ms pulse cycle never block first-frame timing; Reduce Motion disables
  both; no idle animation. One vibrancy view only, no stacked blurs/Core Image, no animated layout.
  Benchmark the styled release build with the same method to confirm RNF-01/02/04/05/06 budgets;
  if any regresses, simplify effect/tokens rather than NFR targets.
- **Accessibility:** rows expose `"<title>, <subtitle>, application"` and selected state; states
  announced; footer hints carry key names; decorative glyphs hidden; contrast checked against
  WCAG AA (adjust token values only if below target).
- **Verification:** add Swift tests for token resolution (light/dark, Reduce Transparency, Reduce
  Motion, accent override) and state/copy/selection/session model; human visual review in light/
  dark, Reduce Transparency/Motion on/off, VoiceOver, empty/no-results/error/scrolling; the
  human demo checklist records visual sign-off. Future appearance settings (`Accent`, `Appearance`,
  `Transparency`) are documented in `docs/UI_DESIGN.md` §8 and scheduled for V1.3/V6.2.

## Risks / Trade-offs

- [Porting by copy regresses a spike fix unnoticed] → Port the validated ranking rules, focus
  restoration, Tab→Enter table activation, and stale-query discard explicitly; keep the
  corresponding tests; rerun the human checklist on the product build.
- [Single package lets core import an adapter by mistake] → Enforce via folder/namespace layout,
  prune contracts so core has no adapter symbols, review with `blood map --deps`; split to a
  workspace later if drift appears.
- [Old spike DB in the default data dir breaks the product engine] → Startup rejects schema > 1
  with a clear error; developer instructions say to delete the old DB or use
  `BLOODSTREAM_DATA_DIR`.
- [Beta suffix in Apple bundle metadata] → `CFBundleShortVersionString` stays numeric
  `2026.1231.0`; full `2026.1231.0-beta.0` lives in engine/app version strings, changelog, and
  tags.
- [Benchmark mode leaks into normal UX or changes timings] → Flag-gated paths only activate when
  explicitly passed/exported; default startup path unchanged; measure with the same harness as
  Phase 0.
- [Removing lua-extensions/ai-bridge specs looks like losing Phase 0 knowledge] → Behavior stays
  documented in DESIGN §§6–8, ADR-0003, and `docs/spikes/poc-report.md`; Phase 3/4 slices re-add
  the product capabilities via OpenSpec specs.
- [Visual styling regresses latency/memory or accessibility] → Tokens/effects are bounded to one
  vibrancy view and simple vector marks; benchmark the styled release build with the same harness;
  Swift token tests plus VoiceOver/Reduce Motion/Reduce Transparency/contrast review are part of
  the slice checklist; simplify visuals if a budget regresses.
- [Design drifts in future slices] → `docs/UI_DESIGN.md` is the single token/component source of
  truth referenced from DESIGN/AGENTS and change artifacts; new UI work updates it first.

## Migration Plan

1. Copy/partition the V0.1 spike engine files into `engine/` (single package, ring folders and
   namespaces); remove `pkg/lua` from deps; add product tests and fixtures.
2. Copy/partition the Swift shell into `apps/macos/`; strip extension code; keep benchmark hook;
   add Resources/Info.plist.
3. Add product scripts under `scripts/`; re-point/adjust `bench/`; update docs/ADR.
4. Run checks (`blood check`, `blood test`, `swift build -c release`, `swift test`,
   `openspec validate v1-1-search-launch-apps --strict`), run product smoke/verify scripts,
   execute the human demo checklist, and record release measurements.
5. Rollback: revert the slice PR; `.local/spikes/` is untouched and no existing product data or
   released schema is migrated, so no data rollback is needed.
