## Context

See [proposal.md](proposal.md) for why V0.1 exists and the capability specs under `specs/` for the
observable contract. Constraints that shape this design:

- Phase 0 code is disposable and lives in `.local/spikes/` (ADR-0005); it still follows the engine
  hexagonal rules (ADR-0008) and the vertical-slice rules (ADR-0009).
- Toolchain on the reference machine: macOS 15+ Apple Silicon, Blood 0.0.26 pinned, Swift/Xcode.
- Blood first-party packages used by this slice: `fuzzy` and `bsqlite` (both available in the
  package list for the pinned toolchain).
- No product code in `apps/macos/` or `engine/` yet; `V1.1` promotes this slice.

## Goals / Non-Goals

**Goals:**
- One end-to-end path: `⌥Space` → Swift panel → JSON-RPC/NDJSON → Blood use case → fuzzy/app
  index/SQLite → result list → `action.run` → shell opens app.
- A disposable but cleanly structured spike that can be moved into `apps/macos/` and `engine/` in
  `V1.1` without duplicating logic or leaving dead code.
- Deterministic tests for the risky parts (concurrent out-of-order RPC, restart, scanner, ranking,
  SQLite persistence, stale query discard) plus a human demo checklist including VoiceOver.
- Measured evidence for H1, H5, RNF-01…RNF-05 and RNF-12 in a release build.

**Non-Goals:**
- Product features beyond the slice: settings, calculator, clipboard, snippets, Lua, AI, file
  search, extension views.
- Usage-weighted ranking (V1.5); usage is recorded and verified by script only.
- Parsing `Info.plist`/bundle IDs/localized names; title comes from the bundle filename.
- `pkg/ui` prototype for ADR-0006; the ADR starts from the Swift/AppKit bias and only reopens if
  V0.1 fails a criterion.
- Product packaging, notarization, updater, login item, configurable hotkey, or third-party
  launcher baselines.

## Decisions

### 1. Spike layout and promotion path

```
.local/spikes/v0.1-walking-skeleton/
  engine/                       # single Blood package
    package.blood               # deps: fuzzy, bsqlite
    src/
      domain.blood              # AppEntry, QueryResult, UsageRecord, pure sorting/ranking policy
      ports.blood               # AppCatalog, Ranker, UsageStore (only what is used)
      usecases.blood            # query apps, run action
      adapters/
        rpc.blood               # NDJSON framing, JSON-RPC 2.0, dispatch
        app_index.blood         # scan three roots
        fuzzy_ranker.blood      # pkg/fuzzy adapter
        sqlite_store.blood      # bsqlite adapter
      app.blood                 # composition root + stdin/stdout loop
      *_tests.blood             # colocated tests
  macos/                        # SwiftPM package, no .xcodeproj
    Package.swift
    Sources/Bloodstream/
      App/AppDelegate.swift     # lifecycle, status item, composition
      EngineClient/EngineClient.swift + DTOs.swift
      Panel/PanelController.swift
      Hotkey/Hotkey.swift
    Tests/BloodstreamTests/     # EngineClient tests with fake engine
  scripts/
    build_run.sh                # build engine + app, assemble dist/Bloodstream.app, sign, open
    verify_state.sh             # sqlite3 check after kill/restart
    bench_v0_1.sh               # metrics + soak driver
    demo_checklist.md           # human checklist (or in spike README)
```

Rationale:
- **Single Blood package with namespaces/files mirroring rings** instead of a workspace with one
  package per ring: fewer moving parts in a spike, no empty packages, still enforces the dependency
  direction (`domain` no I/O; `ports` contracts; `usecases` orchestration; `adapters` implement
  ports; `app` wires them). Tests inject fakes via `provide`. If `V1.1` needs a workspace split
  (compile times/visibility), it happens then.
