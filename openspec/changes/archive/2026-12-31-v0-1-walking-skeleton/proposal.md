## Why

Phase 0 currently has no runnable product: we need a first vertical slice that proves the core
architecture (Swift shell ↔ Blood engine over JSON-RPC) with a capability a human can actually use,
while producing the evidence required by H1, H5, and ADR-0006. V0.1 is the first lego brick: a
minimal launcher that searches real installed apps and opens them end-to-end.

## What Changes

- Add a disposable walking-skeleton slice under `.local/spikes/v0.1-walking-skeleton/`:
  - A minimal ad-hoc signed `Bloodstream.app` (SwiftPM executable, menu bar item) with a fixed
    `⌥Space` global hotkey, non-activating `NSPanel`, IME/emoji-capable text field, native results
    list with `NSWorkspace` icons, keyboard navigation, and Enter/Esc behavior.
  - A minimal Blood engine sidecar communicating JSON-RPC 2.0 over NDJSON on stdin/stdout, with
    concurrent request dispatch, out-of-order response support, `system.hello`, `system.ping`,
    `query`, and `action.run`.
  - App discovery over real applications, fuzzy ranking with `pkg/fuzzy`, opening/activating apps
    via the shell, and minimal local usage persistence in `bsqlite`.
- Add build/demo/verification scripts for the slice: one-command build + `.app` assembly + run,
  persistence verification after engine kill/restart, and benchmark/soak metrics (RPC, panel show,
  keypress→results, cold start, RSS/CPU, 1 h soak).
- Add human demo checklist evidence, including a VoiceOver smoke test and a second-monitor pass.
- Record V0.1 measurements (aggregates in `bench/results/`, raw in `.local/`) and update ADR-0006.
- No product code is added to `apps/` or `engine/` yet; V1.1 promotes this slice into those paths.

## Capabilities

### New Capabilities

- `launcher-panel`: global hotkey, non-activating panel behavior across Spaces/monitors, text input
  with IME/accents/emoji, results rendering with icons, keyboard navigation, and launch handoff.
- `engine-rpc`: Blood sidecar lifecycle, JSON-RPC 2.0/NDJSON protocol, handshake, concurrent
  dispatch with out-of-order responses, stdout/stderr rules, and automatic restart.
- `app-search`: application scanning, fuzzy query behavior (empty query shows nothing, limit 20,
  deterministic ordering), and scalar/memory expectations for the walking skeleton.
- `app-launch`: default action effect for opening/activating apps, usage persistence in SQLite,
  missing-app error handling, and restart survival.

### Modified Capabilities

None — this is the first change; no existing specs exist under `openspec/specs/`.

## Impact

- New code only under `.local/spikes/v0.1-walking-skeleton/` (Swift shell, Blood engine, scripts, fixture
tests).
- New measurement outputs in `bench/results/` (aggregates) and `.local/` (raw, ignored).
- Uses local data directory `~/Library/Application Support/Bloodstream/` with
  `BLOODSTREAM_DATA_DIR` override and `0700`/`0600` permissions.
- Decisions/evidence output: `docs/spikes/poc-report.md` (V0.1 section) and ADR-0006 updated from
  Proposed to Accepted (Swift/AppKit) unless V0.1 fails a criterion.
- No Lua extensions, AI, clipboard, settings UI, calculator, file search, or product packaging in
  this slice.
