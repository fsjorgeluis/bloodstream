# DESIGN — Bloodstream

> Last updated: 2027-01-01 · Status: draft v0.2 (vertical-slice delivery)
> Related docs: [ROADMAP.md](ROADMAP.md) · [FEATURES.md](FEATURES.md) · [adr/](adr/README.md)

## 1. Overview and principles

Bloodstream is a macOS launcher made of:

- **Swift shell** (`Bloodstream.app`): everything that touches macOS and the panel UI.
- **Blood engine** (`bloodstream-engine`): indexing, fuzzy search, calculator, storage, Lua extension
  host, and the optional AI provider bridge.
- **Lua extensions**: isolated scripts with explicit permissions and declarative UI.

Principles:

1. **Keyboard first**: everything is operated by typing; the mouse is optional.
2. **Local-first**: no accounts, no cloud, no telemetry (ADR-0007).
3. **Latency is a feature**: measure in every slice before optimizing (starting with V0.1; §14).
4. **Least privilege**: Swift has what macOS requires; Lua has no system access; Blood avoids FFI
   unless justified.
5. **Validate the thesis first**: disposable spikes and gates before product code (ADR-0005).
6. **Independent implementation**: no third-party code, assets, icons, or text copied.

## 2. Component view

```mermaid
flowchart LR
    U[User] -->|hotkey / text| S["Bloodstream.app<br/>Swift · AppKit/SwiftUI"]
    S -->|JSON-RPC 2.0 · NDJSON · stdio| E["bloodstream-engine<br/>Blood"]
    E --> IDX["Index<br/>apps · files"]
    E --> FZ["pkg/fuzzy"]
    E --> DB[("bsqlite<br/>usage · clipboard · snippets<br/>quicklinks · extensions · AI history")]
    E --> LUA["Lua host<br/>pkg/lua"]
    LUA --> EXT["Extensions<br/>isolated Lua 5.1"]
    E -->|subprocess, optional| AI["Configured AI provider<br/>OpenCode · Claude · Gemini · custom"]
    E -.->|optional| MCP["MCP servers<br/>pkg/mcp"]
    S <--> PB["NSPasteboard"]
    S --> AU["Accessibility / TCC"]
    S --> WS["NSWorkspace<br/>apps · icons · open"]
```

Typical flow (hotkey → results):

```mermaid
sequenceDiagram
    participant U as User
    participant S as Swift Shell
    participant E as Blood Engine
    participant L as Lua (if applicable)
    U->>S: ⌥Space
    S->>S: show non-activating panel (≤ 50 ms)
    U->>S: "term"
    S->>E: {"method":"query","params":{"text":"term","limit":20}}
    E->>E: fuzzy over apps/commands + usage ranking
    E-->>S: results
    S->>S: render list (icons via NSWorkspace)
    U->>S: ↵
    S->>E: {"method":"action.run","params":{"id":"app:...","action":"open"}}
    E-->>S: ok (or path to open)
    S->>S: hide panel and open the app
```

## 3. Key decisions

| Topic | Decision | ADR |
|-------|----------|-----|
| Responsibility split | Swift = macOS shell/UI; Blood = engine | [ADR-0001](adr/0001-hybrid-swift-blood-architecture.md) |
| Extensions | Sandboxed Lua with own declarative API | [ADR-0002](adr/0002-sandboxed-lua-extensions.md) |
| AI | Optional; provided by the user's own tool/plan, no keys owned by Bloodstream | [ADR-0003](adr/0003-user-provided-ai-providers.md) |
| IPC | JSON-RPC 2.0 over stdio (NDJSON); engine as child process | [ADR-0004](adr/0004-jsonrpc-stdio-sidecar.md) |
| Work process | Phase 0 thesis validation with a gate | [ADR-0005](adr/0005-validate-thesis-first.md) |
| Panel UI | **Swift/AppKit** (Option A; decided from V0.1 evidence) | [ADR-0006](adr/0006-panel-ui.md) (accepted) |
| Privacy | Local-first, no accounts, no telemetry | [ADR-0007](adr/0007-local-first-no-telemetry.md) |
| Engine internals | Hexagonal (ports and adapters); extensions are plug-ins behind a permission-enforcing host adapter | [ADR-0008](adr/0008-hexagonal-architecture.md) |
| Delivery | Vertical slices (lego tower); every merged slice ends in a human-verifiable capability | [ADR-0009](adr/0009-vertical-slices.md) |
| Product versioning & package layout | Single Blood package with ring namespaces; UTC calendar product version (numeric for Apple bundle metadata); independent integer SQLite schema version | [ADR-0011](adr/0011-product-versioning-engine-layout-and-toolchain-pin.md) |
| Shell settings and Spotlight handoff | Shell-owned atomic preferences; guided user-controlled Spotlight shortcut change | [ADR-0012](adr/0012-shell-settings-ownership.md) |

## 4. Swift shell (`apps/macos/`)

Responsibilities (what Blood should not do):

- **App lifecycle**: `NSApplication`, `NSStatusItem` (menu bar icon), launch at login
  (`SMAppService`), app menu.
- **Global hotkey**: `RegisterEventHotKey` (Carbon) or equivalent; hot-reload on settings change.
  One default hotkey (show/hide panel) and optional per-command hotkeys.
- **Launcher panel**: `NSPanel` with `.nonactivatingPanel`, `canBecomeKey = true`,
  `collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]`, level above the menu
  bar. Appears on the screen under the cursor (or active screen), hides on focus loss (`Esc`, click
  outside). **May change per ADR-0006.**
- **Text input**: `NSTextField`/SwiftUI with full IME support (accents, Spanish, emoji), `⌘K` for
  actions, arrows, `↵`, `Tab`, `Esc`.
- **Clipboard**: `NSPasteboard.general.changeCount` polled at ≤ 2 Hz (or 0.5 s) on a lightweight
  timer; ignores items with `org.nspasteboard.ConcealedType`, `TransientType`,
  `AutoGeneratedType`; sends `clipboard.ingest` to the engine; writing is done by Swift.