- **SwiftPM executable + manual `.app` assembly** instead of an `.xcodeproj`: faster to author and
  review, easy to script in `build_run.sh`, and directly movable into `apps/macos/`. The script
  builds a release engine binary, release Swift binary, creates
  `dist/Bloodstream.app/Contents/{MacOS,Info.plist}` with `LSUIElement=true`, places the engine
  binary next to the app executable, and ad-hoc signs with `codesign --force --deep -s -`.
- No module in the spike exists without a caller/test; no reserved files for future phases.

### 2. Protocol and engine concurrency

- **Transport:** NDJSON, one UTF-8 JSON object per line; engine stdout = RPC only; stderr = logs.
  Shell `EngineClient` launches the engine with `Process`, drains stdout with a line buffer and
  stderr into its log sink, and resolves pending requests by `id`.
- **Handshake:** first request is `system.hello` with `{protocol:1, shellVersion:"0.1.0-spike"}`;
  result `{protocol:1, engineVersion:"0.1.0-spike", bloodVersion:"0.0.26"}`. Version strings are
  compile-time constants in V0.1. A major mismatch or launch failure shows a modal alert and stops
  normal operation; unexpected engine exit triggers supervised restart.
- **Methods:** `system.ping`, `query`, `action.run` as defined in the specs. JSON-RPC errors:
  `-32601` unknown method, `-32602` invalid params, `-32001` `APP_NOT_FOUND` (and other
  `-32000..-32099` application errors).
- **Concurrency:** the stdin reader parses each line and dispatches handling to a Blood task;
  responses are serialized through a single writer channel/lock so lines never interleave. The app
  catalog is immutable after startup; SQLite writes are serialized inside the store (single writer
  or mutex). Requests can finish out of order; the client correlates by `id` and does not assume
  arrival order.
- **Deterministic out-of-order test:** a contract/integration test wires the engine with a fake
  `Ranker` (via `provide`) that delays the query response; it sends `query` id=1 then `system.ping`
  id=2 and asserts id=2's response is written before id=1's. No debug/delay method is added to the
  production protocol.
- **Shell client concurrency:** `EngineClient` keeps `[id: PendingRequest]` behind a serial lock;
  callbacks are delivered on the main queue. When the engine exits, all pending requests fail and
  the client emits a "ready again" event after restart so the panel can reissue the current query.
- **Restart policy:** on unexpected exit, relaunch with bounded backoff (250 ms → 500 ms → 1 s →
  2 s cap), reset after a successful `system.hello`; after 3 consecutive failed handshakes surface a
  visible alert (app stays alive for Quit) while continuing bounded retries in the background.
  Clean app quit terminates the child process explicitly and does not restart it.
- **Alternatives considered:** single-threaded request loop (simpler, but fails the explicit
  out-of-order H5 requirement and would stall once slow methods arrive); `pkg/jsonrpc` /
  server helpers (extra dependency for a small, explicit contract; manual dispatch keeps error
  codes and testability under our control). Use `std.json` for parsing/encoding.

### 3. App catalog, ranking, and action handling

- **Scan:** recursively walk `/Applications`, `/System/Applications`, `~/Applications`; skip
  hidden directories and symbolic links, do not descend into `.app` bundles, ignore missing roots.
  Deduplicate by canonical path. Build once at engine startup (fast on ~100–200 apps).
- **Entry:** `id = "app:" + path`, title = last path component without `.app`, subtitle = parent
  folder name, `kind = "app"`, `actions = ["open"]`, `defaultAction = "open"`. `score` is the
  fuzzy score. The engine returns no `bundleId` and no binary data in V0.1.
- **Query:** trim whitespace; empty → `{items:[]}`; otherwise fuzzy-match titles
  case-insensitively with `pkg/fuzzy`. Sort by score desc, then title case-insensitive asc, then
  path asc for determinism. Default/cap 20; a supplied smaller positive `limit` is honored
  (`limit` clamped to 1..20 in the handler).
- **Action:** `action.run` accepts only `action == "open"`; reject others with `-32602`. Look up
  the item in the catalog, re-check that the path still exists; if missing return `-32001`; on
  success record usage and return `{effect:{kind:"open", value:path}}`. The engine never spawns the
  app itself.
