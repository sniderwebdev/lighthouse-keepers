#!/usr/bin/env bash
# build_models.sh — every model in the game, rebuilt from its script.
#
#   tools/build_models.sh
#
# Models come from scripts (CLAUDE.md, Rendering & art law). This is the only
# supported way to change one: edit art/blender/, run this, commit both.
set -euo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BLENDER="${BLENDER:-/Applications/Blender.app/Contents/MacOS/Blender}"
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
LOG="$(mktemp)"
"$BLENDER" -b --factory-startup --python "$REPO/art/blender/build_models.py" >"$LOG" 2>&1 || true
grep -E "LK_EXPORTED|Traceback|Error" "$LOG" || true
if ! grep -q "LK_BUILD_OK" "$LOG"; then
  echo "model build FAILED — full log: $LOG" >&2
  exit 1
fi
echo "==> importing into Godot"
"$GODOT" --headless --path "$REPO/godot" --import >/dev/null 2>&1 || true
echo "models built."
