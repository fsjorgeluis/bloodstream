#!/usr/bin/env bash
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo="$(cd "$here/.." && pwd)"
engine_dir="$repo/engine"
bench_src="$repo/bench/v0_1_rpc_bench.swift"
raw_dir="$repo/.local/bench"
engine_bin="$repo/.build/product/engine/bloodstream-engine"
harness="$repo/.build/product/bench/v0_1_rpc_bench"
app="$repo/dist/Bloodstream.app"

mode="${1:-snapshot}"
shift || true

mkdir -p "$raw_dir" "$repo/.build/product/bench" "$repo/.build/product/engine"

build_engine() {
  echo "==> building release engine"
  (cd "$engine_dir" && blood build bloodstream_engine.app.main --release -o "$engine_bin" >/dev/null)
}

build_harness() {
  echo "==> compiling bench harness"
  swiftc -O -parse-as-library "$bench_src" -o "$harness"
}

ensure_app() {
  "$here/build_run.sh" --no-open >/dev/null
}

stamp="$(date +%Y%m%d-%H%M%S)"
tmp_root="$repo/.build/tmp"
tmp_data=""
app_pid=""
engine_pid=""
cleanup() {
  if [[ -n "$app_pid" ]] && kill -0 "$app_pid" 2>/dev/null; then
    kill "$app_pid" 2>/dev/null || true
    wait "$app_pid" 2>/dev/null || true
  fi
  if [[ -n "$engine_pid" ]] && kill -0 "$engine_pid" 2>/dev/null; then
    kill "$engine_pid" 2>/dev/null || true
  fi
  if [[ -n "$tmp_data" ]]; then
    rm -rf "$tmp_data"
  fi
  rmdir "$tmp_root" 2>/dev/null || true
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'exit 129' HUP
mkdir -p "$tmp_root"

case "$mode" in
  snapshot)
    idle_wait="${IDLE_WAIT:-2}"
    out="$raw_dir/rpc-snapshot-$stamp.jsonl"
    build_engine
    build_harness
    "$harness" snapshot --engine "$engine_bin" --out "$out" --n "${PING_COUNT:-100}" --idle-wait "$idle_wait" --burst "${BURST_COUNT:-64}"
    echo "raw: $out"
    ;;
  soak)
    duration="${SOAK_SECONDS:-3600}"
    out="$raw_dir/rpc-soak-$stamp.jsonl"
    build_engine
    build_harness
    "$harness" soak --engine "$engine_bin" --out "$out" --duration "$duration" --batch "${SOAK_BATCH:-8}" --interval-ms "${SOAK_INTERVAL_MS:-100}" --stall-ms "${STALL_MS:-1000}"
    echo "raw: $out"
    ;;
  app)
    runs="${BENCH_RUNS:-100}"
    out="$raw_dir/panel-$stamp.jsonl"
    ensure_app
    tmp_data="$(mktemp -d "$tmp_root/bs-panel-data.XXXXXX")"
    BLOODSTREAM_DATA_DIR="$tmp_data/data" \
    BLOODSTREAM_BENCH_MODE=panel \
    BLOODSTREAM_BENCH_RUNS="$runs" \
    BLOODSTREAM_BENCH_OUT="$out" \
      "$app/Contents/MacOS/Bloodstream" >/dev/null 2>"$tmp_data/stderr.log" &
    app_pid=$!
    rc=0
    wait "$app_pid" || rc=$?
    app_pid=""
    if [[ "$rc" -ne 0 ]]; then
      cat "$tmp_data/stderr.log" >&2 || true
      exit "$rc"
    fi
    if [[ ! -s "$out" ]]; then
      echo "panel benchmark produced no output" >&2
      cat "$tmp_data/stderr.log" >&2 || true
      exit 1
    fi
    python3 - "$out" "$runs" <<'PY'
