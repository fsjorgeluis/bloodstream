## Context

See `proposal.md` for motivation. V0.1 shipped a Swift/AppKit panel and a hexagonal Blood engine over JSON-RPC with app search/open and SQLite usage persistence (`.local/spikes/v0.1-walking-skeleton/`). This slice extends that spike in place so a human can validate H3 through the same panel and engine, while V0.2 fixture assets live in `.local/spikes/v0.2-lua-host/`.

Constraints from `AGENTS.md` and `openspec/config.yaml`: Phase 0 code stays under `.local/spikes/`; `apps/` and `engine/` product paths stay untouched; the engine stays hexagonal, portable, stdout JSON-RPC-only with logs on stderr; local data uses `~/Library/Application Support/Bloodstream/` (overridable via `BLOODSTREAM_DATA_DIR`) with `0700`/`0600`; no network/telemetry; no third-party launcher names in artifacts. `pkg/lua` from Blood 0.0.26 was approved as the new engine dependency; the new protocol methods/error codes and the `ext_storage` schema change were approved for this slice.

## Goals / Non-Goals

**Goals**
- Prove H3 end-to-end: manifest-driven fixture extensions, four permissioned/unpermissioned host capabilities, deterministic limits, permission denial, infinite-loop containment, per-extension SQLite storage, bounded persistent VM residency, and ≤ 5 ms p95 warm execution.
- Preserve V0.1 behavior and benchmarks (app search/open, panel, RPC handshake, restart, persistence).
- Keep engine portable: Lua and storage live in the engine; clipboard and toast effects are executed by the Swift shell.
- Produce reusable artifacts: `LuaExtensionHost` adapter, fixture extensions, benchmark harness, supported-subset documentation, and evidence in `docs/spikes/poc-report.md` / `bench/results/`.

**Non-Goals (deferred to later phases)**
- User permission consent/grant UI and persisted grant management (Phase 3).
- Declarative `form`, `detail`, actions (`copy`, `open`, `paste`, `submit`, `push`, `pop`), extension storage management UI, extension installation/zip/checksum.
- Coroutines/reentrant host calls, async host APIs, and `loading` + event streaming (`ext.event`); V0.2 documents the model but only runs synchronous host calls.
- Network, filesystem, clipboard read, AI host functions, hotkeys for extensions, marketplace.
- Product path changes (`apps/`, `engine/`) or changes to accepted ADRs.

## Decisions

### 1. In-place spike extension + V0.2 assets directory

- Modify `.local/spikes/v0.1-walking-skeleton/engine/` and `.local/spikes/v0.1-walking-skeleton/macos/` in place; all V0.1 tests and benchmark modes must keep passing.
- Put V0.2 fixtures and scripts in `.local/spikes/v0.2-lua-host/`:
  - `extensions/<fixture>/manifest.json` + command Lua files.
  - `scripts/install_fixtures.sh` (copy fixtures into `<data_dir>/extensions` and remove them), `scripts/demo_v0_2.sh` (build/run app with fixtures installed), `scripts/bench_v0_2.sh` (release engine benchmark), `README.md` (supported subset, host API, demo checklist, limitations).
- Engine resolves the extensions directory from `BLOODSTREAM_EXTENSIONS_DIR` when set, otherwise `<data_dir>/extensions`. Engine resolves `data_dir` using the existing `BLOODSTREAM_DATA_DIR` rule. Tests and benchmark point both env vars at temporary directories; the human demo installs fixtures into the default data dir.
- Bump `ENGINE_VERSION` to `0.2.0-spike` (update V0.1 tests/smoke expectations accordingly); protocol version stays `1`.
- **Alternative considered:** a standalone V0.2 CLI spike. Rejected by the user in favor of human-validated panel→engine flow, although engine-only unit tests and the CLI benchmark still drive the same adapter.

### 2. Manifest, fixtures, and searchable commands

Manifest schema (`schema: 1`):

```json
{
  "schema": 1,
  "id": "com.bloodstream.fixtures.hello",
  "name": "Hello Fixture",
  "version": "0.1.0",
  "runtime": "lua",
  "permissions": ["storage", "ui"],
  "commands": [
    { "id": "hello", "title": "Hello", "keywords": ["hello", "greet"], "entry": "commands/hello.lua" }
  ]
}
```

