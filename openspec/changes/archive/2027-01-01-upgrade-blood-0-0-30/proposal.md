## Why

The engine pins Blood `0.0.26` in `engine/package.blood` `toolchain` and in the live `engine-rpc` and `product-packaging` specs, while Blood `0.0.30` is the latest release (four releases later: `0.0.27`, `0.0.28`, `0.0.29`, `0.0.30`; tag commit `c28f09053cb2fdabfd3bd6ee6aa8222ad3614309`, released 2027-01-01). Project rules require Blood upgrades as explicit OpenSpec tasks and require the `system.hello` `bloodVersion` and live specs to match the pinned toolchain; the maintainer also requested recoloring the README Blood badge from blue (`5B5BD6`) to wine red (`8B0000`, referencing "blood").

This change preserves the V1.1 (search & launch apps) slice behavior and demo checklist while upgrading the compiler and lockfile. Affected NFRs are the `engine-rpc` performance/reliability budget (ping latency, cold start, idle memory/CPU, 1-hour soak) and the `product-packaging` app size budget; docs to update are `README.md`, `AGENTS.md`, `docs/DESIGN.md`, `CHANGELOG.md`, `docs/adr/`, and `bench/results/`.

## What Changes

- Pin Blood `0.0.30` in `engine/package.blood` `toolchain`, add `.Random` to `bsqlite` `Dep.caps` so it becomes `[.Clock, .Fs, .Random, .Stdio]` (required by `bsqlite` since 0.0.27 for per-connection ChaCha20 `random()`/`randomblob()`; local RNG only, no network), and regenerate `engine/package.lock` via `blood pkg update` so `.Blood` deps `bsqlite` and `fuzzy` lock to `refs/tags/v0.0.30` at commit `c28f09053cb2fdabfd3bd6ee6aa8222ad3614309`.
- Update `bloodVersion` reported by `system.hello` to `"0.0.30"` in `engine/adapters/inbound/rpc/rpc.blood` in BOTH places (currently `BLOOD_VERSION` const on line 5 and a separate hardcoded JSON literal inside `handle_hello` on line 82), and make `handle_hello` build the JSON using the version constants via Blood `${...}` string interpolation (same idiom already used on line 274 `"engine: bloodstream-engine ${ENGINE_VERSION} ready"`) so there is a single source of truth. Keep `protocol` `1` and `engineVersion` `"2026.1231.0-beta.0"` unchanged.
- Update `bloodVersion` expectations in `engine/adapters/inbound/rpc/rpc_tests.blood` (line 96), `engine/tests/rpc_contract_tests.blood` (lines 90, 94), `apps/macos/Tests/BloodstreamTests/ShellModelTests.swift` (lines 35, 38), and `apps/macos/Tests/BloodstreamTests/EngineClientTests.swift` (lines 56, 119, 158, 243).
- Update the `bloodVersion` assertion to `"0.0.30"` in `scripts/smoke_rpc.sh` (line 44) and `scripts/engine_contract_test.sh` (line 77) without modifying any other lines of those scripts.
- Update `BLOOD_VERSION: "0.0.30"` in `.github/workflows/ci.yml` (line 21) and `.github/workflows/release.yml` (line 83) without changing runners (`macos-15`), triggers, or permissions.
- Update current toolchain references in `README.md` (lines 82, 109), `AGENTS.md` (lines 17 and 25 only), `docs/DESIGN.md` (line 136 `toolchain 0.0.30` and line 252 Blood `0.0.30`), and `.github/ISSUE_TEMPLATE/bug_report.yml` (line 52 placeholder).
- Update README Blood badge (line 9) to `[![Blood 0.0.30](https://img.shields.io/badge/Blood-0.0.30-8B0000)](https://blood-lang.org/)` (wine-red hex `8B0000`, label `Blood 0.0.30`).
- Add a `## [Unreleased]` section with `### Changed` entries to `CHANGELOG.md` per `CONTRIBUTING.md` (toolchain upgrade and README Blood badge color), leaving the dated `## [2026.1231.0-beta.0]` release section untouched.
- Add ADR-0011 `docs/adr/0011-product-versioning-engine-layout-and-toolchain-pin.md` superseding ADR-0010: carry over ADR-0010's architectural decisions unchanged (single Blood package with ring folders/namespaces, UTC calendar product versioning with numeric `CFBundleShortVersionString` and unchanged product version source, independent integer `meta.schema_version` starting at `1`), update the pinned Blood toolchain to `0.0.30`, and record that `package.lock` tracks `toolchain` in `engine/package.blood` with future Blood patch upgrades performed through explicit OpenSpec upgrade tasks rather than rewriting ADR text. Change ONLY the `Status:` line of ADR-0010 to `Superseded by ADR-0011`, update/add rows in `docs/adr/README.md`, and point `docs/DESIGN.md` ADR links/mentions (lines 77, 121, 132, 159, 200, 549, 586) to ADR-0011.
- Record release benchmark/size evidence in a new aggregate-only file `bench/results/2027-01-01-blood-0-0-30-upgrade.md` (method, machine, macOS, Blood version/build hash, release build mode, comparison against `bench/results/2026-12-31-v1-1-search-launch-apps.md`, limitations; raw `.local/` data never committed).
- Explicit non-goals / untouched historical references: no `blood lint` cleanup (pre-existing lint findings on 0.0.26; CI runs `blood check` and `blood test`, not `lint`); no SQLite journal mode/WAL, schema (`schema_version` stays `1`), product CalVer version (`2026.1231.0-beta.0` stays), RPC protocol (`1` stays), or feature scope changes; no new external dependencies; never touch `.local/spikes/`. Historical `0.0.26` strings intentionally left unchanged in: dated `CHANGELOG.md` `2026.1231.0-beta.0` section (line 15), `docs/ROADMAP.md` line 188 (dated V1.1 closing note — do not touch `docs/ROADMAP.md` at all), `docs/DESIGN.md` line 284 (V0.3 spike) and line 439 (V0.2 `pkg/lua` evidence), `bench/README.md` line 46 and existing `bench/results/*.md`, `docs/adr/0002-sandboxed-lua-extensions.md` line 60, and ADR-0010 body.

