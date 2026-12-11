#!/usr/bin/env bash
# verify_m12.sh — runs the M12 acceptance criteria against a live local stack.
#
#   (cd nakama && npx tsc) && docker compose up -d && tools/verify_m12.sh
#
# M12 is the 3D feel room: the first room of the v3 world. This proves the
# SYSTEMS — models come from scripts, the room loads in both play modes, the
# harness walks it by marker, the tide catches you and costs you nothing, the
# crank takes two. It cannot prove the room FEELS right or LOOKS right; AC8 is
# the author's, with their partner, and is reported as owed until PLAYTESTS.md
# says otherwise.
set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
OUT="${OUT:-$REPO/.m12-evidence}"
HOST="http://127.0.0.1:7350"
SKIP_BUILD="${SKIP_BUILD:-0}"
MODELS="$REPO/godot/assets/models"

mkdir -p "$OUT"
# Stale evidence is truncated, not deleted: a log from an earlier run must never
# be what an assertion reads.
for f in "$OUT"/v_*.log "$OUT"/v_*.csv "$OUT"/rpc.log; do [ -e "$f" ] && : >"$f"; done

TAG=$(date +%s | tail -c 5)
pass=0
fail=0
check() {
  if [ "$2" = "0" ]; then echo "  PASS  $1"; pass=$((pass + 1))
  else echo "  FAIL  $1"; fail=$((fail + 1)); fi
  echo "        $3"
}

PIDS=()
launch() { # launch <name> [--windowed] <args...>   (headless unless --windowed)
  local name="$1"; shift
  local head=(--headless)
  if [ "$1" = "--windowed" ]; then head=(); shift; fi
  "$GODOT" ${head[@]+"${head[@]}"} --path "$REPO/godot" -- "$@" >"$OUT/$name.log" 2>&1 &
  PIDS+=($!)
}
## Only what this script started, by pid.
stop_all() {
  local p
  for p in ${PIDS[@]+"${PIDS[@]}"}; do kill "$p" 2>/dev/null; done
  for p in ${PIDS[@]+"${PIDS[@]}"}; do wait "$p" 2>/dev/null; done
  PIDS=()
}
trap stop_all EXIT

## Wait for the thing, never sleep a guess.
wait_log() { # wait_log <file> <regex> <seconds>
  local i
  for i in $(seq 1 $(( $3 * 2 ))); do
    grep -qE "$2" "$1" 2>/dev/null && return 0
    sleep 0.5
  done
  return 1
}

TOKEN=$(curl -s -X POST "$HOST/v2/account/authenticate/device?create=true" \
  -H "Authorization: Basic $(printf 'defaultkey:' | base64)" \
  -H "Content-Type: application/json" \
  -d '{"id":"verify-m12-device-000"}' | python3 -c 'import sys,json; print(json.load(sys.stdin)["token"])')

rpc() { # rpc <id> <json-with-escaped-quotes>   — retried until the match is live
  local i out
  for i in $(seq 1 20); do
    out=$(curl -s -X POST "$HOST/v2/rpc/$1" -H "Authorization: Bearer $TOKEN" \
      -H "Content-Type: application/json" -d "\"$2\"")
    echo "$1 $2 -> $out" >>"$OUT/rpc.log"
    case "$out" in *"no live match"*) sleep 1 ;; *) return 0 ;; esac
  done
  return 1
}
set_tide() { rpc debug_set_tide "{\\\"world_code\\\":\\\"$1\\\",\\\"t\\\":$2,\\\"cycle\\\":100000}"; }
set_flag() { rpc debug_set_flag "{\\\"world_code\\\":\\\"$1\\\",\\\"flag\\\":\\\"$2\\\"}"; }

echo "=============================================================="
echo "AC1 — every model is built by a script in the repo"
echo "=============================================================="
# Proven by age, not by deleting: every .glb must be NEWER than the moment this
# run started the build. A model nobody's script wrote stays old and fails.
STAMP="$OUT/v_build_started"
: >"$STAMP"
sleep 1
if [ "$SKIP_BUILD" = "1" ]; then
  echo "  (SKIP_BUILD=1: models not rebuilt; AC1 cannot pass this way)"
else
  "$REPO/tools/build_models.sh" >"$OUT/v_build.log" 2>&1
