# V1.1 Search & Launch Apps (Product) — Release Measurements

- **Slice:** V1.1 Search & launch apps (product), Phase 1
- **Product version:** `2026.1231.0-beta.0` (bundle `CFBundleShortVersionString` `2026.1231.0`, `CFBundleVersion` `202612310`)
- **Date:** 2026-12-31
- **Machine:** Apple M3 Pro (`Mac15,7`), 12 CPU cores, 18 GB unified memory
- **OS:** macOS 27.3.1 (build 26C91), arm64
- **Toolchain:** Blood `0.0.26` (`#26b18274`, store vintage `#33f2e756`); Swift `6.4` (`swiftlang-6.4.0.34.1 clang-2100.3.34.1`)
- **Build mode:** release (`blood build bloodstream_engine.app.main --release`; `swift build -c release`; `scripts/build_run.sh --no-open`, ad-hoc signed `dist/Bloodstream.app` with `codesign --force --deep -s -`)
- **Raw data:** `.local/bench/rpc-snapshot-*.jsonl`, `.local/bench/panel-*.jsonl`, `.local/bench/idle-app-*.jsonl`, `.local/bench/rpc-soak-*.jsonl` (not committed)

## Method

- **Engine RPC snapshot** (`scripts/bench_v1_1.sh snapshot`, harness `bench/v0_1_rpc_bench.swift`):
  spawns the product release engine (`.build/product/engine/bloodstream-engine`) with a temporary
  `BLOODSTREAM_DATA_DIR`, sends `system.hello`, waits for a warmup query so the catalog scan is
  complete, measures cold `system.hello`, `N=100` sequential `system.ping` round-trips, one
  concurrent burst of 64 mixed `system.ping`/`query` requests correlated by `id`, and engine idle
  RSS/CPU over the configured idle window. Percentiles are nearest-rank over raw samples.
- **Panel benchmark** (`BENCH_RUNS=100 scripts/bench_v1_1.sh app`): launches the release
  `dist/Bloodstream.app` with the hidden `BLOODSTREAM_BENCH_MODE=panel` environment hook and
  `N=100` iterations. Each iteration exercises the product `handleHotkey` → panel-show path
  (force layout/display), records hotkey-handler-entry → visible/first layout time, then exercises
  the real text-change → `EngineClient.query` → results-applied + layout path. First frame is
  measured from `AppDelegate` initialization to the first completed show/layout pass.
- **Idle shell + engine** (`APP_IDLE_WAIT=300 scripts/bench_v1_1.sh idle-app`): launches the
  release app normally with a temporary data dir, waits 2 s for handshake, samples `ps` RSS/CPU
  time for app and engine child, idles for 300 s, samples again, and reports total RSS and average
  CPU%.
- **Soak** (`SOAK_SECONDS=600 scripts/bench_v1_1.sh soak`): runs the release engine with
  continuous mixed `system.ping`/`query` batches and records crashes, protocol errors,
  stall/timeouts, and latency percentiles. The script supports the default one-hour soak
  (`SOAK_SECONDS=3600`); this interactive measurement session used a 600 s run (see Limitations).
- **Persistence/permissions** (`scripts/verify_state.sh`): drives the release engine with a
  temporary data dir, performs a valid `action.run` open, kills the engine with `kill -9`,
  restarts it, verifies a query, the SQLite `usage` row, product schema (`meta`/`usage`,
  `schema_version` `1`), and `0700`/`0600` permissions.
- **Contract/integration** (`scripts/engine_contract_test.sh`): launches the release engine over
  stdio, checks every stdout line is valid JSON-RPC while diagnostics stay on stderr, verifies
  concurrent id correlation without stalls, and that the engine stays alive after errors.
- **App size** (`du -sk dist/Bloodstream.app`): release bundle disk size on the build machine.
- **Tests:** `(cd engine && blood check && blood test)` and
  `(cd apps/macos && swift build -c release && swift test)` on the product trees.

