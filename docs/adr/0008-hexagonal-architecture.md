# ADR-0008 — Hexagonal architecture (ports and adapters) for the Blood engine

- **Status:** Accepted
- **Date:** 2026-12-30
- **Phase:** 0 (conventions apply from the first engine code in spike 0.2)
- **Related:** [ADR-0001](0001-hybrid-swift-blood-architecture.md), [ADR-0002](0002-sandboxed-lua-extensions.md), [ADR-0003](0003-user-provided-ai-providers.md), [DESIGN.md §5](../DESIGN.md#5-blood-engine-engine)

## Context

The Blood engine has to:

- expose the same use cases (search, calculator, clipboard, snippets, extensions, AI) to several
  inbound channels: the Swift shell's JSON-RPC today, tests, and potentially a CLI or an MCP server
  later;
- depend on replaceable outbound technologies: SQLite (`bsqlite`), fuzzy scoring (`pkg/fuzzy`),
  filesystem and FSEvents (`pkg/watch`), process spawning, clock, AI provider CLIs, and the Lua
  runtime (`pkg/lua`);
- keep the core logic (ranking, calculator, clipboard rules, extension orchestration) testable
  without filesystem, clock, network, or subprocesses;
- integrate third-party Lua extensions without letting them reach the operating system directly.

Blood already encourages dependency inversion at the language level: functions declare their
services with `needs`, and tests swap implementations with `provide`. That maps naturally to ports
and adapters. The open questions are how far to take it — and whether extensions themselves should
be modeled as ports or adapters.

## Decision

Apply **hexagonal architecture (ports and adapters) to `engine/` only**, with these conventions:

1. **Rings and folders**
   - `engine/core/domain/` — entities, value objects, and pure policies. No I/O, no adapters, no
     OS services.
   - `engine/core/ports/` — contracts owned by the core: inbound use-case boundaries and outbound
     capability ports.
   - `engine/core/usecases/` — application services that implement inbound ports by orchestrating
     the domain and outbound ports.
   - `engine/adapters/inbound/<transport>/` — driving adapters (today `rpc`: JSON-RPC 2.0 over
     NDJSON stdio; future: test drivers, CLI, MCP).
   - `engine/adapters/outbound/<technology>/` — driven adapters: `sqlite`, `lua`, `ai`, `search`,
     `index`, `system`.
   - `engine/app/` — composition root and entry point. The only place that imports adapters and
     wires them to the core.
2. **Dependency rule:** adapters depend on core; core depends on nothing outward; `app/` depends on
   both. Domain types never depend on RPC DTOs, SQL rows, Lua values, or provider JSON. Boundary
   adapters translate to/from core types.
3. **Ports are capabilities, not one port per function.** Examples: `Store`, `Ranker`,
   `SearchIndex`, `ExtensionHost`, `AiProviders`, `FileWatcher`, `Clock`, `ProcessRunner`,
   `UiSink`. In Blood, ports are expressed with the language's service/layer contracts and wired
   through `needs`/`provide`; no dynamic dispatch.
4. **Extensions are not ports or adapters themselves.** They are third-party plug-ins (driven
   actors) executed by `LuaExtensionHost`, an outbound adapter implementing the `ExtensionHost`
   port with `pkg/lua`. The host exposes a restricted capability API; every host function maps to a
   core capability and passes a **permission guard in the adapter** before reaching core services
   (`storage`, `clipboard`, `net.http` with allowlist, `fs.read`, `ai.provider`, `open.url`).
   Extension views are declarative data returned through use cases, never host code.
5. **AI providers** are an outbound port (`AiProviders`) with one adapter per provider technology
   under `engine/adapters/outbound/ai/` (`OpencodeProvider`, `ClaudeProvider`, `GeminiProvider`,
   `CommandTemplateProvider`). Adding a provider is adding one adapter.
6. **Naming and files:** port contracts live in `core/ports/` named after the capability (e.g.
   `Store`, `Ranker`, `AiProviders`); adapters are named `<Technology><Capability>` (e.g.
   `SqliteStore`, `FuzzyRanker`, `LuaExtensionHost`, `OpencodeProvider`, `FsWatcher`). Unit tests
   are colocated as `*_tests.blood`; contract and integration tests live in `engine/tests/`.
7. **The Swift shell is not fully hexagonal.** It is already a driving adapter outside the engine;
   it keeps light module boundaries (`App`, `EngineClient`, `Panel`, `Hotkey`, `Clipboard`,
   `Settings`, `Permissions`, `Views`) and protocol seams only where tests need them.

## Alternatives considered

| Alternative | Why not |
|-------------|---------|
| Classic layered/N-tier inside the engine | Simpler at first, but storage, search, AI, and Lua would leak into use cases; tests would need real processes/files; adding a second inbound channel (CLI/MCP) would duplicate logic. |
| Microkernel/plugin model only | Fits extensions well but does not organize core↔infrastructure boundaries; chosen approach uses hexagonal for the engine plus a plug-in model through the `ExtensionHost` port. |
| Full hexagonal architecture across the Swift shell too | Ceremony without payoff: the shell already sits at the outer ring; UI-boundary protocols only where testing requires them. |
| No formal convention | Faster first file, but inconsistent dependencies and harder-to-swap adapters across phases. |

## Consequences

- **Positive:** core logic is deterministic and tested with fakes via `provide`; adapters are
  swappable (SQLite, fuzzy ranker, Lua host, AI providers); new inbound channels stay thin;
  extension permissions have one clear enforcement point; fallbacks from H1/H3/H5 stay isolated
  (a Swift engine can reuse the protocol; a C liblua host swaps under the Lua adapter).
- **Negative:** more packages/files and DTO translation at boundaries; discipline needed to keep
  `core/` free of I/O; exact Blood package/workspace layout is finalized in spike 0.2.
- **Things to keep in mind:** do not invent ports for pure internal helpers (they stay in domain);
  every adapter gets contract tests; fake adapters live next to tests, not in production packages.

## Validation

- Spike 0.2 lays out the `engine/` skeleton with one inbound adapter (`rpc`), 2–3 outbound adapters
  plus fakes, and a composition root; core tests run with no I/O and RPC contract tests pass.
- If Blood's package/workspace system makes this layout impractical (namespace cycles, compile
  times), simplify inside `engine/adapters/` and record the deviation here or in a new ADR.
