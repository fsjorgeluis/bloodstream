## 1. Toolchain and manifest/lock migration

- [x] 1.1 Install Blood `0.0.30` side by side with `blood toolchain install 0.0.30`, verify `~/.blood/toolchains/v0.0.30` exists and `~/.blood/default` still points to `toolchains/v0.0.26` (never run `blood update` or `blood toolchain default`).
- [x] 1.2 In `engine/package.blood`, update `toolchain` to `0.0.30` and add `.Random` to `bsqlite` `Dep.caps` so it becomes `[.Clock, .Fs, .Random, .Stdio]` (local RNG only, no network).
- [x] 1.3 Run `BLOOD_TOOLCHAIN=local ~/.blood/toolchains/v0.0.30/blood pkg update` in `engine/` BEFORE rewrite, and verify `engine/package.lock` locks `.Blood` deps `bsqlite` and `fuzzy` to `refs/tags/v0.0.30` at commit `c28f09053cb2fdabfd3bd6ee6aa8222ad3614309`.
- [x] 1.4 Preview and apply `BLOOD_TOOLCHAIN=local ~/.blood/toolchains/v0.0.30/blood rewrite --to 0.0.30 --from 0.0.26 --apply --allow-dirty` in `engine/` (only `toolchain:` bumped; 0 `.blood` source files rewritten), then run `blood load .` with the default package cache (`~/.cache/blood/v1/pkgs`).
- [x] 1.5 Run `blood check` and `blood test` in `engine/` under normal `umask 022`; verify 51/51 tests pass and `blood --version` resolves to `0.0.30` inside the worktree (specifically in `engine/` where `package.blood` lives; the worktree root has no `package.blood` and uses global default `0.0.26`).

## 2. `bloodVersion` single source of truth and test/script expectations

- [x] 2.1 In `engine/adapters/inbound/rpc/rpc.blood`, set `BLOOD_VERSION` to `"0.0.30"` (line 5) and change `handle_hello` (line 82) to build its JSON via `${...}` interpolation of `ENGINE_VERSION` and `BLOOD_VERSION` (same idiom as line 274), keeping `protocol` `1` and `engineVersion` `"2026.1231.0-beta.0"` unchanged and producing byte-exact `{"protocol":1,"engineVersion":"2026.1231.0-beta.0","bloodVersion":"0.0.30"}`.
- [x] 2.2 Update `bloodVersion` expectations to `"0.0.30"` in `engine/adapters/inbound/rpc/rpc_tests.blood` (line 96) and `engine/tests/rpc_contract_tests.blood` (lines 90, 94); re-run `blood check` and `blood test` in `engine/`.
- [x] 2.3 Update Swift test fixtures to `"0.0.30"` in `apps/macos/Tests/BloodstreamTests/ShellModelTests.swift` (lines 35, 38) and `apps/macos/Tests/BloodstreamTests/EngineClientTests.swift` (lines 56, 119, 158, 243).
- [x] 2.4 Update ONLY the `bloodVersion` assertion to `"0.0.30"` in `scripts/smoke_rpc.sh` (line 35) and `scripts/engine_contract_test.sh` (line 68); confirm no other lines change.

## 3. CI/workflow pins, docs version pins, badge, and changelog

- [x] 3.1 Update `BLOOD_VERSION: "0.0.30"` in `.github/workflows/ci.yml` (line 21) and `.github/workflows/release.yml` (line 83) without changing runners (`macos-15`), triggers, or permissions.
- [x] 3.2 Update current toolchain references to `0.0.30` in `README.md` (lines 82, 109), `AGENTS.md` (lines 17 and 25 only for toolchain strings), `docs/DESIGN.md` (line 136 `toolchain 0.0.30` and line 252 Blood `0.0.30`), `.github/ISSUE_TEMPLATE/bug_report.yml` (line 52 placeholder), and current pins in `engine/README.md` (lines 13, 74).
- [x] 3.3 Update README Blood badge (line 9) to `[![Blood 0.0.30](https://img.shields.io/badge/Blood-0.0.30-8B0000)](https://blood-lang.org/)` (wine-red hex `8B0000`, label `Blood 0.0.30`).
- [x] 3.4 Add entries under `### Changed` of `CHANGELOG.md`'s existing `## [Unreleased]` section per `CONTRIBUTING.md` covering the toolchain upgrade and README Blood badge color, leaving the dated `## [2026.1231.0-beta.0]` release section untouched.