## Results

| Metric / target | Measured | Verdict |
|-----------------|----------|---------|
| Engine ready for `system.hello` ≤ 150 ms | `36.75 ms` | Pass |
| `system.ping` p95 ≤ 2 ms (p50/p95/p99) | `p50 0.023 ms / p95 0.036 ms / p99 0.051 ms (N=100)` | Pass |
| Concurrent burst correlation | `64/64 received, 64 matched, 0 errors, 0.963 ms duration` | Pass |
| Hotkey handler → visible ≤ 50 ms p95 | `p50 4.05 ms / p95 7.76 ms / p99 8.48 ms (N=100)` | Pass |
| Keypress (text change) → results applied ≤ 16 ms p95 | `p50 8.35 ms / p95 13.49 ms / p99 59.70 ms (N=100)` | Pass |
| First frame ≤ 500 ms | `131.97 ms` | Pass |
| Idle engine RSS/CPU | `13.34 MiB RSS, 0.003% CPU over 300 s` | Informational (shell+engine target below) |
| Idle shell + engine RSS ≤ 80 MB, CPU < 1% | `63.69 MiB total, 0.030% CPU over 300 s (app 49.97 MiB, engine 13.72 MiB)` | Pass |
| Engine RPC soak (600 s configured; default 1 h): 0 crashes / 0 protocol errors / no stalls | `600.04 s, 5809 batches, 46472 requests, 0 crashes, 0 protocol errors, 0 stalls (p50 0.579 ms / p95 0.979 ms / p99 1.115 ms / max 8.27 ms)` | Pass for 600 s run; full 1 h soak not run (limitation) |
| Kill/restart persistence + permissions | `usage row survived kill -9 + restart (count=1); data dir 0700, DB 0600; meta.schema_version=1; tables meta,usage` | Pass |
| App size ≤ 20 MB | `6012 KiB (5.87 MiB)` `du -sk dist/Bloodstream.app` (includes app icon; measured after final asset build) | Pass |
| Bundle identity/signature | `CFBundleIdentifier com.bloodstream.app`, `CFBundleShortVersionString 2026.1231.0`, `CFBundleVersion 202612310`, `LSMinimumSystemVersion 15.0`, `LSUIElement true`; `codesign --verify --deep --strict` valid; `Contents/MacOS/` has `Bloodstream` + `bloodstream-engine` | Pass |
| Automated tests | Blood `39` passed / `0` failed; Swift XCTest `19` passed / `0` failed; `scripts/engine_contract_test.sh` passed (32 concurrent correlated responses); `scripts/smoke_rpc.sh` passed | Pass |

## Limitations

- **OS hotkey delivery excluded:** the panel benchmark measures the internal handler entry →
  visible/first-layout path; physical `⌥Space` event delivery from the window server is not
  included and is checked manually in the demo checklist.
- **No physical key-event timing:** text-change latency starts at the programmatic text change and
  includes engine query + callback + table reload/layout/display; keyboard hardware and IME
  delivery are excluded.
- **First-frame origin:** measured from `AppDelegate` initialization, not process exec.
- **Machine-specific numbers:** only compare same-machine/same-build runs; background system load
  and filesystem cache state affect single-run tail samples.
- **Idle CPU method:** `ps` time deltas over the idle window; RSS is `ps` RSS in KiB converted to
  MiB (1 MiB = 1024 KiB).
- **Soak method:** batched requests generated by the Swift harness over stdio; raw per-batch
  summaries are in `.local/bench/`. The measured soak was 600 s; the default 1 h (`3600 s`) soak
  supported by `scripts/bench_v1_1.sh soak` was not completed in this interactive session (an
  earlier partial 7.5 min run was stopped and its raw file remains local-only).
- **Token review:** panel components consume `PanelTheme`/`PanelMetrics`/`PanelStrings`; grep
  review confirmed no unexplained hard-coded colors/fonts/spacing outside the token layer (layout
  frames are derived from metrics).
