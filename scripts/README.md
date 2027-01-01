# Scripts

Build, packaging, signing, verification, and development helper scripts. Keep them small,
executable, and documented here as they are added.

## Headless E2E scenarios

- `e2e.sh list` — lists available engine/UI scenarios with descriptions.
- `e2e.sh run engine-contract [--no-build] [--keep]` — GUI-free scenario driving the real
  release engine over stdio JSON-RPC (contract, errors, concurrency, `action.run` open/reveal
  contract, kill `-9` persistence, schema/permissions, test-only fixture scan roots). Runs in
  macOS 15 CI.
- `e2e.sh run ui-panel [--no-build] [--keep]` — local, opt-in scenario launching the real signed
  `dist/Bloodstream.app` with `--e2e ui-panel` in an isolated temp environment: panel show,
  app/calculator queries, navigation, fixture-app open via `NSWorkspace.open`, calculator copy,
  Escape hide, and host-side post-quit checks. Requires a logged-in macOS GUI session; the
  in-app driver is controller/model-driven (no pointer/keyboard/Accessibility automation).
- Raw artifacts go under `.local/e2e/<scenario>-<timestamp>/` (`report.txt`, `report.json`,
  logs, state, screenshots), gitignored. `--keep` retains only the temp work dir under `$TMPDIR`
  for debugging. Use the repo-local `.agents/skills/headless-e2e/SKILL.md` skill for how to add
  scenarios and the isolation/cleanup rules.

## Version and release scripts

- `sync_versions.sh [--check]` — synchronizes product, Blood, Swift, Xcode, and minimum macOS
  metadata from root `versions.json` into native manifests. The default writes managed values;
  `--check` reports drift without rewriting files. CI and tag preparation run the check mode.
- `tag_release.sh [--dry-run]` — after a clean, up-to-date `main` merge, validates synchronized
  versions, `CHANGELOG.md`, and tag absence. Run the dry run first, then run without the flag to
  create and push the annotated version tag; only a matching merged tag starts release publication.

## V1.1 product scripts

- `build_run.sh [--no-open]` — builds the release Blood engine and Swift shell from `engine/`
  and `apps/macos/` only, assembles and ad-hoc signs `dist/Bloodstream.app` (with
  `Contents/MacOS/Bloodstream` and `Contents/MacOS/bloodstream-engine`), copies the product
  `Info.plist`, and verifies the signature.
- `smoke_rpc.sh` — drives the release engine with a temp `BLOODSTREAM_DATA_DIR`: `system.hello`,
  `system.ping`, app-only `query`, and unknown-method error, checking JSON-RPC stdout purity.
- `verify_state.sh` — open action → SQLite row → `kill -9` → restart survival, product schema
  (`meta`/`usage`, `schema_version` `1`), and `0700`/`0600` permissions; `--inspect-default`
  inspects the default data dir.
- `engine_contract_test.sh` — stdio integration test against the release engine: valid
  JSON-RPC stdout only, diagnostics on stderr, concurrent id correlation without stalls, and the
  engine stays alive after errors.
- `bench_v1_1.sh [snapshot|soak|app|app-soak|idle-app|clean]` — release-build product benchmark
  driver (`bench/v0_1_rpc_bench.swift` harness, product engine/app paths, raw JSONL under
  `.local/bench/`).

Developer ID signing and notarization are deferred (see ROADMAP V6.3, which adds the updater's
release-manifest signing/verification scripts).

## Test hygiene

Every test/benchmark script must not leave residue in persistent locations outside the repo
(`~/Applications`, `/Applications`, `~/Library`, `/Library`, LaunchAgents, login items, TCC or
preferences). Use repo-local scratch under `.build/tmp/` (or ephemeral `$TMPDIR`) and clean it on
`EXIT`/`INT`/`TERM`/`HUP`. Product Bloodstream data under `~/Library/Application Support/Bloodstream`
is the app's own data, not test residue.
