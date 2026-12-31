# AGENTS.md

## Project

Bloodstream is a local-first macOS launcher: a Swift/AppKit shell (`apps/macos/`) plus a portable
Blood engine (`engine/`) over JSON-RPC 2.0/NDJSON stdio, sandboxed Lua extensions, and optional
user-provided AI. No accounts, cloud sync, or telemetry.

Code map: shell → `apps/macos/`; hexagonal engine → `engine/{core,adapters,app}/`; disposable
Phase 0 slices → `.local/spikes/`; benchmark harness → `bench/` (aggregates in `bench/results/`);
roadmap/features/design/ADRs → `docs/`; behavior specs and changes → `openspec/`.

## Commands

Run from repo root unless noted. Verified locally: Blood `0.0.26`, OpenSpec `1.9.0`, Swift 6.4 /
Xcode 27.0, macOS 15+ Apple Silicon target. There is no repo-wide lint/E2E harness.

- **OpenSpec (planning artifacts):** `openspec status --change <name> --json`,
  `openspec instructions <artifact> --change <name> --json`, `openspec validate <change> --strict`,
  `openspec list --json`. Artifacts: `proposal`, `specs`, `design`, `tasks`.
- **Blood (run inside the package dir once it exists — `.local/spikes/v0.1-walking-skeleton/engine/`
  for V0.1, `engine/` after V1.1):** `blood check`, `blood test`, focused
  `blood test -k <substring>`, `blood build <entry> -o <path>`. Use `blood guide` for
  language/API reference. Pin `0.0.26`; upgrades are explicit tasks.
- **Swift (run inside the SwiftPM dir once it exists — `.local/spikes/v0.1-walking-skeleton/macos/`
  for V0.1, `apps/macos/` after V1.1):** `swift build -c release`, `swift test`, focused
  `swift test --filter <TestClass>`. No Swift package exists yet.
- **V0.1 slice scripts (once tasks 4.x/5.x land):**
  `.local/spikes/v0.1-walking-skeleton/scripts/build_run.sh` (build + `.app` + open),
  `.local/spikes/v0.1-walking-skeleton/scripts/verify_state.sh` (persistence/permissions check),
  `.local/spikes/v0.1-walking-skeleton/scripts/bench_v0_1.sh` (metrics/soak; run only when
  perf/lifecycle is affected, not in the normal edit loop).
- **Current state:** `apps/macos/` and `engine/` contain no product code yet (only area READMEs
  and `.gitkeep` placeholders); there are no build/test commands there yet.

## Limits and do-not-touch

- **Phase 0 only:** do not add product code to `apps/` or `engine/`; spike code lives in `.local/spikes/`.
  Do not start Phase 1 features until H1–H5 are approved (or fallbacks accepted) and ADR-0006 is
  decided — unless the user explicitly says so.
- **Git:** repository initialized with `origin` → `fsjorgeluis/bloodstream` (public). Do not
  force-push. `.local/` (including `.local/spikes/`) is gitignored and must stay local-only.
- **Never commit:** `.local/` (raw benchmarks, baselines, research), credentials, API keys, or
  provider secrets. Never store or log credentials in app/engine code.
- **Approval required:** new dependencies, schema/migrations, protocol methods or error codes,
  engine FFI, and scope beyond the active slice. `no unsafe`; engine FFI only with an ADR.
- **Naming:** never mention third-party launcher names or "the reference app/product" in docs,
  product, specs, or artifacts.
- **OpenSpec boundary:** `/opsx-explore`, `/opsx-propose`, and `/opsx-update` edit planning
  artifacts only — never project code in the same turn. Implementation starts only when the user
  explicitly starts apply (`/opsx-apply`). Do not hand-edit `.opencode/commands/opsx-*.md` or
  `.claude/commands/opsx/`; refresh with `openspec update`.
- **ADRs:** never rewrite accepted ADRs (status/typo updates only); supersede with a new one from
  `docs/adr/0000-template.md`, add the row in `docs/adr/README.md`, and link from
  `docs/DESIGN.md`. Behavior specs/changes go in OpenSpec; architecture decisions go in ADRs;
  do not duplicate them.

## Non-obvious conventions

- **Where docs go:** phases/gates/hypotheses → `docs/ROADMAP.md`; feature IDs/priority/status/NFRs
  → `docs/FEATURES.md`; architecture/protocol/data model/benchmark method → `docs/DESIGN.md`;
  accepted decisions → `docs/adr/`; Phase 0 evidence → `docs/spikes/poc-report.md`; benchmark
  aggregates only (method + numbers + machine/versions) → `bench/results/YYYY-MM-DD-<topic>.md`;
  raw data → `.local/`. All docs are in English.
- **Engine boundaries:** shell owns macOS APIs/panel UI; engine owns logic/index/search/storage/Lua
  host/AI bridge. Engine stdout is JSON-RPC only; logs go to stderr; binaries/icons never cross
  RPC (paths/hashes only). Hexagonal rule: `core/{domain,ports,usecases}` has no I/O and imports no
  adapter; adapters depend on core and are named `<Technology><Capability>`; only `app/` wires
  them. Ports are capabilities (not per-function wrappers); core tests use fakes via `provide`.
  The Swift shell is deliberately not hexagonal — don't add ceremony there.
- **Lua extensions** are plugins, not ports/adapters: they run inside `LuaExtensionHost`; every
  host function passes its permission guard. No OS/file/network/FFI access or native binaries.
- **Local data:** only under `~/Library/Application Support/Bloodstream/` (tests/spikes may set
  `BLOODSTREAM_DATA_DIR`), directories `0700`, files `0600`; no network without explicit user
  action. AI is optional: the app must work fully with no provider configured.
- **Slices:** follow the active slice ID and demo checklist in `docs/ROADMAP.md`; create only
  ports/adapters/packages/tables the slice uses. Copy existing patterns before abstracting; the
  active change's design/tasks win over speculative future needs.

## Definition of done

- Run the checks named by the active change: `openspec validate <change> --strict`, `blood check`
  + `blood test` for engine work, `swift test` for shell work, and any slice build/verify scripts.
  Mark a task `[x]` only when its specified behavior is implemented and verified.
- A slice is done only when its human demo checklist passes (record pass/fail notes), affected NFR
  measurements are recorded with machine/macOS/Blood version/build mode/method/limitations, and
  all ROADMAP/FEATURES/ADR/poc-report updates in the change are done. Earlier slice demos must
  still work.
- Benchmarks: release builds only; commit aggregates, never raw data; never report a number
  without its method.
- Final report: list files changed, exact commands run with results (pass/fail, test counts,
  measurements), demo evidence, and anything not run or still blocked. Never claim an unrun check.
