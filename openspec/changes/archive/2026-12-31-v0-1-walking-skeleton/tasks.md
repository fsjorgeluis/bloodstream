## 1. Spike scaffold and toolchain

- [x] 1.1 Create `.local/spikes/v0.1-walking-skeleton/{engine,macos,scripts}` layout; create `engine/package.blood` pinned to Blood `0.0.26` with deps `fuzzy` and `bsqlite`; verify `blood check` and `blood test` run on a minimal package.
- [x] 1.2 Create the SwiftPM package in `macos/` with an executable target `Bloodstream` and XCTest target `BloodstreamTests`; verify `swift build` and `swift test` work from `.local/spikes/v0.1-walking-skeleton/macos/`.
- [x] 1.3 Ensure generated spike build artifacts (`dist/`, `.build/`, raw bench output in `.local/`) are ignored and do not mix with product paths.

## 2. Blood engine core and adapters

- [x] 2.1 Implement `domain.blood` types (`AppEntry`, `QueryResult`, `UsageRecord`) and pure query policy (trim, empty query → empty, sort score desc → title asc → path asc, default/cap 20, smaller limit honored) with colocated tests.
- [x] 2.2 Implement `adapters/app_index.blood`: scan `/Applications`, `/System/Applications`, `~/Applications` recursively, skip hidden dirs and symlinks, do not descend into `.app`, dedupe canonical paths, ignore missing roots, derive id/title/subtitle/path/kind/actions/defaultAction; tests with temporary fixture roots and a missing root.
- [x] 2.3 Implement `adapters/fuzzy_ranker.blood` over `pkg/fuzzy`: case-insensitive Unicode-safe title matching, deterministic ranking, accent/emoji query safety; tests for match/no-match/case/limit/determinism.
- [x] 2.4 Implement `adapters/sqlite_store.blood` over `bsqlite`: data dir default and `BLOODSTREAM_DATA_DIR` override, create dir `0700` and DB `0600`, `meta` schema version 1, `usage` upsert incrementing `count` and updating `last_used`, serialized writes; tests on temporary DB for insert/update/permissions and no dead read APIs.
- [x] 2.5 Implement `usecases.blood`: `queryApps` and `runAction`; `action.run` accepts only `"open"`, checks path still exists, returns `-32001` when missing and `-32602` for unknown action, records usage only on success; port fakes in tests verify usage does not alter query ordering.
- [x] 2.6 Implement `adapters/rpc.blood` + `app.blood`: NDJSON line framing, JSON-RPC 2.0 parse/validate, `system.hello` (protocol 1, engine/blood versions), `system.ping`, `query`, `action.run`, standard error codes, logs only to stderr; golden-fixture tests and a test that stdout contains only valid JSON-RPC lines even when logs are emitted.
- [x] 2.7 Implement concurrent request dispatch: reader dispatches tasks, serialized single writer for stdout, serialized SQLite writes; deterministic out-of-order test with a fake slow ranker (query id 1 delayed, ping id 2 answered first) plus concurrent burst test; verify no interleaved lines.
- [x] 2.8 Build the release engine binary and run its end-to-end RPC smoke script against the real app catalog; confirm `blood test` green and `system.hello`/`query` work over stdin/stdout.

## 3. Swift shell and panel

- [x] 3.1 Implement `EngineClient` and DTOs: launch engine binary next to the app executable, NDJSON line buffer, concurrent pending map keyed by id, out-of-order response resolution, stderr forwarding, pending-request failure on exit, `system.hello` handshake with protocol check, bounded-backoff restart and `ready` event; XCTest with a fake engine script covers out-of-order responses, protocol mismatch, kill/restart, and stderr separation.
- [x] 3.2 Implement app lifecycle: AppKit `LSUIElement` app, `NSStatusItem` menu with Show Panel and Quit, composition root wiring `EngineClient` + panel, clean engine termination on Quit.
- [x] 3.3 Implement fixed global `⌥Space` hotkey (Carbon `RegisterEventHotKey`) toggling the panel from any app/Space/display, with a timestamp hook for benchmark mode.
- [x] 3.4 Implement non-activating `NSPanel`: pointer-display selection, centered-near-top placement, collection behavior for all Spaces/full-screen and level above the menu bar, hide on Esc/hotkey/resign-key/outside click, restore focus to the previously active app, reissue current query on engine ready; verify manually in basic app, full-screen app, another Space, and second monitor.
- [x] 3.5 Implement input and results UI: `NSTextField` with IME/accents/emoji/paste, query generation token discarding stale responses, list of up to 20 rows with cached `NSWorkspace` icons/title/subtitle, arrow-key selection, blank empty query vs explicit "No results" for non-empty no-match, Enter → `action.run` → hide panel → `NSWorkspace.open` (activates existing instance) with error alert on failure, accessible labels for VoiceOver.
- [x] 3.6 Add Swift tests for DTO decoding/query generation and verify `swift test` is green; confirm no unused view models or dead shell modules exist.

