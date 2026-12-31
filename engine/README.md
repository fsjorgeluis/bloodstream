# Blood engine

Portable core of Bloodstream, written in [Blood](https://github.com/anomalyco/blood). It exposes
JSON-RPC 2.0 over NDJSON on stdio to the Swift shell, and hides all OS-facing details behind
adapters.

The engine follows a **hexagonal (ports and adapters) architecture** — see
[ADR-0008](../docs/adr/0008-hexagonal-architecture.md) and
[DESIGN.md §5](../docs/DESIGN.md#5-blood-engine-engine).

## Layout

```
engine/
  core/                    # inside ring — no I/O, no adapter imports
    domain/                # entities, value objects, pure policies
    ports/                 # capability contracts owned by the core
    usecases/              # application services (implement inbound ports)
  adapters/
    inbound/
      rpc/                 # JSON-RPC 2.0 / NDJSON over stdio (driving adapter)
    outbound/
      sqlite/              # SqliteStore (bsqlite)
      lua/                 # LuaExtensionHost (pkg/lua) + permission guard
      ai/                  # provider adapters: OpenCode, Claude, Gemini, command template
      search/              # FuzzyRanker (pkg/fuzzy)
      index/               # app scanner, file index, FsWatcher (pkg/watch)
      system/              # Clock, ProcessRunner
  app/                     # composition root and entry point
  tests/                   # contract and integration tests
```

The concrete `package.blood` / `workspace.blood` manifests and namespace names are finalized in
slice V0.1 (Phase 0); the folder layout and dependency rule apply from the first slice, creating
only the packages that slice needs (ADR-0009).

## Conventions

- **Dependency rule:** adapters → `core`; `core` → nothing outward; `app/` → both. Domain types
  never depend on RPC DTOs, SQL rows, Lua values, or provider JSON; adapters translate at the
  boundary.
- **Ports are capabilities, not one port per function:** `Store`, `Ranker`, `SearchIndex`,
  `ExtensionHost`, `AiProviders`, `FileWatcher`, `Clock`, `ProcessRunner`, `UiSink`. Express them
  with Blood service/layer contracts and declare dependencies with `needs`; tests replace them with
  `provide`.
- **Adapters are named `<Technology><Capability>`:** `SqliteStore`, `FuzzyRanker`,
  `LuaExtensionHost`, `OpencodeProvider`, `ClaudeProvider`, `GeminiProvider`,
  `CommandTemplateProvider`, `FsWatcher`.
- **Extensions are plug-ins, not ports/adapters.** Lua scripts run inside `LuaExtensionHost`;
  every host function maps to a core capability and is gated by the permission guard in the
  adapter (`ui`, `storage`, `clipboard.*`, `net.http`, `fs.read`, `ai.provider`, `open.url`).
- **I/O rules:** `core/` does no I/O. All effects (FS, clock, process, network, DB) live in
  adapters. No `unsafe`; FFI only with an ADR. Logs go to **stderr**; stdout is RPC only.
- **Tests:** unit tests colocated as `*_tests.blood` (run with `blood test`, using `provide` for
  deterministic fakes); adapter contract tests and RPC golden fixtures in `engine/tests/`.
  Fake adapters live with tests, not in production packages.
- **Blood version:** pinned per phase; upgrades are explicit tasks with their own budget.
