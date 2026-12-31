# ADR-0001 — Hybrid architecture: Swift shell + Blood engine

- **Status:** Accepted (subject to validation of H1 and H5 in Phase 0)
- **Date:** 2026-12-30
- **Phase:** 0
- **Related:** [ADR-0004](0004-jsonrpc-stdio-sidecar.md), [ADR-0006](0006-panel-ui.md), [DESIGN.md](../DESIGN.md)

## Context

Bloodstream is a macOS launcher that needs:

- deep macOS integration (global hotkey, non-activating panel, clipboard, accessibility, TCC
  permissions, app icons, opening apps);
- a fast, lightweight engine written in **Blood**, Anomaly's native language (pre-alpha 0.0.x),
  which compiles to native code and ships its own libraries (`pkg/lua`, `pkg/objc`, `pkg/fuzzy`,
  `pkg/watch`, `bsqlite`, `pkg/mcp`, GPU UI `pkg/ui`);
- speed and low memory use; the perceived speed of a launcher comes mostly from design (not
  blocking the main thread, fast native indexing, minimal runtime) rather than from the UI language
  alone.

Blood exposes `pkg/objc`, so the whole app could theoretically be written in Blood. But Blood is
pre-alpha, has no backward compatibility before 1.0, and fighting AppKit/NSPanel/text input (IME,
accessibility) through FFI would add risk and time to the MVP. Swift is mature in exactly that
layer.

## Decision

Split responsibilities across **two processes**:

1. **Swift shell** (`Bloodstream.app`): everything that touches macOS and the panel UI, hotkey,
   clipboard, permissions, and settings. See [DESIGN.md §4](../DESIGN.md#4-swift-shell-appsmacos).
2. **Blood engine** (`bloodstream-engine`): index, fuzzy search, calculator, SQLite, Lua host, and
   the optional AI provider bridge. See [DESIGN.md §5](../DESIGN.md#5-blood-engine-engine).

They communicate via JSON-RPC 2.0 over stdio ([ADR-0004](0004-jsonrpc-stdio-sidecar.md)). The
engine avoids FFI by default; if it needs something from macOS (e.g. FSEvents through `pkg/watch`)
it does so from Blood and that is validated in H2.

## Alternatives considered

| Alternative | Why not |
|-------------|---------|
| Everything in Blood (including UI with `pkg/ui` and AppKit via `pkg/objc`) | Higher risk and time: AppKit/NSPanel/IME/accessibility from a pre-alpha language. Panel UI is re-evaluated in ADR-0006. |
| Everything in Swift | Fast to build, but does not validate the Blood thesis or take advantage of its libraries; moves away from the goal of learning/measuring Blood. |
| Electron/Tauri + native engine | Weight, RAM, and complexity we explicitly want to avoid. |
| Plugin inside an existing closed-source launcher | The host app is closed; cannot replace the core or the AI layer. |

## Consequences

- **Positive:** each layer uses the right tool; the Blood engine stays portable and testable with
  `blood test`; Blood can be measured in isolation; clear fallback (Swift engine behind the same
  interface) if H1/H5 fail.
- **Negative:** two toolchains (Xcode/Swift + Blood), a versioned IPC contract to maintain,
  subprocess startup/management, and packaging the Blood binary inside the `.app`.
- **Things to keep in mind:** pin the Blood compiler version per phase; no FFI in the engine unless
  an ADR justifies it; the shell must not assume engine business logic.

## Validation

- **H1** (spikes 0.2/0.4): the Blood engine responds to JSON-RPC, uses `bsqlite` and `pkg/fuzzy`
  without stalls or crashes.
- **H5** (spike 0.4): round-trip ≤ 2 ms p95 and engine restart without losing state.
- If H1 or H5 fail with no acceptable fallback, reopen this ADR (options: Swift engine, Blood for
  CLI/AI pieces; or Blood embedded as a C-ABI library).
