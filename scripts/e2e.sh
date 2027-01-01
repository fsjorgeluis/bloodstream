#!/usr/bin/env bash
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo="$(cd "$here/.." && pwd)"
export PYTHONPATH="$repo/scripts${PYTHONPATH:+:$PYTHONPATH}"
exec python3 -m e2e.cli "$@"