- **macOS integration**: `NSWorkspace` (list/open apps, icons by bundle id), activate running apps,
  reveal in Finder, TCC permissions (`AXIsProcessTrusted`, Full Disk Access), paste into the active
  app (snippets), read the active selection (AI context, Phase 4).
- **Settings**: accessible preferences window (`Settings`) with Appearance, Startup, and Shortcuts
  sections; V1.3 shell shortcut and appearance preferences are persisted in the atomic,
  permission-limited file defined by ADR-0012. Login state comes from `SMAppService.mainApp`; later
  engine-owned settings may include hotkey,
  theme, clipboard limits, AI provider configuration (paths, command templates, default
  provider/model), etc.
- **Engine client**: launches `bloodstream-engine` as a child process, speaks JSON-RPC over
  stdin/stdout, correlates `id`, handles notifications, restarts the process if it dies, logs to
  stderr.
- **Declarative view rendering**: receives `ui.render` from the engine (Lua extensions) and renders
  it with native components (list, detail, form, toast, actions).

Modules (under `apps/macos/Sources/`): `App/`, `EngineClient/`, `Panel/`, `Hotkey/`, `Clipboard/`,
`Settings/`, `Permissions/`, `Views/`; `Updater/` is added in Phase 6 (own ad-hoc updater:
Ed25519-signed release manifest, verified zip, atomic bundle replace, relaunch; no Sparkle). The
shell is a driving adapter outside the engine and is deliberately **not** fully hexagonal: protocol
seams only where tests need them (ADR-0008).

Visual language, design tokens, panel anatomy, UI copy, and appearance preferences are defined
separately in [UI_DESIGN.md](UI_DESIGN.md) ("pulse / stream"); it is the single source of truth for
everything visual in `apps/macos/`.

## 5. Blood engine (`engine/`)

CLI binary written in Blood as a single package (`engine/package.blood`, versioned per
[ADR-0011](adr/0011-product-versioning-engine-layout-and-toolchain-pin.md)). No UI. A single stdin reader loop
dispatches requests to tasks; queries should answer in arrival order without blocking. Logs go to
**stderr** (never stdout, which is the RPC channel).