- **Alternatives:** resolve bundle IDs/display names via `Info.plist`/`mdls` (extra parsing and
  process spawning; defer to V1.1); scan in Swift (keeps indexing out of the Blood thesis checked
  by H1); persist the catalog (unnecessary startup cost; scan is fast at this scale).

### 4. SQLite storage

- **Location:** `~/Library/Application Support/Bloodstream/` by default, overridden by
  `BLOODSTREAM_DATA_DIR` (tests and benchmarks use a temp dir). Create directory with `0700`, DB
  file with `0600`.
- **Schema v1:** `meta(key TEXT PRIMARY KEY, value TEXT NOT NULL)` with `schema_version = 1`;
  `usage(item_id TEXT PRIMARY KEY, last_used INTEGER NOT NULL, count INTEGER NOT NULL)`.
- **Operations:** on valid open, upsert `count = count + 1`, `last_used = unix_seconds` (or monotonic
  ordering equivalent). No read API is exposed until V1.5; `verify_state.sh` reads the DB with
  `sqlite3` to prove survival. Tests use a temporary DB to assert writes, increments, and
  permissions.
- **Alternatives:** JSON file/key-value store (loses the `bsqlite` check required by H1); full
  schema from DESIGN.md (dead tables not used by this slice; add them per slice).

### 5. Swift shell and panel

- **App lifecycle:** SwiftPM executable with AppKit, `LSUIElement=true` (no Dock icon),
  `NSStatusItem` menu with Show Panel and Quit. Quit terminates the engine cleanly.
- **Hotkey:** Carbon `RegisterEventHotKey` with `⌥Space` (fixed during V0.1 to avoid colliding with
  the system search shortcut; configurable hotkey is L-01 in V1.3). The handler toggles the panel
  and records the hotkey timestamp for benchmark mode.
- **Panel:** `NSPanel` with `.nonactivatingPanel` style, `canBecomeKey = true`, collection
  behavior `[.canJoinAllSpaces, .fullScreenAuxiliary, .transient]`, window level above the menu bar
  (validated on full-screen apps), width ~680 pt, max height ~420 pt, centered horizontally near
  the top of the screen containing `NSEvent.mouseLocation`, on the display recorded at invocation.
  Hide on `Esc`, hotkey toggle, window resign key, and outside click (local/global event monitor).
- **Focus behavior:** record the previously frontmost `NSRunningApplication` at invocation; after
  hiding, confirm focus returns to it (and reactivate only if AppKit did not restore it). This is
  explicitly checked in the human demo.
- **Input and results:** `NSTextField` with standard field editor (IME/accents/emoji/paste);
  `NSTableView`-based list with custom cells showing cached `NSWorkspace.shared.icon(forFile:)`,
  title, subtitle; arrow-key selection; Enter runs the default action; non-empty no-match shows
  "No results"; empty/whitespace query shows an empty list. Each query carries a monotonically
  increasing generation; responses with a stale generation are dropped. Query is sent on every
  text change (no debounce, to exercise the ≤ 16 ms target).
- **Accessibility:** native AppKit controls with explicit accessible labels for the search field
  and result rows; VoiceOver smoke verified manually.
- **Action handoff:** on Enter, call `action.run`, hide the panel first, then
  `NSWorkspace.shared.open(path)` (which activates an existing instance); on error show a simple
  alert and keep the panel or re-show it.
- **Alternatives considered:** SwiftUI-only panel (weaker control of non-activating panel/focus);
  `NSPanel` with `.titled` chrome (visual/behavior overhead); a web view (rejected by project
  goals).

### 6. Measurement and verification