## Capabilities

### New Capabilities
<!-- None -->

### Modified Capabilities

- `engine-rpc`: `system.hello` handshake now reports Blood version `0.0.30` instead of `0.0.26` (protocol `1` and engine version `2026.1231.0-beta.0` unchanged).
- `product-packaging`: clean-checkout product build now uses Blood `0.0.30` instead of `0.0.26` (Swift 6.4 toolchain and bundle identity/size budgets unchanged).

## Impact

- Engine manifest, lockfile, RPC implementation, and Blood unit/contract tests: `engine/package.blood`, `engine/package.lock`, `engine/adapters/inbound/rpc/rpc.blood`, `engine/adapters/inbound/rpc/rpc_tests.blood`, `engine/tests/rpc_contract_tests.blood`.
- Swift shell test fixtures: `apps/macos/Tests/BloodstreamTests/ShellModelTests.swift`, `apps/macos/Tests/BloodstreamTests/EngineClientTests.swift`.
- Product verification scripts: `scripts/smoke_rpc.sh`, `scripts/engine_contract_test.sh`.
- CI/release environment pins: `.github/workflows/ci.yml`, `.github/workflows/release.yml` (no runner, trigger, or permission changes).
- Docs and release notes: `README.md` (pins + wine-red Blood badge), `AGENTS.md`, `docs/DESIGN.md`, `.github/ISSUE_TEMPLATE/bug_report.yml`, `CHANGELOG.md`, `docs/adr/0011-product-versioning-engine-layout-and-toolchain-pin.md`, `docs/adr/0010-*.md` (status line only), `docs/adr/README.md`.
- New benchmark aggregate: `bench/results/2027-01-01-blood-0-0-30-upgrade.md` (raw `.local/bench/` data never committed).
- CI compatibility: Blood `0.0.30` requires Apple Clang ≥ 17 on arm64 and GitHub `macos-15` default Xcode 16.4 provides Apple Clang 17.0.0 (local machine has Apple Clang 21.0.0); `~/.blood/toolchains/v0.0.26` remains installed for rollback.
- Merge isolation: disjoint with concurrent `v1-2-calculator` branch work; uncommitted work in the primary checkout is untouched.