- **Human/visual sign-off:** automated build/RPC/benchmark/persistence/quit checks passed; interactive physical demo items (physical `⌥Space`/IME/VoiceOver/Spaces/second monitor/visual appearance screenshots) require a human session with GUI accessibility and were not executed in this non-interactive environment. Results are recorded as pass for automated-covered behavior and not run/blocked for the human-only items below; see the checklist.

## Human demo and visual sign-off checklist

| Checklist item | Result | Evidence / notes |
|----------------|--------|------------------|
| Build and launch product bundle; menu-bar accessory; no Dock icon | Pass (automated build/launch) | `scripts/build_run.sh --no-open` assembled/signed `dist/Bloodstream.app`; `codesign --verify --deep --strict` valid; bundle layout/identity checked. |
| Hotkey opens/toggles panel (physical `⌥Space`) | Automated path pass; physical delivery not run | `bench_v1_1.sh app` N=100 exercises `handleHotkey` → panel-show path (p95 7.76 ms); CGEvent posting was blocked because the session lacks Accessibility trust (`AXIsProcessTrusted=false`), so physical hotkey delivery was not verified. |
| Panel appears over full-screen apps, other Spaces, second monitor, without stealing focus | Not run (human GUI required) | Collection behavior/level configured (`canJoinAllSpaces`, `fullScreenAuxiliary`, non-activating panel above menu bar); automated short panel run observed layer 25, 728×307 window on screen. |
| Accents/emoji/`⌘V` in search field | Not run (human GUI required) | Standard borderless `NSTextField` preserves AppKit field editor/IME and panel key equivalents for paste/copy/cut/select-all. |
| Search/ranked results with real icons | Pass (automated) | Real release engine query path in `bench_v1_1.sh app` (`term`/`cal`) applied results in p95 13.49 ms with 0 failures; `smoke_rpc.sh` queried real catalog app items; icon cache uses `NSWorkspace`. |
| Arrows/Tab/Enter open or activate Terminal | Not run interactively (human GUI required) | Selection bounds tested in Swift (`PanelSelection`), table Enter-after-Tab handler ported; no physical keyboard automation available. |
| Esc/outside click hides and restores focus | Not run interactively (human GUI required) | Implemented/ported (Esc via search field/table/panel cancelOperation; outside-click local/global monitors; previous-app restore on Esc/hotkey hide). |
| Kill engine → restart → usage state persists | Pass (automated) | `scripts/verify_state.sh`: open action wrote usage row, engine `kill -9`, restart query succeeded, row survived `count=1`, schema `1`, `0700`/`0600`; engine client kill/restart covered by Swift test; UI demo harness observed engine PID restart after `kill -9`. |
| Works with no network, no AI provider, no extensions | Pass (automated) | Product RPC surface is app-only (`extension.run`/`ai.ask` return `-32601`); no network/provider/extension dependencies; engine contract and smoke tests run offline with temp data dir. |
| Quit stops engine cleanly | Pass (automated) | Launching `dist/Bloodstream.app` and sending `quit` via Apple Event terminated both app and `bloodstream-engine` child (no orphan process). |
| Visual/accessibility sign-off (light/dark, Reduce Transparency/Motion, empty/results/selection/scrolling >8/no-results/engine error, flow hairline/rail/pulse/flow bar, VoiceOver, contrast) | Not run interactively (human GUI required); token/state checks pass | Swift tests cover light/dark tokens, Reduce Transparency opaque fallback, Reduce Motion disabling reveal/pulse, Indigo/Neutral/System accent override, canonical copy/state/flow-bar mapping, and accessibility label strings; contrast spot-check: text primary/secondary ≥ 5.97:1 light / ≥ 7.99:1 dark, error ≥ 5.89:1 light / ≥ 8.61:1 dark (indigo accent ≥ 4.84:1 light / ≥ 8.75:1 dark). Interactive appearance/VoiceOver review remains pending. |

