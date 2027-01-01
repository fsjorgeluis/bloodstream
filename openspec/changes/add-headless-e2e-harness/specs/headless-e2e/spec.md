## Purpose

Provides a reusable, isolated headless end-to-end verification harness for the real Bloodstream engine and signed app UI, plus a repo-local skill that teaches agents how to run and extend it.

## ADDED Requirements

### Requirement: Scenario runner CLI
The project SHALL provide `scripts/e2e.sh` with `list` and `run <scenario>` commands, `--no-build` to reuse existing engine/app builds, and `--keep` to retain the temp work directory under `$TMPDIR` for debugging. A run MUST execute only the named scenario, print named PASS/FAIL/NOTE checks, write its reports, and exit `0` only when every check passed.

#### Scenario: List available scenarios
- **WHEN** a developer or agent runs `scripts/e2e.sh list`
- **THEN** it prints the available engine and UI scenario names with a short description and exits `0`

#### Scenario: Scenario failure fails the command
- **WHEN** any named check in the selected scenario fails
- **THEN** the command prints the failing check names, still writes the run artifacts, and exits non-zero

### Requirement: Run artifacts and reports
Every E2E run SHALL write raw output under `.local/e2e/<scenario>-<timestamp>/` (gitignored), including `report.txt`, `report.json` with scenario name, passed/failed counts, failed check names, and artifacts path, plus relevant logs, engine state, and screenshots. Product source directories and committed benchmark results MUST NOT be modified by a run.

#### Scenario: Artifacts for an engine run
- **WHEN** the engine scenario completes, whether passing or failing
- **THEN** `.local/e2e/engine-contract-<timestamp>/` contains `report.txt`, `report.json`, and the captured engine log/state files

#### Scenario: No committed-tree pollution
- **WHEN** any E2E scenario runs
- **THEN** `git status --porcelain` shows no new or modified files in the repository working tree caused by the run

### Requirement: Deterministic isolation and residue cleanup
E2E runs MUST use a temporary `BLOODSTREAM_DATA_DIR`, an isolated `UserDefaults` suite, direct app-executable launch with test environment variables, and MUST skip global hotkey registration in E2E app mode. All fixture apps, temp files, and child processes MUST be cleaned up on success, failure, `SIGINT`, and `SIGTERM`; persistent locations outside the repo (`/Applications`, `~/Applications`, `~/Library`, `/Library`, LaunchAgents, login items, preferences) MUST be left untouched.

#### Scenario: Cleanup after failure or signal
- **WHEN** a scenario fails or receives `SIGINT`/`SIGTERM`
- **THEN** its app/engine processes are terminated, temp fixtures are removed, and no test files or preference entries remain outside the temp workspace

#### Scenario: Isolated preferences and hotkey
- **WHEN** the UI scenario launches the app in E2E mode
- **THEN** the app uses only its temporary defaults suite and does not register the global hotkey or modify the real `com.bloodstream.app` defaults

### Requirement: Engine headless scenario contract
The engine scenario SHALL drive the real release `bloodstream-engine` over stdio JSON-RPC with a temp `BLOODSTREAM_DATA_DIR`. It MUST verify handshake/version, empty/term/calculator queries, malformed/unknown requests leaving the engine alive, concurrent id correlation, and `action.run`: `open` returns the expected open effect and `reveal` returns `-32602` (`Invalid params`). It MUST NOT require a GUI session, network, or hardware and MUST be runnable in CI.

#### Scenario: Engine baseline scenario passes headlessly
- **WHEN** `scripts/e2e.sh run engine-contract` runs on a machine with no logged-in GUI session
- **THEN** it verifies the engine contract and persistence checks and exits `0`

#### Scenario: Action run open and reveal contract
- **WHEN** the scenario sends `action.run` with action `open` and then with action `reveal` for a valid app id
- **THEN** `open` returns the expected `{effect:{kind:"open", value:"<path>"}}` result and `reveal` returns JSON-RPC error code `-32602` (`Invalid params`)

### Requirement: Engine persistence and output hygiene
The engine scenario MUST verify usage persistence across a `kill -9` restart, schema `1` with `0700`/`0600` permissions, stdout JSON-RPC purity, and stderr diagnostics.

