# V0.1 Walking Skeleton — Release Measurements

- **Slice:** V0.1 Walking skeleton: search & open apps (Phase 0)
- **Date:** 2026-12-30 (measurement window; 1 h soaks ended 2026-12-31 00:06 CET)
- **Machine:** Apple M3 Pro (`Mac15,7`), 12 CPU cores, 18 GB unified memory
- **OS:** macOS 27.3.1 (build 26C91), arm64
- **Toolchain:** Blood `0.0.26` (`#26b18274`, store vintage `#33f2e756`); Swift `6.4` (`swiftlang-6.4.0.34.1 clang-2100.3.34.1`)
- **Build mode:** release (`blood build bloodstream_engine.app.main --release`; `swift build -c release`; assembled `dist/Bloodstream.app` ad-hoc signed with `codesign --force --deep -s -`)
- **Raw data:** `.local/bench/rpc-snapshot-*.jsonl`, `.local/bench/panel-*.jsonl`, `.local/bench/idle-app-*.jsonl`, `.local/bench/rpc-soak-*.jsonl`, `.local/bench/app-soak-*.jsonl` (not committed)

## Method

- **Engine RPC snapshot** (`bench/v0_1_rpc_bench.swift snapshot`, driven by
  `.local/spikes/v0.1-walking-skeleton/scripts/bench_v0_1.sh snapshot`): spawns the release engine
  with a temporary `BLOODSTREAM_DATA_DIR`, sends `system.hello`, waits for a warmup query so
  the startup catalog scan is complete, then measures `N=100` sequential `system.ping`
  round-trips, one concurrent burst of 64 mixed `system.ping`/`query` requests correlated by
  `id`, and engine idle RSS/CPU over the configured idle window. Percentiles are
  nearest-rank over the raw samples.
- **Panel benchmark** (`bench_v0_1.sh app`): launches the release `.app` with the hidden
  `BLOODSTREAM_BENCH_MODE=panel` environment hook and `N=100` iterations. Each iteration
  exercises the same `handleHotkey` → panel-show path (force layout/display), records
  hotkey-handler-entry → visible/first layout time, then exercises the real text-change →
  `EngineClient.query` → results-applied + table layout path and records that latency. It
  also records first-frame time from `AppDelegate` initialization to the first completed
  panel show/layout pass.
- **Idle shell + engine** (`bench_v0_1.sh idle-app`): launches the release app normally with
  a temporary data dir, waits 2 s for handshake, samples `ps` RSS/CPU time for the app and
  engine child, idles for 300 s, samples again, and reports total RSS and average CPU%.
- **Soak** (`bench_v0_1.sh soak` and `app-soak`): runs the release engine with continuous
  mixed `system.ping`/`query` batches and the release app in panel benchmark mode for 3600 s,
  recording crashes, protocol errors, stall/timeouts, and latency percentiles. Raw JSONL is
  retained in `.local/bench/`.
- **Persistence** (`scripts/verify_state.sh`): drives the release engine with a temporary data
  dir, performs a valid `action.run` open, kills the engine with `kill -9`, restarts it,
  verifies a query and the SQLite `usage` row, and asserts directory `0700`/DB `0600`.

## Results

| Metric / target | Measured | Verdict |
|-----------------|----------|---------|
| Engine ready for `system.hello` ≤ 150 ms | `46.67 ms` | Pass |
| `system.ping` p95 ≤ 2 ms (p50/p95/p99) | `p50 0.024 ms / p95 0.038 ms / p99 0.049 ms` | Pass |
| Concurrent burst correlation | `64/64 received, 64 matched, 0 errors, 1.44 ms duration` | Pass |
| Hotkey handler → visible ≤ 50 ms p95 | `p50 4.49 ms / p95 8.62 ms / p99 13.06 ms (N=100)` | Pass |
| Keypress (text change) → results applied ≤ 16 ms p95 | `p50 8.25 ms / p95 12.03 ms / p99 16.18 ms (N=100)` | Pass |
| First frame ≤ 500 ms | `130.69 ms` | Pass |
| Idle engine RSS/CPU | `14.73 MiB RSS, 0.000% CPU over 300 s` | Informational (shell+engine target below) |
| Idle shell + engine RSS ≤ 80 MB, CPU < 1% | `58.31 MiB total, 0.000% CPU over 300 s (app 44.95 MiB, engine 13.36 MiB)` | Pass |
| 1 h engine RPC soak: 0 crashes / 0 protocol errors / no stalls | `3600.1 s, 269440 requests, 0 crashes, 0 protocol errors, 0 stalls (p50 0.297 ms / p95 0.436 ms / p99 0.545 ms)` | Pass |
| 1 h app benchmark-mode shell+engine soak | `3600.1 s, 15115 show cycles / 15115 text queries, 0 failures` | Pass |
| Kill/restart persistence + permissions | usage row survived `kill -9` + restart (`count=1`); data dir `0700`, DB file `0600` | Pass |

## Limitations

- **OS hotkey delivery excluded:** the panel benchmark measures the internal handler entry →
  visible/first-layout path; physical `⌥Space` event delivery from the window server is not
  included and is checked manually in the demo checklist.
- **No physical key-event timing:** text-change latency starts at the programmatic text
  change and includes engine query + callback + table reload/layout/display; keyboard hardware
  and IME delivery are excluded.
- **First-frame origin:** measured from `AppDelegate` initialization, not process exec.
- **Machine-specific numbers:** only compare same-machine/same-build runs; background system
  load and filesystem cache state affect single-run tail samples.
- **Idle CPU method:** `ps` time deltas over the idle window; RSS is `ps` RSS in KiB converted
  to MiB (1 MiB = 1024 KiB).
- **Soak method:** batched requests generated by the Swift harness over stdio; raw per-batch
  summaries are in `.local/bench/`.
- **Human verification:** the human demo checklist passed on the reference machine after the
  automated runs, including VoiceOver, focus return, IME/emoji/paste, full-screen/Spaces/second
  monitor, Quit, and persistence/restart; notes are recorded in the spike report.
- **Build note:** the panel benchmark and app benchmark-mode soak raw runs were captured before a
  final one-line `PanelController` ordering fix (set `isFloatingPanel` before assigning the
  above-menu-bar window level). A `CGWindowList` probe on the final build confirmed window layer
  25 (above main-menu layer 24) with the same 680×420 bounds and X=524, Y=120 placement; the
  fix does not touch the measured query/IPC/timing paths.
- **UI soak safety note:** the 1 h app benchmark-mode soak raw run predates the low-churn UI
  soak mitigation. During/after that original run macOS WindowServer and
  CursorUIViewService came under heavy CPU/memory pressure; the current benchmark mode shows
  the panel once, clears search focus, paces text queries (default 250 ms), and requires an
  explicit `BLOODSTREAM_ALLOW_UI_SOAK=1` opt-in. Long app-soak runs should be attended and
  benchmark tooling must never kill system UI services.

## Raw artifacts

- `.local/bench/rpc-snapshot-20261230-230045.jsonl`
- `.local/bench/panel-20261230-230037.jsonl`
- `.local/bench/idle-app-20261230-230045.jsonl`
- `.local/bench/rpc-soak-20261230-230558.jsonl`
- `.local/bench/app-soak-20261230-230558.jsonl`
