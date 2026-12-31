#!/usr/bin/env bash
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo="$(cd "$here/.." && pwd)"
engine_dir="$repo/engine"
macos_dir="$repo/apps/macos"
build_dir="$repo/.build/product"
dist_dir="$repo/dist"
app="$dist_dir/Bloodstream.app"
engine_bin="$build_dir/engine/bloodstream-engine"
info_plist="$macos_dir/Resources/Info.plist"
app_icon="$macos_dir/Resources/AppIcon.icns"
open_app=1

for arg in "$@"; do
  case "$arg" in
    --no-open) open_app=0 ;;
    *)
      echo "usage: $0 [--no-open]" >&2
      exit 2
      ;;
  esac
done

mkdir -p "$build_dir/engine"
echo "==> building Blood engine (release)"
(cd "$engine_dir" && blood build bloodstream_engine.app.main --release -o "$engine_bin")

echo "==> building Swift shell (release)"
(cd "$macos_dir" && swift build -c release)
bin_path="$(cd "$macos_dir" && swift build -c release --show-bin-path)"
swift_bin="$bin_path/Bloodstream"
if [[ ! -x "$swift_bin" ]]; then
  echo "Swift executable not found at $swift_bin" >&2
  exit 1
fi

echo "==> assembling $app"
# Stop a previously running copy from this bundle before replacing its executable.
osascript -e 'tell application id "com.bloodstream.app" to quit' >/dev/null 2>&1 || true
pkill -f "$app/Contents/MacOS/Bloodstream" >/dev/null 2>&1 || true
pkill -f "Bloodstream.app/Contents/MacOS/Bloodstream" >/dev/null 2>&1 || true
sleep 0.2
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$swift_bin" "$app/Contents/MacOS/Bloodstream"
cp "$engine_bin" "$app/Contents/MacOS/bloodstream-engine"
chmod +x "$app/Contents/MacOS/Bloodstream" "$app/Contents/MacOS/bloodstream-engine"
cp "$info_plist" "$app/Contents/Info.plist"
cp "$app_icon" "$app/Contents/Resources/AppIcon.icns"

echo "==> ad-hoc signing"
codesign --force --deep -s - "$app"
codesign --verify --deep --strict "$app"

if [[ "$open_app" -eq 1 ]]; then
  echo "==> opening $app"
  open "$app"
else
  echo "==> built $app (not opened)"
fi
