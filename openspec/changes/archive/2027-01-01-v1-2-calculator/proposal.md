## Why

V1.2 adds the Calculator (L-11) to the Phase 1 launcher so a person can type an arithmetic or scientific expression — or a common math phrase in Spanish or English — and see the result in the panel, then copy it with Enter. The engine already owns pure policy and the `query` path; a calculator there is fast, deterministic, offline, and testable without adding network or AI dependencies.

## What Changes

- Add a pure Blood calculator in the engine core: canonical expression parser/evaluator with `+ - * / ^`, unary minus, precedence, parentheses, implicit multiplication, scientific notation, percentages, constants (`pi`, `e`), scientific functions (roots, abs/round/floor/ceil, min/max/mod, trig/inverse/hyperbolic, ln/log/exp, factorial/combinations if kept unambiguous), controlled result formatting, and clean errors (syntax, domain, division by zero, overflow). No `eval`, no new dependencies.
- Add a deterministic natural-language math front-end (ES/EN phrase tables with longest-match normalization, including spelled-out numbers, word operators, `mitad/doble/triple`, powers/squares/cubes, roots, and percentage phrases) that lowers to the same canonical expression; the evaluator has one semantic path.
- Extend the `query` result list: when the text is a calculator expression or supported math phrase, a calculator result item appears first with `kind` `"calculator"` and `defaultAction` `"copy"`; app results remain below. Non-math queries keep the existing app search behavior unchanged.
- Shell: render the calculator result and a clean error state for complete-looking invalid calculations (incomplete input while typing produces no calculator item), and on Enter copy the result value to the clipboard via macOS APIs. The engine never owns the clipboard.
- Define the boundary explicitly instead of deferring silently:
  - Open-ended semantic/contextual natural-language math (multi-clause word problems, free-form tips/taxes/discounts phrasing, unsupported languages) is assigned to **V4.x optional AI** (V4.1 Ask AI / V4.4 `ai.ask`); with no provider configured the deterministic V1.2 calculator remains the fallback.
  - Unit conversion, currency/live rates, dates, and other conversions are assigned to **post-1.0 L-12**: `V7.1 Unit conversion (offline)` and `V7.2 Currency & live conversion (opt-in network)` (RNF-09); extension network access belongs to V3.4.
  - Add the V7.1/V7.2 rows and the V4.x assignment to `docs/ROADMAP.md` and `docs/FEATURES.md` as part of this slice's planning updates.

## Capabilities

### New Capabilities
- `calculator`: pure expression evaluation, deterministic ES/EN math-phrase normalization, result formatting, and calculator error results.

### Modified Capabilities
- `app-search`: `query` returns a leading calculator result item alongside app results for calculator-like input, preserving existing app ranking for non-calculator queries.
- `engine-rpc`: `query` item contract gains the calculator item shape and `copy` default action; stdout/JSON-RPC rules unchanged, no new RPC method required.
- `launcher-panel`: calculator result/error rendering and Enter-to-copy behavior in the panel, keeping existing navigation, selection, and app-launch behavior unchanged.

## Impact

- Engine: `engine/core/domain` (calculator parser/evaluator, phrases, formatting), `engine/core/usecases` (query orchestration), `engine/adapters/inbound/rpc` (item JSON shape and contract fixtures), colocated Blood tests.
- Shell: `apps/macos/Sources/EngineClient` (result DTO fields/kind), `apps/macos/Sources/Panel` (calculator row, error presentation, Enter → `NSPasteboard`), Swift tests.
- Docs/planning: `docs/ROADMAP.md` (V1.2 status/notes, V7.1/V7.2 rows), `docs/FEATURES.md` (L-11 status, L-12 destination slices, V4.x NL boundary), `docs/DESIGN.md` (calculator policy and query item contract), `docs/UI_DESIGN.md` (calculator result/error copy and row anatomy), `bench/results/` trend rerun (accuracy suite unchanged for app queries + calculator case suite).
- No new dependencies, schema/migrations, protocol methods, or error-code changes; no network or AI in this slice.
