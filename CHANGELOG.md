# Changelog

All notable changes to Bloodstream are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/). Versions use
calendar versioning: `YYYY.MDD.P` for stable releases and `YYYY.MDD.P-beta.N` for betas. See
[CONTRIBUTING.md](CONTRIBUTING.md#versioning-and-releases) for the version rules.

## [2027.102.0-beta.0] - 2027-01-02

### Added

- V1.3 launcher Settings: configurable global shortcut with validation and retry, live and
  persistent appearance/accent/transparency controls, guided Spotlight handoff, and launch-at-login
  state and recovery guidance. See [V1.3 release measurements](bench/results/2027-01-02-settings.md).
- Accessible Settings window available from the status menu and `⌘,`, including when the engine is
  unavailable; V1.3 release measurements and UI E2E evidence.

### Changed

- Settings now loads saved preferences once during startup and avoids redundant initial panel theme
  and layout work. Release profiling and follow-up measurements show panel latency and idle resource
  use at or below the pre-settings baseline.
- Explicit shortcut recording and reset retry registration when the selected shortcut is unchanged.

## [2027.101.0-beta.0] - 2027-01-01

### Added

- V1.2 numeric calculator in the launcher with a pure Blood expression parser/evaluator,
  deterministic Spanish and English math phrases, scientific functions, percentage and degree
  handling, clear invalid-input results, and Enter-to-copy behavior.
- Calculator RPC and panel coverage, OpenSpec behavior/design artifacts, and release benchmark
  results in `bench/results/2027-01-01-v1-2-calculator.md`.

### Changed

- App search remains unchanged for non-calculator input; symbolic calculus and graphing remain
  possible future enhancements if graphing becomes a product goal.

## [2026.1231.0-beta.0] - 2026-12-31

### Added

- V1.1 product slice: app search and launch in `apps/macos/` (SwiftPM executable `Bloodstream`
  with AppKit/Carbon, hotkey, panel, engine supervision) backed by a single hexagonal Blood
  package in `engine/` (`bloodstream_engine`, Blood `0.0.26`, deps `fuzzy` + `bsqlite`).
- Product RPC surface limited to `system.hello`, `system.ping`, `query`, and `action.run` with
  `engineVersion` `2026.1231.0-beta.0`; app-only query items; product SQLite schema `1`
  (`meta` + `usage`, `0700`/`0600`, newer schemas rejected); usage persistence and restart
  supervision.
- "Pulse / stream" visual foundation from `docs/UI_DESIGN.md`: semantic light/dark tokens,
  vibrancy card, hero search field with pulse glyph, flow hairline, result rows with selection
  rail, flow bar keycap hints, empty/no-results/engine-unavailable states, accessibility labels,
  and Reduce Motion/Transparency adaptation.
- Product packaging and scripts: `apps/macos/Resources/Info.plist` (`com.bloodstream.app`,
  `CFBundleShortVersionString` `2026.1231.0`), release build/run/sign script
  `scripts/build_run.sh`, `scripts/smoke_rpc.sh`, `scripts/verify_state.sh`,
  `scripts/engine_contract_test.sh`, and product benchmark driver `scripts/bench_v1_1.sh`.
- Engine RPC contract fixtures in `engine/tests/` and Swift tests for the engine client,
  panel/session model, and token/state resolution; release measurements in
  `bench/results/2026-12-31-v1-1-search-launch-apps.md`.
- ADR-0010: single-package engine layout and UTC calendar product versioning; docs updates to
  ROADMAP, FEATURES, DESIGN, UI_DESIGN, README, and AGENTS.

### Changed

- Promoted the validated Phase 0 V0.1 capability into product paths; `.local/spikes/` remains
  local-only historical evidence.
- Product search, panel, and RPC no longer include Lua extension commands/`extension.run` or
  AI `ai.*` methods (they return `-32601` until Phase 3/4 product slices).

### Removed

- Phase 0 spike extension/AI requirements from the product V1.1 baseline; disposable spike code
  stays under `.local/spikes/` and is not part of the product build.

## [Unreleased]

### Added

- Public repository bootstrap: product README, roadmap, feature catalog, design document,
  architecture decision records, and OpenSpec baseline specs.
- JSON-RPC benchmark harness and V0.1 benchmark aggregate results.
- Contribution workflow: pull request template, issue forms, contributing guide, and changelog.
- V0.3 AI bridge proof documentation and the `v0-3-ai-bridge` OpenSpec change: engine/RPC AI
  protocol additions, H4 accepted via the documented fallback, and the engine/RPC human demo
  checklist evidence.

### Changed

- Phase 0 spike code is kept in the local-only, gitignored `.local/spikes/` directory and is no
  longer tracked.
- Product README rewritten to describe the product and use cases instead of implementation details.
- Blood toolchain upgraded from `0.0.26` to `0.0.30` (`bsqlite` `caps` adds `.Random`; `fuzzy` and
  `bsqlite` locked to `v0.0.30`); `system.hello` `bloodVersion` now interpolates `BLOOD_VERSION`
  from a single source of truth; CI/release `BLOOD_VERSION` pins and current docs updated; ADR-0011
  supersedes ADR-0010.
- README Blood badge recolored to wine red (`8B0000`) and updated to `0.0.30`.
