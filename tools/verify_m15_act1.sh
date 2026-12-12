#!/usr/bin/env bash
# verify_m15_act1.sh — M15, slice 2: everything Act 1 had in the 2D rooms is in
# the 3D world, and the tower and the cottage have insides.
#
#   (cd nakama && npx tsc) && docker compose restart nakama && tools/verify_m15_act1.sh
#
# Proves each thing exists and does what its 2D original did, through the same
# server commands, in couch play and (for doors) online. It does not prove a
# whole Act 1 played start to finish in 3D by people; nobody has done that yet.
set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
OUT="${OUT:-$REPO/.m15-evidence}"
HOST="http://127.0.0.1:7350"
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
  -d '{"id":"verify-m15-device-000"}' | python3 -c 'import sys,json; print(json.load(sys.stdin)["token"])')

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


server_log() { docker logs --since 4m lighthouse-keeper-nakama-1 2>&1; }
run() { # run <name> <route> <done-regex> <secs> [extra args...]  — couch, low water, a world of its own
  local name=$1 route=$2 done_re=$3 secs=$4; shift 4
  W=$(printf '%s%s%s' "$(echo "$name" | cut -c3-4 | tr a-z A-Z)" "$TAG" "$RANDOM" | cut -c1-8)
  launch "$name" --couch-both --world=$W --scene=island3d --autowalk=$route "$@"
  wait_log "$OUT/$name.log" "\[island\] open" 20
  set_tide $W 0.0
  wait_log "$OUT/$name.log" "$done_re" "$secs"
}
L() { echo "$OUT/$1.log"; }

echo "=============================================================="
echo "AC1 — everything the 2D shore had is on the island"
echo "=============================================================="
run v_gather gather_once "route 'gather_once' complete" 40
NODES=$(grep -oE "\[node\] [a-z_0-9]+ visible=true" "$(L v_gather)" | sort -u | wc -l | tr -d ' ')
[ "$NODES" = "17" ]
check "all 17 gathering spots are on the sand" $? "$NODES of 17"
BOTTLES=$(grep -oE "\[bottle\] bottle_0[123]" "$(L v_gather)" | sort -u | wc -l | tr -d ' ')
[ "$BOTTLES" = "3" ]
check "all three of Elio's bottles have a place" $? "$BOTTLES of 3"
grep -q "inventory driftwood=3" "$(L v_gather)" && grep -q "\[node\] driftwood_01 visible=false" "$(L v_gather)"
check "gathering: the driftwood on the sandbar goes into the basket" $? "$(grep -oE 'inventory driftwood=[0-9]+' "$(L v_gather)" | tail -1)"
stop_all

echo
echo "=============================================================="
echo "AC2 — the crab talks, and a bottle opens"
echo "=============================================================="
run v_crab talk_crab "route 'talk_crab' complete" 40
grep -q "\[dialogue\] talking to hermit_crab at stage 0" "$(L v_crab)" && grep -q "\[dialogue\] closed" "$(L v_crab)"
check "the crab has his first conversation" $? "$(grep -oE '\[dialogue\] talking.*' "$(L v_crab)" | head -1)"
stop_all
run v_bottle read_bottle "route 'read_bottle' complete" 50
grep -q "\[reader\] finished bottle_01" "$(L v_bottle)" && grep -q "\[bottle\] bottle_01 not here" "$(L v_bottle)"
check "the first bottle is read to the end and is gone from the sand" $? "$(grep -oE '\[reader\] opened.*' "$(L v_bottle)" | head -1)"
stop_all

echo
echo "=============================================================="
echo "AC3 — through the cottage door, to the stove"
echo "=============================================================="
run v_tea isle_kelp_tea "route 'isle_kelp_tea' complete" 70
grep -q "room -> cottage3d" "$(L v_tea)" && grep -q "\[cottage3d\] entered" "$(L v_tea)"
check "the cottage has an inside, and the door leads to it" $? "$(grep -oE 'room -> [a-z0-9]+' "$(L v_tea)" | tr '\n' ' ')"
grep -q "\[radial\] crafting kelp_tea at stove" "$(L v_tea)" && grep -q "inventory kelp_tea=1" "$(L v_tea)"
check "kelp from the bar becomes tea at the stove" $? "$(grep -oE 'inventory kelp_tea=[0-9]+' "$(L v_tea)" | tail -1)"
stop_all

