#!/usr/bin/env bash
# verify_act1_3d.sh — Act 1, start to finish, in the 3D world, on ONE world.
#
#   (cd nakama && npx tsc) && docker compose restart nakama && tools/verify_act1_3d.sh
#
# Every other verifier proves a piece, usually with a debug flag standing in
# for the pieces before it. This one sets no story flag and grants no item: two
# keepers arrive on a fresh world and do the whole of Act 1 by walking, picking
# up, crafting, talking, reading, carrying and cranking, with only the TIDE
# moved by hand (a real evening is forty minutes of it). If the chain has a
# hole — a cost nobody can pay, a door that does not lead there — it fails here.
set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
OUT="${OUT:-$REPO/.act1-evidence}"
HOST="http://127.0.0.1:7350"
mkdir -p "$OUT"
for f in "$OUT"/*.log; do [ -e "$f" ] && : >"$f"; done

pass=0; fail=0
check() {
  if [ "$2" = "0" ]; then echo "  PASS  $1"; pass=$((pass + 1)); else echo "  FAIL  $1"; fail=$((fail + 1)); fi
  echo "        $3"
}
PID=""
stop() { [ -n "$PID" ] && kill "$PID" 2>/dev/null && wait "$PID" 2>/dev/null; PID=""; }
trap stop EXIT
wait_log() { local i; for i in $(seq 1 $(( $3 * 2 ))); do grep -qE "$2" "$1" 2>/dev/null && return 0; sleep 0.5; done; return 1; }
L() { echo "$OUT/$1.log"; }

TOKEN=$(curl -s -X POST "$HOST/v2/account/authenticate/device?create=true" \
  -H "Authorization: Basic $(printf 'defaultkey:' | base64)" -H "Content-Type: application/json" \
  -d '{"id":"verify-act1-3d-device0"}' | python3 -c 'import sys,json; print(json.load(sys.stdin)["token"])')
rpc() { local i R; for i in $(seq 1 20); do
    R=$(curl -s -X POST "$HOST/v2/rpc/$1" -H "Authorization: Bearer $TOKEN" -H "Content-Type: application/json" -d "\"$2\"")
    case "$R" in *"no live match"*) sleep 1 ;; *) return 0 ;; esac; done; return 1; }
W="A$(date +%s | tail -c 6)$((RANDOM % 9))"
CYCLE=100000
low() { rpc debug_set_tide "{\\\"world_code\\\":\\\"$W\\\",\\\"t\\\":0.02,\\\"cycle\\\":$CYCLE}"; }
fair() { rpc debug_set_weather "{\\\"world_code\\\":\\\"$W\\\",\\\"kind\\\":\\\"clear\\\"}"; }

# leg <name> <seconds> <steps>  — one sitting: arrive, low water, walk the steps.
leg() {
  local name="$1" secs="$2" steps="$3"
  "$GODOT" --headless --path "$REPO/godot" -- --couch-both --world=$W --scene=island3d "--autowalk=steps:$steps" >"$OUT/$name.log" 2>&1 &
  PID=$!
  wait_log "$(L $name)" "\[weather\]" 40
  fair; low
  wait_log "$(L $name)" "\[autowalk\] route .* complete" "$secs"; local rc=$?
  sleep 2.5   # one more heartbeat, so the basket in the log is the basket
  stop
  return $rc
}
inv() { grep -oE "inv=\{.*" "$(L $1)" | tail -1; }
has() { inv "$1" | python3 -c "
import sys,json,re
m=re.search(r'inv=(\{.*\})', sys.stdin.read()); d=json.loads(m.group(1)) if m else {}
want=dict(kv.split('=') for kv in sys.argv[1:])
sys.exit(0 if all(int(d.get(k,0))==int(v) for k,v in want.items()) else 1)" "${@:2}"; }

GATHER="tap;wait:1.2"
TALK="tap;wait:1.2;read;wait:1.5"
TOWER="go:tower_door;tap;wait:1.0"
COTTAGE="go:isle_yard;go:cottage_door;tap;wait:1.0"
SEAL="go:milestone_board;tap;wait:0.7;tap;wait:3.0"

echo "=============================================================="
echo "Act 1 in 3D, one world ($W), no story flag set by hand"
echo "=============================================================="

leg a1_arrive 110 "go:hermit_crab;$TALK;go:bottle_01;tap;wait:0.8;read;wait:1.5;go:arrival_crate_01;$GATHER;go:arrival_crate_02;$GATHER;go:driftwood_04;$GATHER;$TOWER;$SEAL"
check "evening 1: the route was walked to its end" $? "$(grep -oE "route .* complete after [0-9.]+s" "$(L a1_arrive)" | grep -oE 'after.*')"
grep -q "\[visual\] hearth_lit -> after" "$(L a1_arrive)"
check "met the crab, read Elio's first letter, cleared the hearth" $? "$(grep -oE '\[visual\] hearth_lit -> after' "$(L a1_arrive)" | head -1) · $(inv a1_arrive)"

leg a2_shore 110 "go:driftwood_01;$GATHER;go:glass_shard_01;$GATHER;go:brass_scrap_01;$GATHER;go:kelp_01;$GATHER;go:fish_stub_01;$GATHER;go:smooth_stone_01;$GATHER;go:kelp_02;$GATHER;go:glass_shard_02;$GATHER;go:driftwood_02;$GATHER;go:driftwood_03;$GATHER;go:hermit_crab;$TALK;$TALK"
check "evening 1: the low-water round" $? "$(inv a2_shore)"
has a2_shore driftwood=6 kelp=3 fish_stub=2 glass_shard=2 brass_scrap=1 smooth_stone=0
check "the shore gave what the server says it gives, and the crab took his stone" $? "$(inv a2_shore)"

leg a3_kit 60 "$COTTAGE;go:workbench;aim:right:6:1.5;wait:3.0"
has a3_kit patch_kit=1 driftwood=3 kelp=2
check "the crab's recipe is on the bench: a patch kit" $? "$(inv a3_kit)"

CYCLE=100001
leg a4_stairs 120 "go:driftwood_01;$GATHER;go:fish_stub_01;$GATHER;go:kelp_01;$GATHER;go:kelp_02;$GATHER;go:bottle_02;tap;wait:0.8;read;wait:1.5;go:driftwood_02;$GATHER;go:driftwood_03;$GATHER;$TOWER;$SEAL"
grep -q "\[visual\] stairs_fixed -> after" "$(L a4_stairs)"
check "evening 2: more wood, the second letter, the stairs" $? "$(grep -oE '\[visual\] stairs_fixed -> after' "$(L a4_stairs)" | head -1) · $(inv a4_stairs)"

leg a5_fish 60 "go:hermit_crab;$TALK;$TALK"
has a5_fish fish_stub=3
check "the crab asks for a fish and is given one" $? "$(inv a5_fish)"

CYCLE=100002
leg a6_glass 130 "go:driftwood_01;$GATHER;go:glass_shard_01;$GATHER;go:bottle_03;tap;wait:0.8;read;wait:1.5;go:brass_scrap_01;$GATHER;go:kelp_01;$GATHER;go:glass_shard_02;$GATHER;go:isle_pier_head;$COTTAGE;go:workbench;aim:right:6:1.5;wait:3.0"
has a6_glass patch_kit=1 glass_shard=4 brass_scrap=2
check "evening 3: glass, brass, the third letter, a second patch kit" $? "$(inv a6_glass)"

leg a7_pane 60 "$TOWER;$SEAL"
grep -q "\[visual\] glass_repaired -> after" "$(L a7_pane)"
check "the lamp room has glass" $? "$(grep -oE '\[visual\] glass_repaired -> after' "$(L a7_pane)" | head -1) · $(inv a7_pane)"

leg a8_chest 110 "go_both:isle_chest_a,isle_chest_b;tap_both;wait_lifted:sea_chest:true;go_both:isle_door_a,isle_door_b;tap;wait_lifted:sea_chest:false;wait:3.0"
has a8_chest brass_scrap=5 glass_shard=3
check "Elio's sea chest comes home, an end each" $? "$(inv a8_chest)"

leg a9_lens 60 "$TOWER;$SEAL"
grep -q "\[visual\] lens_restored -> after" "$(L a9_lens)"
check "the lens is restored with what was in it" $? "$(grep -oE '\[visual\] lens_restored -> after' "$(L a9_lens)" | head -1) · $(inv a9_lens)"

leg a10_oil 80 "$COTTAGE;go:workbench;aim:up:6:1.5;wait:3.0;aim:up:6:1.5;wait:3.0"
has a10_oil lamp_oil=2
check "two measures of lamp oil" $? "$(inv a10_oil)"

leg a11_lamp 90 "$TOWER;$SEAL;ui:cancel;wait:0.6;go_both:crank,crank_b;tap_both;wait:14.0"
grep -q "\[visual\] lamp_lit -> after" "$(L a11_lamp)"
check "the lamp is fuelled, and the two of them light it" $? "$(grep -oE '\[visual\] lamp_lit -> after' "$(L a11_lamp)" | head -1) · $(inv a11_lamp)"

leg a12_after 60 "go:isle_yard;wait:4.0"
grep "\[tower\] lamp" "$(L a12_after)" | tail -1 | grep -q "LIT"
check "next sitting, from outside: the tower is lit" $? "$(grep -oE '\[tower\] lamp [A-Za-z]+' "$(L a12_after)" | tail -1)"

ERRS=$(cat "$OUT"/a*.log | grep -cE "SCRIPT ERROR|Parse Error|could not reach" || true)
[ "$ERRS" = "0" ]
check "no script errors, and nowhere the keepers could not get to" $? "$ERRS"

echo
echo "Act 1 in 3D: $pass passed, $fail failed"
[ "$fail" = "0" ]
