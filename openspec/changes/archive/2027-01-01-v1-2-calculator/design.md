## Context

See `proposal.md` for the motivation and `specs/{calculator,app-search,engine-rpc,launcher-panel}/spec.md` for the behavioral contract. The V1.1 product path is shell → `query` RPC → `query_apps` (catalog + `Ranker`) → `QueryResult[]` → panel table. The engine core is pure hexagonal (`core/domain` has no I/O), and the shell owns macOS APIs (window, clipboard, app launch). V1.2 must fit the same single-round-trip query path without adding dependencies, RPC methods, or network/AI.

## Goals / Non-Goals

**Goals:**
- Full scientific expression calculator in Blood with one canonical evaluator shared by symbol input and deterministic ES/EN math phrases.
- Integrate the calculator result into the existing `query` response and panel with correct precedence, clean errors, and Enter-to-copy owned by the shell.
- Keep non-calculator app search byte-compatible with existing contract fixtures and within V1.1 latency budgets.
- Record every deferred capability with an owning later phase/slice (see Deferred scope).

**Non-Goals:**
- No open-ended natural-language understanding, word problems, or arbitrary-language phrase coverage (assigned to V4.x optional AI).
- No unit/currency/date/live conversions (assigned to post-1.0 L-12, slices V7.1/V7.2).
- No new JSON-RPC method or error code, no new dependency, no SQLite schema change, no network or AI provider access.

## Decisions

### D1 — Pure evaluator in `core/domain`
Place expression tokenizer, precedence parser, evaluator, phrase normalizer, and formatting helpers in `engine/core/domain` as pure functions; no ports, adapters, or I/O. The usecase `query_apps` (or a small query orchestrator in `core/usecases`) calls the calculator policy before app ranking.
- **Why:** matches ADR-0008/0009 (pure policy, no I/O in core), makes unit/property tests trivial, and keeps latency in the engine's single `query` call.
- **Alternative rejected:** a shell-side Swift parser — violates the engine-owns-logic boundary and the L-11 "own parser in Blood" constraint.

### D2 — One canonical grammar, two front-ends
Every input is normalized to canonical tokens and parsed by one recursive-descent/precedence parser. The symbolic front-end tokenizes digits/operators/functions; the phrase front-end (D3) rewrites recognized words into the same canonical tokens before parsing. Precedence (design target): parentheses → postfix `!` / `%` / degree markers → `^` (right-associative, with unary-minus binding below `^` so `-2^2 = -4`) → implicit multiplication → `* / mod` → `+ -`. Canonical token serialization (lowercase function names, no whitespace, explicit `*` for implicit multiplication, canonical number literals, `%`/`°` attached) is defined in the `calculator` spec and is used verbatim for `subtitle` and `id`; angle conversion is exact: `°`/`grados`/`degrees` postfix marks degrees (converted to radians), `rad(x)` converts degrees to radians, and `deg(x)` converts radians to degrees (for example `deg(asin(1)) = 90`). Input classification is exact: a calculator-like token stream with only an end-of-input operand/closing-delimiter expectation is incomplete (no item); all other calculator-like parse/evaluation failures produce an error item (see the `calculator` spec rule).
- **Why:** one evaluation semantic avoids drift between “natural” and symbolic inputs; unary/power/factorial precedence is explicit and testable.
- **Alternative rejected:** separate phrase evaluator — duplicates semantics and causes mismatches.

### D3 — Deterministic ES/EN phrase layer as data tables with longest-match
Phrase normalization runs before parsing: fold case and diacritics, strip polite prefixes (`cuanto es`, `cuánto es`, `what is`, `calculate`), map word numbers and operators/functions/phrases via language tables (Spanish and English), resolve overlaps by longest match (so `por ciento` wins over `por`), and emit canonical tokens. Spelled-out numbers cover at least integers commonly used in math phrases (0–999,999) and common fractions used by the phrase set; unsupported words leave the text unrecognized rather than guessing.
- **Why:** deterministic, offline, microsecond-scale, easily testable and extensible by adding table rows for a language.
- **Alternative rejected:** AI/NLU classifier in V1.2 (out of scope, breaks offline fallback) and regex-only hacks (fragile with overlapping phrases and accented variants).
- **Classification:** unrecognized words produce no calculator item. Fully recognized token streams follow the calculator spec's incomplete-versus-error classification.

### D4 — Numeric semantics and formatting
Use `f64` for evaluation with explicit domain checks (`nan`/`inf` are never displayed). The in-range result set is zero (normalize `-0` to `0`) or `1e-9 ≤ |value| < 1e15`; anything else is a clean out-of-range error. Format in-range finite values in the engine with the exact canonical algorithm: round to 12 significant decimal digits using round-half-away-from-zero, render as a plain decimal string with dot decimal separator, no grouping, no exponent notation, leading `0` below 1, and no trailing fractional zeros (for example `0.1+0.2 → "0.3"`, `1/3 → "0.333333333333"`, `sqrt(2) → "1.41421356237"`, `2pi → "6.28318530718"`, `1e12 → "1000000000000"`); this string is `copyValue` (machine-friendly) and the basis for display. The engine has no locale contract; the `calculator` spec requires canonical plain engine output only. Locale-aware grouping/decimal separators are a shell presentation requirement in `launcher-panel` (Foundation number formatting over the canonical `copyValue`), and Enter always copies the canonical string. Percentage and trig semantics follow the spec (additive percent uses the left operand; trig evaluates in radians; `°`/`grados`/`degrees` marks degrees, `rad(x)` converts degrees to radians, `deg(x)` converts radians to degrees; no separate tolerance applies beyond the 12-significant-digit canonical rounding).
- **Why:** `f64` + controlled formatting covers scientific calculator needs without a big-decimal dependency; keeping formatting in the shell avoids locale tables in Blood and avoids protocol changes.
- **Alternative rejected:** adding a `locale` RPC parameter — extra protocol surface for a presentation-only concern.

