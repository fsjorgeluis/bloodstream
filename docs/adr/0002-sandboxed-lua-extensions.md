# ADR-0002 — Sandboxed Lua extensions with a declarative API

- **Status:** Accepted (H3 validated in V0.2, 2026-12-31)
- **Date:** 2026-12-30
- **Phase:** 0 (validation) / 3 (implementation)
- **Related:** [DESIGN.md §7](../DESIGN.md#7-lua-extensions), [FEATURES.md](../FEATURES.md)

## Context

Some launchers build their ecosystems on TypeScript/React extensions that run on an embedded
JS/Node runtime. That means carrying a heavy runtime and a large attack surface, which does not fit
the goal of being lightweight. The project wants **Lua** extensions.

Blood ships `pkg/lua`: a Lua 5.1 interpreter written in pure Blood, sandboxed (`caps: []`), with no
FFI, `lua.Host` for host functions, step limits, and persistent VMs. It is marked *early*, so its
sufficiency must be proven before committing (H3).

## Decision

Bloodstream extensions are **folders with `manifest.json` + Lua scripts** executed in isolated
`pkg/lua` VMs inside the Blood engine:

- **Declarative host API**: the extension returns a view model (`list`, `detail`, `form`, `toast`)
  with actions; the shell renders it with native components. Lua never draws or runs host code.
- **Explicit permissions** declared in the manifest and granted by the user (`ui`, `storage`,
  `clipboard.*`, `net.http` with allowlist, `fs.read` with paths, `ai.provider`, `open.url`).
  Enforced in host functions; Lua has no direct access to `io`/`os`/network/files.
- **Per-invocation limits** (steps, memory, time): a script that fails or hangs returns an error
  and its VM is discarded without taking down the engine.
- **No native binaries** and no FFI in extensions.
- **No compatibility** with third-party TypeScript/React extension formats or manifests; the
  extension model and SDK are Bloodstream's own.

## Alternatives considered

| Alternative | Why not |
|-------------|---------|
| TypeScript/React extension runtime compatible with existing launcher ecosystems | Would require embedding Node/V8/React and a compatibility layer for a proprietary API: weight, RAM, complexity. |
| C `liblua` via FFI | Native dependency and FFI (weakens Blood's memory-safety story); `pkg/lua` already exists in pure Blood. Kept as a last resort if H3 fails. |
| WASM / WIT | Extra runtime and a more complex plugin toolchain; Lua is simpler and was explicitly requested. |
| No extensions (core only) | Loses one of the most valued launcher features. |
| Lua with direct system access | Contradicts the permission model and `pkg/lua`'s sandbox. |

## Consequences

- **Positive:** minimal runtime (already inside the Blood binary), strong isolation, explicit
  permissions, no Node/React, low extension startup latency.
- **Negative:** ecosystem and SDK are built from scratch; existing third-party extension catalogs
  cannot be reused; UI is less flexible than JSX (declarative views only); `pkg/lua` is early and
  its subset (coroutines/metatables/`pcall`) is not yet confirmed.
- **Things to keep in mind:** document the API well and publish 3 example extensions; keep host API
  compatibility even as `pkg/lua` evolves; measure per-command latency.

## Validation

- **H3** (spike 0.3): embedded VM with manifest, host functions, permissions, and limits; typical
  script ≤ 5 ms p95; infinite loop cut; access without permission denied.
- If `pkg/lua` lacks what is needed: restrict the API to the viable subset, contribute fixes
  upstream, or as a last resort switch the host to C liblua behind the same API (new ADR).
- **Validation evidence (V0.2, 2026-12-31):** Passed. `pkg/lua` 0.0.26 ran the sandboxed manifest
  fixtures with host functions behind permission checks, deterministic step/depth/table/memory
  limits, and host-call wall-clock deadline checks; warm `hello` p95 `0.812 ms`, warm `patterns`
  p95 `0.038 ms` (N=500), infinite-loop cut max `1.589 ms` (N=20), permission/sandbox error checks
  passed, and 2,000 mixed runs across six fixtures kept engine RSS bounded (final `15.94 MiB`). Resolved Q2:
  `pkg/lua` has no coroutines/reentrant host calls; host functions are synchronous, async is a
  `loading` view plus a later host event (deferred beyond V0.2), and wall-clock deadlines are
  checked between host calls without preempting a single VM run. The viable subset and V0.2
  manifest-grant limitation are documented in `.local/spikes/v0.2-lua-host/README.md`; no H3
  fallback is required. Full measurements: `bench/results/2026-12-31-v0-2-lua-host.md`.