echo
echo "=============================================================="
echo "AC4 — into the tower: the board, the hearth, the bed"
echo "=============================================================="
run v_seal isle_seal "route 'isle_seal' complete" 50 --debug-harvest
grep -q "room -> tower3d" "$(L v_seal)" && grep -q "\[tower3d\] entered" "$(L v_seal)"
check "the tower has an inside" $? "$(grep -oE '\[tower3d\] entered.*' "$(L v_seal)" | head -1)"
grep -q "\[visual\] hearth_lit -> before" "$(L v_seal)" && grep -q "\[visual\] hearth_lit -> after" "$(L v_seal)"
check "sealing the first step at the board lights the hearth, where you can see it" $? \
  "$(grep -oE '\[visual\] hearth_lit -> [a-z]+' "$(L v_seal)" | tr '\n' ' ')"
LIGHTS=$(grep -oE "\[tower3d\] warm lights: [0-9]+ .*" "$(L v_seal)" | tail -1)
echo "$LIGHTS" | grep -q "HearthLight" && [ "$(echo "$LIGHTS" | grep -oE '[0-9]+' | head -1)" -le 3 ]
check "the hearth is a light now, and the room keeps to three" $? "$LIGHTS"
stop_all
run v_bed isle_turn_in "route 'isle_turn_in' complete" 50
grep -q "\[logbook\] opened" "$(L v_bed)"
check "turning in at the bed opens the keeper's log" $? "$(grep -oE '\[logbook\] opened.*' "$(L v_bed)" | head -1)"
stop_all

echo
echo "=============================================================="
echo "AC5 — the crank, together, and the lamp seen from outside"
echo "=============================================================="
W=CR${TAG}A
launch v_crank --couch-both --world=$W --scene=island3d --autowalk=isle_crank
wait_log "$(L v_crank)" "\[island\] open" 20
set_tide $W 0.0; set_flag $W lamp_ready
wait_log "$(L v_crank)" "\[relight\] the lamp is lit" 50
check "both keepers on the crank relight the lamp" $? "$(grep -oE '\[relight\] .*' "$(L v_crank)" | head -1)"
grep -q "\[visual\] lamp_lit -> after" "$(L v_crank)"
check "and the flame is in the lamp" $? "$(grep -oE '\[tower3d\] warm lights: .*' "$(L v_crank)" | tail -1)"
stop_all
launch v_lit --couch-both --world=$W --scene=island3d
wait_log "$(L v_lit)" "\[tower\] lamp LIT" 20
check "outside, the tower is lit for the same world" $? "$(grep -oE '\[tower\] lamp [A-Za-z]+' "$(L v_lit)" | tail -1)"
# The island counts its lights a frame after it opens; wait for the count, not
# for the lamp (2026-12-11: the sea now takes longer to build, and lost the race).
wait_log "$(L v_lit)" "\[island\] warm lights: [0-9]+ \(.*Tower" 20
N=$(grep -oE "\[island\] warm lights: [0-9]+" "$(L v_lit)" | tail -1 | grep -oE "[0-9]+$")
[ "${N:-9}" -le 3 ]
check "still no more than three warm lights outside" $? "$(grep -oE '\[island\] warm lights: .*' "$(L v_lit)" | tail -1)"
stop_all