fi
COUNT=0; FRESH=0; STALE=""
for glb in "$MODELS"/*.glb; do
  [ -e "$glb" ] || continue
  COUNT=$((COUNT + 1))
  if [ "$glb" -nt "$STAMP" ]; then FRESH=$((FRESH + 1)); else STALE="$STALE $(basename "$glb")"; fi
done
[ "$COUNT" -ge 5 ] && [ "$FRESH" = "$COUNT" ]
check "running the build rewrites every model on disk" $? \
  "$FRESH of $COUNT .glb rewritten${STALE:+; NOT from a script:$STALE}"
OFFRAMP=$(grep -c "is not on the locked ramps" "$OUT/v_build.log" 2>/dev/null || true)
grep -q 'is not on the locked ramps' "$REPO/art/blender/lk.py" && [ "${OFFRAMP:-0}" = "0" ]
check "the kit refuses an off-ramp material colour, and none was asked for" $? \
  "guard present in lk.py; ${OFFRAMP:-0} refusals in the build"

echo
echo "=============================================================="
echo "AC2 — the room loads, couch mode, with no script errors"
echo "=============================================================="
W=C${TAG}A
launch v_couch --couch-both --world=$W --scene=feel3d --autowalk=feel_far --trace="$OUT/v_couch.csv"
wait_log "$OUT/v_couch.log" "\[feeltest\] room open · 3d" 20
OPENED=$?
set_tide $W 0.0
ERRS=$(grep -cE "SCRIPT ERROR|Parse Error|Invalid call|Invalid access" "$OUT/v_couch.log" || true)
[ "$OPENED" = "0" ] && [ "$ERRS" = "0" ]
check "feel3d opens with both keepers claimed" $? \
  "$(grep -oE '\[feeltest\] room open.*' "$OUT/v_couch.log" | tail -1); $ERRS script errors"

echo
echo "=============================================================="
echo "AC3 — the harness walks it by marker, and the tide catches you"
echo "=============================================================="
wait_log "$OUT/v_couch.log" "\[autowalk\] step 0 go done" 30
check "keeper A reached tm_feel_far by steering to the marker" $? \
  "$(grep -E '\[autowalk\] step 0' "$OUT/v_couch.log" | tail -1)"
AT=$(awk -F, '$2=="keeper_a"{x=$4} END{print x}' "$OUT/v_couch.csv")
python3 -c "import sys; sys.exit(0 if abs(float('${AT:-0}')-11.0) < 0.6 else 1)"
check "and is standing on the wet sand, out at x=11" $? "keeper_a x=$AT m"
INV_BEFORE=$(grep -oE 'inv=\{.*' "$OUT/v_couch.log" | tail -1)
# The sea comes in under them.
set_tide $W 0.25
wait_log "$OUT/v_couch.log" 'caught=\{[^}]*keeper_a' 15
check "the water takes the sandbar and the SERVER says keeper A was caught" $? \
  "$(grep -oE 'caught=\{[^}]*\}' "$OUT/v_couch.log" | grep keeper_a | tail -1)"
sleep 3
HOME_X=$(awk -F, '$2=="keeper_a"{x=$4} END{print x}' "$OUT/v_couch.csv")
python3 -c "import sys; sys.exit(0 if abs(float('${HOME_X:-0}')-41.0) < 1.5 else 1)"
check "they are set down at the safe return — nothing else happens to them" $? \
  "keeper_a x=$HOME_X m (safe return is 41)"
INV_AFTER=$(grep -oE 'inv=\{.*' "$OUT/v_couch.log" | tail -1)
[ -n "$INV_BEFORE" ] && [ "$INV_BEFORE" = "$INV_AFTER" ]
check "being caught cost no inventory (demanding, never cruel)" $? "before ${INV_BEFORE:-?} · after ${INV_AFTER:-?}"
OFF=$(awk -F, 'NR>1 && $8=="0"{n++} END{print n+0}' "$OUT/v_couch.csv")
ROWS=$(awk -F, 'NR>1{n++} END{print n+0}' "$OUT/v_couch.csv")
# The one legitimate moment off-frame is the instant of the set-down, before the
# camera has caught up; allow about a second of it.
[ "$ROWS" -gt 100 ] && [ "$OFF" -lt 130 ]
check "the camera kept both keepers in frame throughout" $? "$OFF of $ROWS rows off-frame"
stop_all

echo
echo "=============================================================="
echo "AC4 — the crank takes two"
echo "=============================================================="
W=K${TAG}A
launch v_crank --couch-both --world=$W --scene=feel3d --autowalk=feel_crank_couch
wait_log "$OUT/v_crank.log" "\[feeltest\] room open" 20
# The gate is armed by the story (lamp_ready). This room has no story, so arm it.
set_flag $W lamp_ready
wait_log "$OUT/v_crank.log" "route 'feel_crank_couch' complete" 40
REACHES=$(grep -c "\[crank\] keeper_. reached for relight_lamp" "$OUT/v_crank.log" || true)
FIRED=$(docker logs --since 2m lighthouse-keeper-nakama-1 2>&1 | grep -c "tandem gate relight_lamp fired (lamp_lit) in $W" || true)
[ "$REACHES" -ge 2 ] && [ "$FIRED" -ge 1 ]
check "both slots reached and the server fired the gate" $? "$REACHES reaches; server fired $FIRED time(s)"
stop_all

echo
echo "=============================================================="
echo "AC5 — online: two instances, each sees the other walk"
echo "=============================================================="
W=O${TAG}A
launch v_on_b --slot=b --world=$W --scene=feel3d --trace="$OUT/v_on_b.csv"
wait_log "$OUT/v_on_b.log" "\[feeltest\] room open" 20
launch v_on_a --slot=a --world=$W --scene=feel3d --autowalk=feel_walkabout
wait_log "$OUT/v_on_a.log" "route 'feel_walkabout' complete" 60
check "keeper A walked out and home on its own instance" $? \
  "$(grep -E "route 'feel_walkabout'" "$OUT/v_on_a.log" | tail -1)"
SPAN=$(awk -F, '$2=="keeper_a" && $3=="0"{ if(min==""||$4<min)min=$4; if($4>max)max=$4 } END{printf "%.1f", max-min}' "$OUT/v_on_b.csv")
python3 -c "import sys; sys.exit(0 if float('${SPAN:-0}') > 20 else 1)"
check "B's instance drew A as a mirror crossing the room" $? "mirror of keeper_a covered ${SPAN} m on B's screen"
stop_all

echo
echo "=============================================================="
echo "AC6 — the feel room contains zero story content"
echo "=============================================================="
STORY=$(grep -nE "BottleDef|MilestoneDef|NpcDef|BottlePickup|MilestonePost|bottle_id|milestone_id|npc_id|hermit" \
  "$REPO/godot/scenes/feel_test_3d.tscn" "$REPO/godot/scenes/feel_test_3d.gd" || true)
NOSTORY=$(cat "$OUT"/v_*.log | grep -cE "\[bottle\]|\[board\]|\[dialogue\]" || true)
[ -z "$STORY" ] && [ "$NOSTORY" = "0" ]
check "no story class, scene or id in the room, and none woke up in any run" $? \
  "${STORY:-none}; $NOSTORY story events"

echo
echo "=============================================================="
echo "AC7 — the sky is the tide: high water is darker, and still has two lights"
echo "=============================================================="
shot() { # shot <name> <t>   — writes $OUT/shot_<name>.png, a real window (it renders)
  local name="$1" w
  w=$(echo "P${TAG}${name}" | tr a-z A-Z | cut -c1-8)
  launch "v_shot_$name" --windowed --couch-both --world=$w --scene=feel3d \
    --shot="$OUT/shot_$name.png" --shot-at=6
  wait_log "$OUT/v_shot_$name.log" "\[feeltest\] room open" 20
  set_tide "$w" "$2"
  wait_log "$OUT/v_shot_$name.log" "screenshot ok" 30
  stop_all
}
shot low 0.0
shot high 0.5
LUM=$(python3 - "$OUT/shot_low.png" "$OUT/shot_high.png" "$STAMP" <<'PY'
import os, sys
from PIL import Image
out = []
stamp = os.path.getmtime(sys.argv[3])
for p in sys.argv[1:3]:
    if not os.path.exists(p) or os.path.getmtime(p) < stamp:
        out.append("0 0")      # a screenshot from an earlier run proves nothing
        continue
    im = Image.open(p).convert("RGB")
    px = list(im.getdata())
    mean = sum(0.2126*r + 0.7152*g + 0.0722*b for r, g, b in px) / len(px)
    warm = sum(1 for r, g, b in px if r > 200 and g > 150 and b < 140)
    out.append("%.1f %d" % (mean, warm))
print(" ".join(out))
PY
)
set -- $LUM
# 1.2, not the 1.3 this was first written with: the sea became a real surface
# with foam on it (M13) and high water reflects a little more than a flat sheet
# did. The claim defended is "night is plainly darker", and a fifth is plain.
python3 -c "import sys; sys.exit(0 if float('${3:-0}') > 0 and float('${1:-0}') > float('${3:-999}') * 1.2 else 1)"
check "high water renders clearly darker than low" $? "mean luminance low=${1:-?} high=${3:-?}"
[ "${4:-0}" -gt 200 ]
check "and the keepers' light is still there in it" $? "${4:-0} warm-bright pixels at high water"

echo
echo "=============================================================="
echo "AC8 — a human playtest of the 3D room is logged   (the author's)"
echo "=============================================================="
if grep -qE "feel3d|3D feel room" "$REPO/PLAYTESTS.md" 2>/dev/null; then
  echo "  NOTE  PLAYTESTS.md mentions the 3D room — read it; this script does not judge it."
else
  echo "  OWED  no playtest of the 3D room is logged. Only two people on a couch can pass this."
fi

echo
echo "M12: $pass passed, $fail failed (AC8 is not counted: it is not a machine's to pass)"
[ "$fail" = "0" ]
