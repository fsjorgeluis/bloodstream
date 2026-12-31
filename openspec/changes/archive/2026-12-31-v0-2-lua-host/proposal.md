## Why

V0.1 validated the Swift shell ↔ Blood engine skeleton but left H3 unproven: `pkg/lua` has not yet been exercised as the extension runtime behind real host functions, permissions, resource limits, and persistence. This slice proves H3 through the real panel-to-engine flow instead of an isolated harness, so a human can type an extension command, see its result, and observe permission denial and infinite-loop containment without crashing the app.

## What Changes

- **ROADMAP slice:** V0.2 — Lua host proof (H3; NFR-07, NFR-10). Human-verifiable capability: from the launcher panel, a person finds and runs fixture Lua extensions, sees declarative results/toasts, writes to the clipboard through an effect executed by the shell, persists extension storage across engine restarts, and observes a missing permission being denied and an infinite loop being cut while the engine keeps serving queries.
- Load fixture extensions from `.local/spikes/v0.2-lua-host/` in the existing V0.1 spike engine and shell; V0.1 app search/open and panel behavior MUST keep working.
- Add a real `manifest.json` format (`id`, `name`, `version`, `runtime`, `permissions`, `commands`) and expose manifest commands as searchable results.
- Add the V0.2 host API under a `bs` namespace built by a Lua prelude: `bs.storage.get`/`bs.storage.set` (permission `storage`), `bs.clipboard.write` (permission `clipboard.write`), `bs.ui.toast` (permission `ui`), and `bs.log` (no permission).
- Enforce permissions in the host layer and cut runaway scripts with deterministic step/depth/table/memory limits plus host-call deadline checks; no wall-clock preemption inside a single VM run.
- Keep one lazily loaded persistent VM per extension with bounded LRU/TTL eviction, periodic collection, and discard-on-error/limit; document the `pkg/lua` subset (no coroutines; async is `loading` + event) and the V0.2 limitation that fixture manifests grant their declared permissions.
- Add RPC support for `extension.run` and extension command items in `query`, new application error codes, and the `ext_storage(ext_id, key, value)` SQLite table.
- Render extension results/toasts/errors in the panel and execute clipboard/toast effects in the Swift shell; engine never touches macOS APIs.
- Record measurements and evidence in `bench/results/`, `docs/spikes/poc-report.md`, `docs/ROADMAP.md`, `docs/FEATURES.md`, and `docs/DESIGN.md` as needed.

## Capabilities

### New Capabilities

- `lua-extensions`: manifest loading, searchable commands, Lua host functions, permission enforcement, sandboxed execution limits, VM lifecycle/eviction, per-extension SQLite storage isolation, and the documented `pkg/lua` subset.

### Modified Capabilities

- `engine-rpc`: add the `extension.run` method, extension result/effect contract, and extension application error codes while preserving existing methods and stdout/stderr rules.
- `app-search`: extend query matching and response contract so extension command items appear alongside app results with their own kind and metadata.
- `launcher-panel`: render extension command results, run them from Enter, display declarative views/toasts/errors, and execute clipboard/toast effects from the shell.

## Impact

- Affected spike code: `.local/spikes/v0.1-walking-skeleton/engine/` (new `lua` dependency locked to Blood 0.0.26, extension host adapter/usecase/domain, SQLite `ext_storage` table, RPC methods) and `.local/spikes/v0.1-walking-skeleton/macos/` (DTOs, extension.run client, panel rendering/effects). New V0.2 assets: `.local/spikes/v0.2-lua-host/` (fixture extensions, manifest files, demo/benchmark scripts, subset README).
- New dependency: `pkg/lua` from Blood 0.0.26 (approved for this slice).
- New protocol methods/error codes and SQLite schema change (approved for this slice; documented in `design.md`).
- Affected docs: `docs/ROADMAP.md` (V0.2 status/note), `docs/FEATURES.md` (X-01/X-02/X-03/X-07/V0.2 evidence), `docs/DESIGN.md` (resolved Q2, protocol extensions, lifecycle policy), `docs/spikes/poc-report.md` (H3 row and human checklist), `bench/results/YYYY-MM-DD-v0-2-lua-host.md`.
- No changes to `apps/`, `engine/` product paths, ADR-0002's accepted status (unless validation fails; a failure would require a new ADR rather than rewriting it).
