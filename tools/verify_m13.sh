#!/usr/bin/env bash
# verify_m13.sh — runs the M13 acceptance criteria against a live local stack.
#
#   (cd nakama && npx tsc) && docker compose up -d && tools/verify_m13.sh
#
# M13 is the island's models and the stage they stand on. This proves they are
# built by script, that only characters are inked, that the island loads and
# can be walked in both play modes, and that the scene keeps the light law. It
# does not prove the island is beautiful. That is judged by looking: the
# screenshots this writes are the evidence, and the author has the last word.
set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
OUT="${OUT:-$REPO/.m13-evidence}"
HOST="http://127.0.0.1:7350"
MODELS="$REPO/godot/assets/models"

mkdir -p "$OUT"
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
launch() { # launch <name> [--windowed] <args...>
  local name="$1"; shift
  local head=(--headless)
  if [ "$1" = "--windowed" ]; then head=(); shift; fi
  "$GODOT" ${head[@]+"${head[@]}"} --path "$REPO/godot" -- "$@" >"$OUT/$name.log" 2>&1 &
  PIDS+=($!)
}
stop_all() {
  local p
  for p in ${PIDS[@]+"${PIDS[@]}"}; do kill "$p" 2>/dev/null; done
  for p in ${PIDS[@]+"${PIDS[@]}"}; do wait "$p" 2>/dev/null; done
  PIDS=()
}
trap stop_all EXIT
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
  -d '{"id":"verify-m13-device-000"}' | python3 -c 'import sys,json; print(json.load(sys.stdin)["token"])')
