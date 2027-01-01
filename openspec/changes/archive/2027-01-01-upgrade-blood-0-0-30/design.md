## Context

See `proposal.md` for motivation. Blood is pre-1.0, so there is no backward compatibility guarantee before 1.0. `.Blood` dependencies (`bsqlite`, `fuzzy`) lock to `refs/tags/vX.Y.Z` matching the compiler version, so a compiler upgrade requires `blood pkg update`. Blood `0.0.30` sets `OLDEST_CHECKOUT_PIN` to `0.0.30` (it will not auto-dispatch a `0.0.26`-pinned checkout; rollback uses the `0.0.26` binary explicitly). Internal formats moved (`CACHE_FORMAT` 43→52, `FORM_VERSION` 5→7), so `blood load .` is required after upgrading. Blood `0.0.30` requires Apple Clang ≥ 17 on arm64; local machine has Apple Clang 21.0.0 and GitHub `macos-15` default Xcode 16.4 provides Apple Clang 17.0.0.

A completed, non-destructive pre-trial was already run in isolated `$TMPDIR` copies (now deleted; the repository and `~/.blood` were untouched):

- SHA-256 of the official Blood `0.0.30` tarball verified.
- Adding `.Random` to `bsqlite` `Dep.caps`, running `blood pkg update`, then `blood rewrite --to 0.0.30 --from 0.0.26` (direct rewrite, no bridges, 0 `.blood` source files rewritten, only `toolchain:` bumped).
- `blood load .` and `blood check` clean with zero logic edits; `51/51` tests pass on BOTH `0.0.26` and `0.0.30` under normal `umask 022`. Note: `umask 077` masks `create_dir_mode(0o755)` in one test on both versions — run tests with a normal umask.
- `blood lint` already fails on `0.0.26` (pre-existing findings, fewer on `0.0.30`); CI runs `blood check` and `blood test`, not `lint`.
- Release binary size `5,229,914 B` (`0.0.26`) → `4,730,922 B` (`0.0.30`, −9.5%), linking only `libSystem.B.dylib`.
- SQLite `journal_mode=delete` (rollback journal, NOT WAL), so the `bsqlite` `0.0.29` macOS WAL sync change (#13271) does not affect default durability. `kill -9` restart preserved the `usage` row, `schema_version=1`, and `0700`/`0600` permissions.
- `fuzzy` scoring algorithm unchanged (1-allocation escaped-token decode + `std.bytes.is_valid_utf8`).
- Apple Clang floor ≥ 17 satisfied locally (21.0.0) and on `macos-15` CI (17.0.0).

## Goals / Non-Goals

**Goals:**
- Upgrade the pinned Blood toolchain and `.Blood` lock refs to `0.0.30` with a single-source-of-truth `system.hello` `bloodVersion`, keeping V1.1 behavior, protocol `1`, product version `2026.1231.0-beta.0`, and `schema_version` `1` intact.
- Satisfy the modified `engine-rpc` (startup handshake) and `product-packaging` (clean-checkout build) requirements in the delta specs.
- Supersede ADR-0010 with ADR-0011 so the durable pin and versioning decisions stay accurate without rewriting accepted ADR text.

**Non-Goals:**
- No `blood lint` cleanup and no `lint` CI gate.
- No SQLite journal mode/WAL change, schema/migration, product CalVer version change, RPC protocol or method/error-code changes, or feature scope expansion.
- No new external dependencies; `.local/spikes/` is never touched; raw `.local/bench/` data is never committed.

## Decisions

1. **Worktree isolation and side-by-side toolchain.** Work in the isolated git worktree `/Users/jorge/Development/projects/ai/bloodstream-blood-0-0-30` on branch `chore/upgrade-blood-0-0-30` from `origin/main` (`f6fe063`), so uncommitted `v1-2-calculator` work in `/Users/jorge/Development/projects/ai/bloodstream` is never touched. Install `0.0.30` side by side with `blood toolchain install 0.0.30`, which creates `~/.blood/toolchains/v0.0.30` without changing `~/.blood/default` (stays `toolchains/v0.0.26`). Never run `blood update` or `blood toolchain default`. Alternative considered: upgrading in the primary checkout — rejected due to isolation risk.

2. **Verified upgrade order in worktree `engine/`.** Edit `bsqlite` `caps` to `[.Clock, .Fs, .Random, .Stdio]`; run `BLOOD_TOOLCHAIN=local ~/.blood/toolchains/v0.0.30/blood pkg update` BEFORE rewrite (rewrite refuses mismatched lock refs); preview then apply `BLOOD_TOOLCHAIN=local ~/.blood/toolchains/v0.0.30/blood rewrite --to 0.0.30 --from 0.0.26 --apply --allow-dirty` (only bumps `toolchain:`); then run `blood load .` with the default package cache (`~/.cache/blood/v1/pkgs`), never custom cache dirs in group-writable paths. Once `toolchain: "0.0.30"` is set, plain `blood` auto-dispatches to installed `0.0.30` inside the worktree while the original checkout remains on `0.0.26`.

3. **Single source of truth for `system.hello`.** In `engine/adapters/inbound/rpc/rpc.blood`, set `BLOOD_VERSION` to `"0.0.30"` and make `handle_hello` build the JSON using `ENGINE_VERSION` and `BLOOD_VERSION` via Blood `${...}` string interpolation (same idiom as line 274 `"engine: bloodstream-engine ${ENGINE_VERSION} ready"`). Keep `"protocol":1` (or an interpolation that compiles cleanly given `PROTOCOL_VERSION` is `u64`), `engineVersion` `"2026.1231.0-beta.0"`, and exact byte output `{"protocol":1,"engineVersion":"2026.1231.0-beta.0","bloodVersion":"0.0.30"}` as asserted by exact-string tests in `rpc_tests.blood` and `rpc_contract_tests.blood`. Empirically verified trap: updating `BLOOD_VERSION` alone left `handle_hello` reporting `0.0.26`. Satisfies `engine-rpc` handshake requirement.

4. **ADR-0011 supersedes ADR-0010.** Create `docs/adr/0011-product-versioning-engine-layout-and-toolchain-pin.md` from `docs/adr/0000-template.md` carrying over all ADR-0010 architectural decisions unchanged (single Blood package with ring folders/namespaces, UTC calendar product versioning with numeric `CFBundleShortVersionString` and unchanged product version source, independent integer `meta.schema_version` starting at `1`), update the pinned Blood toolchain to `0.0.30`, and record that `package.lock` tracks `toolchain` in `engine/package.blood`, with future Blood patch upgrades handled via explicit OpenSpec upgrade tasks rather than rewriting ADR text. Change ONLY the `Status:` line of ADR-0010 to `Superseded by ADR-0011`, update/add rows in `docs/adr/README.md`, and point `docs/DESIGN.md` ADR links/mentions (lines 77, 121, 132, 159, 200, 549, 586) to ADR-0011.

5. **Surgical version-pin edits and historical-reference audit.** Restrict edits to the enumerated lines in `engine/`, `apps/macos/Tests/`, `scripts/`, `.github/`, `README.md`, `AGENTS.md`, `docs/DESIGN.md`, `.github/ISSUE_TEMPLATE/bug_report.yml`, and `CHANGELOG.md`. Deliberately preserve historical `0.0.26` strings in the dated `CHANGELOG.md` `2026.1231.0-beta.0` section (line 15), `docs/ROADMAP.md` line 188 (do not touch `docs/ROADMAP.md` at all), `docs/DESIGN.md` line 284 (V0.3 spike) and line 439 (V0.2 `pkg/lua` evidence), `bench/README.md` line 46 and existing `bench/results/*.md`, `docs/adr/0002-sandboxed-lua-extensions.md` line 60, and ADR-0010 body. Final `git grep 0.0.26` audit must show only those intentional historical hits.

6. **Verification gate and evidence.** Run `openspec validate upgrade-blood-0-0-30 --strict`, `blood check` and `blood test` in `engine/`, `swift test` in `apps/macos/`, `scripts/build_run.sh --no-open` plus bundle checks (`du -sk dist/Bloodstream.app` ≤ `20480` KiB, `codesign --verify --deep --strict`, `CFBundleIdentifier`, `CFBundleIconFile`, `CFBundleShortVersionString` parity), `scripts/smoke_rpc.sh`, `scripts/verify_state.sh`, `scripts/engine_contract_test.sh`, and release `scripts/bench_v1_1.sh snapshot` (plus app size from the built bundle). Record release benchmark/size aggregates in `bench/results/2027-01-01-blood-0-0-30-upgrade.md` with method, machine, macOS, Blood version/build hash, release build mode, comparison against `bench/results/2026-12-31-v1-1-search-launch-apps.md`, and limitations; raw `.local/bench/` data is never committed. `blood lint` is explicitly not a gate.

7. **Rollback.** The global default never leaves `0.0.26`; `~/.blood/toolchains/v0.0.26/blood` remains available. Reverting the branch restores `0.0.26` manifest/lock/strings with no user data migration (`schema_version` unchanged at `1`).

8. **Delivery and OpenSpec flow inside the branch.** After all apply tasks pass and are marked `[x]`, commit 1 = implementation + docs + ADR + benchmark aggregate; commit 2 = `openspec archive upgrade-blood-0-0-30` (or current CLI archive command, non-interactive flags per `openspec archive --help`) syncing deltas into `openspec/specs/engine-rpc/spec.md` and `openspec/specs/product-packaging/spec.md` and moving the change to `openspec/changes/archive/2027-01-01-upgrade-blood-0-0-30` (matching repo PR #6 convention). Push the branch to `origin`, open a PR to `main` with `gh pr create` following `.github/pull_request_template.md` in English (checking only verification items actually run). Per maintainer decision and repo convention, do **not** run manual `workflow_dispatch` CI on the branch: `.github/workflows/ci.yml` intentionally runs on `main` after maintainer review/merge (plus optional maintainer-initiated manual dispatch), and the PR is reviewed with local verification evidence covering every `ci.yml` step. Do NOT merge the PR, do NOT create/push tags, do NOT modify workflow triggers, and do NOT touch `release.yml` publish conditions.

## Risks / Trade-offs

- **Pre-1.0 upstream churn** → Mitigated by the full real pre-trial in isolated copies and pinned lock hashes at commit `c28f09053cb2fdabfd3bd6ee6aa8222ad3614309`.
- **`handle_hello` hardcoded literal regression** → Mitigated by interpolation from version constants plus exact-string tests in `rpc_tests.blood` and `rpc_contract_tests.blood`.
- **`scripts/build_run.sh` kills any running `Bloodstream.app/Contents/MacOS/Bloodstream` process by pattern** → Mitigation: maintainer should keep the app closed during the local script run and pass `--no-open`.
- **CI does not run automatically on PR open** → By design and maintainer choice, CI runs after merge to `main`; before merge the PR carries local release verification evidence running the same checks (`blood check`/`test`, `swift test`, bundle build/identity/size, and all three RPC/state scripts).
- **Future merge of `v1-2-calculator`** → Overlapping files `AGENTS.md`, `scripts/smoke_rpc.sh`, and `scripts/engine_contract_test.sh` have disjoint hunks (verified line numbers: 17/25 vs 62–70; 44 vs 11–24; 77 vs 11–24).
- **`blood lint` pre-existing non-zero status** → Explicitly not a gate; CI runs `blood check` and `blood test`.

## Migration Plan

1. Install `0.0.30` side by side; verify `~/.blood/default` remains `toolchains/v0.0.26`.
2. In worktree `engine/`: add `.Random` cap, `pkg update`, preview/apply `rewrite`, `blood load .`.
3. Apply all version-pin, interpolation, test, script, workflow, docs, ADR-0011, and CHANGELOG edits.
4. Run the full verification gate and record the release benchmark aggregate.
5. `openspec validate --strict`, commit implementation, archive change into `openspec/specs/` + `openspec/changes/archive/`, push branch, open PR, dispatch CI.
6. Rollback by reverting the branch; no user data migration needed.
