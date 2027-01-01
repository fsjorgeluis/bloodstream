#!/usr/bin/env bash
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo="$(cd "$here/.." && pwd)"
product_version="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["product"])' "$repo/versions.json")"
blood_version="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["blood"])' "$repo/versions.json")"
engine_dir="$repo/engine"
engine_bin="$repo/.build/product/engine/bloodstream-engine"

check_permissions() {
  local data_dir="$1"
  local db="$data_dir/bloodstream.db"
  python3 - "$data_dir" "$db" <<'PY'
import os, sys
data_dir, db = sys.argv[1], sys.argv[2]
dir_mode = os.stat(data_dir).st_mode & 0o777
file_mode = os.stat(db).st_mode & 0o777
assert dir_mode == 0o700, f"data dir mode {oct(dir_mode)} != 0o700"
assert file_mode == 0o600, f"db file mode {oct(file_mode)} != 0o600"
print(f"permissions ok: dir {oct(dir_mode)}, db {oct(file_mode)}")
PY
}

if [[ "${1:-}" == "--inspect-default" ]]; then
  data_dir="${BLOODSTREAM_DATA_DIR:-$HOME/Library/Application Support/Bloodstream}"
  db="$data_dir/bloodstream.db"
  [[ -d "$data_dir" ]] || { echo "data dir missing: $data_dir" >&2; exit 1; }
  [[ -f "$db" ]] || { echo "database missing: $db" >&2; exit 1; }
  check_permissions "$data_dir"
  echo "usage rows:"
  sqlite3 "$db" "SELECT item_id, count, last_used FROM usage ORDER BY last_used DESC;"
  exit 0
fi

mkdir -p "$(dirname "$engine_bin")"
(cd "$engine_dir" && blood build bloodstream_engine.app.main --release -o "$engine_bin" >/dev/null)

tmp_root="$repo/.build/tmp"
mkdir -p "$tmp_root"
tmp="$(mktemp -d "$tmp_root/bs-verify-state.XXXXXX")"
cleanup() {
  rm -rf "$tmp"
  rmdir "$tmp_root" 2>/dev/null || true
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'exit 129' HUP
data_dir="$tmp/data"

python3 - "$engine_bin" "$data_dir" "$product_version" "$blood_version" <<'PY'
import json, os, subprocess, sys, time

engine, data_dir, product_version, blood_version = sys.argv[1:5]

candidates = [
    "/System/Applications/Utilities/Terminal.app",
    "/Applications/Utilities/Terminal.app",
    "/System/Applications/Calculator.app",
]
app_path = next((os.path.realpath(p) for p in candidates if os.path.exists(p)), None)
if app_path is None:
    for root in ("/Applications", "/System/Applications"):
        for dirpath, dirnames, _ in os.walk(root):
            for d in dirnames:
                if d.endswith(".app"):
                    app_path = os.path.realpath(os.path.join(dirpath, d))
                    break
            if app_path:
                break
        if app_path:
            break
if app_path is None:
    raise SystemExit("no installed app found in the scan roots")
item_id = f"app:{app_path}"

env = os.environ.copy()
env["BLOODSTREAM_DATA_DIR"] = data_dir

def start_engine():
    return subprocess.Popen(
        [engine],
        stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        bufsize=1,
        env=env,
    )

def send(proc, payload):
    proc.stdin.write(json.dumps(payload, separators=(",", ":")) + "\n")
    proc.stdin.flush()

def receive_for(proc, rid):
    deadline = time.time() + 5
    while time.time() < deadline:
        line = proc.stdout.readline()
        if not line:
            raise RuntimeError("engine exited before response: " + proc.stderr.read())
        msg = json.loads(line)
        if msg.get("id") == rid:
            return msg
    raise RuntimeError(f"timed out waiting for response id {rid}")

proc = start_engine()
send(proc, {"jsonrpc": "2.0", "id": 1, "method": "system.hello", "params": {"protocol": 1, "shellVersion": product_version}})
hello = receive_for(proc, 1)
assert hello.get("result") == {"protocol": 1, "engineVersion": product_version, "bloodVersion": blood_version}, hello
send(proc, {"jsonrpc": "2.0", "id": 2, "method": "action.run", "params": {"id": item_id, "action": "open"}})
action = receive_for(proc, 2)
assert action.get("result", {}).get("effect") == {"kind": "open", "value": app_path}, action
proc.kill()
proc.wait(timeout=5)

proc2 = start_engine()
send(proc2, {"jsonrpc": "2.0", "id": 3, "method": "system.hello", "params": {"protocol": 1, "shellVersion": product_version}})
hello2 = receive_for(proc2, 3)
assert hello2.get("result") == {"protocol": 1, "engineVersion": product_version, "bloodVersion": blood_version}, hello2
send(proc2, {"jsonrpc": "2.0", "id": 4, "method": "query", "params": {"text": os.path.basename(app_path)[:-4]}})
query = receive_for(proc2, 4)
assert query.get("result", {}).get("items"), query
proc2.stdin.close()
proc2.wait(timeout=5)
print(f"engine action and restart ok for {item_id}")
PY

db="$data_dir/bloodstream.db"
count="$(sqlite3 "$db" "SELECT count FROM usage LIMIT 1;")"
row_count="$(sqlite3 "$db" "SELECT count(*) FROM usage;")"
schema="$(sqlite3 "$db" "SELECT value FROM meta WHERE key = 'schema_version';")"
tables="$(sqlite3 "$db" "SELECT group_concat(name, ',') FROM (SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%' ORDER BY name);")"
[[ "$row_count" -ge 1 ]] || { echo "usage row missing after restart" >&2; exit 1; }
[[ "$count" == "1" ]] || { echo "unexpected usage count after one open: $count" >&2; exit 1; }
[[ "$schema" == "1" ]] || { echo "unexpected schema_version: $schema" >&2; exit 1; }
[[ "$tables" == "meta,usage" ]] || { echo "unexpected product tables: $tables" >&2; exit 1; }
check_permissions "$data_dir"
echo "verify_state ok: usage row survived kill/restart (rows=$row_count, count=$count, schema=$schema)"
