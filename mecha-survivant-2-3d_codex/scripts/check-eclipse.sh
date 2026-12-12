#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/godot-env.sh"
XDG_DATA_HOME="$(mktemp -d)"
export XDG_DATA_HOME ECLIPSE_ISOLATED_TEST=1
ensure_import
timeout 90 "$GODOT" --headless --fixed-fps 60 --path "$ROOT/godot" --script "$ROOT/scripts/check-eclipse.gd" 2>&1 | tee "$XDG_DATA_HOME/result.log"
grep -q '^ECLIPSE OK' "$XDG_DATA_HOME/result.log"
! grep -q 'SCRIPT ERROR' "$XDG_DATA_HOME/result.log"
