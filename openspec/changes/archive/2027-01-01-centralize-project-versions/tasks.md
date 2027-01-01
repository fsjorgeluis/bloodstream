## 1. Version synchronization

- [x] 1.1 Add `versions.json` and `scripts/sync_versions.sh` with write and read-only check modes. Cover `engine/package.blood`, `engine/app/app.blood`, `engine/adapters/inbound/rpc/rpc.blood`, `apps/macos/{Package.swift,Resources/Info.plist,Sources/EngineClient/EngineClient.swift}`.
- [x] 1.2 Remove unmanaged current-version literals from Blood and Swift tests and `scripts/{smoke_rpc,verify_state,engine_contract_test}.sh`. Preserve exact hello checks against configured values.
- [x] 1.3 In a temporary copy test stable and beta inputs, independent Swift fields, malformed JSON, drift diagnostics and repeat sync with no further diff.

## 2. Publication

- [x] 2.1 Gate `scripts/tag_release.sh` and `.github/workflows/ci.yml` on `scripts/sync_versions.sh --check`. Preserve existing manual tag safeguards and CI triggers.
- [x] 2.2 Restrict `.github/workflows/release.yml` to tag pushes, validate before building and skip existing releases. Read the checkout pin in both workflows. Preserve signing, prerelease handling and macos-15.
- [x] 2.3 Simulate two main pushes and valid, unmerged, mismatched and published tags without pushing. Verify pin selection against c67968a (0.0.26) and 29701ba (0.0.30).

## 3. Verification

- [x] 3.1 Update `README.md`, `AGENTS.md` and `scripts/README.md` with the sync and manual release sequence. Replace duplicate live version guidance with configuration references.
- [x] 3.2 Run `(cd engine && blood check && blood test)`, `(cd apps/macos && swift test)`, `scripts/build_run.sh --no-open`, `scripts/smoke_rpc.sh`, `scripts/engine_contract_test.sh` and `scripts/verify_state.sh`. Record bundle and hello parity.
- [x] 3.3 Record demo results, run `openspec validate centralize-project-versions --strict` and `git diff --check`, then confirm no generated residue.

## Demo and verification notes

- Version sync in disposable copies: stable `2027.1.0` and beta `2027.2.0-beta.3` inputs updated every managed target. Swift compiler, tools, language mode, Xcode, and macOS fields were independent. A second sync had identical SHA-256 values; malformed JSON and a drifted `engine/package.blood` failed with diagnostics.
- Release flow in local Git fixtures with a mocked GitHub release lookup and no remote push: merged/unpublished tag selected publication; published tag set `publish=false`; unmerged and mismatched tags failed. CI remains limited to main pushes and manual dispatch, while Release is tag-only. Checkout pin extraction returned `0.0.26` at `c67968a` and `0.0.30` at `29701ba`.
- Final checks: `blood check` + `blood test` passed (51/51); `swift test` passed (22/22); `scripts/build_run.sh --no-open`, `scripts/smoke_rpc.sh`, `scripts/engine_contract_test.sh`, `scripts/verify_state.sh`, and `scripts/sync_versions.sh --check` passed. Bundle parity: full `2026.1231.0-beta.0`, short `2026.1231.0`, build `202612310`, minimum macOS `15.0`. Smoke verified the exact hello product and Blood values from `versions.json`.
- Temporary test data used `mktemp` directories with cleanup traps. No `.local/` test residue was created; `.build/` and `dist/` are the expected ignored outputs from the required product build.
