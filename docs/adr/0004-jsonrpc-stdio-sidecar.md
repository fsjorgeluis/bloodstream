# ADR-0004 — Engine sidecar with JSON-RPC 2.0 over stdio (NDJSON)

- **Status:** Accepted (subject to validation of H5 in Phase 0)
- **Date:** 2026-12-30
- **Phase:** 0 (validation) / 1 (implementation)
- **Related:** [ADR-0001](0001-hybrid-swift-blood-architecture.md), [DESIGN.md §6](../DESIGN.md#6-shell--engine-protocol)

## Context

The Swift shell and the Blood engine are separate processes. They need a communication channel that
is simple, fast, easy to implement on both sides, testable without the app, and does not complicate
packaging or macOS permissions.

Typical options on macOS: XPC (`NSXPCConnection`), Unix socket, local HTTP, or stdin/stdout pipes of
a child process.

## Decision

The Swift shell launches `bloodstream-engine` as a **child process** and they communicate over
**stdin/stdout with JSON-RPC 2.0 in NDJSON** (one JSON object per line, UTF-8):

- Engine `stdout`: RPC messages only. `stderr`: logs.
- Requests carry an `id` (the engine may answer out of order); notifications without `id` are used
  for streaming and extension views.
- `system.hello` handshake with protocol version (major) and engine/Blood versions.
- The shell automatically restarts the engine if it dies; persistent state lives in SQLite.
- Large binaries (icons, images, blobs) **do not** travel over RPC: paths/hashes are passed and
  Swift reads the file or uses `NSWorkspace`.
- The transport is isolated behind an interface (`EngineClient` in Swift, `rpc/` in Blood) so it
  can be replaced without touching the rest.

## Alternatives considered

| Alternative | Why not (or why not now) |
|-------------|--------------------------|
| XPC | Very native and sandbox-friendly, but implementing it from Blood requires FFI to `libxpc`/Objective-C and adds complexity beyond what the MVP needs. |
| Unix socket | Needs a path, permissions, and cleanup; allows multiple clients (CLI), but adds lifecycle and security management. Can be added behind the same framing later if needed. |
| Local HTTP | More overhead plus a port/network surface; adds nothing for a single local client. |
| Embedded library (C ABI) | Couples Blood and Swift builds and deployment; an engine crash takes down the app; harder to iterate during Phase 0. |

## Consequences

- **Positive:** trivial to implement in both languages; no permissions or ports; lifecycle tied to
  the app; easy to test with a script writing lines to stdin; logs are separate.
- **Negative:** single client (the shell); must handle backpressure and large messages; the shell
  must supervise and restart the child; the Blood binary must be packaged and signed inside the
  `.app`.
- **Things to keep in mind:** validate maximum line size and incremental streaming (do not wait
  for EOF); never write logs to stdout; version the protocol from day one.

## Validation

- **H5** (spike 0.4): `system.ping` round-trip ≤ 2 ms p95; concurrent requests with out-of-order
  responses; killing the engine and verifying restart without losing history/settings.
- If a CLI or other clients need access, add a Unix socket transport keeping NDJSON/JSON-RPC (new
  ADR).
