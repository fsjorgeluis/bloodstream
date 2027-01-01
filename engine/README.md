# Blood engine

Portable core of Bloodstream, written in [Blood](https://github.com/anomalyco/blood). It exposes
JSON-RPC 2.0 over NDJSON on stdio to the Swift shell, and hides all OS-facing details behind
adapters.

The engine follows a **hexagonal (ports and adapters) architecture** — see
[ADR-0008](../docs/adr/0008-hexagonal-architecture.md),
[ADR-0011](../docs/adr/0011-product-versioning-engine-layout-and-toolchain-pin.md), and
[DESIGN.md §5](../docs/DESIGN.md#5-blood-engine-engine).

V1.1 is a single Blood package. Current product and toolchain versions are tracked in root
[`versions.json`](../versions.json) and synchronized into `package.blood` by
`../scripts/sync_versions.sh`. Its product RPC surface is `system.hello`, `system.ping`, `query`, and `action.run`.
App search, ranking, launch actions, and SQLite usage persistence are in scope; Lua extensions,
AI providers, calculator, settings, and file search arrive with later slices.

## Layout

```
engine/
  package.blood            # single package: bloodstream_engine, entry app.main
  package.lock             # pinned Blood deps (V1.1: fuzzy, bsqlite)
  core/                    # inside ring — no I/O, no adapter imports
    domain/                # entities, value objects, pure policies
    ports/                 # capability contracts owned by the core (AppCatalog, Ranker, UsageStore)
    usecases/              # application services (query_apps, run_action)
  adapters/
    inbound/
      rpc/                 # JSON-RPC 2.0 / NDJSON over stdio (driving adapter)
    outbound/
      index/               # app scanner (IndexedCatalog)
      search/              # FuzzyRanker (pkg/fuzzy)
      sqlite/              # SqliteUsageStore (bsqlite, product schema 1)
  app/                     # composition root and entry point
  tests/                   # RPC contract fixtures and integration tests
```

Future slices add their adapter folders (`outbound/lua`, `outbound/ai`, etc.) only when needed
(ADR-0009). Namespaces mirror the folders: `bloodstream_engine.core.{domain,ports,usecases}`,
`bloodstream_engine.adapters.inbound.rpc`,
`bloodstream_engine.adapters.outbound.{index,search,sqlite}`, and
`bloodstream_engine.app`.

## Commands

Run from `engine/`:

```sh
blood check
blood test
blood build bloodstream_engine.app.main --release -o ../.build/product/engine/bloodstream-engine
```

## Conventions

- **Dependency rule:** adapters → `core`; `core` → nothing outward; `app/` → both. Domain types
  never depend on RPC DTOs, SQL rows, Lua values, or provider JSON; adapters translate at the
  boundary.
- **Ports are capabilities, not one port per function:** V1.1 ports are `AppCatalog`, `Ranker`,
  and `UsageStore`. Express them with Blood service/layer contracts and declare dependencies with
  `needs`; tests replace them with `provide`.
- **Adapters are named `<Technology><Capability>`:** `SqliteUsageStore`, `FuzzyRanker`,
  `IndexedCatalog`; future slices add `LuaExtensionHost`, `OpencodeProvider`, `FsWatcher`, etc.
- **Extensions are plug-ins, not ports/adapters.** When Phase 3 adds them, Lua scripts run inside
  `LuaExtensionHost` behind a permission guard in the adapter, never as core imports.
- **I/O rules:** `core/` does no I/O. All effects (FS, clock, process, network, DB) live in
  adapters. No `unsafe`; FFI only with an ADR. Logs go to **stderr**; stdout is RPC only.
- **Local data:** `~/Library/Application Support/Bloodstream/bloodstream.db` (overridable with
  `BLOODSTREAM_DATA_DIR`), directory `0700`, file `0600`, product `schema_version` `1` with `meta`
  and `usage`; a newer schema is rejected with a stderr diagnostic and non-zero exit.
- **Tests:** unit tests colocated as `*_tests.blood` (run with `blood test`, using `provide` for
  deterministic fakes); RPC golden/contract fixtures in `engine/tests/`. Fake adapters live with
  tests, not in production packages.
- **Blood version:** pin is tracked in root `versions.json`; upgrades are explicit tasks with their
  own budget.
