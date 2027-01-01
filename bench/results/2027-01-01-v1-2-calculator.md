# V1.2 Calculator — Release Measurements

- **Slice:** V1.2 Calculator, Phase 1
- **Product version:** `2027.101.0-beta.0`
- **Date:** 2027-01-01
- **Machine:** Apple M3 Pro (`Mac15,7`), 12 CPU cores, 18 GB unified memory
- **OS:** macOS 27.3.1 (build 26C91), arm64
- **Toolchain:** Blood package pin `0.0.30`; Swift `6.4` (`swiftlang-6.4.0.34.1 clang-2100.3.34.1`)
- **Build mode:** release for engine snapshot and panel benchmark; app bundle `dist/Bloodstream.app`
- **Raw data:** `.local/bench/rpc-snapshot-20270101-195839.jsonl`, `.local/bench/panel-20270101-195847.jsonl` (local only)
- **Accuracy readiness:** `.local/bench/launcher-bench/state/bloodstream/readiness.json` (local only)

## Method

- **Engine snapshot:** `scripts/bench_v1_1.sh snapshot`; cold hello, 100 sequential ping round trips, one 64-request correlated burst, then short idle RSS/CPU sample. Percentiles use the harness's nearest-rank method.
- **Panel:** `BENCH_RUNS=100 scripts/bench_v1_1.sh app`; exercises the release panel show path and app-query-to-results path for 100 iterations. This text→results number is for the existing app-search benchmark query, not a calculator-specific expression latency measurement.
- **App accuracy:** `python3 .local/bench/launcher-bench/state/suite/bloodstream_accuracy.py`; 164 local engine-RPC queries with fixture apps materialized under a temporary `HOME` and removed in `finally`.
- **Calculator corpus:** `python3 .local/bench/launcher-bench/state/bloodstream/run_calculator_corpus.py`; 23 symbolic, ES/EN phrase, Spanish trig alias, incomplete, and error queries through the release engine RPC. Engine and data directories use a temporary home/data path.
- **Bundle size:** `du -sk dist/Bloodstream.app`.

## Results

| Metric / target | Measured | Verdict |
|---|---:|---|
| Engine ready ≤ 150 ms | 109.86 ms | Pass |
| `system.ping` p95 ≤ 2 ms | p50 0.0197 / p95 0.0260 / p99 0.0318 ms (N=100) | Pass |
| Concurrent burst | 64/64 correlated, 0 errors, 0.860 ms | Pass |
| Panel show p95 ≤ 50 ms | p50 4.98 / p95 6.73 / p99 11.43 ms (N=100) | Pass |
| Text→results p95 ≤ 16 ms | p50 6.81 / p95 11.62 / p99 12.74 ms (N=100) | Pass |
| First frame ≤ 500 ms | 155.88 ms | Pass |
| Engine idle RSS/CPU | 15.12 MB / 0.000% in snapshot sample | Pass for snapshot sample |
| App size ≤ 20 MB | 5632 KiB (5.5 MiB) | Pass |
| Existing app accuracy | Hit@1 0.8639 (baseline 0.8639), 0/17 negative false positives; query RPC p50/p95/p99 0.110/0.124/0.145 ms (N=164) | No regression |
| Calculator corpus | 23/23 pass | Pass |

## Verification

- `cd engine && blood check && blood test`: pass, 82/82 tests.
- `cd apps/macos && swift build -c release && swift test`: pass, 25/25 tests.
- `scripts/engine_contract_test.sh`: pass, 32 concurrent correlated responses.
- `scripts/smoke_rpc.sh`: pass.
- `scripts/verify_state.sh`: pass; schema 1 and `0700`/`0600` permissions verified, usage row survived kill/restart.

## Limitations and demo status

- Snapshot idle RSS/CPU is a short sample, not the 300-second idle-app measurement. No soak was run for V1.2.
- Panel text→results measures the existing app-search benchmark path. Calculator expression RPC correctness is covered by the 23-case corpus, but a separate calculator latency distribution was not collected.
- The user confirmed the manual V1.2 demo passed against the rebuilt bundle on 2027-01-01, including Spanish trig names and the power phrase.

| Human demo item | Result | Evidence |
|---|---|---|
| Arithmetic, parentheses, `%`, scientific functions, ES/EN phrases | Pass | User-confirmed manual demo; calculator corpus 23/23 |
| Invalid complete input shows error; incomplete input stays quiet | Pass | User-confirmed manual demo and engine/RPC contract tests |
| Enter copies canonical value and leaves panel open | Pass | User-confirmed manual demo and shell action tests |
| App results still launch and navigation remains intact | Pass | User-confirmed manual demo and shell regression tests |
| VoiceOver result/error announcement | Automated coverage | Accessibility labels verified by shell tests; no separate live VoiceOver result recorded |
