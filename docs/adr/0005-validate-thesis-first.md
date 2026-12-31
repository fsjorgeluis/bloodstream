# ADR-0005 — Validate the thesis before the MVP (spikes + gate)

- **Status:** Accepted (delivery refined by [ADR-0009](0009-vertical-slices.md))
- **Date:** 2026-12-30
- **Phase:** 0
- **Related:** [ROADMAP.md](../ROADMAP.md), [DESIGN.md §10](../DESIGN.md#10-performance-and-measurement)

## Context

The proposed architecture rests on young or unproven technologies in this context:

- **Blood** is pre-alpha (0.0.x), with no backward compatibility before 1.0; its libraries
  (`pkg/lua`, `pkg/objc`, `pkg/watch`, `pkg/fuzzy`, `bsqlite`) exist but vary in maturity.
- The promise of being "faster and lighter" than existing launchers is a hypothesis, not a fact:
  commercial launchers already ship native/Rust indexers and highly optimized UIs. What is likely to
  be gained is startup time, RAM, and app size — not magic everywhere.
- **pkg/lua** is marked *early* and its subset (coroutines, `pcall`, limits, cancellation) must be
  confirmed before designing the extension API on top of it.
- The AI layer depends on the real CLI/streaming contract of whichever provider tools the user has
  installed (OpenCode, Claude, Gemini, or a custom command).

Starting the MVP directly risks weeks of work on assumptions that may fall apart and force redesign.

## Decision

Before Phase 1, run a **Phase 0 thesis-validation** with five disposable spikes and an explicit gate:

1. **0.1** Minimal Swift shell (hotkey, non-activating panel, text input, pasteboard watcher).
2. **0.2** Blood ↔ macOS bridge (`pkg/objc`/FFI + `pkg/watch` + JSON-RPC sidecar + `bsqlite`).
3. **0.3** Lua host (`pkg/lua` with manifest, host functions, permissions, limits, latency).
4. **0.4** Search benchmark (`pkg/fuzzy`, app index) + local baseline of existing market launchers
   on the same machine (startup, RSS, CPU, latency, size; raw data in `.local/`).
5. **0.5** AI through user-provided providers (at least two adapters, streaming, model selection,
   cancellation, timeout; plus the "no provider configured" state).
6. **0.6** Report `docs/spikes/poc-report.md` + ADR-0006 decision + ADR status updates.

Rules:

- Spike code lives in `.local/spikes/` (or `spike/*` branches) and is **not** product code.
- Each hypothesis (H1–H5 in ROADMAP.md) has an approval criterion and a documented fallback.
- Numeric performance targets are set against the measured local baseline, not before.
- The exit gate is mandatory: without H1–H5 approved (or an accepted fallback), Phase 1 does not
  start.

## Alternatives considered

| Alternative | Why not |
|-------------|---------|
| Build the MVP first and optimize later | High risk of redesign if Blood/`pkg/lua`/provider tools do not behave as expected; the project runs on part-time effort. |
| Trust published benchmarks of Blood | Those benchmarks cover specific programs (bgrep, bfd, bjq…), not a launcher with IPC, UI, and extensions; measure our own workload. |
| Validate only by reading the repository/docs | Does not catch real integration issues (AppKit, Lua VM, provider event formats, latencies). |

## Consequences

- **Positive:** expensive assumptions are invalidated in about a week; a comparable local baseline
  is obtained; spikes leave a reusable benchmark harness and documented provider contracts; roadmap
  and estimates are adjusted with data.
- **Negative:** Phase 1 slips 5–8 days; some code is thrown away; measuring existing launchers as
  black boxes has methodological limits that must be documented.
- **Things to keep in mind:** the report must include machine, versions, and method; results are
  versioned in `bench/results/` with dates; raw baseline data stays in `.local/` and is not committed.

## Validation

The Phase 0 gate itself: report published, H1–H5 with a verdict, and ADR-0006 decided. If a
hypothesis fails, apply the fallback and record it in a new ADR or in the corresponding update.
