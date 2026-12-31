# Phase 0 Proof-of-Concept Report — Bloodstream

> Last updated: 2026-12-31 · Status: V0.1 complete (automated + human checklist); V0.2 complete (automated + release measurements + human checklist); V0.3 complete via accepted H4 fallback (automated + engine/RPC human checklist; second real provider deferred)
> Method and raw-data rules: [DESIGN.md §10](../DESIGN.md#10-performance-and-measurement) and
> [ROADMAP.md](../ROADMAP.md). Raw JSONL stays in `.local/bench/` (ignored); committed
> aggregates live in [`bench/results/2026-12-30-v0-1-walking-skeleton.md`](../../bench/results/2026-12-30-v0-1-walking-skeleton.md)
> and [`bench/results/2026-12-31-v0-2-lua-host.md`](../../bench/results/2026-12-31-v0-2-lua-host.md).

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

## V0.2 Lua Host Proof

**Scope:** V0.1 spike extended in place with manifest-driven fixture extensions under
`.local/spikes/v0.2-lua-host/`, `pkg/lua` 0.0.26 VMs in the hexagonal engine
(`FileExtensionCatalog`, `LuaExtensionHost`, `SqliteExtensionStorage`), `bs.*` host API with
permission checks, deterministic step/depth/table/memory limits plus host-call wall-clock
deadline checks, bounded per-extension VM residency (LRU/TTL + `Vm.collect()`), per-extension
SQLite `ext_storage` isolation (additive schema version 2), extension command search results,
`extension.run` RPC (`-32010`..`-32013`, storage failures as `-32603`), and panel
rendering/effects/errors in the Swift shell. All slice code stays under `.local/spikes/`; no
product paths were changed.

### Evidence table

| Hypothesis / requirement | Criterion | V0.2 measurement / evidence (release build) | Verdict |
|---------------------------|-----------|---------------------------------------------|---------|
| **H3 — `pkg/lua` runtime** | 3+ fixture scripts; host functions; permissions; limits; typical script ≤ 5 ms p95; infinite loop cut; permission denial; `blood test` green | Warm `hello` (storage get/set + log + toast + list view) p50 `0.602 ms` / p95 `0.812 ms` / p99 `0.907 ms` / max `1.595 ms`; warm `patterns` p50 `0.030 ms` / p95 `0.038 ms`; infinite-loop cut p50 `0.746 ms` / max `1.589 ms` (N=20); permission/sandbox checks pass; **61 Blood tests passed / 0 failed**; `bench/results/2026-12-31-v0-2-lua-host.md` | Pass |
| **RNF-07 — Lua command latency** | Warm typical command p95 ≤ 5 ms; bounded by limits | Both typical fixtures far below budget (p95 `0.812 ms` and `0.038 ms`); cold first run measured separately (`p50 5.582 ms`, `p95 6.073 ms`; one launch outlier `56.679 ms`); deterministic limits cut infinite loop in max `1.589 ms` | Pass |
| **RNF-10 — Extension isolation** | No OS/file/network access without permission; failure never takes down engine | `os`/`io`/`require`/`loadstring` unavailable (`-32011`); denied storage/clipboard/toast return `-32010` with no side effects/effects; storage failure returns `-32603` with no effects even when `pcall`-caught; engine stays alive and answers `system.ping`/`query` during/after infinite loop, sandbox, and crash; 2,000-run mixed stress kept engine RSS bounded (final `15.94 MiB`) | Pass |
| **Q2 — coroutines / async / wall-clock timeout** | Determine `pkg/lua` async support and timeout model | `pkg/lua` 0.0.26 supports core Lua 5.1, closures, metatables (not `__gc`/`__mode`), `pcall`/`xpcall`, string patterns/`table`/`math`/`bit`; no coroutines/reentrant host suspend. Host functions are synchronous; async is modeled as a `loading` view plus a later host event (deferred past V0.2). No wall-clock preemption inside a single `Vm.run`; runaway code is bounded deterministically by steps/depth/tables/memory plus wall-clock deadline checks between host calls (`RUN_DEADLINE_MS=100`), raising uncatchable `EXT_LIMIT_EXCEEDED`. | Resolved |
| **Storage / persistence** | Per-extension isolation; survives kill -9/restart; `0700`/`0600` | `ext_storage(ext_id, key, value)` additive schema v2 migration test; isolation, restart, permission tests green; `demo_rpc_v0_2.sh` verified `hello` count 3 and `copy` count 2 after `kill -9` + restart; dir `0700`, DB `0600` | Pass |
| **V0.1 regression** | Earlier slice still works | Release rebuild + ad-hoc sign passed; `bench_v0_1.sh snapshot`: ping p95 `0.0356 ms`, burst `64/64`, idle RSS `15.27 MiB`/`0.000%` CPU; `bench_v0_1.sh app`: show p95 `7.55 ms`, text p95 `12.83 ms`, first frame `151.42 ms`; `verify_state.sh`: usage row survived kill/restart, `0700`/`0600`; Swift **11 tests passed / 0 failed** | Pass (automated + human; human confirmation and follow-up fixes recorded in the checklist section below) |

### Resolved Q2 (V0.2)

`pkg/lua` 0.0.26 is a pure-Blood Lua 5.1 VM with no coroutines, no `setfenv`/`getfenv`, no
userdata/weak tables/finalizers, and no `io`/`os`/`debug`/`package`/`dofile`/`loadfile`/`load`/
`loadstring`/`require`. Host calls are synchronous (no suspend/resume inside a host function), so
async work is modeled as a `loading` view plus a later host event (`ext.event`, deferred beyond
V0.2). There is no wall-clock preemption inside a single run: limits are deterministic
(`MAX_STEPS=200_000`, `MAX_DEPTH=80`, `MAX_TABLES=4_096`, `MAX_MEM_BYTES=8_388_608`) and a wall-clock
deadline (`RUN_DEADLINE_MS=100`) is checked at host-call boundaries with an injectable clock,
raising uncatchable `lua.Error { kind: .Limit }`. The supported subset, host API, permissions, and
the V0.2 limitation that fixture manifests are treated as granted are documented in
`.local/spikes/v0.2-lua-host/README.md`.

### Human demo checklist results

The automated checks and engine-level scripted demo passed (`demo_rpc_v0_2.sh`, `smoke_rpc.sh`,
`verify_state.sh`, `demo_v0_2.sh --no-open`; Blood `61` tests passed / `0` failed; Swift `11` tests
passed / `0` failed). The interactive panel/VoiceOver checklist from
`.local/spikes/v0.2-lua-host/README.md` was executed by the user on the reference machine and
passed; two observations were reported and fixed afterward (see notes):

| Checklist item | Result | Notes |
|----------------|--------|-------|
| Install and build (`demo_v0_2.sh --no-open`) | Pass (human + automated) | Release engine + Swift shell built, app assembled/ad-hoc signed, six fixtures installed under `BLOODSTREAM_DATA_DIR/extensions` with `0700` dirs; fixed macOS Bash 3.2 empty-array `set -u` failure in `demo_v0_2.sh`. |
| Search/run `hello` (toast + list view) | Pass (human + automated) | Human verified search/run, toast and list row. |
| `copy` clipboard effect | Pass (human + automated) | Human verified clipboard effect; engine returns ordered `clipboard.write` effect. |
| Storage count persistence across restart | Pass (human + automated) | Human verified persistence across restart; `demo_rpc_v0_2.sh` also verified count 1→2, `kill -9`, restart → 3. |
| Storage isolation between `hello`/`copy` | Pass (human + automated) | Human verified independent counts; SQLite isolation tests + RPC demo (`hello` count 3 vs `copy` count 2). |
| `denied` permission error | Pass (human + automated) | Human verified readable inline permission error; `denied/denied` → `-32010 EXT_PERMISSION_DENIED`. |
| `sandbox` script error | Pass (human + automated) | Human verified readable inline script error; `denied/sandbox` → `-32011 EXT_SCRIPT_ERROR`. |
| `infinite` cut + panel still works | Pass (human + automated) | Human verified quick limit error and panel still queries; cut max `1.589 ms`; concurrent ping/query answered. |
| `patterns` text view | Pass (human + automated) | Human verified text view; RPC returns expected text. |
| `crash` script error | Pass (human + automated) | Human verified readable error and later commands still work; `crash` → `-32011`. |
| Keyboard/UI regression + V0.1 search/open | Pass (human + automated) with follow-up fixes | Human verified V0.1 search/open and panel behavior. Observations fixed after the run: (1) app fuzzy ranking precision — added an absolute score floor (`60` for queries of 3+ chars) so sparse subsequence noise like `cam` → `Navicat Premium Lite` is suppressed while `term`/`cal` rankings remain; (2) pressing `Tab` to move focus to results then `Enter` did nothing — added `ResultsTableView` handling Return/keypad Enter to activate the selected row. |
| VoiceOver announces extension content | Pass (human) | Human verified VoiceOver with extension command row, toast/view, and inline error accessibility labels/roles. |

### Notes from the human run

- `cam` previously returned `Navicat Premium Lite` (a sparse subsequence match scoring 53). The
  ranker now applies an absolute floor of 60 for queries of 3+ characters on top of the existing
  85%-of-best cutoff; `cam` returns no results, while `term`/`cal` rank unchanged. This is a
  V0.1-spike precision bugfix recorded here and covered by `fuzzy_ranker_tests.blood`.
- After `Tab` moved first responder from the search field to the results table, arrows worked but
  `Enter` did not invoke the selected row. `ResultsTableView` now routes Return and keypad Enter to
  `activateSelected()` so both app and extension rows activate from the table as well as the
  search field.

## V0.3 AI Bridge Proof (complete via accepted H4 fallback)

**Scope:** engine-side AI bridge in the extended V0.1 spike
(`.local/spikes/v0.1-walking-skeleton/engine/`) with local-only assets under
`.local/spikes/v0.3-ai-bridge/`: optional read-only `ai.json`/`BLOODSTREAM_AI_CONFIG` config,
discovery/selection, zero/one/many providers, model listing/selection, OpenCode ACP adapter
(tested with OpenCode v2.6.7), generic command-template adapter, `ai.providers.list`/`ai.ask`/
`ai.cancel` RPC, streaming `ai.delta`/`ai.done`/`ai.error`, error codes `-32020`/`-32021`/
`-32022`, concurrency, cancellation, timeout process-group kill, EOF/shutdown cancellation, and
privacy/non-persistence. No Swift shell, `apps/`, or `engine/` product-path changes; no AI
history/DB schema.

### Evidence table

| Hypothesis / requirement | Criterion | V0.3 engine-bridge evidence (release build) | Verdict |
|---------------------------|-----------|---------------------------------------------|---------|
| **H4 — user-provided AI providers** | ≥ 2 provider adapters working with streaming, model selection, cancellation, timeout; clean no-provider state; 0 credentials stored by Bloodstream | OpenCode ACP adapter live-verified against installed OpenCode v2.6.7 (list 45 models, model selection applied, streaming done, cancel `done:cancelled`, timeout `AI_TIMEOUT`, model rejection `AI_PROVIDER_FAILED`); command-template adapter fixture-verified (stream/placeholders/model rejection/non-zero/invalid UTF-8/timeout/cancel/blocked-write/process-group cleanup); no-provider state returns empty list + `AI_NOT_CONFIGURED`; zero credentials read/stored | **Accepted fallback (2026-12-31)** (explicit decision: OpenCode ACP live-verified v2.6.7 + generic command-template adapter fixture-verified; second real provider deferred to Phase 4; supersedes the earlier "Generic command-template adapter only" fallback for Phase 0 closure; product AI UX/settings/history/context/MCP/`ai.ask` deferred to Phase 4) |
| **RPC + protocol behavior** | `ai.providers.list`/`ai.ask`/`ai.cancel`, ordered deltas, single terminal, validation/error codes, concurrency, stdout purity, shutdown | Blood `125` tests passed / `0` failed (`blood check` clean; three consecutive full-suite runs after stabilizing PID-file fixture/assertion races); `verify_v0_3.sh` and engine/RPC human demo checklist `demo_v0_3.sh` (7/7 checks) passed list/ask/stream/model-select/model-rejection/error/timeout/cancel/concurrency/blocked-write cancel+timeout+EOF/EOF during slow enumeration/PID-and-grandchild cleanup/V0.1–V0.2 regression; `smoke_rpc.sh` and `demo_rpc_v0_2.sh` passed; `system.hello` reports `engineVersion: "0.3.0-spike"`, protocol `1`, Blood `0.0.26`; stdout JSON-RPC only, providers stderr discarded | Pass (engine scope) |
| **Privacy / zero-provider state** | No credentials stored/logged; prompts/responses/secrets not logged/persisted; app fully usable without provider | Fixture tests assert prompt/response/stderr secret absent from engine stderr/stdout/data dir and no AI DB/history files; zero-provider session keeps hello/ping/query/action/extension behavior working; child environment inherited untouched (no credential parsing); live check records only status/count/outcomes (no prompt/response text) | Pass (engine scope) |

### V0.3 human demo checklist results

Executed on the reference machine (2026-12-31) via the one-command engine/RPC demo
`.local/spikes/v0.3-ai-bridge/scripts/demo_v0_3.sh` (no Swift panel UI in V0.3; see the
H4 fallback):

| Checklist item | Result | Notes |
|----------------|--------|-------|
| Zero-provider state + non-AI RPC | Pass (automated + observed) | `ai.providers.list` returned `providers:[]`; `ai.ask` returned `-32020 AI_NOT_CONFIGURED`; `system.hello`/`ping`/`query`/`extension.run` stayed healthy. |
| Configured command-template provider listing | Pass (automated + observed) | Provider listed available with its configured models. |
| Visible streaming + model selection | Pass (automated + observed) | Terminal printed `[stream] model=fast;visible-1`, `visible-2`, `visible-3` in order; model selection applied before streaming. |
| Cancellation of in-flight stream | Pass (automated + observed) | `ai.cancel` returned `{ok:true}`, terminal `ai.done {cancelled:true}` emitted; repeat cancel returned `{ok:false}`. |
| Model rejection | Pass (automated + observed) | Unsupported model ended with one terminal `ai.error` `AI_PROVIDER_FAILED`. |
| Provider timeout | Pass (automated + observed) | Slow provider ended with `AI_TIMEOUT` after its 1.20s budget and its process group was killed. |
| Live OpenCode provider | Pass (automated + observed summary) | OpenCode v2.6.7: list ok (45 models), model selection applied, ask done, cancel `done:cancelled`, timeout `AI_TIMEOUT`, model rejection `AI_PROVIDER_FAILED`; summary only, no prompt/response content recorded. |

### Limitations (V0.3 via H4 fallback)

- H4 was accepted via the explicit fallback decision recorded in the ROADMAP H4 row and ADR-0003
  Validation: OpenCode v2.6.7 is the only real provider live-verified; the command-template
  adapter is fixture-verified only; no second real provider was available (Antigravity/Claude/
  other deferred to Phase 4).
- V0.3 human checklist is an engine/RPC demo (`demo_v0_3.sh`); there is no Swift shell/panel UI,
  settings management screen, history/context attachment, MCP, or `ai.ask` Lua host function in
  this slice (deferred to Phase 4).
- Availability checks only executable presence, not authentication or network/provider health;
  model enumeration spawns a short ACP process (10 s cap); abrupt `SIGKILL`/power loss cannot run
  process-group cleanup (graceful EOF/cancel/timeout/failure paths are verified with PID files).
- Live OpenCode outcomes are network/model-dependent and informational only; no raw
  prompt/response content was recorded. Raw local logs/artifacts remain under `.local/` only.

### Phase 0 gate status

- **V0.1 Walking skeleton** — complete (human checklist passed; H1/H5 Pass, H2 fallback accepted; ADR-0006 accepted).
- **V0.2 Lua host proof** — complete (automated + human checklist; H3 Pass).
- **V0.3 AI bridge proof** — complete via accepted H4 fallback decision (OpenCode live +
  command-template fixture; engine/RPC human checklist 7/7 passed; second real provider deferred).
- **Phase 0 exit gate** — complete (2026-12-31). No blocking Phase 0 items remain. Follow-ups deferred
  beyond Phase 0: second real provider and product AI UX/settings/history/context/MCP/`ai.ask` Lua
  host function in Phase 4; promote spike code into product `engine/` and `apps/macos/` in Phase 1;
  keep Phase 0 evidence local-only under `.local/spikes/`.