The engine follows a **hexagonal (ports and adapters) architecture**; see
[ADR-0008](adr/0008-hexagonal-architecture.md) and [section 5.1](#51-hexagonal-architecture-ports-and-adapters).

### 5.1 Hexagonal architecture (ports and adapters)

`engine/` is one Blood package (`package.blood` + `package.lock`) whose folders and namespaces
mirror the hexagonal rings ([ADR-0008](adr/0008-hexagonal-architecture.md),
[ADR-0011](adr/0011-product-versioning-engine-layout-and-toolchain-pin.md)):

```
engine/
  package.blood  # bloodstream_engine, version 2027.102.0-beta.0, entry app.main, toolchain 0.0.30
  package.lock   # pinned Blood deps (V1.1: fuzzy + bsqlite)
  core/
    domain/      # namespace bloodstream_engine.core.domain — entities, value objects, pure policies (no I/O)
    ports/       # namespace bloodstream_engine.core.ports — capability contracts owned by the core
    usecases/    # namespace bloodstream_engine.core.usecases — application services
  adapters/
    inbound/
      rpc/       # namespace bloodstream_engine.adapters.inbound.rpc — JSON-RPC 2.0 over NDJSON stdio
    outbound/
      sqlite/    # namespace bloodstream_engine.adapters.outbound.sqlite — bsqlite store
      search/    # namespace bloodstream_engine.adapters.outbound.search — FuzzyRanker (pkg/fuzzy)
      index/     # namespace bloodstream_engine.adapters.outbound.index — app scanner
  app/           # namespace bloodstream_engine.app — composition root, starts the RPC loop
  tests/         # RPC contract fixtures and integration tests
```

V1.1 product ports are `AppCatalog`, `Ranker`, and `UsageStore`; the package wires only
`IndexedCatalog`, `FuzzyRanker`, and `SqliteUsageStore`. Later slices add their own adapter
folders (`adapters/outbound/lua`, `ai`, `system`, file index) only when they need them
(ADR-0009). Namespaces follow the folder rings even though Blood does not require it; the
dependency rule (adapters → core, core → nothing outward, `app/` → both) remains a review rule
(`blood map --deps` / `blood lint`). A multi-package workspace is deferred until engine scale
justifies it (ADR-0011).

| Ring | Contents | Responsibility |
|------|----------|----------------|
| `core/domain/` | Entities, value objects, pure policies | Ranking rules, calculator parsing, clipboard rules, extension manifest model, view-model data types. Uses no OS services. |
| `core/ports/` | `Store`, `Ranker`, `SearchIndex`, `ExtensionHost`, `AiProviders`, `FileWatcher`, `Clock`, `ProcessRunner`, `UiSink`, inbound use-case boundaries | Declared with Blood service/layer contracts and `needs`/`provide`. Ports are **capabilities**, not one port per function. |
| `core/usecases/` | Query, run action, calculate, clipboard ingest/search, snippets, quicklinks, run extension command, ask AI | Orchestrates domain + outbound ports; knows nothing about JSON-RPC, SQL rows, Lua values, or provider output formats. |
| `adapters/inbound/rpc/` | NDJSON framing, JSON-RPC 2.0 parsing/validation, DTO translation, dispatch, errors, `system.hello` | Translates protocol messages to/from use-case calls. The only adapter that knows JSON-RPC. |
| `adapters/outbound/sqlite/` | `SqliteStore` (`bsqlite`) | Implements `Store`: `usage`, `clipboard`, `snippets`, `quicklinks`, `settings`, `ext_storage`, `chat_history`. Versioned schema with migrations. |
| `adapters/outbound/lua/` | `LuaExtensionHost` (`pkg/lua`) | Implements `ExtensionHost`: manifest loading, VMs, host functions, permission guard, limits, UI events. |
| `adapters/outbound/ai/` | One provider adapter per technology + generic command template | Implements `AiProviders`: detection, streaming, cancellation, timeout. |
| `adapters/outbound/search/` | `FuzzyRanker` (`pkg/fuzzy`) | Implements `Ranker`: fuzzy score + usage frequency/recency + per-kind boosts (ranking policy lives in core). |
| `adapters/outbound/index/` | App scanner, file index, `FsWatcher` (`pkg/watch`) | Implements `SearchIndex`/`FileWatcher`: scans `/Applications`, `~/Applications`, `/System/Applications`; Phase 5 file names. |
| `adapters/outbound/system/` | `Clock`, `ProcessRunner` | OS/process utilities behind ports. |

**Dependency rule:** adapters → core; core → nothing outward; `app/` → both. Domain types never
depend on RPC DTOs, SQL rows, Lua values, or provider JSON — boundary adapters translate.

**Extensions are not ports or adapters themselves.** They are third-party plug-ins executed by the
`LuaExtensionHost` adapter behind the `ExtensionHost` port. Every host function exposed to Lua maps
to a core capability and passes a permission guard in the adapter (`ui`, `storage`, `clipboard.*`,
`net.http` with domain allowlist, `fs.read`, `ai.provider`, `open.url`). Lua never gets direct OS,
network, or filesystem access.

Blood conventions:

- Declare effects with `needs { ... }` and errors with `fails { ... }`; use `provide` in tests to
  replace FS/clock/network and keep tests deterministic (`blood test`).
- Ports are Blood service/layer contracts; fake adapters live with tests, not in production
  packages. Adapters are named `<Technology><Capability>` (e.g. `SqliteStore`, `FuzzyRanker`,
  `LuaExtensionHost`, `OpencodeProvider`).
- Unit tests are colocated as `*_tests.blood`; contract and integration tests live in
  `engine/tests/`.
- Linear data/tokens where applicable; zero `unsafe`; FFI only if H2 requires it and with an ADR.
- Pin the project's Blood compiler version (upgrading is an explicit per-phase task).

### Data model (local SQLite)

Path: `~/Library/Application Support/Bloodstream/` (directory permissions `0700`; database file
`0600`; overridable with `BLOODSTREAM_DATA_DIR` for tests/benchmarks). The product V1.1 database
contains only `meta` and `usage` with integer `meta.schema_version` `1` (independent of calendar
product versions per [ADR-0011](adr/0011-product-versioning-engine-layout-and-toolchain-pin.md)); a database
with a newer `schema_version` is rejected at startup with a stderr diagnostic and non-zero exit.
The tables below beyond `meta`/`usage` are planned for later slices and are not part of V1.1.

| Table | Content | Notes |
|-------|---------|-------|
| `meta` | schema version, app/engine version | product V1.1 starts at integer `schema_version` `1`; migrations are additive integers |
| `usage` | `item_id`, `last_used`, `count` | ranking (usage-aware ranking deferred to V1.5; V1.1 persists only) |
| `clipboard` | `id`, `kind`, `text`, `blob_path?`, `hash`, `created_at`, `pinned` | hash dedupe; no confidential items; configurable retention |
| `snippets` | `id`, `keyword`, `title`, `body`, `updated_at` | placeholders in `body` |
| `quicklinks` | `id`, `keyword`, `title`, `template` | URL templates |
| `ext_storage` | `ext_id`, `key`, `value` | Phase 3: per-extension namespace; `PRIMARY KEY(ext_id, key)`; additive migration from product schema 1 |
| `extensions` | `id`, `path`, `enabled`, `granted_permissions` | granted permissions |
| `chat_history` | `id`, `title`, `provider`, `model`, `messages_json`, `created_at` | Phase 4; deletable |
| `file_index` | file name index (or separate file) | Phase 5 |

Large blobs (clipboard images) live in `blobs/` named by hash; the database stores only a
pointer. Nothing leaves the machine.

## 6. Shell ↔ engine protocol

**Transport:** the shell launches the engine as a child process and speaks over `stdin`/`stdout`
with **one line = one JSON message** (NDJSON), JSON-RPC 2.0. `stderr` = logs. ADR-0004.

- Shell requests carry an `id`; the engine may answer out of order.
- Notifications (no `id`) in both directions for events (streaming, extension views).
- `system.hello` is mandatory at startup: `{ "protocol": 1, "engineVersion": "...", "bloodVersion": "..." }`;
  if the major protocol version does not match, the shell shows an error and stops.
- Messages larger than 1 MB: binary data (icons, images) does not travel over RPC; the engine
  returns paths/hashes and Swift reads the file or uses `NSWorkspace`.

Initial methods (draft; frozen at the end of Phase 1):

| Method | Direction | Params | Result |
|--------|-----------|--------|--------|
| `system.hello` | S→E | `{protocol, shellVersion}` | `{protocol, engineVersion, bloodVersion}` |
| `query` | S→E | `{text, limit?, scope?}` | `{items:[{id, kind, title, subtitle, path?, bundleId?, score, actions[], defaultAction}]}` |
| `action.run` | S→E | `{id, action, args?}` | `{effect: {kind:"open"|"reveal"|"copy"|"paste"|"url"|..., value}}` (the shell performs macOS actions) |
| `calc.eval` | S→E | `{expr}` | `{value, display}` or error |
| `clipboard.ingest` | S→E | `{kind, text?, hash, ts}` | `{ok}` |
| `clipboard.search` | S→E | `{text, kind?, limit?}` | `{items}` |
| `ext.run` | S→E | `{commandId, input?}` | `{sessionId}` + initial view via `ui.render` |
| `extension.run` | S→E | `{extensionId, commandId}` | `{view?, effects:[{kind, value}]}` (V0.2 spike; views `toast`/`text`/`list`; ordered effects `clipboard.write`/`toast`, shell executes them) |
| `ext.event` | S→E | `{sessionId, event}` | `{ok}` (next view via `ui.render`) |
| `ai.providers.list` | S→E | `{}` | `{providers:[{id, name, available, models?}]}` (optional; may be cached from settings) |
| `ai.ask` | S→E | `{prompt, context?, provider?, model?}` | `{requestId}` (stream via notifications) |
| `ai.cancel` | S→E | `{requestId}` | `{ok}` |
| `ui.render` | E→S (notif.) | `{sessionId, view}` | — |
| `toast` | E→S (notif.) | `{text, style?}` | — |
| `ai.delta` / `ai.done` / `ai.error` | E→S (notif.) | `{requestId, ...}` | — |

V1.1/V1.2/V1.3 product surface (protocol version `1`, `engineVersion` `2027.102.0-beta.0`, Blood
`0.0.30`): exactly `system.hello`, `system.ping`, `query`, and `action.run`. `query` accepts
`{text: string, limit?: int}` (limit clamped `1..20`, default `20`, empty/whitespace text returns
`{items:[]}`) and returns application items (`id: "app:<absolute-path>"`, `kind: "app"`, `title`,
`subtitle`, `path`, numeric `score`, `actions: ["open"]`, `defaultAction: "open"`) plus a leading
calculator item when a complete recognized expression or supported phrase is entered; no icons or
binary data cross RPC. Unknown methods — including `extension.run` and `ai.*` — return `-32601`;
invalid params `-32602`; parse errors `-32700`; invalid requests `-32600`; missing app path
`-32001` (`App not found`); storage/internal failures `-32603` (`Internal error`). The engine
stays alive after errors, dispatches requests concurrently, and writes responses through one
serialized stdout writer (ids preserved, responses may be out of order). The Phase 0 spike
sections below are historical validation records for V0.2/V0.3 capabilities that return with
their product slices (Phase 3/Phase 4).

### V1.2 calculator policy and query item

The calculator is a pure `engine/core/domain` capability. It parses a fixed expression grammar and
supported Spanish/English phrases locally, including Spanish trig names such as `seno`, `coseno`,
`tangente`, and `arcotangente`; it does not use `eval`, AI, or network access. Query
recognition requires a calculator vocabulary token stream and a calculator signal. Complete
successes and complete parse/evaluation errors lead the `query` items; end-of-input incomplete
expressions produce no calculator item, and ordinary text/unknown identifiers retain app search.

Calculator success items use `id: "calc:<canonical-expression>"`, `kind: "calculator"`, canonical
formatted `title` and `copyValue`, canonical `subtitle`, empty `path`, score `0`, actions `["copy"]`,
`defaultAction: "copy"`, and `status: "ok"`. Error items use
`id: "calc:error:<canonical-expression>"`, `status: "error"`, a readable title, no copy value or
actions. The total requested/default query limit includes the calculator item; app ranking remains
unchanged underneath it. The shell owns locale display formatting and clipboard writes.

The engine accepts finite results with zero or `1e-9 ≤ |x| < 1e15`, rounds to 12 significant
decimal digits half away from zero, and emits plain dot-decimal copy text without grouping or
exponents. It strips trailing fractional zeroes and renders negative zero as `0`. Values outside
that range are calculator overflow errors. V1.2 returns numeric scalar results; symbolic calculus
and graphing are deferred as possible future enhancements if graphing becomes a product goal.

V0.2 spike additions (protocol version remains `1`, `engineVersion` `0.2.0-spike`):

- `extension.run` validates string `extensionId`/`commandId` (`-32602` otherwise) and preserves
  request ids. Success result carries `effects` (always present, ordered, possibly empty) and an
  optional declarative `view` (`{type:"toast", text}`, `{type:"text", text}`, or
  `{type:"list", items:[{id, title, subtitle?}]}`). Effects are applied by the shell only when the
  run succeeds; failing runs return no partial effects.
- Extension application error codes: `-32010 EXT_PERMISSION_DENIED`, `-32011 EXT_SCRIPT_ERROR`,
  `-32012 EXT_LIMIT_EXCEEDED`, `-32013 EXT_NOT_FOUND`; extension storage (SQLite) backend failures
  map to the existing `-32603 Internal error` (same as `action.run` storage failures) with no
  effects even if Lua catches the host error with `pcall`.
- `query` includes extension command items alongside apps (`id: "extension:<extId>:<commandId>"`,
  `kind: "extension"`, `title`, `subtitle` = extension name, `path` = extension folder path, numeric
  `score`, `actions: ["run"]`, `defaultAction: "run"`); combined results share the default 20/smaller
  `limit` cap.
- Requests still dispatch concurrently: `extension.run` serializes runs inside the Lua host while
  `system.ping`, `query`, and `action.run` do not take that mutex and remain responsive. stdout
  remains JSON-RPC only; extension logs/`print`/diagnostics go to stderr.

V0.3 spike additions (protocol version remains `1`, `engineVersion` `0.3.0-spike`, Blood
`0.0.26`):

- **Provider configuration (read-only):** optional JSON `schema: 1` at
  `BLOODSTREAM_AI_CONFIG` or `<data_dir>/ai.json` (missing file = zero providers; the engine
  never creates/writes it). Top-level `defaultProvider?` and `providers[]`; each entry has unique
  non-empty `id`, `type` (`"opencode"`/`"command"`), optional `enabled` (default `true`),
  `name`, `model`, `timeoutMs` (positive ms, default `60000`); OpenCode optional `path`;
  command required non-empty string `command[]`, optional unique `models[]`. Malformed file-level
  JSON/schema yields zero providers + stderr diagnostic; invalid entries/duplicate ids skip only
  that entry. Config is re-read for each `ai.providers.list`/`ai.ask`/selection call. Discovery
  resolves explicit paths or known OpenCode install locations (`~/.opencode/bin/opencode`,
  `/opt/homebrew/bin/opencode`, `/usr/local/bin/opencode`) then engine `PATH`, and command
  executables via explicit path or `PATH`; unavailable enabled providers are listed as
  `available: false` and never spawned. The spike captures the environment snapshot at
  composition and expands `~/` with `HOME`.
- **`ai.providers.list`:** params omitted/`null`/object; other JSON types `-32602`. Result
  `{providers:[{id, name, available, models?:[{id, name?}]}]}` in configuration order for enabled
  providers only. Command models come from configured `models`; OpenCode models are enumerated
  via a short bounded `opencode acp` session (cap `min(timeoutMs, 10000 ms)`) without prompting
  and omitted on enumeration failure. `models` is omitted when not exposed.
- **`ai.ask`:** params `{prompt, provider?, model?}` (object; non-empty string prompt; string
  provider/model; other/non-object params `-32602`). Selection/availability failure or shutting
  down returns synchronous `-32020 AI_NOT_CONFIGURED` with no notifications/spawn; model
  acceptance and runtime errors are decided inside the accepted request. Success returns
  `{requestId}` (`ai-<n>` monotonic) before streaming ordered `ai.delta {requestId, text}`
  notifications and exactly one terminal `ai.done {requestId}` (normal),
  `ai.done {requestId, cancelled:true}` (cancel), or
  `ai.error {requestId, code:-32021, message:"AI_PROVIDER_FAILED"}` /
  `ai.error {requestId, code:-32022, message:"AI_TIMEOUT"}` (no raw provider output in errors).
  Model rejection for OpenCode or command templates is terminal `AI_PROVIDER_FAILED` (never
  synchronous). Requests run concurrently in their own task/process with independent ids.
- **`ai.cancel`:** params `{requestId}` non-empty string (`-32602` otherwise); active →
  `{ok:true}` and the request ends with one cancelled `ai.done`; unknown/already terminal →
  `{ok:false}` with no notification.
- **Provider contracts:** OpenCode invokes `<path> acp` in `<data_dir>/ai-work` (lazily `0700`)
  over NDJSON JSON-RPC 2.0: `initialize` → `session/new` (`cwd`, `mcpServers:[]`) → optional
  `session/set_config_option` model selection → `mode=plan` (read-only) → `session/prompt`;
  streams `session/update` `agent_message_chunk` text only (thoughts/unrelated updates ignored);
  `end_turn` = done, `cancelled` = cancelled; cancellation sends `session/cancel` with bounded
  grace then best-effort `session/delete`; timeout/shutdown abort immediately without session
  cleanup. Command-template spawns the configured argv directly (no shell), substitutes exact
  `{model}`/`{prompt}` placeholders, sends prompt via stdin when `{prompt}` is absent, enforces
  model-template compatibility (`AI_PROVIDER_FAILED` without spawning), streams incremental UTF-8
  stdout, maps non-zero/invalid UTF-8/spawn/read failures to `AI_PROVIDER_FAILED`, and discards
  stderr (`Stream.Null`). Both use bounded interruptible `write_some` loops (never blocking
  `write_all`), an OS timeout backstop, `stderr: Null`, process groups, and unconditional
  `IoChild.abort()` on every terminal path (including normal completion) so children/grandchildren
  are reaped. On stdin EOF the engine calls `cancel_all` before joining request tasks so active
  asks and model enumerations abort/reap and exit promptly.
- **Privacy/non-persistence:** no credentials/auth files read or stored; child environment
  inherited untouched; no prompt/response/secret/provider stderr logging or persistence; no AI
  SQLite tables or history in this slice. **Tested contracts:** OpenCode v2.6.7 (macOS arm64,
  live check) and local deterministic fixtures for both adapters; command-template has no live
  second provider yet (H4 accepted via explicit fallback decision: OpenCode live + command-template fixture; second real provider deferred). **Limitations:** availability means
  executable present (not authenticated
  or network-ready); model listing spawns a short ACP process; abrupt `SIGKILL`/power loss may
  leave an own-group provider child; only engine/RPC surface exists (no Swift panel/AI UX,
  settings screen, history/context, MCP, or `ai.ask` Lua host function yet).

Example:

```json
{"jsonrpc":"2.0","id":7,"method":"query","params":{"text":"term","limit":20}}
{"jsonrpc":"2.0","id":7,"result":{"items":[{"id":"app:/System/Applications/Utilities/Terminal.app","kind":"app","title":"Terminal","subtitle":"Utilities","path":"/System/Applications/Utilities/Terminal.app","bundleId":"com.apple.Terminal","score":0.94,"actions":["open","reveal"],"defaultAction":"open"}]}}
```

Errors: standard JSON-RPC codes (`-32601` unknown method, `-32602` invalid params) plus
application codes `-32000..-32099` (e.g. `ENGINE_BUSY`, `EXT_PERMISSION_DENIED`,
`AI_NOT_CONFIGURED`, `AI_PROVIDER_FAILED`).

## 7. Lua extensions

> **Product scope:** Lua extensions are not part of the V1.1 product baseline; the host,
> search rows, storage, and RPC return with Phase 3 slices. The contract below and the V0.2
> spike implementation notes are retained as validated Phase 0 history.

See [ADR-0002](adr/0002-sandboxed-lua-extensions.md). Proposed format:

```
extensions/my-extension/
  manifest.json
  main.lua
  lib/            (optional)
```

`manifest.json`:

```json
{
  "schema": 1,
  "id": "com.example.converter",
  "name": "Converter",
  "version": "0.1.0",
  "runtime": "lua",
  "permissions": ["ui", "storage", "clipboard.read"],
  "network": [],
  "commands": [
    { "id": "convert", "title": "Convert units", "keywords": ["conv"], "mode": "view", "entry": "main.lua" }
  ]
}
```

`main.lua` (preliminary API, frozen in Phase 3):

```lua
local bs = require("bloodstream")

bs.command("convert", function(ctx)
  local n = (bs.storage.get("count") or 0) + 1
  bs.storage.set("count", n)
  return {
    type = "list",
    items = {
      { id = "1", title = "10 km → 6.21 mi", subtitle = "length", actions = {
          { title = "Copy", effect = { kind = "copy", value = "6.21 mi" } }
      } }
    }
  }
end)
```

Host design rules:

- **Permissions** declared in the manifest and granted by the user (shown before enabling or on
  first use). Enforced in host functions (`lua.Host`), never trusting Lua. Planned permissions:
  `ui`, `storage`, `clipboard.read`, `clipboard.write`, `net.http` (with `network` as domain
  allowlist), `fs.read` (declared paths), `ai.provider`, `open.url`.
- **Isolation**: one `lua.Vm` per extension (or per command session), no access to `io`, `os`, or
  files outside the extension; `limits` on steps and memory; host-side time-based cancellation; no
  FFI. A script that fails or hits limits returns an error to the UI and its VM is discarded; the
  engine stays alive.
- **Declarative UI**: Lua returns a view tree (`list`, `detail`, `form`, `toast`) and the host
  renders it. Actions (`copy`, `open`, `paste`, `refresh`, `submit`, `push`, `pop`) are executed by
  the host after a user gesture. No HTML/JSX.
- **V0.2 implementation subset (frozen for the spike, validated in H3):** manifest `schema: 1`
  with `id`, `name`, `version`, `runtime: "lua"`, `permissions`, and non-empty `commands`
  (`id`, `title`, `keywords`, relative `entry` inside the extension folder); invalid manifests are
  skipped with stderr diagnostics and a missing extensions directory means zero extensions. The
  host prelude builds `bs.*` from flat registered host functions (`bs.log`, `bs.storage.get`,
  `bs.storage.set`, `bs.clipboard.write`, `bs.ui.toast`) and hides `__bs_*`. `storage` requires the
  `storage` permission, `clipboard.write` requires `clipboard.write`, `ui` requires `ui`; `log`
  requires none. Checks run before any side effect/effect append; denied calls raise catchable
  `EXT_PERMISSION_DENIED`; wrong argument types/counts or invalid UTF-8 raise
  `EXT_SCRIPT_ERROR`; effects are collected in call order and returned to the shell only on
  success. V0.2 treats manifest-declared permissions as granted (no consent UI yet; Phase 3).
  Supported views are `toast`, `text`, and `list`; unsupported/invalid shapes fail with
  `EXT_SCRIPT_ERROR`.
- **Shell rendering (V0.2):** the engine returns declarative views/effects only; the Swift shell
  renders extension command rows with a distinct non-app indicator, dispatches `extension.run` on
  Enter, keeps the panel open while running, executes effects in order (`NSPasteboard` write for
  `clipboard.write`, visible toast for `toast`), renders read-only `toast`/`text`/`list` views,
  shows readable inline errors for permission/script/limit failures, and exposes accessibility
  labels/roles for rows, views, toasts, and errors. The next query clears extension output.
- **Async (Q2 resolved):** if `pkg/lua` cannot suspend/resume the VM inside host functions, slow
  operations (`net.http`, `ai.ask`) are modeled as: the view returns `loading: true` and the host
  delivers the result later as an event (`ext.event`). `pkg/lua` 0.0.26 has no coroutines or
  reentrant/suspend API; host functions are synchronous and `loading` + event is the documented
  model, with event transport deferred beyond V0.2.
- **Limits and lifecycle (Q2 resolved):** `pkg/lua` supports core Lua 5.1 syntax/semantics,
  closures/upvalues, tail calls, varargs/multi-return, `pcall`/`xpcall`, metatables except
  `__gc`/`__mode`, string patterns/format, `table`, `math`, and `bit`; it omits `io`, `os`,
  `debug`, `package`, `require`, `dofile`, `loadfile`, `load`, `loadstring`, userdata, weak tables,
  finalizers, and coroutines. Every run is bounded deterministically by `max_steps` (200,000),
  `max_depth` (80), `max_tables` (4,096), and `max_mem_bytes` (8,388,608) plus an injected-clock
  wall-clock deadline (`RUN_DEADLINE_MS` 100 ms) checked at each host call; there is no wall-clock
  preemption inside a single `Vm.run`. Limit/deadline errors are uncatchable (`lua.Error` kind
  `.Limit`), fail with `EXT_LIMIT_EXCEEDED`, clear effects, and discard the VM; uncaught script
  errors fail with `EXT_SCRIPT_ERROR` and discard the VM. One lazily created VM per extension is
  reused across commands while resident, bounded by `MAX_RESIDENT_VMS=4` LRU and
  `IDLE_TTL_SECS=300` idle eviction at run boundaries with `Vm.collect()` on quiescent VMs;
  storage remains durable across eviction/restart. Runs are serialized by a host mutex while
  ping/query/action remain concurrent.
- **State**: key-value storage isolated by `id`; no filesystem access without permission. V0.2
  persists strings in SQLite `ext_storage(ext_id, key, value)` with `PRIMARY KEY(ext_id, key)`
  (`schema_version` 2, additive v1→v2 migration); writes complete to the OS file cache before
  returning (survives engine `kill -9`/restart; power-loss durability is not claimed).
- **Distribution**: folder/zip with checksum; the extension declares permissions; no native binaries.
- **AI in extensions**: `ai.ask` goes through the engine's provider adapters; requires `ai.provider`
  permission and first-use confirmation; if no provider is configured, the call fails with
  `AI_NOT_CONFIGURED` and the extension shows a helpful message.

## 8. AI integration (optional, user-provided)

> **Product scope:** AI providers and `ai.*` RPC are not part of the V1.1 product baseline; the
> optional AI bridge returns with Phase 4 slices. The contract below and the V0.3 spike
> implementation notes are retained as validated Phase 0 history.

See [ADR-0003](adr/0003-user-provided-ai-providers.md). Bloodstream does **not** sell AI, manage
accounts, or hold API keys. The user configures a provider they already use.

**Provider adapter layer** (`engine/ai/`). Each adapter implements the same internal interface:

- `available()` — is the provider usable on this machine (binary found, version supported)?
- `list_models()` — optional; models the provider exposes.
- `start(prompt, context, model?)` — starts a request and emits a stream of normalized events
  (`delta`, `done`, `error`).
- `cancel()` — terminates the running request and its process tree.

Built-in adapters (Phase 4):

| Adapter | How it is invoked | Notes |
|---------|-------------------|-------|
| **OpenCode** | User's installed `opencode acp` CLI (NDJSON JSON-RPC over stdio) | V0.3 spike tested against OpenCode v2.6.7; read-only `mode=plan`, model config options, `session/cancel`, process-group cleanup; `opencode serve` remains an alternative behind the same adapter |
| **Claude** | User's installed Claude CLI in non-interactive/streaming mode | Model list depends on what the CLI exposes |
| **Gemini** | User's installed Gemini CLI in non-interactive/streaming mode | Same |
| **Custom command** | Command template configured by the user (e.g. `my-ai --model {model} --prompt {prompt}` or prompt via stdin) | Escape hatch for any other tool |

Rules:

- **Detection**: the engine looks for each provider binary on `PATH` or at the path configured in
  Settings. Unavailable providers are shown as such; if **no** provider is available, AI commands
  are hidden/disabled with a short explanation and the rest of Bloodstream is unaffected.
- **Authentication**: owned by the user's tool (environment, its own config files). Bloodstream
  never reads, stores, or logs credentials and passes the environment through untouched.
- **Invocation**: one child process per request; prompt through stdin when possible to avoid
  argument-length limits. Normalized events are forwarded to the shell as `ai.delta` / `ai.done` /
  `ai.error`. `ai.cancel` kills the process group. Requests have a configurable timeout.
- **Context**: the shell may attach the active selection (requires Accessibility), a clipboard
  snapshot, or file paths; the UI shows a summary of what will be sent before sending; size limit
  configurable.
- **History**: local in SQLite (`chat_history`), deletable, never synced; logs never contain
  prompts or responses by default.
- **Extensions**: host function `ai.ask` with permission `ai.provider` and first-use confirmation;
  the prompt being sent is visible in the UI.
- **MCP (optional, Phase 4)**: the engine can act as a client of user-configured MCP servers
  (`pkg/mcp`) and expose their tools to the chat. Later: serve Bloodstream over MCP so AI tools can
  use its commands.
- **Adding a provider**: implement one adapter module and test it with the contract fixtures; no
  other component changes.

**V0.3 spike implementation (complete via accepted H4 fallback, 2026-12-31):** The engine-side bridge
lives in the disposable V0.1 spike (`.local/spikes/v0.1-walking-skeleton/engine/src/`) with
hexagonal domain/ports/usecases and adapters (`ai_config`, `command_template_provider`,
`opencode_provider`, `ai_provider_bridge`); RPC adds the V0.3 methods/notifications above without
changing the Swift shell. Command-template and OpenCode adapters are engine-verified (see §6) and
the engine/RPC human demo checklist (`demo_v0_3.sh`, 7/7 checks) passed; product paths (`apps/`,
`engine/`) are unchanged. H4 was accepted via the explicit fallback decision recorded in
ROADMAP/ADR-0003: OpenCode v2.6.7 is the sole real provider verified, the command-template
adapter is fixture-verified, no second real provider is available yet (deferred to Phase 4), and
the panel AI UX/settings/history/context/Lua `ai.ask` remain deferred to Phase 4.

## 9. Permissions and security

| macOS permission | Who asks | For what | When |
|------------------|----------|----------|------|
| Accessibility (AX) | Swift shell | Read active selection, paste snippets, windows (post-1.0) | Only when the feature is used; explained |
| Full Disk Access | Shell (optional) | Index file names across the whole disk | Phase 5, optional; without it, user folders are indexed |
| Apple Events / Automation | Shell | Control specific apps (post-1.0) | If added |
| Screen Recording | — | Not in v1 | — |

- Clipboard filtering: drop *concealed/transient/auto-generated* types; avoid persisting items the
  system marks as sensitive; the user can pause capture.
- On-disk data with `0700`/`0600` permissions, no custom encryption in v1 (the user's disk is
  already encrypted with FileVault); AES for blobs is not promised until Blood's crypto is reviewed
  (unaudited).
- No root privileges. No LaunchDaemon. Only a LaunchAgent / the normal user session.
- No network by default; all outbound traffic is a visible action (user-configured AI provider,
  extension HTTP with permission, opt-in updater).

## 10. Performance and measurement

Numeric targets are in [FEATURES.md](FEATURES.md#3-non-functional-requirements-nfrs). Method:

- **Harness** `bench/` (scripts + Swift/Blood harness) with versioned results in
  `bench/results/YYYY-MM-DD-*.md`. Product measurements run against the release bundle built by
  `scripts/build_run.sh` and record the product calendar version (ADR-0011), Blood version,
  macOS, chip, and release build mode (via `scripts/bench_v1_1.sh`).
- **Fixed machine and build**: same machine, release build; document macOS, chip, and
  Blood/provider versions.
- **Metrics**: p50/p95/p99 over N=100 repetitions (hotkey→panel latency with shell timestamps;
  keypress→result with marks inside the panel; RPC via `system.ping`), idle RSS after 5 min
  (`ps`/`footprint`), idle CPU, cold start, disk size.
- **Local baseline**: measure existing market launchers on the same machine with the same method
  when possible (RSS/CPU/size/startup and high-speed capture for keypress→frame); document the
  method's limitations. Raw data stays in `.local/` (ignored by git) and only aggregate,
  product-neutral findings go into the report.
- **Test data**: real apps from `/Applications`; 5k and 10k synthetic commands; 100k/1M synthetic
  file names for the Phase 5 index.
- **Spikes**: every Phase 0 result goes to `docs/spikes/poc-report.md` with a hypothesis → measurement
  → verdict table.

## 11. Repository layout

```
bloodstream/
  README.md
  .gitignore
  docs/
    ROADMAP.md
    FEATURES.md
    DESIGN.md
    adr/
      0000-template.md
      README.md
      0001-...md
    spikes/                 # Phase 0 reports (poc-report.md)
  apps/
    macos/                  # SwiftPM shell package (Package.swift, macOS 15, Swift 5 mode)
      README.md
      Sources/              # App, EngineClient, Panel, Hotkey (+ future Clipboard/Settings/Permissions/Views)
      Tests/BloodstreamTests/
      Resources/Info.plist
  engine/                   # single Blood package (hexagonal: see 5.1 / ADR-0011)
    README.md
    package.blood
    package.lock
    core/
      domain/
      ports/
      usecases/
    adapters/
      inbound/rpc/
      outbound/{index,search,sqlite}/   # future slices add lua/ai/system as needed
    app/                    # composition root
    tests/                  # contract and integration tests
  extensions/
    README.md
    examples/               # example Lua extensions (Phase 3)
  bench/
    README.md
    results/
  scripts/                  # build_run, smoke_rpc, verify_state, engine_contract_test, bench_v1_1
  .local/                   # local-only research/baseline/scratch + Phase 0 spike code (ignored by git)
```

Each top-level area has a short `README.md` with its conventions; empty leaf folders carry
`.gitkeep` until their first real file lands in the corresponding phase.

## 12. Testing strategy

- **Blood**: `blood test` with `provide` to replace FS/clock/services; property-based tests where
  applicable (ranking, calculator parser); `blood check` in CI.
- **JSON-RPC contract**: golden fixtures per method (request → response/error) and a test that the
  engine never writes logs to stdout.
- **Extensions**: fixture extensions that attempt unpermitted access, infinite loops, runtime
  errors, and huge output; the host must deny/cut them without taking down the engine.
- **Swift**: XCTest for clipboard filtering (excluded types), RPC client (id correlation, engine
  restart), hotkey, and panel lifecycle.
- **AI adapters**: fixture CLIs that emulate each provider's streaming output, failure, timeout, and
  cancellation; plus an opt-in manual check with the real tools installed.
- **E2E manual/scripted**: each slice ships a human demo checklist that passes on `main` (launch
  app, paste snippet, run extension, ask AI and cancel, run with no AI provider configured). A
  slice is not done until its demo passes; see [§14](#14-delivery-model-vertical-slices).
- **Headless E2E harness**: `scripts/e2e.sh list` / `run <scenario> [--no-build] [--keep]` writes
  raw reports/logs/state/screenshots under `.local/e2e/<scenario>-<timestamp>/`. Engine scenarios
  drive the real release engine over stdio JSON-RPC with temp `BLOODSTREAM_DATA_DIR` and run in
  `macos-15` CI. UI scenarios launch the real signed `dist/Bloodstream.app` directly with the
  gated `--e2e <scenario>` driver, isolated `UserDefaults` suite, skipped hotkey registration,
  and a disposable temp `Fixture.app` via the test-only `BLOODSTREAM_E2E_APP_DIRS` override;
  they are controller/model-driven (no pointer/keyboard or Accessibility automation), require a
  logged-in macOS GUI session, and stay local/opt-in. Existing scripts remain standalone checks;
  extension and cleanup rules live in `.agents/skills/headless-e2e/SKILL.md`.

## 13. Risks and open questions

Main risks in [ROADMAP.md](ROADMAP.md#risks-and-mitigations). Questions to close in Phase 0:

- **Q1 (V0.1)** — Panel UI in native Swift or `pkg/ui`? → ADR-0006.
- **Q2 (V0.2)** — Does `pkg/lua` support reentrant coroutines / async in host functions? Which
  standard libraries does it expose and which can be disabled? How is a wall-clock timeout applied? →
  **Resolved in V0.2:** no coroutines/reentrant host calls; synchronous host functions with a
  documented `loading` + later-event async model; standard libraries limited to `table`, `string`,
  `math`, `bit` plus base functions (no `io`/`os`/`debug`/`package`/`require`/`load*`); runaway runs
  bounded by deterministic `pkg/lua` limits plus host-call deadline checks (no in-run wall-clock
  preemption). See §7 and `bench/results/2026-12-31-v0-2-lua-host.md`.
- **Q3 (V0.3)** — What are the stable non-interactive/streaming contracts of the supported provider
  tools (OpenCode, Claude, Gemini)? JSON event formats, model selection, cancellation, exit codes.
  How do they behave with the user's own plan/authentication? Document tested versions.
- **Q4 (V0.1)** — Is Blood's `pkg/objc`/FFI stable enough to call ObjC APIs, or should the engine be
  100% portable and leave all macOS integration to Swift? Default: rely on the portable-engine
  fallback; optional smoke check only.
- **Q5 (V0.1)** — How do we measure existing launchers fairly as black boxes? Document the method;
  a baseline is optional and not on the critical path.
- **Q6 (1)** — App icons from `NSWorkspace` in Swift (recommended) or over IPC? (initial bias: Swift,
  so binaries never cross RPC).
- **Q7 (5)** — File index scope: home + `/Applications` only, or whole disk with optional Full Disk
  Access? How to handle external volumes?
- **Q8 (cross-cutting)** — Policy for upgrading the pinned Blood version per phase and time budget
  for migrations when it breaks.

## 14. Delivery model: vertical slices

Work is delivered in **vertical slices** — small end-to-end increments that each add one
human-verifiable capability (ADR-0009). The ordered slice list lives in
[ROADMAP.md](ROADMAP.md); this section records how slices interact with the architecture.

- A slice crosses only the layers it needs: Swift shell (`apps/macos/`) → JSON-RPC/NDJSON →
  Blood use case → outbound adapter/storage. A slice may introduce a port, adapter, RPC method,
  SQLite table, or UI component when it is required by that slice; it must not create empty
  folders, speculative ports, or unused adapter scaffolding.
- ADR-0008 (hexagonal engine) and the dependency rules in §5.1 still apply inside each slice.
  Domain types, ports, and adapters are added as the slice needs them, not all at once.
- Phase 0 validation slices are disposable code in `.local/spikes/`, but follow the same rule: `V0.1`
  is a walking skeleton a human can use to search and open apps; `V0.2` and `V0.3` ship one-command
  runnable demos that cross the real integration they validate.
- Every slice leaves `main` runnable with all previous slice demos working. It lands as one PR by
  default (target ≤ 2–3 days of part-time work) with: human demo checklist, automated tests,
  affected NFR measurements in `bench/results/` or the phase report, and updated ROADMAP/FEATURES
  statuses. Non-functional horizontal PRs are not merged.
- Performance measurement happens inside the slice that creates the relevant path, using the
  method in §10; there is no separate benchmark phase.