#### Scenario: Restart persistence check
- **WHEN** an open action is recorded and the engine is killed with `SIGKILL` and restarted with the same temp data directory
- **THEN** the usage row survives and the schema/permission checks still pass

#### Scenario: Output stream contract
- **WHEN** the engine runs the scenario requests
- **THEN** every stdout line is valid JSON-RPC and diagnostics appear only on stderr

### Requirement: Test-only fixture scan roots
The engine SHALL honor an optional test-only environment override (for example `BLOODSTREAM_E2E_APP_DIRS`) that appends temporary fixture application directories to its scan roots only when non-empty. When the override is absent, default discovery under `/Applications`, `/System/Applications`, and `~/Applications` MUST remain unchanged. Fixture `.app` bundles MUST live only in temp storage and MUST NEVER be installed into `/Applications` or `~/Applications`.

#### Scenario: Fixture app is discoverable only when requested
- **WHEN** the engine starts with the test-only scan-root override pointing at a temp directory containing `Fixture.app`
- **THEN** `query` returns `app:<temp-path>/Fixture.app` as an application item and Enter can open it through the real `NSWorkspace.open` path

#### Scenario: Default discovery is unaffected
- **WHEN** the engine starts without the test-only override
- **THEN** its application discovery roots and results match the existing `app-search` behavior

### Requirement: UI scenario launch and driver
The UI scenario SHALL launch the real signed release `dist/Bloodstream.app` executable directly with `--e2e <scenario>` and a temp engine. The in-app driver MUST exercise real controller/model paths, assert panel/result/calculator/selection/open/copy/hide states, capture window screenshots when allowed, write a UI report, and quit. It MUST require no Accessibility TCC permission.

#### Scenario: Panel scenario passes in a GUI session
- **WHEN** `scripts/e2e.sh run ui-panel` runs in a logged-in macOS GUI session
- **THEN** the real app shows the panel, renders app and calculator results, opens the fixture app, copies a calculator value, hides on Escape, and writes report plus screenshots

### Requirement: UI host checks and automation scope
Host checks MUST verify engine/database/process state after the app exits, and documentation MUST state the driver is controller/model-driven rather than pointer/keyboard automation.

#### Scenario: Host-side post-quit checks
- **WHEN** the UI driver finishes and the app quits
- **THEN** the host runner verifies the isolated engine/DB state, confirms no leftover E2E processes or fixtures remain, and records the checks in the report

#### Scenario: GUI session requirement is explicit
- **WHEN** a UI scenario is requested without a usable logged-in GUI session
- **THEN** the runner exits non-zero with a clear diagnostic instead of hanging or silently skipping; engine scenarios remain available

### Requirement: Existing verification compatibility and CI split
The existing `scripts/smoke_rpc.sh`, `scripts/engine_contract_test.sh`, `scripts/verify_state.sh`, and benchmark scripts SHALL remain runnable unchanged. The macOS 15 CI job SHALL run the engine E2E scenario alongside those checks; UI E2E scenarios SHALL stay local/opt-in and MUST NOT be required by hosted CI.

#### Scenario: CI runs engine scenario
- **WHEN** the CI workflow runs on `macos-15`
- **THEN** it executes the engine E2E scenario and fails the job if any check fails

#### Scenario: Existing scripts remain compatible
- **WHEN** existing product verification scripts are run after this change
- **THEN** they pass with their previous behavior and exit codes unchanged

### Requirement: Repo-local headless E2E skill
The repository SHALL include `.agents/skills/headless-e2e/SKILL.md` with a pointer from `AGENTS.md` that documents scenario listing/running, artifact locations, isolation and cleanup invariants, how to add engine and UI scenarios, the CI/local split, and honest limitations. The skill MUST be updated when the harness interface or scenario extension pattern changes.

#### Scenario: Agent can discover and extend the harness
- **WHEN** an agent reads `AGENTS.md` or loads the `headless-e2e` skill
- **THEN** it finds the exact commands to list/run scenarios, where artifacts are written, the rules for adding a new engine or UI scenario, and the statement that UI scenarios are controller/model-driven and require a logged-in GUI session