- Required fields: `schema` (1), `id` (non-empty, unique), `name`, `version`, `runtime` (`"lua"` only), `permissions` (array of strings), `commands` (non-empty array). Each command requires `id` (unique within extension), `title`, `keywords` (array of strings), `entry` (relative path existing inside the extension folder; reject absolute paths and `..` escapes).
- Unknown permission strings are preserved but grant nothing in V0.2; known permissions are `storage`, `clipboard.write`, `ui`. Invalid manifests are skipped with a stderr diagnostic; other extensions load. Missing extensions directory means zero extensions.
- Fixtures (six extensions; storage isolation demonstrated by `hello` and `clipboard` both using key `count`):
  - `com.bloodstream.fixtures.hello` — permissions `storage`, `ui`; command `hello`: `bs.log`, `bs.ui.toast`, `bs.storage.set/get("count")`, returns a `list` view with the stored value.
  - `com.bloodstream.fixtures.clipboard` — permissions `storage`, `clipboard.write`; command `copy`: increments its own `count` in storage, calls `bs.clipboard.write("Bloodstream V0.2 clipboard")`, returns a `text` view.
  - `com.bloodstream.fixtures.denied` — permissions `[]`; commands `denied` (calls `bs.storage.get` and `bs.clipboard.write`, letting `EXT_PERMISSION_DENIED` surface) and `sandbox` (attempts `os.execute`, `io.open`, `require`, letting the missing-global/runtime error surface).
  - `com.bloodstream.fixtures.infinite` — permissions `[]`; command `infinite`: `while true do end`.
  - `com.bloodstream.fixtures.patterns` — permissions `[]`; command `patterns`: exercises closures/upvalues, metatables, `pcall`, string patterns, table/math/bit, returns a `text` view.
  - `com.bloodstream.fixtures.crash` — permissions `[]`; command `crash`: raises an uncaught Lua error.

Search: extension commands match a non-empty query when the lowercased trimmed query is a substring of the command title or any keyword (case-insensitive). Deterministic score (illustrative exact tiers; tests pin them): exact keyword 1000, keyword prefix 900, keyword substring 800, title exact 700, title prefix 600, title substring 500. Combined with app results (apps keep their V0.1 fuzzy scores/cutoff), sort by score desc, title case-insensitive asc, id asc, and cap at limit/default 20. Item shape follows `app-search`: `id: "extension:<extId>:<commandId>"`, `kind: "extension"`, `title`, `subtitle` = extension `name`, `path` = extension folder path, `score`, `actions: ["run"]`, `defaultAction: "run"`.

### 3. RPC protocol additions

- `extension.run` request:
  ```json
  {"jsonrpc":"2.0","id":10,"method":"extension.run","params":{"extensionId":"com.bloodstream.fixtures.hello","commandId":"hello"}}
  ```
- Success result:
  ```json
  {"jsonrpc":"2.0","id":10,"result":{
    "view":{"type":"list","items":[{"id":"count","title":"Count: 1","subtitle":"hello"}]},
    "effects":[{"kind":"toast","value":"hello from fixture"}]
  }}
  ```
  - `effects` is always present (possibly empty), ordered by host-call order. Supported kinds: `clipboard.write`, `toast`. Effects are applied only when the whole run succeeds; a failing run returns no partial effects.
  - `view` is optional: omitted when the chunk returns `nil`; otherwise a Lua table with `type` `"toast"` + `text`, `"text"` + `text`, or `"list"` + `items` array of `{id, title, subtitle?}`. Invalid/unsupported view shapes fail the run with `EXT_SCRIPT_ERROR`.
  - Missing/non-string `extensionId` or `commandId` → `-32602`. Unknown extension/command → `-32013 EXT_NOT_FOUND`.
  - Error mapping (JSON-RPC error `{code, message}` where message starts with the symbolic code):
    - `-32010 EXT_PERMISSION_DENIED`
    - `-32011 EXT_SCRIPT_ERROR` (syntax/runtime/invalid-argument/view error; message may include detail truncated by `pkg/lua`)
    - `-32012 EXT_LIMIT_EXCEEDED` (step/depth/table/memory/host deadline)
    - `-32013 EXT_NOT_FOUND`
    - `-32603 Internal error` for extension storage (SQLite) failures, matching `action.run`'s `StorageFailure` mapping; no new protocol code is introduced. Storage failure is fatal to the run: no effects are returned and the VM is discarded, even if Lua wraps the failing host call in `pcall`.
