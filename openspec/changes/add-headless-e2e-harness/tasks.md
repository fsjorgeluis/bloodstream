# Tasks

## 1. Runner foundation and engine scenario

- [x] 1.1 Create `scripts/e2e.sh` and the `scripts/e2e/` Python stdlib package: scenario registry, `list`/`run <scenario>` CLI, `--no-build`/`--keep`, shared `CheckRunner` (`PASS`/`FAIL`/`NOTE`), process/wait/temp helpers, and `.local/e2e/<scenario>-<timestamp>/` report writer (`report.txt`, `report.json` with scenario, passed/failed, failedChecks, artifacts) with non-zero exit on failure; verify with `python3 -m py_compile` over the modules, `scripts/e2e.sh list` exiting 0, and an unknown scenario exiting non-zero.
- [x] 1.2 Add signal-aware cleanup to the harness: kill child process groups and remove temp workspaces/fixtures on success, failure, `SIGINT`, and `SIGTERM`; `--keep` may retain only a temp work dir under `$TMPDIR` for debugging. Verify an interrupted engine run leaves no temp fixture/child process behind and that a normal run leaves no residue.
- [x] 1.3 Implement the `engine-contract` scenario driving the real release `bloodstream-engine` over stdio JSON-RPC with temp `BLOODSTREAM_DATA_DIR`: handshake/version, empty/term/calculator queries, malformed/unknown/bad-params errors with engine alive, concurrent id correlation, `action.run` checking `open` returns the expected open effect and `reveal` returns `-32602` (`Invalid params`), kill `-9` restart usage persistence, schema `1` with `0700`/`0600`, stdout JSON-RPC purity, stderr diagnostics. Verify `scripts/e2e.sh run engine-contract` exits 0 with complete report/artifacts and no working-tree changes; confirm `scripts/smoke_rpc.sh`, `scripts/engine_contract_test.sh`, and `scripts/verify_state.sh` still pass unchanged.
- [x] 1.4 Add the engine E2E step to `.github/workflows/ci.yml` on `macos-15` using `--no-build` against the release engine, and document the runner commands/artifacts in `scripts/README.md`. Verify the documented local command matches the CI step and passes.

## 2. Engine test-only fixture scan roots

- [x] 2.1 Add the optional `BLOODSTREAM_E2E_APP_DIRS` test-only override in `engine/adapters/outbound/index/app_index.blood`: append non-empty colon-separated roots only when set; leave default `/Applications`, `/System/Applications`, `~/Applications` discovery unchanged when unset/empty. Add colocated Blood tests for both paths; verify `(cd engine && blood check && blood test)` passes.
- [x] 2.2 Extend engine verification for the fixture seam: create a temp `Fixture.app` and assert with `BLOODSTREAM_E2E_APP_DIRS` set that `query` returns `app:<temp>/Fixture.app` with the app item shape, and without the override the fixture is absent/default roots unchanged; verify via `scripts/e2e.sh run engine-contract` and cleanup leaves no temp fixture.

## 3. UI E2E mode, driver, and ui-panel scenario

- [x] 3.1 Add gated app E2E mode: `AppDelegate` recognizes `--e2e <scenario>`, uses an isolated `UserDefaults` suite from the E2E environment, skips global hotkey registration and failure alert, passes through `BLOODSTREAM_DATA_DIR`/`BLOODSTREAM_E2E_APP_DIRS` to the engine, and hands off to the driver after engine readiness; add only minimal test-seam helpers in `PanelController` needed to show/hide/query/navigate/invoke actions without changing normal behavior. Verify `(cd apps/macos && swift build -c release && swift test)` passes and normal startup/`--benchmark-panel` code paths remain intact.
- [x] 3.2 Implement `apps/macos/Sources/E2E/UIE2EDriver.swift` with step/wait/report helpers, `report.json` + `e2e-done.json`, best-effort window screenshots via `screencapture -x -l <windowNumber>`, clipboard snapshot/restore around copy checks, and the `ui-panel` steps: show panel, app query results, calculator ok/error rows, arrow navigation/selection, Enter opens fixture through the real `NSWorkspace.open` path, calculator Enter copies canonical value, Escape hides, quit. Verify the driver compiles into the release bundle and `swift test` passes; record any non-automated pointer/keyboard limitation in the report.
- [x] 3.3 Implement host `ui-panel` scenario in Python: build/locate signed release `dist/Bloodstream.app` (`build_run.sh --no-open` unless `--no-build`), create temp workspace and disposable `Fixture.app` (marker executable under temp, never `/Applications` or `~/Applications`), launch the app executable directly with isolated env, wait for completion with timeout, collect reports/logs/screenshots, and run host checks: fixture marker observed, isolated engine/DB state and permissions, no leftover processes/fixtures, clipboard restored, and no persistent preferences/LaunchServices residue. Fail non-zero with a clear diagnostic when no usable GUI session exists. Verify `scripts/e2e.sh run ui-panel` and `scripts/e2e.sh run ui-panel --no-build` pass in a logged-in GUI session and leave no residue.

## 4. Skill and documentation

- [x] 4.1 Add `.agents/skills/headless-e2e/SKILL.md` matching repo skill conventions with: list/run commands, artifact locations, isolation/cleanup invariants, CI/local split, how to add an engine scenario and a UI scenario, and honest limitations (controller/model-driven, GUI session required, screenshots best-effort). Verify every command/path in the skill exists and matches `scripts/e2e.sh --help`/`list`.
- [x] 4.2 Add the `AGENTS.md` commands-section pointer to the skill/runner and update `docs/DESIGN.md` §12 testing strategy to describe engine vs UI E2E, fixture seam, artifacts, and limitations; verify links/paths exist and documented commands run as written.

## 5. Integration verification

- [x] 5.1 Run and verify the full matrix: `openspec validate add-headless-e2e-harness --strict`; `(cd engine && blood check && blood test)`; `(cd apps/macos && swift build -c release && swift test)`; `scripts/build_run.sh --no-open`; `scripts/smoke_rpc.sh`; `scripts/engine_contract_test.sh`; `scripts/verify_state.sh`; `scripts/e2e.sh run engine-contract --no-build`; `scripts/e2e.sh run ui-panel --no-build`; confirm reports/artifacts are under `.local/e2e/`, `git status --porcelain` shows only expected source/docs changes, and no test residue remains in persistent locations.

## Workflow follow-up

- Proposal confirmed by `fsjorgeluis` on PR #13 (including `action.run` open/reveal correction); implementation completed.
- After implementation review, archive the change and verify the archived result.
