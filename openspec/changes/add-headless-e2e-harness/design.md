# Design

## Context

See `proposal.md` for motivation and `specs/headless-e2e/spec.md` for the behavioral contract. Today the product verification surface is:

- `scripts/smoke_rpc.sh`, `scripts/engine_contract_test.sh`, `scripts/verify_state.sh`: standalone bash + inline Python clients that build and drive the release engine over stdio JSON-RPC with a temp `BLOODSTREAM_DATA_DIR`.
- `scripts/bench_v1_1.sh` and `AppDelegate`'s `--benchmark-panel` / `BLOODSTREAM_BENCH_MODE=panel` seam: a release-shell benchmark loop that shows the panel and sets query text but produces latency JSONL, not scenario reports.
- `apps/macos/` (SwiftPM executable `Bloodstream`, AppKit `PanelController`, `QuerySession`, `EngineClient`) and `scripts/build_run.sh` producing the signed `dist/Bloodstream.app`.
- AGENTS rule: tests MUST NOT leave residue in persistent locations outside the repo; cleanup must run on success, failure, and `SIGINT`/`SIGTERM`.
- Next slice: V1.3 (settings, hotkey, launch at login), which needs isolated preferences and hotkey behavior in tests.

Hikari's headless/UI E2E harness is prior art for scenario selection, check reports, real binaries with mocked external systems, and a model-driven in-app UI driver with screenshots and host-side post-quit checks. Its Swift `HikariDevTools` package and media/control-socket specifics are not portable.

## Goals / Non-Goals

**Goals:**
- One stable, discoverable command surface for engine and UI E2E scenarios.
- Real release binaries behind every scenario; only external boundaries (temp dirs, fixture app, future provider CLIs/mock servers) are substituted.
- Deterministic isolation/cleanup that satisfies the no-residue rule and works for V1.3 settings/hotkey tests.
- A small extension pattern an agent can copy to add a new engine or UI scenario, documented by a repo-local skill.
- Engine scenario runnable in the existing `macos-15` CI job; UI scenario local/opt-in.

**Non-Goals:**
- No new Blood/Swift dependencies, no Xcode project, no Swift dev-tools package, no new product RPC methods/errors, no schema change.
- No pointer/keyboard or Accessibility-driven UI automation in the default harness; no visual pixel-diff assertions.
- No replacement of Blood unit tests, Swift XCTest suites, or existing product scripts; no product feature work.
- No attempt to run UI E2E on hosted CI runners without a verified GUI/screen-capture setup.

## Decisions

### D1 — Python stdlib host runner + Swift in-app UI driver
Keep process orchestration, JSON-RPC stdio clients, temp workspaces, cleanup traps, artifact collection, and host-side checks in `scripts/e2e/` (Python 3 stdlib) behind `scripts/e2e.sh`. Keep UI scenario step logic in `apps/macos/Sources/E2E/UIE2EDriver.swift`, compiled into the app and activated only by `--e2e <scenario>`.

- **Why:** Existing product scripts already use Python stdlib for RPC checks; Python gives process/JSON/file handling without new dependencies and is easy for agents to extend. The UI driver must run inside the app process anyway to reach `PanelController`/`QuerySession`/`AppDelegate` without Accessibility APIs.
- **Alternative rejected:** a Swift `BloodstreamDevTools` package (adds build/dependency ceremony and would need shell internals factored into a library target); extending bash scripts (harder to grow structured reports/helpers).

### D2 — Runner CLI, workspace, and artifacts
`scripts/e2e.sh` delegates to a Python package with:

- `list` — prints scenario names and descriptions.
- `run <scenario> [--no-build] [--keep]` — builds missing artifacts unless `--no-build`, creates a temp workspace under `$TMPDIR` (or via `mktemp -d`), runs the scenario, and writes `.local/e2e/<scenario>-<timestamp>/` containing `report.txt`, `report.json` (`scenario`, `passed`, `failed`, `failedChecks`, `artifacts`), and scenario-specific logs/state/screenshots. Exit `0` only if `failed == 0`.
- `--keep` prints/retains the temp work dir under `$TMPDIR` for debugging; report artifacts still land in `.local/e2e/`. All other temp files are removed in `finally`/signal handlers.