- The existing `serve()` task-per-request dispatch already allows concurrent requests; `extension.run` uses the same path. The Lua host serializes extension runs with a mutex while a run is active (one extension run at a time in V0.2) so the shared VM cache is safe; `system.ping`, `query`, and `action.run` do not take that mutex and remain responsive. A bounded infinite loop is cut by step limits; tests assert a concurrent ping/query is answered while `extension.run` is in flight.
- stdout purity: `bs.log`, Lua `print`, diagnostics, and extension errors never write to stdout; all go to stderr (or into the JSON-RPC error message). Existing stdout/stderr requirement remains.

### 4. Hexagonal placement

- **Domain (`domain.blood`)**: `ExtensionManifest`, `ExtensionCommand`, `ExtensionPermission`, `ExtensionCatalogEntry`, `ExtensionView`/`ViewItem`, `ExtensionEffect`, `ExtensionError` (`PermissionDenied`, `ScriptError`, `LimitExceeded`, `NotFound`, `StorageFailure`), and pure helpers (manifest validation policy, command matching/score, view validation, limit constants). No I/O. `StorageFailure` maps to JSON-RPC `-32603 Internal error`, matching the existing `ActionError.StorageFailure` mapping in `rpc.blood`.
- **Ports (`ports.blood`)**: `ExtensionCatalog` (capability: list command entries, lookup manifest/command, load failures diagnostics), `ExtensionHost` (capability: run command returning effects/view/error), `ExtensionStorage` (get/set scoped by extension id). Capability-level, not per-host-function wrappers.
- **Usecases (`usecases.blood`)**: extend `query_apps` to combine app and extension command results; add `run_extension_command(extension_id, command_id)`. Pure orchestration over ports.
- **Adapters**:
  - `adapters/file_extension_catalog.blood` — `FileExtensionCatalog(dir): ExtensionCatalog` (`std.sys.Fs` + JSON parsing; scans folders, validates manifests, logs skip diagnostics to stderr).
  - `adapters/lua_extension_host.blood` — `LuaExtensionHost: ExtensionHost` using `pkg/lua`; owns manifest lookup, prelude, VM cache, permission guard, host dispatch, limits, deadline, effect collection, error mapping.
  - Extend `adapters/sqlite_store.blood` with extension storage operations (or `adapters/sqlite_extension_storage.blood` implementing `ExtensionStorage`); reuses the same DB file/permissions.
  - Extend `adapters/rpc.blood` for `extension.run`, query serialization for extra items (already generic fields), and error codes.
  - **Composition root (`app.blood`)**: resolve data dir/extensions dir, initialize SQLite schema, build catalog/host/storage layers, warm app catalog as before, serve RPC; invalid/missing extensions dir does not block startup.
- Tests follow existing patterns: top-level `*_tests.blood` with fakes via `provide`; adapter tests use temp dirs (`BLOODSTREAM_DATA_DIR`) and fixture files.

### 5. Host API, permissions, and effect boundary