rpc() {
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
echo "AC1 — the island's models are built by script; only characters are inked"
echo "=============================================================="
STAMP="$OUT/v_build_started"
: >"$STAMP"
sleep 1
"$REPO/tools/build_models.sh" >"$OUT/v_build.log" 2>&1
COUNT=0; FRESH=0; STALE=""
for glb in "$MODELS"/*.glb; do
  [ -e "$glb" ] || continue
  COUNT=$((COUNT + 1))
  if [ "$glb" -nt "$STAMP" ]; then FRESH=$((FRESH + 1)); else STALE="$STALE $(basename "$glb")"; fi
done
[ "$COUNT" -ge 15 ] && [ "$FRESH" = "$COUNT" ]
check "running the build rewrites every model on disk" $? \
  "$FRESH of $COUNT .glb rewritten${STALE:+; NOT from a script:$STALE}"
NEED=""
for m in tower cottage pier driftwood kelp rock_a rock_b rock_c crab island keeper_a keeper_b; do
  [ -s "$MODELS/$m.glb" ] || NEED="$NEED $m"
done
[ -z "$NEED" ]
check "tower, cottage, pier, props, crab, island and both keepers exist" $? "${NEED:-all present}"
INKED=""; BARE=""
for glb in "$MODELS"/*.glb; do
  n=$(basename "$glb" .glb)
  if grep -aq "_ink" "$glb"; then INKED="$INKED $n"; else BARE="$BARE $n"; fi
done
# Reinterpreted 2026-12-12 (DESIGN 6b): the keepers are rigged, generated
# models and get their line in the game, on the skinned mesh — proven below
# from the running island. In the model files the line is on the crab alone.
[ "$(echo $INKED | tr ' ' '\n' | sort | tr '\n' ' ')" = "crab " ]
check "in the model files, the ink outline is on the crab and on no scenery" $? "inked:$INKED"

echo
echo "=============================================================="
echo "AC2 — the island opens, and keeps the light law"
echo "=============================================================="
W=I${TAG}A
launch v_isle --couch-both --world=$W --scene=island3d --autowalk=isle_tour --trace="$OUT/v_isle.csv"
wait_log "$OUT/v_isle.log" "\[island\] open" 20
OPENED=$?
set_tide $W 0.0
wait_log "$OUT/v_isle.log" "\[island\] warm lights" 10
LINED=$(grep -c "\[ink\] keeper_[ab] outlined ([1-9]" "$OUT/v_isle.log" || true)
[ "$LINED" -ge 2 ]
check "both keepers carry the ink outline in the running game" $? "$(grep -h "\[ink\]" "$OUT/v_isle.log" | cut -d' ' -f2- | tr '\n' ';')"
ERRS=$(grep -cE "SCRIPT ERROR|Parse Error|Invalid call|Invalid access" "$OUT/v_isle.log" || true)
[ "$OPENED" = "0" ] && [ "$ERRS" = "0" ]
check "island3d opens with both keepers and no script errors" $? "$ERRS script errors"
grep -q "\[tower\] lamp dark" "$OUT/v_isle.log"
check "the lamp is dark in a world that has not relit it" $? \
  "$(grep -oE '\[tower\] lamp .*' "$OUT/v_isle.log" | head -1)"
LIGHTS=$(grep -oE "warm lights: [0-9]+ .*" "$OUT/v_isle.log" | head -1)
N=$(echo "$LIGHTS" | grep -oE "[0-9]+" | head -1)
[ -n "$N" ] && [ "$N" -le 3 ] && [ "$N" -ge 1 ]
check "at most three warm lights besides the sky" $? "${LIGHTS:-not reported}"

echo
echo "=============================================================="
echo "AC3 — it can be walked: tower, home, and out to the end of the pier"
echo "=============================================================="
wait_log "$OUT/v_isle.log" "route 'isle_tour' complete" 90
check "the harness toured four markers by steering to them" $? \
  "$(grep -E "route 'isle_tour'" "$OUT/v_isle.log" | tail -1)"
END=$(awk -F, '$2=="keeper_a"{z=$5; y=$6} END{print z, y}' "$OUT/v_isle.csv")
set -- $END
python3 -c "import sys; sys.exit(0 if float('${1:-0}') > 36 and abs(float('${2:-0}') - 1.8) < 0.05 else 1)"
check "keeper A is standing ON the pier deck, out over the beach" $? "z=${1:-?} m, feet at y=${2:-?} m (deck is 1.80)"
OFF=$(awk -F, 'NR>1 && $8=="0"{n++} END{print n+0}' "$OUT/v_isle.csv")
ROWS=$(awk -F, 'NR>1{n++} END{print n+0}' "$OUT/v_isle.csv")
[ "$ROWS" -gt 100 ] && [ "$OFF" = "0" ]
check "the camera held both keepers the whole way" $? "$OFF of $ROWS rows off-frame"

echo
echo "=============================================================="
echo "AC4 — the lamp answers to the world, and the budget still holds"
echo "=============================================================="
set_flag $W lamp_lit
wait_log "$OUT/v_isle.log" "\[tower\] lamp LIT" 10
check "setting lamp_lit on the SERVER lights the tower on the client" $? \
  "$(grep -oE '\[tower\] lamp .*' "$OUT/v_isle.log" | tail -1)"
sleep 1
LIGHTS=$(grep -oE "warm lights: [0-9]+ .*" "$OUT/v_isle.log" | tail -1)
N=$(echo "$LIGHTS" | grep -oE "[0-9]+" | head -1)
echo "$LIGHTS" | grep -q "Tower" && [ "$N" -le 3 ]
check "the lamp is one of three, not a fourth" $? "${LIGHTS:-not reported}"
stop_all

echo
echo "=============================================================="
echo "AC5 — online: two instances share the island"
echo "=============================================================="
W=J${TAG}A
launch v_on_b --slot=b --world=$W --scene=island3d --trace="$OUT/v_on_b.csv"
wait_log "$OUT/v_on_b.log" "\[island\] open" 20
launch v_on_a --slot=a --world=$W --scene=island3d --autowalk=isle_tour
wait_log "$OUT/v_on_a.log" "route 'isle_tour' complete" 90
SPAN=$(awk -F, '$2=="keeper_a" && $3=="0"{ if(min==""||$5<min)min=$5; if($5>max)max=$5 } END{printf "%.1f", max-min}' "$OUT/v_on_b.csv")
python3 -c "import sys; sys.exit(0 if float('${SPAN:-0}') > 25 else 1)"
check "B's instance drew A's mirror walking out along the pier" $? "mirror of keeper_a covered ${SPAN} m north-south"
MY=$(awk -F, '$2=="keeper_a" && $3=="0"{y=$6} END{print y}' "$OUT/v_on_b.csv")
python3 -c "import sys; sys.exit(0 if abs(float('${MY:-0}') - 1.8) < 0.05 else 1)"
check "and the mirror stood on the deck too (height is derived, not sent)" $? "mirror feet at y=${MY:-?} m"
stop_all

echo
echo "=============================================================="
echo "AC6 — the island holds no story of its own"
echo "=============================================================="
# REINTERPRETED 2026-12-11 (CLAUDE.md Testing law). As written this forbade any
# story id on the island, because M13 was a stage with nothing on it. M15 put
# Act 1 there on purpose. What the check was defending still holds and is still
# checked: the scene carries no story CONTENT (definitions and text stay in
# content/ and on the server), and walking about starts no story by itself.
STORY=$(grep -nE "BottleDef|MilestoneDef|NpcDef|pages *=|lines *=" \
  "$REPO/godot/scenes/island_3d.tscn" "$REPO/godot/scenes/island_3d.gd" || true)
NOSTORY=$(cat "$OUT"/v_*.log | grep -cE "\[reader\]|\[board\]|\[dialogue\]" || true)
[ -z "$STORY" ] && [ "$NOSTORY" = "0" ]
check "no story definitions or text in the scene, and none woke up" $? "${STORY:-none}; $NOSTORY story events"

echo
echo "=============================================================="
echo "AC7 — pictures, for a person to judge"
echo "=============================================================="
shot() { # shot <name> <t> <route|-> <at> [flag]
  local name="$1" w args
  w=$(echo "Q${TAG}${name}" | tr a-z A-Z | tr -d _ | cut -c1-8)
  args=(--windowed --couch-both --world=$w --scene=island3d --shot="$OUT/shot_$name.png" --shot-at=$4)
  [ "$3" != "-" ] && args+=(--autowalk=$3)
  launch "v_shot_$name" "${args[@]}"
  wait_log "$OUT/v_shot_$name.log" "\[island\] open" 20
  set_tide "$w" "$2"
  [ -n "${5:-}" ] && set_flag "$w" "$5"
  wait_log "$OUT/v_shot_$name.log" "screenshot ok" 60
  stop_all
}
shot home_dusk 0.0 - 6
shot pier_rising 0.2 isle_pier 22
shot pier_night 0.42 isle_pier 22
shot home_night 0.5 - 6
shot lamp_lit 0.5 isle_tower 10 lamp_lit
RES=$(python3 - "$STAMP" "$OUT"/shot_home_dusk.png "$OUT"/shot_pier_rising.png "$OUT"/shot_pier_night.png "$OUT"/shot_home_night.png "$OUT"/shot_lamp_lit.png <<'PY'
import os, sys
from PIL import Image
stamp = os.path.getmtime(sys.argv[1])
vals = []
for p in sys.argv[2:]:
    if not os.path.exists(p) or os.path.getmtime(p) < stamp:
        vals.append(0.0); continue
    im = Image.open(p).convert("L").resize((160, 90))
    vals.append(sum(im.tobytes()) / (160 * 90))
print(" ".join("%.1f" % v for v in vals))
PY
)
set -- $RES
python3 -c "import sys; v=[float(x) for x in '$RES'.split()]; sys.exit(0 if len(v)==5 and min(v) > 8 else 1)"
check "five fresh screenshots were written and none is blank" $? "mean luminance: $RES"
python3 -c "import sys; v=[float(x) for x in '$RES'.split()]; sys.exit(0 if v[0] > v[3] * 1.25 else 1)"
check "home at high water is clearly darker than home at dusk" $? "dusk=${1:-?} night=${4:-?}"
python3 -c "import sys; v=[float(x) for x in '$RES'.split()]; sys.exit(0 if v[4] > v[3] * 1.1 else 1)"
check "and a lit lamp makes the night brighter than an unlit one" $? "unlit night=${4:-?} lamp lit=${5:-?}"

echo
echo "M13: $pass passed, $fail failed. The pictures are in $OUT/shot_*.png."
[ "$fail" = "0" ]