Shared helpers provide `CheckRunner` (`pass`/`fail`/`check`/`note`/summary), `run_process`, `wait_until(predicate, timeout)`, port/temp allocation, and `--no-build` artifact lookup. Checks are named behavior statements (e.g. `query returns Terminal with app shape`), never anonymous assertions. Artifacts are gitignored; no raw run output goes into `bench/results/` or docs.

- **Why:** matches Hikari's proven `CheckRunner`/artifact convention and the repo's `.local/` rule; stable JSON report makes failures visible to agents without reading terminal output.
- **Alternative rejected:** top-level `artifacts/` (new gitignore surface; repo already treats `.local/` as raw-data home); test-only output in temp dirs (loses evidence unless `--keep`).

### D3 — Engine scenario independent of existing scripts
`engine-contract` builds/locates `.build/product/engine/bloodstream-engine` (the same release output as existing scripts; `--no-build` requires it), starts it with `BLOODSTREAM_DATA_DIR=<temp>/data`, and uses a Python NDJSON JSON-RPC client. Checks cover handshake/version, empty/term/calculator queries, malformed/unknown/bad-params errors with engine survival, concurrent id correlation, `action.run` verifying `open` returns the expected open effect and `reveal` returns `-32602` (`Invalid params`), a `kill -9` restart with usage persistence/schema/permissions, stdout JSON-RPC purity, and stderr diagnostics. The existing scripts remain untouched and runnable; the runner does not shell out to them or delete them.

- **Why:** One scenario can keep state/process alive across correlated checks and emit one structured report; the scripts stay as fast standalone checks and CI compatibility.
- **Alternative rejected:** making `scripts/e2e.sh` wrap the three scripts (harder to produce per-check reports and share temp data for persistence checks); deleting/migrating scripts now (unnecessary churn and breaks existing documented commands).

### D4 — Fixture-app test seam in the engine
Add a test-only environment override, `BLOODSTREAM_E2E_APP_DIRS`, read by the engine's app-index adapter. When set to a non-empty colon-separated list, those directories are appended to the default scan roots; when unset/empty, behavior is exactly today's three roots. The UI scenario host creates a minimal disposable `Fixture.app` bundle under its temp workspace (executable writes a marker file to a temp path and exits immediately) and launches the engine with `BLOODSTREAM_E2E_APP_DIRS` pointing at the fixture parent. The shell still performs the real `action.run` → effect → `NSWorkspace.open` path on Enter; the host asserts the marker appeared and later cleans up the bundle. The fixture app is never copied into `/Applications` or `~/Applications`. Host cleanup also removes any temporary fixture registration/side effects and verifies no persistent residue remains.