- Prelude script runs once per created VM: registers flat host globals via `register_fn("__bs_log")`, `__bs_storage_get`, `__bs_storage_set`, `__bs_clipboard_write`, `__bs_ui_toast`, then executes a prelude chunk that builds `bs = { log = __bs_log, storage = { get = __bs_storage_get, set = __bs_storage_set }, clipboard = { write = __bs_clipboard_write }, ui = { toast = __bs_ui_toast } }` and sets the `__bs_*` globals to `nil`. Only `bs.*` is promised to scripts.
- Host implementation is a per-run `lua.Host` layer carrying the extension id, granted permissions, storage port, effect collector, and deadline. `lua.Host.call(name, args)` dispatches:
  - `__bs_log(text)` — no permission; requires UTF-8 string; writes `extension.<id>: <text>` to stderr via `std.sys.Stdio.eprintln`; returns `[]`.
  - `__bs_storage_get(key)` — permission `storage`; string key; returns `[.Str(value)]` or `[.Nil]`.
  - `__bs_storage_set(key, value)` — permission `storage`; strings; writes SQLite; returns `[.Bool(true)]`.
  - `__bs_clipboard_write(text)` — permission `clipboard.write`; UTF-8 string; appends `{kind:"clipboard.write", value:text}` to run effects; returns `[.Bool(true)]`.
  - `__bs_ui_toast(text)` — permission `ui`; UTF-8 string; appends `{kind:"toast", value:text}`; returns `[.Bool(true)]`.
  - Unknown host name or wrong arg types/counts → host error mapped to `EXT_SCRIPT_ERROR` (message `EXT_SCRIPT_ERROR: ...`); missing permission → host error mapped to `EXT_PERMISSION_DENIED`. These script-visible host errors are raised with `lua.Error.host("EXT_...: detail")` so `pcall` can catch them; if uncaught, the engine inspects the symbolic prefix to choose the RPC application code.
  - Wall-clock deadline failures are raised as the uncatchable `lua.Error { kind: .Limit, message: "EXT_LIMIT_EXCEEDED: wall-clock deadline exceeded" }` so `pcall`/`xpcall` cannot swallow them; the run fails with `EXT_LIMIT_EXCEEDED` and the VM is discarded. The host layer reads time through the injected clock environment so tests can advance it past the deadline inside a `pcall` fixture.
  - Extension storage backend failures (`ExtensionStorage` returning `StorageFailure`) set a per-run `fatal = StorageFailure` flag and raise a host error (`EXT_STORAGE_FAILURE: ...`). The runner checks the fatal flag after the VM call regardless of whether Lua caught the host error, returns `-32603 Internal error` with no effects, and discards the VM.
- Permission checks run before any side effect (storage mutation, effect append); denied calls have no partial effect. Manifest permissions are treated as granted in V0.2; this limitation is documented in `.local/spikes/v0.2-lua-host/README.md`.
- `lua.Host.print(line)` writes `extension.<id>: <line>` to stderr (never stdout).
- **Alternative considered:** engine writes the macOS pasteboard/show toast directly. Rejected: violates ADR-0001/0008 engine portability and shell ownership.

### 6. VM lifecycle and residency policy

- Persistent VM per extension, created lazily on the first successful lookup of a command run, with a per-extension prelude and compiled command chunks cached for the VM's lifetime. Reused across commands of that extension; globals shared between commands while resident.
- Cache parameters (constants in adapter, configurable for tests): `MAX_RESIDENT_VMS = 4`, `IDLE_TTL_SECS = 300`, `COLLECT_AFTER_RUN = true` (measure cost; if measurable > 0.5 ms p95, switch to every N runs / on eviction and record the decision).
- Creation uses `lua.Vm.with_hash_key(std.crypto.SipKey.random()?, limits)` for collision-resistant table keys and `Limits` constants.
- On runtime/limit error (and unknown/missing VM state): discard the VM; next run recreates. On `EXT_PERMISSION_DENIED` that is caught by `pcall`, the VM remains usable; if uncaught → discard as a script error. On any run failure, clear collected effects and discard the VM.
- Before each run, evict expired idle VMs and LRU-excess VMs; `std.sync.Mutex` serializes extension runs and cache access (V0.2).
- `Vm.collect()` is called on quiescent VMs according to the collect policy; `collectgarbage` inside Lua is a no-op in `pkg/lua`.
- **Alternative considered:** fresh VM per invocation (`lua.eval`). Simpler state isolation, but pays compile + VM setup each command. Benchmark compares cold (fresh engine/first run) vs warm persistent p50/p95; persistent is chosen per user direction and bounded so long-running sessions do not grow without bound.

### 7. Limits, deadlines, and Q2 resolution

