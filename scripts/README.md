# Scripts

Build, packaging, signing, verification, and development helper scripts. Keep them small,
executable, and documented here as they are added.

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
