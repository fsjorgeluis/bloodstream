# Benchmarks

Measurement harness for slice metrics (starting with slice V0.1) and later performance checks.
The harness grows only as slices need it (ADR-0009). Targets and method:
[FEATURES.md §3](../docs/FEATURES.md#3-non-functional-requirements-nfrs) and
[DESIGN.md §10](../docs/DESIGN.md#10-performance-and-measurement).

## Rules

- One machine, release builds, fixed versions — record macOS, chip, and Blood/provider versions in
  every result file.
- Metrics: p50/p95/p99 over N=100 repetitions, idle RSS after 5 minutes, idle CPU, cold start, disk
  size.
- Results are committed to `results/` as `YYYY-MM-DD-<topic>.md` (method + aggregates only).
- Raw measurements and local baselines stay in `.local/` (ignored by git).
- Never report a single number without its method; document black-box measurement limitations.

## V0.1 harness

- `v0_1_rpc_bench.swift` — standalone Swift CLI compiled by
  `.local/spikes/v0.1-walking-skeleton/scripts/bench_v0_1.sh`; `snapshot` measures engine
  handshake cold start, `system.ping` percentiles (`N=100`), concurrent burst correlation,
  and idle RSS/CPU; `soak` drives continuous queries/pings and reports crashes, protocol
  errors, stalls, and latency percentiles.
- Raw output goes to `.local/bench/*.jsonl`; committed aggregates for the slice live in
  `results/2026-12-30-v0-1-walking-skeleton.md`.

## V0.2 harness

- `v0_2_lua_bench.swift` — standalone Swift CLI compiled by
  `.local/spikes/v0.2-lua-host/scripts/bench_v0_2.sh`; `run` measures warm `extension.run`
  (`hello`, `patterns`), infinite-loop cut time, permission/sandbox checks, bounded-residency
  stress across the V0.2 fixtures, and cold first-run latency across fresh engine launches.
- Raw output goes to `.local/bench/v0-2-lua-host-*.jsonl`; committed aggregates live in
  `results/2026-12-31-v0-2-lua-host.md`.

## V1.1 product harness

- `v0_1_rpc_bench.swift` is reused as the generic NDJSON RPC benchmark/soak harness and compiled
  by `scripts/bench_v1_1.sh` against the product release engine
  (`.build/product/engine/bloodstream-engine`).
- `scripts/bench_v1_1.sh` runs `snapshot`, `app` (`dist/Bloodstream.app` in benchmark mode),
  `idle-app`, `soak`, `app-soak` (opt-in), and `clean`. Raw JSONL goes to `.local/bench/`;
  committed aggregates live in `bench/results/YYYY-MM-DD-v1-1-search-launch-apps.md`.
- App size (`du -sk dist/Bloodstream.app`) and persistence/permissions (`scripts/verify_state.sh`)
  are measured alongside the harness; reference machine, macOS, Blood `0.0.26`, product version
  `2026.1231.0-beta.0`, and release build mode are recorded in
  `results/2026-12-31-v1-1-search-launch-apps.md`.