- `pkg/lua` 0.0.26 supports: core Lua 5.1 syntax/semantics, closures/upvalues, tail calls, varargs/multi-return, `pcall`/`xpcall`, metatables except `__gc`/`__mode`, string patterns/format, `table`, `math`, `bit`. It does not support coroutines, `setfenv`/`getfenv`, userdata, weak tables, `__gc`, `io`, `os`, `debug`, `package`, `dofile`, `loadfile`, `load`, `loadstring`, `require`.
- `lua.Limits`: `max_steps`, `max_depth`, `max_tables`, `max_mem_bytes`; `ErrorKind.Limit` cannot be swallowed by `pcall`/`xpcall`. There is no wall-clock limit inside `pkg/lua` and no coroutine/suspend API. **Q2 resolution:** host functions are synchronous; async work is modeled as a `loading` view plus a later host event (deferred beyond V0.2); runaway execution is bounded deterministically by steps/depth/tables/memory plus host-call deadline checks between host functions (`RUN_DEADLINE_MS`, provisional 100 ms, checked via `std.sys.Clock.wall()` at each host call). A deadline breach raises `lua.Error { kind: .Limit, message: "EXT_LIMIT_EXCEEDED: ..." }` (uncatchable by Lua `pcall`/`xpcall`); the run fails with `EXT_LIMIT_EXCEEDED` and the VM is discarded. No wall-clock preemption inside a single `Vm.run`.
- Provisional limits: `max_steps: 200_000`, `max_depth: 80`, `max_tables: 4_096`, `max_mem_bytes: 8_388_608` (8 MiB). Tune with measurements: infinite-loop fixture must cut quickly (target ≤ 250 ms wall-clock) while typical fixtures finish well within budget and ≤ 5 ms p95. Constants live in the adapter/domain and are documented.
- This layered choice (deterministic budget + host deadline) was preferred over wall-clock preemption for zero per-run overhead, deterministic tests, portability, and no thread/FFI complexity; a process-level watchdog can be revisited in Phase 3 if extensions perform blocking host work.

### 8. SQLite schema and storage isolation

- Add `ext_storage(ext_id TEXT NOT NULL, key TEXT NOT NULL, value TEXT NOT NULL, PRIMARY KEY(ext_id, key))` to the existing `bloodstream.db` schema; update `meta.schema_version` to `2` using an additive `CREATE TABLE IF NOT EXISTS` plus idempotent update so existing V0.1 databases migrate without data loss. Data dir `0700`, DB file `0600` (existing rules/helpers).
- Storage operations open the DB per call (consistent with existing `SqliteUsageStore`) and scope every statement by `ext_id` from the host layer; keys/values must be valid UTF-8 strings; invalid types fail `EXT_SCRIPT_ERROR`. Values survive `kill -9` and app restart. `BLOODSTREAM_DATA_DIR` isolates tests/benchmarks.
- **Alternative considered:** per-extension files under `extensions/<id>/storage.json`. Rejected: SQLite already exists in the engine, gives atomic upserts, and tests the approved schema path.

### 9. Shell rendering and effects

- DTOs: extend `AppResult`/query item handling with `kind`; add `ExtensionRunResult` (`view`, `effects`), `ExtensionView` (`toast`/`text`/`list`), `ExtensionViewItem`, `ExtensionEffect`; parse JSON-RPC error `code` + `message` so the panel can show a readable message (strip/retain symbolic code).
- `PanelController.activateSelected`: if selected item `kind == "extension"`, parse `extension:<extensionId>:<commandId>`, call `runExtension`; keep panel visible while running. On success: execute `effects` in order — `clipboard.write` sets `NSPasteboard.general` (clear + setString), `toast` shows a visible toast inside the panel — then display `view` (toast/text/list). On error: show an inline error banner/toast inside the panel (not a blocking modal alert) so panel remains usable; `Esc` hides/clears; next query clears extension output.
- List rows show title/subtitle; text view shows text; both are read-only in V0.2. Extension command rows use a system symbol icon distinct from app icons. All extension rows, views, toasts, and errors set accessibility labels/roles; VoiceOver smoke is part of the human checklist.
- App items keep existing `action.run`/launch/hide behavior. `EngineClient.runExtension` correlates by request id through the existing pending-request map (out-of-order safe).
- Swift tests cover DTO decoding (view/effects/error), id parsing, and error-code mapping (no UI automation needed).

### 10. Measurements and verification method

- **Verification mapping:**
  - Manifest discovery/validation, searchable commands, host functions, permissions, sandbox subset, limits, lifecycle, storage, latency → `specs/lua-extensions/spec.md`: Blood unit/adapter tests (fixtures/temp dirs/fake storage/clock), RPC contract fixtures, benchmark script, human demo.
  - `extension.run`, error codes, concurrency, stdout purity → `specs/engine-rpc/spec.md`: engine RPC tests (including concurrent ping/query during in-flight infinite run) and `scripts/smoke_rpc.sh` update.
  - Query item schema/ranking/limit → `specs/app-search/spec.md`: engine query tests with fake catalog/ranker + extension catalog.
  - Panel rendering/effects/errors/VoiceOver → `specs/launcher-panel/spec.md`: Swift unit tests + manual human checklist (window/UI interaction cannot be automated in this environment).
