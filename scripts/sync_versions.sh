#!/usr/bin/env bash
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
mode="write"
case "${1:-}" in
  "") ;;
  --check) mode="check" ;;
  -h|--help)
    echo "usage: $0 [--check]"
    echo "Synchronize managed version values from versions.json, or verify them without writing."
    exit 0
    ;;
  *) echo "usage: $0 [--check]" >&2; exit 2 ;;
esac

python3 - "$repo" "$mode" <<'PY'
import json
import plistlib
import re
import sys
from datetime import date
from pathlib import Path

root = Path(sys.argv[1])
mode = sys.argv[2]
config_path = root / "versions.json"


def fail(message):
    print(f"sync_versions: {message}", file=sys.stderr)
    raise SystemExit(1)


try:
    config = json.loads(config_path.read_text())
except (OSError, json.JSONDecodeError) as exc:
    fail(f"invalid {config_path.relative_to(root)}: {exc}")

try:
    product = config["product"]
    blood = config["blood"]
    swift_version = config["swift"]["version"]
    swift_tools = config["swift"]["tools"]
    swift_language = config["swift"]["language"]
    xcode = config["xcode"]
    macos = config["macos"]
except (KeyError, TypeError) as exc:
    fail(f"missing configuration field: {exc}")

if not all(isinstance(value, str) and value for value in (product, blood, swift_version, swift_tools, swift_language, xcode, macos)):
    fail("all version fields must be non-empty strings")
product_match = re.fullmatch(r"(\d{4})\.([1-9]\d{2,3})\.(0|[1-9]\d*)(?:-beta\.(0|[1-9]\d*))?", product)
if not product_match:
    fail(f"invalid product version: {product!r}")
year, month_day, _, _ = product_match.groups()
month_digits = len(month_day) - 2
try:
    date(int(year), int(month_day[:month_digits]), int(month_day[month_digits:]))
except ValueError:
    fail(f"invalid product calendar date: {product!r}")
if not re.fullmatch(r"\d+\.\d+\.\d+", blood):
    fail(f"invalid Blood version: {blood!r}")
for field, value in (("swift.version", swift_version), ("swift.tools", swift_tools), ("xcode", xcode), ("macos", macos)):
    if not re.fullmatch(r"\d+(?:\.\d+)*", value):
        fail(f"invalid {field}: {value!r}")
if not re.fullmatch(r"\d+", swift_language):
    fail(f"invalid swift.language: {swift_language!r}")

short = product.split("-", 1)[0]
bundle_build = short.replace(".", "")

# Compute all replacements first; check mode and malformed/drift cases never write.
updates = {}

def replace_one(relative, pattern, replacement, label):
    path = root / relative
    try:
        text = updates[path] if path in updates else path.read_text()
    except OSError as exc:
        fail(f"cannot read {relative}: {exc}")
    result, count = re.subn(pattern, replacement, text, count=1, flags=re.MULTILINE)
    if count != 1:
        fail(f"{relative}: expected exactly one {label}; found {count}")
    updates[path] = result

replace_one("engine/package.blood", r'^(\s*version:\s*")[^"]*(".*)$', rf'\g<1>{product}\2', "package version")
replace_one("engine/package.blood", r'^(\s*toolchain:\s*")[^"]*(".*)$', rf'\g<1>{blood}\2', "Blood toolchain")
replace_one("engine/app/app.blood", r'^(pub fn version\(\) -> str \{ ")[^"]*(" \})$', rf'\g<1>{product}\2', "engine app version")
replace_one("engine/adapters/inbound/rpc/rpc.blood", r'^(pub const ENGINE_VERSION: str = ")[^"]*(")$', rf'\g<1>{product}\2', "RPC engine version")
replace_one("engine/adapters/inbound/rpc/rpc.blood", r'^(pub const BLOOD_VERSION: str = ")[^"]*(")$', rf'\g<1>{blood}\2', "RPC Blood version")
replace_one("apps/macos/Package.swift", r'^(// swift-tools-version: )[0-9.]+$', rf'\g<1>{swift_tools}', "Swift tools version")
replace_one("apps/macos/Package.swift", r'platforms: \[\.macOS\((?:\.v\d+|"[^"]+")\)\]', rf'platforms: [.macOS("{macos}")]', "minimum macOS version")
replace_one("apps/macos/Package.swift", r'swiftLanguageModes: \[\.v\d+\]', rf'swiftLanguageModes: [.v{swift_language}]', "Swift language mode")
replace_one("apps/macos/Sources/EngineClient/EngineClient.swift", r'^(\s*static let defaultShellVersion = ")[^"]*(")$', rf'\g<1>{product}\2', "shell version")

plist_path = root / "apps/macos/Resources/Info.plist"
try:
    plist_bytes = plist_path.read_bytes()
    plist = plistlib.loads(plist_bytes)
except (OSError, plistlib.InvalidFileException, ValueError) as exc:
    fail(f"invalid apps/macos/Resources/Info.plist: {exc}")
for key, value in (("CFBundleShortVersionString", short), ("CFBundleVersion", bundle_build), ("LSMinimumSystemVersion", macos)):
    if key not in plist:
        fail(f"apps/macos/Resources/Info.plist: missing {key}")
    plist[key] = value
# Preserve the existing XML document format and avoid modifying unrelated key ordering.
plist_text = plist_bytes.decode()
for key, value in (("CFBundleShortVersionString", short), ("CFBundleVersion", bundle_build), ("LSMinimumSystemVersion", macos)):
    pattern = rf'(<key>{re.escape(key)}</key>\s*<string>)[^<]*(</string>)'
    plist_text, count = re.subn(pattern, rf'\g<1>{value}\2', plist_text, count=1)
    if count != 1:
        fail(f"apps/macos/Resources/Info.plist: expected one {key}")
updates[plist_path] = plist_text

mismatches = []
for path, result in updates.items():
    current = path.read_text()
    if current != result:
        mismatches.append(path.relative_to(root).as_posix())
if mode == "check":
    if mismatches:
        fail("managed values differ in " + ", ".join(mismatches))
    print("sync_versions: managed versions are synchronized")
else:
    for path, result in updates.items():
        path.write_text(result)
    if mismatches:
        print("sync_versions: updated " + ", ".join(mismatches))
    else:
        print("sync_versions: managed versions already synchronized")
PY
