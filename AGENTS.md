# AGENTS.md

## Project

Bloodstream is a local-first macOS launcher: a Swift/AppKit shell (`apps/macos/`) plus a portable
Blood engine (`engine/`) over JSON-RPC 2.0/NDJSON stdio, sandboxed Lua extensions, and optional
user-provided AI. No accounts, cloud sync, or telemetry.

Code map: shell → `apps/macos/`; hexagonal engine → `engine/{core,adapters,app}/` (single Blood
package, ADR-0011); disposable Phase 0 slices → `.local/spikes/` (historical, local-only);
benchmark harness → `bench/` (aggregates in `bench/results/`); roadmap/features/design/UI
design/ADRs → `docs/` (`docs/UI_DESIGN.md` is the visual source of truth); behavior specs and
changes → `openspec/`.

## Commands

Run from repo root unless noted. Product/build versions and toolchain pins are in `versions.json`;
run `scripts/sync_versions.sh` after changing it and `scripts/sync_versions.sh --check` to verify
all synchronized manifests. OpenSpec is `1.9.0`; target macOS 15+ Apple Silicon.

- **OpenSpec (planning artifacts):** `openspec status --change <name> --json`,
  `openspec instructions <artifact> --change <name> --json`, `openspec validate <change> --strict`,
  `openspec list --json`. Artifacts: `proposal`, `specs`, `design`, `tasks`.
- **Blood (run in `engine/`):** `blood check`, `blood test`, focused `blood test -k <substring>`,
  `blood build bloodstream_engine.app.main --release -o <path>`. Use `blood guide` for
  language/API reference. The Blood pin is declared in `versions.json` and synchronized into
  `engine/package.blood`; upgrades are explicit tasks. Unit tests are colocated as
  `*_tests.blood`; RPC contract fixtures live in `engine/tests/`.
- **Swift (run in `apps/macos/`):** `swift build -c release`, `swift test`, focused
  `swift test --filter <TestClass>`. Package is SwiftPM (`Bloodstream` + `BloodstreamTests`,
  macOS 15, Swift 5 mode, AppKit/Carbon).
- **Product scripts (run from repo root):**
  `scripts/sync_versions.sh [--check]` (write synchronized manifests or verify them read-only),
  `scripts/build_run.sh [--no-open]` (release engine + shell → signed `dist/Bloodstream.app`),
  `scripts/smoke_rpc.sh` (release engine hello/ping/app query/unknown method),
  `scripts/verify_state.sh` (open action → SQLite row → `kill -9` → restart survival,
  `0700`/`0600`, product schema `1`),
  `scripts/engine_contract_test.sh` (stdio JSON-RPC contract/concurrency/error survival),
  `scripts/e2e.sh list|run <scenario> [--no-build] [--keep]` (headless engine/UI E2E scenarios;
  artifacts under `.local/e2e/`; see `.agents/skills/headless-e2e/SKILL.md` for adding scenarios;
  UI scenarios are local GUI-session only, engine scenario runs in CI),
  `scripts/bench_v1_1.sh [snapshot|app|idle-app|soak|app-soak|clean]` (release benchmarks; run
  when perf/lifecycle is affected, not in the normal edit loop; raw data goes to `.local/bench/`).
- **CI/release workflows (convention — do not change casually):**
  `.github/workflows/ci.yml` runs **only on pushes to `main` and manual `workflow_dispatch`**,
  not on PR open/synchronize/commits; PRs are reviewed without per-commit CI runs, and CI runs
  after merge. `.github/workflows/release.yml` triggers on pushes to `main` or `v*` tags, but the
  `publish` job runs **only when the tag `v<engine/package.blood version>` exists and its commit
  is merged into `main`**; it validates tag/version parity, runs the same tests/build/smoke
  checks on the standard free `macos-15` arm64 runner (never larger/paid runners), uploads the
  ad-hoc-signed app zip, and creates a GitHub release (prerelease if the version has a beta
  suffix). Tags are created manually by the maintainer after merge/approval; never auto-create
  tags or add `pull_request` triggers. Use `scripts/tag_release.sh [--dry-run]` to create and
  push the annotated `v<version>` tag after checking clean `main`, version/Info.plist/CHANGELOG
  parity, and tag absence; keep this convention aligned with `README.md`.
- **Current state:** Phase 1 is in progress; V1.1 (search & launch apps product) provides the
  app-only `apps/macos/` shell and `engine/` package with the "pulse / stream" visual foundation.
  Calculator, settings, extensions, AI, and file search are not yet implemented in product paths;
  `.local/spikes/` remains untouched historical Phase 0 evidence.

## Limits and do-not-touch

- **Active slice only:** add product code to `apps/` and `engine/` only within the active
  OpenSpec slice and ADR-0009 scope; do not introduce speculative ports, adapters, tables, or
  later-phase features. `.local/spikes/` is historical and must stay local-only and untouched.
- **Git:** repository initialized with `origin` → `fsjorgeluis/bloodstream` (public). Do not
  force-push. `.local/` (including `.local/spikes/`) is gitignored and must stay local-only.
- **Never commit:** `.local/` (raw benchmarks, baselines, research), credentials, API keys, or
  provider secrets. Never store or log credentials in app/engine code. Product build outputs
  (`dist/`, `.build/`) are gitignored.
- **No test residue in persistent locations outside the repo:** every test, benchmark, or manual
  check that writes to persistent machine locations (`~/Applications`, `/Applications`,
  `~/Library`, `/Library`, LaunchAgents, login items, TCC/preferences, or similar) must record
  and remove it on success, failure, and `SIGINT`/`SIGTERM` (`trap`/`finally`), then verify no
  leftovers remain. `$TMPDIR`/`/tmp` are ephemeral and may be used as scratch, but persistent
  paths must never be left behind; never install fixtures into `/Applications`. Product
  Bloodstream data under `~/Library/Application Support/Bloodstream` is the application's own
  data, not test residue.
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
  UI visual language/tokens/panel anatomy/UI copy/appearance → `docs/UI_DESIGN.md`;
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
  (Not part of the V1.1 product baseline; returns in Phase 3.)
- **Local data:** only under `~/Library/Application Support/Bloodstream/` (tests/benchmarks may
  set `BLOODSTREAM_DATA_DIR`), directories `0700`, files `0600`; product SQLite schema starts at
  integer `meta.schema_version` `1` (`meta` + `usage` only in V1.1; independent of CalVer per
  ADR-0011; reject newer schemas with stderr diagnostic and non-zero exit); no network without
  explicit user action. AI is optional: the app must work fully with no provider configured.
- **Product versioning:** read the current value from `versions.json`. The full version follows
  UTC calendar `YYYY.MDD.P` with an optional beta suffix; `CFBundleShortVersionString` stays
  numeric (ADR-0011). Run `scripts/sync_versions.sh` after changing the config.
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