echo
echo "=============================================================="
echo "AC6 — in by a door, out by the same door"
echo "=============================================================="
W=DR${TAG}A
launch v_door --couch-both --world=$W --scene=island3d --autowalk=isle_tower_and_back --trace=$OUT/door.csv
wait_log "$(L v_door)" "route 'isle_tower_and_back' complete" 50
ROOMS=$(grep -oE "room -> [a-z0-9]+" "$(L v_door)" | tr '\n' ' ')
[ "$ROOMS" = "room -> tower3d room -> island3d " ]
check "in and out again" $? "$ROOMS"
AT=$(grep ",keeper_a," "$OUT/door.csv" | tail -1 | awk -F, '{printf "%.1f,%.1f", $4, $5}')
python3 -c "x,z=map(float,'$AT'.split(',')); import sys; sys.exit(0 if abs(x-46.5)<1.6 and abs(z-8.6)<1.6 else 1)"
check "you come out at the tower door, not back at the cottage" $? "keeper A ends at $AT (door is 46.5,8.6)"
stop_all
run v_cdoor isle_cottage_and_back "route 'isle_cottage_and_back' complete" 50
ROOMS=$(grep -oE "room -> [a-z0-9]+" "$(L v_cdoor)" | tr '\n' ' ')
[ "$ROOMS" = "room -> cottage3d room -> island3d " ]
check "and the same for the cottage" $? "$ROOMS"
stop_all

echo
echo "=============================================================="
echo "AC7 — the light past the shoal"
echo "=============================================================="
W=GL${TAG}A
launch v_glim --couch-both --world=$W --scene=island3d
wait_log "$(L v_glim)" "\[glimmer\] dark" 20
check "dark until the letter has been read" $? "$(grep -oE '\[glimmer\] dark.*' "$(L v_glim)" | head -1)"
set_tide $W 0.0; set_flag $W read_bottle_02
wait_log "$(L v_glim)" "\[glimmer\] flash 3 of 6" 20
check "then three flashes at low water" $? "$(grep -oE '\[glimmer\] flash 3 of 6' "$(L v_glim)" | head -1)"
stop_all

echo
echo "=============================================================="
echo "AC8 — online: one keeper goes in, the other sees them gone"
echo "=============================================================="
W=ON${TAG}A
launch v_on_b --slot=b --world=$W --scene=island3d
wait_log "$(L v_on_b)" "\[island\] open" 20
launch v_on_a --slot=a --world=$W --scene=island3d --autowalk=isle_tower_stay_then_back
wait_log "$(L v_on_a)" "route 'isle_tower_stay_then_back' complete" 60
grep -q "\[presence\] keeper_a is elsewhere (tower3d)" "$(L v_on_b)"
check "keeper B's screen stops drawing A when A is in the tower" $? "$(grep -oE '\[presence\] keeper_a is elsewhere.*' "$(L v_on_b)" | head -1)"
grep -q "\[presence\] keeper_a is here again (island3d)" "$(L v_on_b)"
check "and draws them again when they come out" $? "$(grep -oE '\[presence\] keeper_a is here again.*' "$(L v_on_b)" | head -1)"
! grep -q "room -> " "$(L v_on_b)"
check "B was not dragged through the door" $? "$(grep -c 'room -> ' "$(L v_on_b)") room changes on B"
stop_all

echo
echo "=============================================================="
echo "AC9 — the law holds"
echo "=============================================================="
grep -q 'const TITLE_SCENE := "island3d"' "$REPO/godot/scenes/boot.gd" && grep -q "_scene = TITLE_SCENE" "$REPO/godot/scenes/boot.gd"
check "starting from the title screen puts you on the 3D island" $? "TITLE_SCENE = island3d"
WRITES=$(grep -nE "WorldState\.[a-z_]+(\[[^]]*\])? *=[^=]" "$REPO"/godot/game3d/*.gd "$REPO"/godot/scenes/*_3d.gd | wc -l | tr -d ' ')
[ "$WRITES" = "0" ]
check "nothing in the 3D world writes shared state" $? "$WRITES writes"
ERRS=$(cat "$OUT"/v_*.log | grep -cE "SCRIPT ERROR|Parse Error|Invalid call|Invalid access|ERROR: Condition" || true)
[ "$ERRS" = "0" ]
check "no script or engine errors in any run" $? "$ERRS"

echo
echo "M15 (slice 2): $pass passed, $fail failed"
[ "$fail" = "0" ]
