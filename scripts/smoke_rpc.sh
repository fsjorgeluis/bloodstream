#!/usr/bin/env bash
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo="$(cd "$here/.." && pwd)"
product_version="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["product"])' "$repo/versions.json")"
blood_version="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["blood"])' "$repo/versions.json")"
engine_dir="$repo/engine"
engine="$repo/.build/product/engine/bloodstream-engine"

mkdir -p "$(dirname "$engine")"
(cd "$engine_dir" && blood build bloodstream_engine.app.main --release -o "$engine" >/dev/null)

tmp_root="$repo/.build/tmp"
mkdir -p "$tmp_root"
tmp="$(mktemp -d "$tmp_root/bs-rpc-smoke.XXXXXX")"
cleanup() {
  rm -rf "$tmp"
  rmdir "$tmp_root" 2>/dev/null || true
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'exit 129' HUP

out="$tmp/stdout.ndjson"
err="$tmp/stderr.log"
printf '%s\n' \
  "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"system.hello\",\"params\":{\"protocol\":1,\"shellVersion\":\"${product_version}\"}}" \
  '{"jsonrpc":"2.0","id":2,"method":"system.ping"}' \
  '{"jsonrpc":"2.0","id":3,"method":"query","params":{"text":"term"}}' \
  '{"jsonrpc":"2.0","id":4,"method":"query","params":{"text":""}}' \
  '{"jsonrpc":"2.0","id":5,"method":"extension.run","params":{}}' \
  '{"jsonrpc":"2.0","id":6,"method":"system.ping"}' \
  | BLOODSTREAM_DATA_DIR="$tmp/data" "$engine" >"$out" 2>"$err"

python3 - "$out" "$err" "$product_version" "$blood_version" <<'PY'
import json, sys
stdout_path, stderr_path, product_version, blood_version = sys.argv[1:5]
lines = [line for line in open(stdout_path, encoding="utf-8").read().splitlines() if line]
assert len(lines) == 6, f"expected 6 responses, got {len(lines)}"
responses = [json.loads(line) for line in lines]
for response in responses:
    assert response.get("jsonrpc") == "2.0", response
by_id = {r["id"]: r for r in responses}
assert by_id[1]["result"] == {"protocol": 1, "engineVersion": product_version, "bloodVersion": blood_version}, by_id[1]
assert by_id[2]["result"] == {}, by_id[2]
assert "error" not in by_id[3], by_id[3]
items = by_id[3]["result"]["items"]
assert isinstance(items, list) and len(items) <= 20
assert any(item["title"] == "Terminal" for item in items), "Terminal missing from real catalog query"
assert all(item["kind"] == "app" and "icon" not in item and "path" in item for item in items), items
assert by_id[4]["result"] == {"items": []}, by_id[4]
assert by_id[5]["error"] == {"code": -32601, "message": "Method not found"}, by_id[5]
assert by_id[6]["result"] == {}, by_id[6]
stderr = open(stderr_path, encoding="utf-8").read()
assert f"bloodstream-engine {product_version} ready" in stderr, stderr
assert not any("engine:" in line for line in lines)
PY

echo "smoke ok: handshake, ping, app-only query, unknown-method error against real app catalog"