- **Reusable harness location:** a small standalone Swift CLI under `bench/v0_1_rpc_bench.swift`
  (compiled by `scripts/bench_v0_1.sh` with `swiftc`, not a dependency of the app) spawns the
  engine binary and drives NDJSON directly. It measures: `system.hello` cold start to ready,
  `system.ping` round-trip p50/p95/p99 over N=100, concurrent burst correlation, idle RSS/CPU via
  `ps`, and can run the 1-hour soak with continuous random `query`/`ping` traffic. Raw JSONL goes
  to `.local/bench/`; aggregate markdown goes to `bench/results/YYYY-MM-DD-v0-1-walking-skeleton.md`
  with machine, macOS, Blood version, build mode, and method limitations.
- **Panel timing:** the app supports a benchmark mode (launch flag/env, not part of normal UI)
  that exercises the same panel show and text-change code paths N times and writes timestamp
  deltas to `.local/bench/panel.jsonl`: hotkey handler entry → panel visible/first layout pass, and
  text change → results applied + table layout. Method limitation: OS-level hotkey delivery is
  excluded from the automated hotkey→visible number and checked manually; document this in the
  results file.
- **Soak:** engine-side 1-hour RPC soak (H1); app benchmark mode drives queries through the real
  `EngineClient` while the app runs for the RNF-12 shell+engine soak. Both report crash/error
  counts and stall detection (request timeout above expected bounds).
- **Persistence verification:** `scripts/verify_state.sh` launches the app/engine, performs an
  action, kills the engine (or asks the human to do it), waits for restart, and queries the SQLite
  `usage` table via `sqlite3` to confirm the row survived; also checks directory/file permissions.
- **Evidence outputs:** `docs/spikes/poc-report.md` V0.1 section (H1, H5, ADR-0006 evidence with
  measurements and verdicts); update ADR-0006 to Accepted with option A Swift/AppKit and record
  evidence; mark V0.1 in `docs/ROADMAP.md` when the demo passes.

## Risks / Trade-offs

- **Non-activating panel + IME/VoiceOver/focus behavior is the riskiest UX area** → build the bare
  panel with focus toggling first; run the full human checklist including full-screen, second
  monitor, accents, and VoiceOver; if AppKit cannot meet criteria, record concrete evidence for
  ADR-0006 instead of silently working around it.
- **Blood 0.0.26 APIs (`fuzzy`, `bsqlite`, `std.json`, tasks) may differ from expectations** →
  prototype the engine headless first (RPC + tests + out-of-order), keep adapters thin, and adjust
  internal code before investing in UI polish; spike is disposable.
- **Concurrent tasks + SQLite writes can race** → catalog immutable after startup, serialize store
  writes, cover with concurrent tests; do not share mutable maps across tasks without a channel or
  lock.
- **Restart loops and stale responses can create subtle UI bugs** → explicit tests for out-of-order
  and stale query discard, bounded backoff, and a "ready again" reissue path for the current query.
- **Performance numbers depend on instrumentation method** → record method and limitations with
  every result; compare only same machine/build; keep raw data in `.local/`.
- **Auto hotkey timing excludes OS dispatch** → report as a method limitation and add manual
  qualitative check; the internal code path is the part we control and optimize.

## Migration Plan

- V0.1 lives only in `.local/spikes/v0.1-walking-skeleton/`; no changes to `apps/` or `engine/`.
- When V0.1 is accepted, `V1.1` moves `macos/Sources` → `apps/macos/Sources`, `macos/Tests` →
  `apps/macos/Tests`, and `engine/` → `engine/` (single package initially), keeping module
  boundaries; drop spike-only bench flags/fixtures that are not reused, and keep reusable bench
  code in `bench/`.
- Rollback: delete the spike folder and measurement artifacts; product paths are untouched. Local
  data lives under the app support directory (or `BLOODSTREAM_DATA_DIR` for tests) and can be
  removed manually.

## Open Questions

- Exact `pkg/fuzzy` scoring API and `bsqlite` transaction/permission support in Blood 0.0.26 will be
  confirmed at implementation start; they affect adapter internals only, not the specs or layout.
- Whether the engine stays a single Blood package once promoted to `V1.1` (split only if compile
  time or visibility requires it).
