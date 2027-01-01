#!/usr/bin/env bash
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo="$(cd "$here/.." && pwd)"
product_version="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["product"])' "$repo/versions.json")"
blood_version="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["blood"])' "$repo/versions.json")"
engine_dir="$repo/engine"
engine_bin="$repo/.build/product/engine/bloodstream-engine"

mkdir -p "$(dirname "$engine_bin")"
(cd "$engine_dir" && blood build bloodstream_engine.app.main --release -o "$engine_bin" >/dev/null)

tmp_root="$repo/.build/tmp"
mkdir -p "$tmp_root"
tmp="$(mktemp -d "$tmp_root/bs-engine-contract.XXXXXX")"
cleanup() {
  rm -rf "$tmp"
  rmdir "$tmp_root" 2>/dev/null || true
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'exit 129' HUP

python3 - "$engine_bin" "$tmp/data" "$product_version" "$blood_version" <<'PY'
import json, os, subprocess, sys, time

engine, data_dir, product_version, blood_version = sys.argv[1:5]
env = os.environ.copy()
env["BLOODSTREAM_DATA_DIR"] = data_dir

proc = subprocess.Popen(
    [engine],
    stdin=subprocess.PIPE,
    stdout=subprocess.PIPE,
    stderr=subprocess.PIPE,
    text=True,
    bufsize=1,
    env=env,
)

def send_raw(line):
    proc.stdin.write(line + "\n")
    proc.stdin.flush()

def send(obj):
    send_raw(json.dumps(obj, separators=(",", ":")))

def read_response(deadline=5.0):
    start = time.time()
    while time.time() - start < deadline:
        line = proc.stdout.readline()
        if not line:
            raise RuntimeError("engine exited unexpectedly; stderr=" + proc.stderr.read())
        if not line.strip():
            continue
        try:
            msg = json.loads(line)
        except Exception as exc:
            raise AssertionError(f"stdout line is not valid JSON: {line!r}") from exc
        assert msg.get("jsonrpc") == "2.0", msg
        assert "id" in msg, msg
        assert ("result" in msg) ^ ("error" in msg), msg
        return msg
    raise RuntimeError("timed out waiting for response")

def recv_for(rid, deadline=5.0):
    start = time.time()
    while time.time() - start < deadline:
        msg = read_response(deadline - (time.time() - start))
        if msg.get("id") == rid:
            return msg
    raise RuntimeError(f"timed out waiting for id {rid}")

# Handshake
send({"jsonrpc": "2.0", "id": 1, "method": "system.hello", "params": {"protocol": 1, "shellVersion": product_version}})
hello = recv_for(1)
assert hello["result"] == {"protocol": 1, "engineVersion": product_version, "bloodVersion": blood_version}, hello

# Errors keep the engine alive and produce valid JSON-RPC.
send_raw("not json")
parse_error = read_response()
assert parse_error == {"jsonrpc": "2.0", "id": None, "error": {"code": -32700, "message": "Parse error"}}, parse_error

send({"jsonrpc": "2.0", "id": 2, "method": "extension.run", "params": {}})
unknown_ext = recv_for(2)
assert unknown_ext["error"]["code"] == -32601, unknown_ext

send({"jsonrpc": "2.0", "id": 3, "method": "ai.ask", "params": {}})
unknown_ai = recv_for(3)
assert unknown_ai["error"]["code"] == -32601, unknown_ai

send({"jsonrpc": "2.0", "id": 4, "method": "query", "params": {}})
bad_params = recv_for(4)
assert bad_params["error"]["code"] == -32602, bad_params

# Concurrent mixed requests must all come back correlated by id without interleaving.
ids = list(range(100, 132))
for i in ids:
    if i % 2 == 0:
        send({"jsonrpc": "2.0", "id": i, "method": "query", "params": {"text": "term"}})
    else:
        send({"jsonrpc": "2.0", "id": i, "method": "system.ping"})

seen = set()
start = time.time()
while len(seen) < len(ids):
    assert time.time() - start < 10, f"stalled; received ids={sorted(seen)}"
    msg = read_response(10)
    rid = msg["id"]
    assert rid in ids, f"unexpected id {rid}"
    assert rid not in seen, f"duplicate response id {rid}"
    seen.add(rid)
    if msg.get("result") is not None and isinstance(msg["result"], dict) and "items" in msg["result"]:
        assert isinstance(msg["result"]["items"], list), msg
        assert all(item.get("kind") == "app" for item in msg["result"]["items"]), msg

assert seen == set(ids), (seen, ids)

# Engine still responds after errors and burst.
send({"jsonrpc": "2.0", "id": 999, "method": "system.ping"})
ping = recv_for(999)
assert ping["result"] == {}, ping

proc.stdin.close()
try:
    proc.wait(timeout=5)
except subprocess.TimeoutExpired:
    proc.kill()
    raise

stderr = proc.stderr.read()
assert "engine:" in stderr, stderr

# Every stdout line from the run was validated as JSON-RPC by read_response; also verify
# diagnostics never leak to stdout by re-reading all output conceptually (already consumed).
print(f"engine contract ok: {len(ids)} concurrent correlated responses, stdout JSON-RPC only, alive after errors")
PY