import json, sys
out_path, expected_runs = sys.argv[1], int(sys.argv[2])
records = [json.loads(line) for line in open(out_path, encoding="utf-8") if line.strip()]
done = [r for r in records if r.get("type") == "done"]
if len(done) != 1:
    print(f"panel benchmark invalid: expected exactly 1 done record, got {len(done)}", file=sys.stderr)
    sys.exit(1)
done_record = done[0]
failures = int(done_record.get("failures", -1))
iterations = int(done_record.get("iterations", -1))
texts = [r for r in records if r.get("type") == "text"]
if failures != 0 or iterations != expected_runs or len(texts) != expected_runs:
    print(
        f"panel benchmark failed: failures={failures} iterations={iterations}/{expected_runs} texts={len(texts)}/{expected_runs}",
        file=sys.stderr,
    )
    sys.exit(1)
for kind in ("show", "text"):
    values = sorted(r["latency_ns"] for r in records if r.get("type") == kind)
    if values:
        def pct(p):
            return values[min(len(values) - 1, int(round((p / 100.0) * (len(values) - 1))))] / 1e6
        print(f"{kind}_n={len(values)} p50_ms={pct(50):.2f} p95_ms={pct(95):.2f} p99_ms={pct(99):.2f}")
for record in records:
    if record.get("type") == "first_frame":
        print(f"first_frame_ms={record['latency_ns'] / 1e6:.2f}")
PY
    echo "raw: $out"
    ;;
  app-soak)
    if [[ "${BLOODSTREAM_ALLOW_UI_SOAK:-0}" != "1" ]]; then
      echo "app-soak is opt-in: it runs a long-lived GUI/UI benchmark loop. Run it attended with BLOODSTREAM_ALLOW_UI_SOAK=1." >&2
      exit 2
    fi
    duration="${SOAK_SECONDS:-3600}"
    out="$raw_dir/app-soak-$stamp.jsonl"
    ensure_app
    tmp_data="$(mktemp -d "$tmp_root/bs-app-soak.XXXXXX")"
    BLOODSTREAM_DATA_DIR="$tmp_data/data" \
    BLOODSTREAM_BENCH_MODE=panel \
    BLOODSTREAM_BENCH_SECONDS="$duration" \
    BLOODSTREAM_BENCH_INTERVAL_MS="${SOAK_INTERVAL_MS:-250}" \
    BLOODSTREAM_BENCH_RUNS=100000000 \
    BLOODSTREAM_BENCH_OUT="$out" \
      "$app/Contents/MacOS/Bloodstream" >/dev/null 2>"$tmp_data/stderr.log" &
    app_pid=$!
    rc=0
    wait "$app_pid" || rc=$?
    app_pid=""
    if [[ "$rc" -ne 0 ]]; then
      cat "$tmp_data/stderr.log" >&2 || true
      exit "$rc"
    fi
    if [[ ! -s "$out" ]]; then
      echo "app soak produced no output" >&2
      cat "$tmp_data/stderr.log" >&2 || true
      exit 1
    fi
    python3 - "$out" <<'PY'
import json, sys
records = [json.loads(line) for line in open(sys.argv[1], encoding="utf-8") if line.strip()]
done = [r for r in records if r.get("type") == "done"]
texts = [r for r in records if r.get("type") == "text"]
failures = done[-1].get("failures", 0) if done else -1
elapsed = done[-1].get("elapsed_s", 0.0) if done else 0.0
iterations = done[-1].get("iterations", 0) if done else 0
print(f"app_soak iterations={iterations} text={len(texts)} elapsed_s={elapsed:.1f} failures={failures}")
if not done or failures != 0 or len(texts) == 0:
    sys.exit(1)
