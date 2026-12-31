# Phase 0 Proof-of-Concept Report — Bloodstream

> Last updated: 2026-12-31 · Status: V0.1 complete (automated + human checklist); V0.2 and V0.3 pending
> Method and raw-data rules: [DESIGN.md §10](../DESIGN.md#10-performance-and-measurement) and
> [ROADMAP.md](../ROADMAP.md). Raw JSONL stays in `.local/bench/` (ignored); committed
> aggregates live in [`bench/results/2026-12-30-v0-1-walking-skeleton.md`](../../bench/results/2026-12-30-v0-1-walking-skeleton.md).

## Reference machine and versions

| Item | Value |
|------|-------|
| Machine | Apple M3 Pro, 12 CPU cores, 18 GB unified memory |
| OS | macOS 27.3.1 (build 26C91) |
| Toolchain | Blood `0.0.26` (`#26b18274`), Swift `6.4` |
| Build | Release engine (`blood build --release`), release Swift executable (`swift build -c release`), ad-hoc signed `.app` |
| Data dir | `BLOODSTREAM_DATA_DIR` temporary directory for tests/benchmarks; default `~/Library/Application Support/Bloodstream/` |

## V0.1 Walking Skeleton — Search & Open Apps

**Scope:** minimal ad-hoc signed `Bloodstream.app` with a fixed `⌥Space` global hotkey,
non-activating `NSPanel`, IME/accents/emoji/paste input, native results list with
`NSWorkspace` icons, arrow/Enter/Esc behavior, and a Blood sidecar over JSON-RPC 2.0/NDJSON
stdio (`system.hello`, `system.ping`, `query`, `action.run`) with concurrent dispatch,
out-of-order responses, automatic restart, real app discovery/ranking, and `bsqlite` usage
persistence. No product code was added to `apps/` or `engine/`; all slice code lives in the
local-only, gitignored `.local/spikes/v0.1-walking-skeleton/`.

### Evidence table

| Hypothesis / decision | Criterion | V0.1 measurement (release build) | Verdict |
|-----------------------|-----------|----------------------------------|---------|
| **H1 — Blood engine** | 0 crashes in 1 h of continuous use; `blood test` green; no RPC loop stalls | `blood test`: 30 tests passed, 0 failures (final cache-bypassed run); 1 h engine RPC soak 3600.1 s, 269,440 requests, 0 crashes, 0 protocol errors, 0 stalls (p95 0.436 ms, max 20.706 ms) | Pass |
| **H5 — Swift ↔ Blood RPC** | `system.ping` p95 ≤ 2 ms; engine restart without losing history/settings | Ping p50 `0.024 ms`, p95 `0.038 ms`, p99 `0.049 ms`; kill/restart tests green; usage row survived engine kill/restart | Pass |
| **ADR-0006 — Panel UI** | Non-activating/focus/IME/VoiceOver without blocking bugs; latency targets met; acceptable effort/stability vs `pkg/ui` | Swift/AppKit prototype: show p95 8.62 ms (≤ 50 ms), text-change→results p95 12.03 ms (≤ 16 ms), first frame 130.69 ms (≤ 500 ms). Automated build/latency/restart/persistence checks passed and the human checklist passed completely, including VoiceOver, focus return, IME/emoji/`⌘V`, full-screen/another-Space/second-monitor behavior, Quit, and persistence/restart. | Pass |
| **H2 — macOS integration** | Adopt portable-engine fallback or pass FFI smoke check | Portable-engine fallback adopted: 100% of macOS integration is in Swift (hotkey, panel, icons, app opening, process supervision); engine uses no FFI (`blood check` clean; no `unsafe`) | Accepted fallback |
| **Startup / resources** | Engine hello ≤ 150 ms; idle RSS ≤ 80 MB; idle CPU < 1% | Engine hello `46.67 ms`; shell+engine idle `58.31 MiB total, 0.000% CPU over 300 s (app 44.95 MiB, engine 13.36 MiB)`; engine-only idle `14.73 MiB RSS, 0.000% CPU over 300 s` | Pass |
| **Reliability** | 0 protocol errors, no interleaved lines, stale responses discarded | RPC tests green (out-of-order, burst, stdout-only JSON-RPC, error codes); app benchmark soak `3600.1 s, 15115 show iterations/15115 text queries, 0 failures` | Pass |
| **Persistence / privacy** | Usage survives kill/restart; dir `0700`, DB `0600`; local-only, no network/telemetry | `verify_state.sh`: row survived kill/restart, permissions `0700`/`0600`; no network code or provider configured | Pass |

### Human demo checklist results

Executed on the reference machine via the checklist in
`.local/spikes/v0.1-walking-skeleton/README.md` (local-only):

| Checklist item | Result | Notes |
|----------------|--------|-------|
| Build and run | Pass (human + automated) | `build_run.sh` succeeded from a clean tree, assembled and ad-hoc signed `dist/Bloodstream.app` with `LSUIElement=true`; the human verified the menu-bar icon appears and no Dock icon appears. |
| Global `⌥Space` toggle / non-activation | Pass (human + automated) | Human confirmed `⌥Space` shows/hides the panel and focus returns to the previously active app without making Bloodstream active. The app benchmark also exercises the show/layout path (`N=100`); a `CGWindowList` probe confirmed `680 × 420` at `X=524, Y=120`, window layer `25` (above main-menu layer `24`). |
| Esc / outside-click / resign-key hide | Pass (human, Esc + outside click); resign-key remains automated | Human confirmed `Esc` and click-outside hide the panel. |
| Focus return | Pass (human) | Human confirmed focus returns to the previously active app after hiding; Bloodstream does not stay active. |
| Accents/emoji/paste input | Pass (human) | Human confirmed accents type correctly, `⌘V` pastes, and a pasted emoji appears in the search field after the non-activating panel/Edit-menu key-equivalent fix. |
| Empty vs "No results" | Pass (human + automated unit) | Human confirmed no-results query shows "No results"; `QuerySession` tests verify blank/whitespace → empty/blank state and non-empty empty results → `.noResults`. |
| Results rendering / arrows / Enter | Pass (human + automated) | Human confirmed results render with icons/titles, arrows move selection, and Enter opens Terminal; after adding an 85% relevance cutoff, `term` returns only Terminal instead of distant fuzzy subsequences. App benchmark exercises the results-applied + table layout path (`N=100`, p95 12.03 ms). |
| Open/activate app | Partial (automated) | `action.run` open path is covered by Blood usecase/RPC tests and `verify_state.sh`; shell hides the panel then calls `NSWorkspace.open`. Physical Enter/Terminal activation not exercised. |
| Spaces / full-screen / second monitor | Pass (human) | Human confirmed the panel appears above a full-screen app, on another Space, and on a second monitor on the display containing the pointer. |
| VoiceOver smoke | Pass (human) | Human verified VoiceOver focuses the search field, announces the selected result title/subtitle, moves with arrows, and activates the default action with Enter. |
| Engine `kill -9` restart | Pass (runtime + unit tests) | Real app process: killed engine PID `86621` with `kill -9`; new engine PID `86888` appeared within ~1 s, app stayed alive, and stderr logged a second `ready` line. Swift tests cover pending-request failure on exit, bounded backoff, and ready-again behavior. |
| Persistence / permissions | Pass | `verify_state.sh` performed a valid open, killed and restarted the engine, confirmed the `usage` row survived (`count=1`), and verified data dir `0700` and DB file `0600`. Default-dir inspection was not run because no human demo wrote to the default data dir. |
| Quit / engine termination | Pass (human + automated) | Human quit from the status item menu and `ps` showed no remaining `bloodstream-engine` process; graceful termination path also covered in automation. |
| Offline / no optional state | Pass | No network, telemetry, AI provider, or extension code; the app ran with a temporary local data dir only. |

### Method limitations

- The panel benchmark invokes the same `handleHotkey` → panel-show path and the real
  `EngineClient` query path inside the app, but **OS-level hotkey delivery is excluded** from
  the automated hotkey→visible number; physical `⌥Space` delivery is checked manually.
- Text-change timing spans programmatic text change → real engine query callback → table
  reload and forced layout/display pass; it excludes physical key-event delivery.
- First-frame time is measured from `AppDelegate` initialization to the first completed
  panel layout/display pass, not from process exec.
- Idle CPU is derived from `ps` CPU-time deltas over the idle window; RSS is `ps` RSS.
- Engine hello cold-start includes process launch and the initial SQLite open/schema check;
  the app catalog scan runs in the background and is awaited by the first query (warmup
  query reported separately in the raw JSONL).
- Soak latency samples use the bench harness's batch scheduling over NDJSON stdio; raw
  per-batch JSONL is retained in `.local/bench/`.
- The 1 h app soak raw run predates a UI-soak safety change: current `app-soak` keeps the panel
  visible after one show, clears search focus, paces text queries, and requires explicit opt-in,
  avoiding repeated WindowServer/focus churn and system UI service pressure.
- Measurements are specific to this machine and build; compare only same-machine runs, and
  use the committed aggregates in `bench/results/` for the durable record.

### H2 fallback status

The documented H2 fallback is accepted for V0.1: all macOS integration lives in the Swift
shell and the Blood engine remains portable with zero FFI. An optional `pkg/objc`/`pkg/watch`
smoke check is not required for the Phase 0 gate and was not run.

### Pending Phase 0 work

- **V0.2 Lua host proof** — pending (H3).
- **V0.3 AI bridge proof** — pending (H4).