### D5 — Integration through the existing `query` item list
The query orchestrator attempts calculator recognition first. Calculator items keep the common list envelope (`id`, `kind`, `title`, `subtitle`, `path`, `score`, `actions`, `defaultAction`) so existing Swift decoding works: `path` is `""` and `score` is `0` for calculator items. For a complete valid expression/phrase it prepends a `kind:"calculator"` item (`id:"calc:<normalized-expression>"`, `status:"ok"`, `title` canonical plain result string identical to `copyValue`, `subtitle` canonical normalized expression, `copyValue`, `actions:["copy"]`, `defaultAction:"copy"`) and caps app items so total `items` still honors `limit` (app ranking unchanged); the shell renders locale-aware display formatting over `copyValue`. For a complete-looking calculation that fails (syntax like `2+*3`, domain/div-by-zero/overflow), it prepends a calculator error item (`id:"calc:error:<normalized-input>"`, `status:"error"`, readable title/subtitle, `path:""`, `score:0`, no `copyValue`, `actions:[]`, `defaultAction:""`); app results still follow. Incomplete input while typing (`2+`) yields no calculator item. RPC serialization emits `status`/`copyValue` only for calculator items, so app item fixtures remain identical (app items omit those fields).
- **Why:** keeps one round-trip per keystroke and the existing p95 ≤16 ms budget; non-math queries remain unchanged.
- **Alternative rejected:** a new `calculator.evaluate` method — requires protocol approval, adds a second round-trip/fan-out per keystroke, and complicates ordering with app results.

### D6 — Shell owns clipboard and presentation
Keep the existing required `AppResult` fields (`kind`, `path`, `score`, etc.) unchanged and add only optional calculator fields (`status`, `copyValue`) decoded from the same `query` response; calculator items carry `path:""` and `score:0` plus `status` `"ok"`/`"error"` per the RPC contract. `PanelController` renders calculator rows with the existing row anatomy/theme tokens (result title, expression subtitle; error row with readable reason and no numeric title), and formats the display title with Foundation locale grouping/decimal separators over the canonical `copyValue`. On Enter: calculator `ok` row → write `copyValue` to `NSPasteboard` and keep the panel open; calculator `error` row → no-op; app rows → unchanged `action.run` open flow. Add accessibility labels for the calculator/error row.
- **Why:** macOS APIs stay in the Swift shell; no new UI surface or toast is introduced in this slice.
- **Alternative rejected:** engine-side clipboard or `action.run` for copy — engine has no clipboard access and copy is not an app action.

### D7 — No new dependencies, ports, tables, or protocol errors
The calculator is pure domain code; `query` keeps its existing methods and error codes. Calculator failures are result items, not JSON-RPC errors, so protocol error fixtures do not grow new codes.

## Risks / Trade-offs

- [Phrase ambiguity across languages] → explicit longest-match ordering, per-language tables, and a phrase test corpus; unsupported input falls back to app search.
- [Floating-point display/precision] → canonical formatting with precision cutoff and epsilon rounding, non-finite rejection, explicit tests for `0.1+0.2`, large values, division by zero, trig degrees.
- [Calculator recognition steals app queries] → only complete parseable expressions or recognized phrases produce an item; partial/ordinary text yields no calculator item; app-search accuracy suite must not regress.
- [Limit/latency regression] → prepend-and-cap logic tested at `limit=1/20`; re-run accuracy suite and snapshot/app benchmarks at slice close.
- [Scope creep into units/live conversions or open-ended NL] → Deferred scope table below is normative for this slice; each item has a destination slice/feature.

## Deferred scope (normative destinations)

| Deferred capability | Destination | Notes |
|---|---|---|
| Open-ended semantic/contextual natural-language math (multi-clause word problems, free-form tips/taxes/discounts phrasing, unsupported languages) | **V4.x optional AI** — V4.1 Ask AI / V4.4 `ai.ask` (new roadmap row V4.6) | Optional provider only; with no provider configured, deterministic V1.2 calculator remains the fallback and app works fully |
| Unit conversion (offline static factors) | **Post-1.0 L-12 — V7.1 Unit conversion** | New roadmap row; FEATURES L-12 updated |
| Currency/live rates, dates, weather/stocks and other live conversions | **Post-1.0 L-12 — V7.2 Currency & live conversion** | New roadmap row; network only on explicit user action per RNF-09 |
| Network access for third-party converter extensions | **V3.4 Extension HTTP allowlist** | Existing Phase 3 slice/permission model |
| Calculator history/favorites | **V2.7 Favorites & search history** if adopted | Existing slice, no new mechanism |

## Migration Plan

- Purely additive for clients: existing app items and queries without calculator input behave identically; no data migration.
- Rollback is removing the calculator item emission and shell handling; no schema or dependency rollback needed.
- Planning docs updated with this change: `docs/ROADMAP.md` (V1.2 in progress, V4.6 and V7.1/V7.2 destination rows), `docs/FEATURES.md` (L-11 status, L-12 destination notes, V4.6 note), `docs/DESIGN.md` and `docs/UI_DESIGN.md` as implementation proceeds.

## Open Questions

None that change scope, specs, or task breakdown. Exact phrase-table row count and additional phrase synonyms beyond the spec minimum can grow as data without changing contracts.
