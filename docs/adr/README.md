# Architecture Decision Records (ADRs) — Bloodstream

Every relevant technical decision is recorded here as an immutable ADR: when a decision changes, a
new ADR is created to replace the old one (the historical record is not edited except for status
or typos).

## Index

| ADR | Title | Status | Date |
|-----|-------|--------|------|
| [0001](0001-hybrid-swift-blood-architecture.md) | Hybrid architecture: Swift shell + Blood engine | Accepted | 2026-12-30 |
| [0002](0002-sandboxed-lua-extensions.md) | Sandboxed Lua extensions with a declarative API | Accepted (H3 validated in V0.2) | 2026-12-30 |
| [0003](0003-user-provided-ai-providers.md) | Optional AI through user-provided providers | Accepted | 2026-12-30 |
| [0004](0004-jsonrpc-stdio-sidecar.md) | Engine sidecar with JSON-RPC 2.0 over stdio (NDJSON) | Accepted | 2026-12-30 |
| [0005](0005-validate-thesis-first.md) | Validate the thesis before the MVP (spikes + gate) | Accepted (delivery refined by ADR-0009) | 2026-12-30 |
| [0006](0006-panel-ui.md) | Panel UI: Swift/AppKit vs `pkg/ui` | Accepted (Option A: Swift/AppKit, V0.1 evidence) | 2026-12-30 |
| [0007](0007-local-first-no-telemetry.md) | Local-first: no accounts, no cloud, no telemetry | Accepted | 2026-12-30 |
| [0008](0008-hexagonal-architecture.md) | Hexagonal architecture (ports and adapters) for the Blood engine | Accepted | 2026-12-30 |
| [0009](0009-vertical-slices.md) | Deliver in vertical slices (lego tower) | Accepted | 2026-12-30 |
| [0010](0010-product-versioning-and-engine-layout.md) | Product versioning and single-package engine layout | Superseded by ADR-0011 | 2026-12-31 |
| [0011](0011-product-versioning-engine-layout-and-toolchain-pin.md) | Product versioning, single-package engine layout, and Blood toolchain pin | Accepted | 2027-01-01 |
| [0012](0012-shell-settings-ownership.md) | Shell settings ownership and guided Spotlight handoff | Accepted | 2027-01-02 |

## When to create an ADR

- A technology, architecture, protocol, or policy is chosen that constrains later phases.
- A relevant alternative is discarded (even if only for now).
- An open question from [DESIGN.md](../DESIGN.md#13-risks-and-open-questions) is closed.
- A Phase 0 result (spike/benchmark) changes a hypothesis or a previous decision.

## Statuses

- **Proposed** — under discussion; not binding yet.
- **Accepted** — decided and implemented or to be implemented.
- **Rejected** — considered and not adopted.
- **Superseded by ADR-XXXX** — replaced by another ADR.
- **Deprecated** — no longer applies.

## Conventions

- File: `NNNN-short-kebab-case-title.md` with sequential 4-digit numbering.
- Use the [template](0000-template.md).
- ADRs are written in English (same language as the rest of the project documentation).
- When adding a new one: create the file, add it to the index table, and link it from
  [DESIGN.md](../DESIGN.md) if it affects the architecture.