- **Why:** Exercises the actual shell launch path and engine item shape without touching persistent app directories; keeps product default discovery unchanged.
- **Alternative rejected:** shell-only `NSWorkspace.open` interception (doesn't prove the real effect path); temporarily installing into `~/Applications` (violates no-residue spirit and risks user data); pressing Enter on a real system app (side effects on the developer machine).

### D5 — UI E2E: gated driver in the real signed release app
`build_run.sh --no-open` (or a build helper invoked by the runner) produces `dist/Bloodstream.app`; the release shell includes `Sources/E2E/UIE2EDriver.swift` compiled into the executable but inert unless `--e2e <scenario>` is passed (same pattern as `--benchmark-panel`, and disabled in normal startup paths). E2E launch:

- host launches `dist/Bloodstream.app/Contents/MacOS/Bloodstream --e2e <scenario>` directly (not via `open`) with `BLOODSTREAM_DATA_DIR`, `BLOODSTREAM_E2E_OUT=<temp>/out`, `BLOODSTREAM_E2E_SCENARIO=<scenario>`, `BLOODSTREAM_E2E_APP_DIRS=<fixture root>`, and test-mode flags;
- `AppDelegate` detects `--e2e`; it skips global hotkey registration (no collision with the user's real hotkey/real app), uses an isolated `UserDefaults` suite (a temp suite name passed via E2E env; V1.3 settings will inherit this), creates the usual `EngineClient`/`PanelController`, and hands control to `UIE2EDriver`;
- driver steps call real controller/model methods (`handleHotkey`/show panel, set search text through the existing text-change path, read `QuerySession` results/selection, trigger the same Enter/Escape action paths, write clipboard checks for calculator copy) and record PASS/FAIL steps + `report.json`; add only minimal test-seam helpers in `PanelController` where an action is currently private, leaving normal behavior unchanged;
- the driver snapshots and restores the system clipboard around any copy check so the user's clipboard is not left modified;
- screenshots use `/usr/sbin/screencapture -x -l <windowNumber>` while the panel is visible; capture is best-effort evidence, with unavailable-permission noted in the report rather than used as an assertion;
- driver writes `e2e-done.json` and terminates the app; host collects logs/screenshots, runs post-quit checks (engine child gone/stopped, isolated DB/schema/usage as expected, fixture marker observed, no E2E processes, no persistent residue), and writes host checks.

UI scenarios require a logged-in macOS WindowServer session; if the runner detects no GUI session/launch failure, it exits non-zero with a clear diagnostic. They are controller/model-API driven: they exercise real app objects and rendering paths, not physical mouse/pointer events or Accessibility permissions. This limitation is stated in reports and the skill.

- **Why:** Matches Hikari's permission-free background UI evidence approach; tests the shipped release packaging and real app code without adding a separate UI test target or TCC requirement.
- **Alternative rejected:** external AX/CGEvent automation (fragile, needs Accessibility grant, not CI-safe); debug-only bundle (doesn't test signed product assembly); shipping separate test-only app variant (more build surface).

### D6 — Scenario extension pattern
Engine scenarios live in `scripts/e2e/scenarios/<name>.py` and are registered in one manifest/registry; UI scenarios add a host module plus a `case "<name>"` function in `UIE2EDriver` (shared driver helpers provide step/wait/report/screenshot). Adding a scenario requires no changes to the CLI or report writer. Existing `ui-panel` scenario covers V1.1/V1.2 baseline (show, app query, calculator ok/error, navigation, fixture open, calculator copy, Escape/hide, quit) and doubles as the copyable example.

- **Why:** Keeps future agents on a predictable path: copy a scenario, register it, add Swift driver steps if UI, run via stable CLI.
- **Alternative rejected:** compiled-in scenario list only (steeper agent path for engine tests); generic remote-control command server in app (more app attack surface and protocol to maintain).

### D7 — Skill and documentation
Add `.agents/skills/headless-e2e/SKILL.md` with frontmatter/name/description (matching existing repo skill style), commands, environment/artifact rules, scenario authoring checklist, engine vs UI split, and limitations. Add a short `AGENTS.md` commands-section pointer and update `scripts/README.md` + `docs/DESIGN.md` §12. The skill is repo-local so it travels with the project to any agent/worktree.

### D8 — CI split
Add an engine E2E step/command to `.github/workflows/ci.yml` (on `macos-15`, after existing product scripts) running `scripts/e2e.sh run engine-contract --no-build` against the already-built release engine (or building as needed). Do not add UI E2E to hosted CI; document local/opt-in use. `--no-build` keeps CI time reasonable.

## Risks / Trade-offs

- [UI E2E depends on a logged-in GUI session and screen-capture permission] → Keep engine scenario GUI-free/CI; UI fails with explicit diagnostic when no session; screenshots best-effort and not assertions; document local prerequisite in skill.
- [Fixture app launch leaves LaunchServices/preferences residue] → Fixture lives only in temp workspace, executable writes marker to temp, host cleans fixture and unregisters/verifies no residual artifacts; add post-run residue check.
- [Dormant driver code in release bundle] → Gated strictly behind `--e2e` so normal startup path unchanged; matches existing `--benchmark-panel`; keep driver dependency-free and small.
- [Flaky UI timing/polling] → Use wait-for-condition predicates with explicit timeouts and unique temp dirs instead of sleeps; assert controller/query state and host-side artifacts, not timing.
- [Test-only scan-root env could leak into real runs] → Only read when non-empty; document test-only; cover default-roots regression in engine tests and scenario checks.
- [CI time/size increases] → Engine scenario uses existing release engine output with `--no-build`; no Swift/Blood rebuild beyond existing CI steps.

## Migration Plan

Additive developer tooling: no product schema/data migration, no default behavior change. Rollback is deleting `scripts/e2e.sh`/`scripts/e2e/`, the E2E driver and gated app hook, the optional scan-root override, the skill, and the CI step. Existing scripts and benchmarks remain valid throughout. Docs to update during implementation: `AGENTS.md` (commands pointer), `scripts/README.md`, `docs/DESIGN.md` §12, and add the repo-local skill.

## Open Questions

None that change scope, specs, or task breakdown. Exact scenario names and internal helper signatures can be settled during implementation as long as `scripts/e2e.sh list`/`run` and the documented extension pattern remain stable.