## 4. ADR-0011 and ADR cross-references

- [x] 4.1 Create `docs/adr/0011-product-versioning-engine-layout-and-toolchain-pin.md` from `docs/adr/0000-template.md` superseding ADR-0010: carry over all ADR-0010 architectural decisions unchanged (single Blood package with ring folders/namespaces, UTC calendar product versioning with numeric `CFBundleShortVersionString` and unchanged product version source, independent integer `meta.schema_version` starting at `1`), pin Blood `0.0.30`, and record that `package.lock` tracks `toolchain` in `engine/package.blood` with future Blood patch upgrades done via explicit OpenSpec upgrade tasks rather than rewriting ADR text.
- [x] 4.2 Change ONLY the `Status:` line of `docs/adr/0010-*.md` to `Superseded by ADR-0011`, and update/add the corresponding rows in `docs/adr/README.md`.
- [x] 4.3 Point `docs/DESIGN.md` ADR links/mentions (lines 77, 121, 132, 159, 200, 549, 586), plus active ADR references in `AGENTS.md` and `engine/README.md`, to ADR-0011; leave historical `0.0.26` strings on lines 284 and 439 untouched.

## 5. Full verification and benchmark evidence

- [x] 5.1 Run `swift test` in `apps/macos/`.
- [x] 5.2 Run `scripts/build_run.sh --no-open` (with the app closed) and verify `du -sk dist/Bloodstream.app` ≤ `20480` KiB, `codesign --verify --deep --strict`, `CFBundleIdentifier`, `CFBundleIconFile`, and `CFBundleShortVersionString` parity.
- [x] 5.3 Run `scripts/smoke_rpc.sh`, `scripts/verify_state.sh`, and `scripts/engine_contract_test.sh`; verify handshake reports Blood `0.0.30`, `schema_version=1`, `0700`/`0600` permissions, and `kill -9` restart survival.
- [x] 5.4 Run release `scripts/bench_v1_1.sh snapshot` plus capture the built app bundle size, and record aggregate-only evidence in `bench/results/2027-01-01-blood-0-0-30-upgrade.md` with method, machine, macOS, Blood version/build hash, release build mode, comparison against `bench/results/2026-12-31-v1-1-search-launch-apps.md`, and limitations (never commit raw `.local/bench/` data). (Also ran 600 s release `soak` for engine reliability comparison; panel/UI NFRs not re-run and recorded as limitation.)
- [x] 5.5 Run `git grep 0.0.26` and confirm only intentional historical/provenance hits remain (dated `CHANGELOG.md` release section plus new Unreleased upgrade note, `docs/ROADMAP.md` line 188, `docs/DESIGN.md` lines 284 and 439, `bench/README.md` line 46 and `bench/results/*.md` baseline comparisons, `docs/adr/0002-sandboxed-lua-extensions.md` line 60, ADR-0010 body, ADR-0011 supersession context, `docs/spikes/poc-report.md` Phase 0 evidence, and archived OpenSpec changes; live `openspec/specs/` pins update via `openspec archive` in commit 2); verify `docs/ROADMAP.md` and `.local/spikes/` are untouched.
- [x] 5.6 Run `openspec validate upgrade-blood-0-0-30 --strict` and verify exit 0.
- [x] 5.7 Verify isolation: primary checkout `/Users/jorge/Development/projects/ai/bloodstream` status unchanged and `~/.blood/default` still `toolchains/v0.0.26`; delivery/archive/PR steps follow `design.md` Decision 8 after all tasks are `[x]`.
