---
name: headless-e2e
description: Runs and extends Bloodstream's headless E2E harness — GUI-free engine scenarios over real stdio JSON-RPC and local controller/model-driven UI scenarios against the signed release app.
---

# Headless E2E

Use this skill when you need end-to-end verification of Bloodstream without manual clicking, or when a slice adds behavior that should gain an engine/UI E2E scenario. The harness is dependency-free (Python 3 stdlib host runner + Swift in-app UI driver) and keeps raw artifacts under `.local/e2e/`.

## Run

From the repo root:

```bash
scripts/e2e.sh --help
scripts/e2e.sh list
scripts/e2e.sh run engine-contract            # builds release engine, GUI-free, CI-safe
scripts/e2e.sh run engine-contract --no-build # reuse .build/product/engine/bloodstream-engine
scripts/e2e.sh run ui-panel                   # builds signed release app, needs logged-in GUI session
scripts/e2e.sh run ui-panel --no-build        # reuse dist/Bloodstream.app
```

Optional `--keep` retains the temp work dir under `$TMPDIR` for debugging; it never skips persistent-residue cleanup.

## What exists

- `scripts/e2e.sh` + `scripts/e2e/` — Python stdlib host runner (`cli.py`, `harness.py`, `scenarios/`).
- `engine-contract` (`scripts/e2e/scenarios/engine_contract.py`) — drives the real release engine over stdio JSON-RPC with temp `BLOODSTREAM_DATA_DIR`: handshake/version, empty/term/calculator queries, malformed/unknown/bad-params errors with engine alive, concurrent id correlation, `action.run` (`open` effect; `reveal` returns `-32602 Invalid params`), kill `-9` restart usage persistence, schema `1` + `0700`/`0600`, stdout JSON-RPC purity/stderr diagnostics, and the test-only `BLOODSTREAM_E2E_APP_DIRS` fixture scan-root seam.
- `ui-panel` (`scripts/e2e/scenarios/ui_panel.py` + `apps/macos/Sources/E2E/UIE2EDriver.swift`) — local GUI scenario launching `dist/Bloodstream.app/Contents/MacOS/Bloodstream --e2e ui-panel` directly with isolated env; covers panel show, app/calculator queries, navigation, fixture-app open via real `NSWorkspace.open`, calculator copy + clipboard restore, error-row no-op, Escape hide, and host-side post-quit checks.
- Existing `scripts/smoke_rpc.sh`, `scripts/engine_contract_test.sh`, `scripts/verify_state.sh`, and benchmarks stay independent and unchanged; CI runs `scripts/e2e.sh run engine-contract --no-build` on `macos-15`.

## Artifacts and reports

Every run writes `.local/e2e/<scenario>-<timestamp>/` (gitignored):

- `report.txt` — named `PASS`/`FAIL`/`NOTE` checks plus summary.
- `report.json` — `scenario`, `passed`, `failed`, `failedChecks`, `artifacts`.
- Scenario artifacts: engine logs/stdout/state or UI `ui-report.json`, `app-stdout.log`, `app-stderr.log`, screenshots.

Failures exit non-zero; reports are still written for failed/interrupted runs. `git status --porcelain` must stay clean of run output.

## Invariants (do not break)

- Real release binaries at the product boundary; only temp dirs, fixture apps, and future external mocks are substituted.
- Temp `BLOODSTREAM_DATA_DIR` for every engine/app run; never the real application-support data.
- UI E2E uses an isolated `BLOODSTREAM_E2E_DEFAULTS_SUITE`, skips global hotkey registration, and launches the app executable directly (not `open`).
- Fixture `.app` bundles live only under temp storage via test-only `BLOODSTREAM_E2E_APP_DIRS`; never install into `/Applications` or `~/Applications`.
- Clean up temp workspaces, fixture apps, LaunchServices registration, isolated defaults suites, and child process groups on success, failure, `SIGINT`, and `SIGTERM`; leave no test residue in persistent machine locations. Restore the clipboard around copy checks.
- Use wait-for-condition polling with timeouts instead of fixed sleeps for async state; checks must be named behavior statements.
- UI scenarios are **controller/model-driven** (real app objects/controller methods, no Accessibility TCC, no physical mouse/pointer automation). They require a logged-in macOS GUI session and run locally/opt-in, never required in hosted CI. Screenshots use `screencapture -x -l <windowNumber>` when allowed, with an in-app view snapshot fallback; they are best-effort evidence, not assertions.
- Engine scenario is GUI-free and runs in CI; do not add UI scenarios to hosted CI.

## Add an engine scenario

1. Create `scripts/e2e/scenarios/<kebab-name>.py` with module-level `NAME`, `DESCRIPTION`, and `run(ctx)`.
2. Use `ctx.runner.check(name, condition)`, `pass_`, `fail`, `note`, `ctx.spawn`/`ctx.run_capture` (processes are tracked and killed on cleanup), `ctx.wait_until`, `ctx.work_dir`, and `ctx.artifacts_dir`. Copy engine-contract patterns for build lookup (`--no-build`), temp `BLOODSTREAM_DATA_DIR`, and `EngineSession` JSON-RPC reads.
3. Register the module in `scripts/e2e/scenarios/registry.py`.
4. Verify `scripts/e2e.sh list`, `scripts/e2e.sh run <name>`, and that artifacts/report are written with no working-tree changes.

## Add a UI scenario

1. Add a `run<Name>()` case in `apps/macos/Sources/E2E/UIE2EDriver.swift` (dispatched by `scenario` in `run()`), reusing `record`, `waitUntil`, `captureScreenshot`, clipboard snapshot/restore, and real controller/model test seams in `PanelController` (`e2e...` helpers). Keep the driver inert unless `--e2e <scenario>` is passed and add only minimal test-only helpers without changing normal behavior.
2. Add `scripts/e2e/scenarios/<kebab-name>.py` host module: build/locate signed app (`scripts/build_run.sh --no-open` unless `--no-build`), create temp dirs/fixtures with cleanup callbacks, launch the app executable directly with `--e2e <name>` and isolated env, wait for `ui-out/e2e-done.json` with timeout, copy `ui-report.json`/screenshots/logs into artifacts, then run host-side post-quit checks (marker/DB/usage/permissions, processes gone, no fixture/defaults/LaunchServices residue, clipboard restored). Fail loudly when no logged-in Aqua GUI session exists.
3. Register in `scripts/e2e/scenarios/registry.py`; verify locally with build and `--no-build`. Do not add it to `.github/workflows/ci.yml`.

Update this skill whenever the runner CLI, scenario pattern, isolation rules, or limitations change.

## Verify the harness

```bash
python3 -m py_compile scripts/e2e/*.py scripts/e2e/scenarios/*.py
scripts/e2e.sh list
scripts/e2e.sh run engine-contract
(cd engine && blood check && blood test)
(cd apps/macos && swift build -c release && swift test)
scripts/e2e.sh run ui-panel --no-build   # logged-in GUI session only
```