## 4. Build, run, and human demo tooling

- [x] 4.1 Implement `scripts/build_run.sh`: build release engine and Swift executable, assemble `.local/spikes/v0.1-walking-skeleton/dist/Bloodstream.app` with `Info.plist` (`LSUIElement=true`), place the engine binary next to the app executable, ad-hoc sign with `codesign --force --deep -s -`, and open the app; test from a clean tree.
- [x] 4.2 Implement `scripts/verify_state.sh`: drive the engine with a temporary data dir to perform a valid open action, kill and restart the engine, assert the `usage` row survived, and check directory `0700`/file `0600` permissions; also support inspecting the default app data dir after the human demo.
- [x] 4.3 Write the spike README with the human demo checklist covering build/run, `⌥Space` toggle, Esc/click-outside hide, focus return, accents/emoji/paste, empty query blank vs "No results", arrow/Enter opening and activating apps, full-screen/Space/second monitor, VoiceOver smoke, engine `kill -9` restart, persistence verification, and Quit.
- [x] 4.4 Execute the human demo checklist on the reference machine, including VoiceOver and the second monitor, and record pass/fail notes for each item.

## 5. Benchmarks and soak

- [x] 5.1 Implement `bench/v0_1_rpc_bench.swift` + `scripts/bench_v0_1.sh`: spawn the release engine, measure `system.hello` cold-start ready time, `system.ping` p50/p95/p99 over N=100, concurrent burst correlation, idle RSS/CPU, with raw JSONL in `.local/bench/`; verify it compiles and runs.
- [x] 5.2 Add an app benchmark mode (hidden launch flag/env) that exercises the real panel show path and text-change→results-applied path N=100 times, writes panel timing JSONL to `.local/bench/`, and does not affect normal launches; document that OS hotkey delivery is excluded from the automated number.
- [x] 5.3 Run the 1-hour soak (engine RPC continuous queries plus app benchmark-mode shell/engine queries) and record 0 crashes, 0 protocol errors, and no RPC stalls; save raw output in `.local/`.
- [x] 5.4 Collect release-build measurements on the reference machine and write `bench/results/YYYY-MM-DD-v0-1-walking-skeleton.md` with machine, macOS, Blood version, build mode, method/limitations, and aggregates; verify thresholds (RPC ≤ 2 ms p95, hotkey→visible ≤ 50 ms p95, keypress→results ≤ 16 ms p95, engine ready ≤ 150 ms, first frame ≤ 500 ms, idle RSS ≤ 80 MB, idle CPU < 1%).

## 6. Evidence, decisions, and closure

- [x] 6.1 Write the V0.1 section of `docs/spikes/poc-report.md`: H1/H5/ADR-0006 evidence table (measurement vs criterion vs verdict), machine/versions, method limitations, H2 portable-engine fallback adopted, and V0.2/V0.3 still pending.
- [x] 6.2 Update `docs/adr/0006-panel-ui.md` to Accepted with option A (Swift/AppKit) and record V0.1 evidence; update the ADR index status/date row.
- [x] 6.3 Mark `V0.1` done in `docs/ROADMAP.md` (and phase `[~]` if V0.2/V0.3 remain) only after the human checklist and measurements pass; update any affected FEATURES statuses and record a brief closing note in the roadmap.
- [x] 6.4 Review the spike for dead code/duplication (unused ports/helpers, unused bench hooks, speculative files), confirm all spike code stays under `.local/spikes/v0.1-walking-skeleton/` except reusable bench/results/docs, and run `blood test`, `swift test`, build script, and verify script one final time from a clean checkout state.