PY
    echo "raw: $out"
    ;;
  idle-app)
    wait_seconds="${APP_IDLE_WAIT:-300}"
    out="$raw_dir/idle-app-$stamp.jsonl"
    ensure_app
    tmp_data="$(mktemp -d "$tmp_root/bs-idle-app.XXXXXX")"
    BLOODSTREAM_DATA_DIR="$tmp_data/data" "$app/Contents/MacOS/Bloodstream" >/dev/null 2>"$tmp_data/stderr.log" &
    app_pid=$!
    sleep 2
    engine_pid="$(pgrep -P "$app_pid" bloodstream-engine | head -1 || true)"
    if [[ -z "$engine_pid" ]]; then
      echo "engine child not found" >&2
      exit 1
    fi
    read -r app_rss0 app_cpu0 < <(python3 - "$app_pid" <<'PY'
import subprocess, sys
out = subprocess.check_output(["ps", "-o", "rss=,time=", "-p", sys.argv[1]], text=True).strip().split()
rss = int(out[0])
parts = out[1].split(":")
if len(parts) == 2:
    cpu = float(parts[0]) * 60 + float(parts[1])
elif len(parts) == 3:
    cpu = float(parts[0]) * 3600 + float(parts[1]) * 60 + float(parts[2])
else:
    cpu = float(parts[1])
print(rss, cpu)
PY
)
    read -r eng_rss0 eng_cpu0 < <(python3 - "$engine_pid" <<'PY'
import subprocess, sys
out = subprocess.check_output(["ps", "-o", "rss=,time=", "-p", sys.argv[1]], text=True).strip().split()
rss = int(out[0])
parts = out[1].split(":")
if len(parts) == 2:
    cpu = float(parts[0]) * 60 + float(parts[1])
elif len(parts) == 3:
    cpu = float(parts[0]) * 3600 + float(parts[1]) * 60 + float(parts[2])
else:
    cpu = float(parts[1])
print(rss, cpu)
PY
)
    sleep "$wait_seconds"
    python3 - "$out" "$app_pid" "$engine_pid" "$app_rss0" "$app_cpu0" "$eng_rss0" "$eng_cpu0" "$wait_seconds" <<'PY'
import json, os, subprocess, sys, time
out, app_pid, engine_pid = sys.argv[1], sys.argv[2], sys.argv[3]
app_rss0, app_cpu0, eng_rss0, eng_cpu0 = map(float, sys.argv[4:8])
wait_seconds = float(sys.argv[8])
def sample(pid):
    parts = subprocess.check_output(["ps", "-o", "rss=,time=", "-p", pid], text=True).strip().split()
    rss = int(parts[0])
    t = parts[1].split(":")
    if len(t) == 2:
        cpu = float(t[0]) * 60 + float(t[1])
    elif len(t) == 3:
        cpu = float(t[0]) * 3600 + float(t[1]) * 60 + float(t[2])
    else:
        cpu = float(t[1])
    return rss, cpu
app_rss1, app_cpu1 = sample(app_pid)
eng_rss1, eng_cpu1 = sample(engine_pid)
elapsed = wait_seconds
cpu_delta = max(0.0, app_cpu1 - app_cpu0) + max(0.0, eng_cpu1 - eng_cpu0)
cpu_percent = (cpu_delta / elapsed) * 100.0
rss_kb = app_rss1 + eng_rss1
record = {
    "type": "idle_app",
    "elapsed_s": elapsed,
    "app_rss_kb": app_rss1,
    "engine_rss_kb": eng_rss1,
    "total_rss_kb": rss_kb,
    "total_rss_mb": rss_kb / 1024.0,
    "cpu_seconds": cpu_delta,
    "cpu_percent": cpu_percent,
}
with open(out, "w", encoding="utf-8") as f:
    f.write(json.dumps(record, sort_keys=True) + "\n")
print(f"idle_app_rss_mb={record['total_rss_mb']:.2f} idle_app_cpu_percent={cpu_percent:.3f}")
PY
    echo "raw: $out"
    ;;
  clean)
    rm -rf "$repo/.build/product/bench" "$repo/.build/product/engine" "$repo/dist/Bloodstream.app"
    ;;
  *)
    echo "usage: $0 [snapshot|soak|app|app-soak|idle-app|clean]" >&2
    exit 2
    ;;
esac
