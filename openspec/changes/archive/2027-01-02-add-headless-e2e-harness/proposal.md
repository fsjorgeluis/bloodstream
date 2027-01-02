# Proposal

## Why

Bloodstream currently verifies the product with two disconnected layers: Blood/Swift unit tests and three shell scripts that drive the release engine over stdio, plus a benchmark-only panel mode. There is no reusable, scenario-driven way to exercise the real engine and the real signed app together, capture evidence, or let future agents add end-to-end coverage for new slices. Hikari's headless E2E harness is strong prior art, but it is Swift code tied to Hikari's media/control-socket domain and is not packaged as a skill.

This change adds a small, dependency-free headless E2E harness and a repo-local skill so every later slice (starting with V1.3 settings/hotkey/launch-at-login) can prove behavior headlessly at the engine boundary and, in a logged-in macOS GUI session, at the real UI boundary. It is cross-slice developer tooling rather than a product slice: no launcher behavior changes, and no product NFRs are affected.

## What Changes

- Add a stable scenario runner (`scripts/e2e.sh`) backed by Python stdlib helpers under `scripts/e2e/`, with `list`/`run` scenarios, `--no-build`, `--keep`, named PASS/FAIL/NOTE checks, per-run artifacts under `.local/e2e/<scenario>-<timestamp>/` (`report.txt`, `report.json`, logs, state, screenshots), and non-zero exit on failure.
- Add an engine headless E2E scenario that drives the real release engine over stdio JSON-RPC with a temp `BLOODSTREAM_DATA_DIR`: handshake/version, empty/term/calculator queries, malformed/unknown requests surviving, concurrent id correlation, `action.run` open effect and `reveal` rejection with `-32602` (`Invalid params`), kill `-9` restart persistence, schema `1` with `0700`/`0600`, and stdout JSON-RPC purity/stderr diagnostics.
- Add an in-app UI E2E driver (`apps/macos/Sources/E2E/UIE2EDriver.swift`) gated behind `--e2e <scenario>` in the real signed release bundle. It drives real controller/model paths against a temp engine, asserts panel states, captures window screenshots, writes a UI report, and quits; the host runner then checks engine/DB/process outcome after the app exits. It requires no Accessibility TCC permission and is explicitly not pointer/keyboard automation.
- Add a test-only engine scan-root override (for example `BLOODSTREAM_E2E_APP_DIRS`) used only when set, so a disposable fixture `.app` under temp storage can be indexed and opened through the real `NSWorkspace.open` path without touching `/Applications` or the user's `~/Applications`.
- Add an E2E test mode for the shell that isolates preferences (separate `UserDefaults` suite), skips global hotkey registration to avoid collisions, launches the app executable directly (not via `open`), and cleans up all temp state/fixtures/processes on success, failure, `SIGINT`, and `SIGTERM`. No persistent test residue is left outside the repo.
- Add a first UI scenario covering V1.1/V1.2 panel behavior: show panel, app query results, calculator result/error rendering, selection/navigation, Enter opens the fixture app, calculator Enter copies canonical value, Escape hides, quit; host checks verify no leftover processes and isolated data only.
- Add the repo-local skill `.agents/skills/headless-e2e/SKILL.md` documenting how to list/run scenarios, add engine/UI scenarios, the isolation/cleanup invariants, artifact layout, and honest limitations; link it from `AGENTS.md` and document the runner in `scripts/README.md` and `docs/DESIGN.md` §12.
- Keep existing `smoke_rpc.sh`, `engine_contract_test.sh`, `verify_state.sh`, and benchmark scripts intact; run the engine E2E scenario in the macOS 15 CI job alongside them. UI E2E stays local/opt-in because it needs a logged-in GUI session.

## Capabilities

### New Capabilities
- `headless-e2e`: scenario runner, isolated engine/UI end-to-end verification, fixture scan-root test seam, artifacts/reports, cleanup guarantees, CI/local split, and the repo-local agent skill that documents usage and extension.

### Modified Capabilities
None — no existing product capability requirements change; test-only seams apply only when explicitly enabled and leave default behavior untouched.

## Impact

- Tooling: `scripts/e2e.sh`, `scripts/e2e/`, `.agents/skills/headless-e2e/SKILL.md`, CI workflow engine scenario step, docs (`scripts/README.md`, `docs/DESIGN.md` §12, `AGENTS.md`).
- Engine: optional test-only scan-root env handling in `engine/adapters/outbound/index/app_index.blood` (no new RPC methods/errors, no schema change, no FFI, no new dependencies).
- Shell: test-mode gating and E2E driver in `apps/macos/Sources/App` / new `Sources/E2E`; isolated defaults/hotkey behavior only under E2E mode; release bundle still built by `scripts/build_run.sh`.
- Artifacts: `.local/e2e/` (gitignored); committed evidence summaries/notes remain in docs/ and the change artifacts.
- No product behavior changes for normal users; no new Swift/Blood dependencies; no benchmark or product NFR changes.