- **Benchmark method:** `.local/spikes/v0.2-lua-host/scripts/bench_v0_2.sh` builds the release engine, invokes `bench/v0_2_lua_bench.swift` (new harness alongside `bench/v0_1_rpc_bench.swift`) with a temp data/extensions dir, performs handshake, then:
  - Warm `extension.run` on `com.bloodstream.fixtures.hello/hello` (includes storage get/set + toast effect + log) and `patterns`, N=1000 (or ≥ 500) iterations, discarding warmup; record p50/p95/p99 ms and max.
  - Cold path: N=20 engine launches, handshake, first `extension.run`; record p50/p95 separately.
  - Infinite-loop cut time: measure wall-clock until `EXT_LIMIT_EXCEEDED` for `infinite`, N=20; record max.
  - Permission denial and sandbox error path checks.
  - Supporting stress: N=2,000 mixed runs across > LRU-max extensions (or repeated error/reload) with engine RSS check before/after to confirm bounded residency; no long unattended UI soak.
  - Raw JSON/JSONL in `.local/bench/`; aggregates + method + machine/macOS/Blood/build mode in `bench/results/YYYY-MM-DD-v0-2-lua-host.md`.
- **Human checklist (documented in `.local/spikes/v0.2-lua-host/README.md` and `docs/spikes/poc-report.md`):** install fixtures via `demo_v0_2.sh`; open panel; search `hello` → run → toast/list view; `copy` → clipboard paste check; run `hello` twice and after engine kill/restart → count persists; compare `hello` vs `copy` storage isolation; `denied` → visible permission error; `sandbox` → visible sandbox error; `infinite` → visible limit error quickly and panel/engine still answer `term`; `patterns` → text view; `crash` → visible script error; V0.1 app search/open/panel/VoiceOver still work; Esc/outside click/focus still work.

## Risks / Trade-offs

- **`pkg/lua` is early and pure-Blood** → pin Blood 0.0.26, lock `lua` dep, cover subset with fixtures, keep adapter boundary so a future fix/swap stays contained; if a blocking defect appears, record H3 fail/fallback per ADR-0002 rather than silently rewriting accepted ADR.
- **Step budget vs wall-clock variance** → calibrate `max_steps` and limits on the reference machine; measure infinite-loop cut time; keep host deadline checks; document that CPU contention can stretch wall-clock.
- **Persistent VM state/leak over weeks** → bounded LRU/TTL, discard on error, periodic `collect`, memory limits per VM, stress test + RSS check; storage remains durable state.
- **Global extension-run mutex serializes extension commands** → acceptable for V0.2 fixtures and keeps VM cache/effects safe; query/ping remain concurrent; revisit per-extension locking when extensions become heavy (Phase 3).
- **Blocking panel query while extension runs** → engine step budget bounds the wait; Swift call is async; panel stays visible and errors are inline; human checklist verifies responsiveness. If a slow fixture blocks the single Swift callback queue, note in limitations.
- **Inline UI work adds scope** → minimal read-only views (`toast`/`text`/`list`), inline error banner/toast, system symbol icon; no forms/actions/async events.
- **Fixture manifests treated as granted** → explicitly documented V0.2 limitation; consent UI remains Phase 3.
- **Doc/evidence drift** → tasks require ROADMAP/FEATURES/DESIGN/poc-report/bench results updates before closing; V0.1 benchmarks rerun or spot-checked to prove regressions absent.

## Migration Plan

- Rollout: add `lua` dependency and lockfile update; extend schema additively (`CREATE TABLE IF NOT EXISTS`, schema_version 2); install V0.2 fixtures via demo script into `<data_dir>/extensions`; rebuild/re-sign spike app with `build_run.sh --no-open`.
- Rollback: remove fixture folders from `<data_dir>/extensions`; revert engine/shell changes and `ext_storage` table can remain harmlessly or be dropped in a temp/spike data dir; V0.1 data (`usage`) is unaffected by additive schema.
- No product-path migration; Phase 0 spike is disposable and V0.1 remains green throughout.

## Open Questions

None blocking for V0.2. Deferrable: real permission consent UX, async `loading`+event transport, list-action interactions, automatic background TTL sweeping (V0.2 sweeps on run boundaries), and per-extension locking are for later phases and do not change the V0.2 specs or approach.
