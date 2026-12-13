#!/usr/bin/env bash
# verify_m17.sh — M17: the boat on the water (PLAN.md "ACT 2 LADDER").
#
# Proves the SYSTEM in the story-free test sea: seats are the server's, the
# rower's client moves her and everyone else sees her there, the light goes
# forward, she needs water under her, and she is never lost. It does not prove
# feel: every speed and rate in boat3d.gd is a first guess until a logged
# playtest (CLAUDE.md Testing law).
set -uo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
OUT="${OUT:-$REPO/.m17-evidence}"
HOST="http://127.0.0.1:7350"
mkdir -p "$OUT"
for f in "$OUT"/v_*.log "$OUT"/rpc.log; do [ -e "$f" ] && : >"$f"; done
TAG=$(date +%s | tail -c 5)
pass=0
fail=0
check() {
  if [ "$2" = "0" ]; then echo "  PASS  $1"; pass=$((pass + 1))
  else echo "  FAIL  $1"; fail=$((fail + 1)); fi
  echo "        $3"
}
PIDS=()
launch() {
  local name="$1"; shift
  "$GODOT" --headless --path "$REPO/godot" -- "$@" >"$OUT/$name.log" 2>&1 &
  PIDS+=($!)
}
stop_all() {
  local p
  for p in ${PIDS[@]+"${PIDS[@]}"}; do kill "$p" 2>/dev/null; done
  for p in ${PIDS[@]+"${PIDS[@]}"}; do wait "$p" 2>/dev/null; done
  PIDS=()
}
trap stop_all EXIT
wait_log() {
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
  -d '{"id":"verify-m17-device-000"}' | python3 -c 'import sys,json; print(json.load(sys.stdin)["token"])')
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
done_route() { wait_log "$1" "step $2 [a-z_]+ done" "$3"; }
step_secs() { grep -oE "step $2 [a-z_]+ done in [0-9.]+" "$1" | grep -oE "[0-9.]+$" | head -1; }
# dist <log> <x> <z> : how far the LAST "under way" line was from a point
dist() { python3 - "$1" "$2" "$3" <<'PY'
import re,sys,math
last=None
for l in open(sys.argv[1],errors="ignore"):
    m=re.search(r"under way at (-?[0-9.]+),(-?[0-9.]+)",l)
    if m: last=(float(m.group(1)),float(m.group(2)))
print("%.2f"%math.hypot(last[0]-float(sys.argv[2]),last[1]-float(sys.argv[3])) if last else "999")
PY
}
# nearest <log> <x> <z> : the closest any "under way" line came to a point
nearest() { python3 - "$1" "$2" "$3" <<'PY'
import re,sys,math
best=999.0
for l in open(sys.argv[1],errors="ignore"):
    m=re.search(r"under way at (-?[0-9.]+),(-?[0-9.]+)",l)
    if m: best=min(best,math.hypot(float(m.group(1))-float(sys.argv[2]),float(m.group(2))-float(sys.argv[3])))
print("%.2f"%best)
PY
}
lt() { python3 -c "import sys; sys.exit(0 if float('$1') < float('$2') else 1)"; }
BOARD="go_both:sea_pier_head,sea_pier_head;tap;wait:0.6;tap_b;wait:0.8"

echo "=============================================================="
echo "AC1 — two aboard: out, back, ashore (couch)"
echo "=============================================================="
W=B${TAG}A
launch v_trip --couch-both --world=$W --scene=sea3d \
  "--autowalk=steps:$BOARD;go:sea_mid;wait:1.5;go:sea_berth;wait:3.5;tap;wait:0.6;tap_b;wait:1.5;go:sea_shore;wait:1"
set_tide $W 0.3
done_route "$OUT/v_trip.log" 14 70
L="$OUT/v_trip.log"
grep -q "skiff at 39.80,16.00 oars=keeper_a bow=$" "$L"
check "the first aboard has the oars, and she has not moved for it" $? "$(grep -oE '\[boat\] skiff at .*oars=keeper_a bow=$' "$L" | head -1)"
grep -q "oars=keeper_a bow=keeper_b" "$L"
check "the second sits in the bow" $? "$(grep -oE '\[boat\] skiff at .*bow=keeper_b' "$L" | head -1)"
N=$(nearest "$L" 26 16); lt "$N" 2.5
check "she is rowed out to the mark" $? "came within $N m of it"
grep -qE "touched at .*\(pier\)" "$L"; T=$?
REST=$(grep -oE "\[boat\] skiff at [0-9.,-]+ oars= bow=$" "$L" | tail -1)
[ -n "$REST" ] && [ "$REST" != "[boat] skiff at 39.80,16.00 oars= bow=" ]
check "both step ashore at the pier, and she lies where she was left" $? "$REST (stopped by the pier: $([ $T = 0 ] && echo yes || echo no))"
grep -q "step 13 go done" "$L"
check "and a keeper walks up the pier on their own feet again" $? "$(grep -oE 'step 13 go done in [0-9.]+s' "$L")"
TWO=$(step_secs "$L" 5)
stop_all
launch v_trip2 --couch-both --world=$W --scene=sea3d "--autowalk=steps:wait:3"
wait_log "$OUT/v_trip2.log" "\[boat\] skiff at" 30
AGAIN=$(grep -oE "\[boat\] skiff at [0-9.,-]+" "$OUT/v_trip2.log" | head -1)
[ "$AGAIN" = "$(echo "$REST" | grep -oE '\[boat\] skiff at [0-9.,-]+')" ]
check "the world remembers where she lies" $? "next session: $AGAIN"
stop_all

echo
echo "=============================================================="
echo "AC2 — alone: possible, and slower"
echo "=============================================================="
W=B${TAG}B
launch v_solo --couch-both --world=$W --scene=sea3d \
  "--autowalk=steps:go:sea_pier_head;tap;wait:1.4;go:sea_mid;wait:2"
set_tide $W 0.3
done_route "$OUT/v_solo.log" 4 60
L="$OUT/v_solo.log"
N=$(nearest "$L" 26 16); lt "$N" 2.5
check "one keeper rows her out alone" $? "came within $N m of the mark, crew=$(grep -oE 'crew=[0-9]' "$L" | tail -1)"
ONE=$(step_secs "$L" 3)
python3 -c "import sys; sys.exit(0 if float('${ONE:-0}') > 1.25*float('${TWO:-999}') else 1)"
check "and it takes longer than with two" $? "alone ${ONE:-?}s, two ${TWO:-?}s to the same mark"
grep -q "bow light: keeper_a" "$L"
check "alone, the rower's own light is hung at the bow" $? "$(grep -oE '\[boat\] skiff bow light: .*' "$L" | head -1)"
ASK=$(grep -c "asks: ashore" "$L" || true)
stop_all

echo
echo "=============================================================="
echo "AC3 — the light goes forward with whoever can hold one"
echo "=============================================================="
W=B${TAG}C
launch v_light --couch-both --world=$W --scene=sea3d "--autowalk=steps:wait:4;$BOARD;wait:2;tap;wait:1"
set_flag $W second_lantern
done_route "$OUT/v_light.log" 7 50
L="$OUT/v_light.log"
grep -q "bow light: keeper_b" "$L"
check "with a second lantern, the bow keeper holds the light" $? "$(grep -oE '\[boat\] skiff bow light: .*' "$L" | tail -1)"
LIGHTS=$(grep -c "Light3D" "$REPO/godot/game3d/boat3d.gd" || true)
[ "$LIGHTS" = "0" ]
check "the boat adds no light of its own (rendering law)" $? "$LIGHTS Light3D in boat3d.gd"
grep -q "asks: ashore" "$L"; A=$?
grep -qE "oars= bow=keeper_b" "$L"
check "at the pier, the rower can step off and leave the other aboard" $? "ashore asked: $([ $A = 0 ] && echo yes || echo no)"
stop_all

echo
echo "=============================================================="
echo "AC4 — she needs water under her"
echo "=============================================================="
W=B${TAG}D
launch v_low --couch-both --world=$W --scene=sea3d "--autowalk=steps:$BOARD;go:sea_rock;wait:1;tap;wait:1"
set_tide $W 0.02
done_route "$OUT/v_low.log" 8 70
L="$OUT/v_low.log"
grep -qE "touched at .*\(rock\)" "$L"
check "at low water she strikes the rock and stops" $? "$(grep -oE '\[boat\] skiff touched at .*\(rock\).*' "$L" | head -1)"
N=$(nearest "$L" 17 12); python3 -c "import sys; sys.exit(0 if float('$N') > 1.8 else 1)"
check "and never lies on top of it" $? "closest she came to its middle: $N m (its radius is 1.8)"
[ "$(grep -c 'asks: ashore' "$L" || true)" = "0" ]
check "away from a landing the button offers nothing: nobody steps off into the sea" $? "$(grep -c 'asks:' "$L") asks, none of them ashore"
stop_all
launch v_low2 --couch-both --world=$W --scene=sea3d "--autowalk=steps:wait:3"
wait_log "$OUT/v_low2.log" "\[boat\] skiff at" 30
AT=$(grep -oE "\[boat\] skiff at [0-9.,-]+" "$OUT/v_low2.log" | head -1)
[ -n "$AT" ] && [ "$AT" != "[boat] skiff at 39.80,16.00" ]
check "a crew that leaves the session at sea leaves her there, not lost" $? "next session: $AT"
stop_all
W=B${TAG}E
launch v_high --couch-both --world=$W --scene=sea3d "--autowalk=steps:$BOARD;go:sea_rock;wait:1"
set_tide $W 0.51
done_route "$OUT/v_high.log" 6 70
L="$OUT/v_high.log"
N=$(nearest "$L" 17 12); lt "$N" 1.8
check "at high water she passes over the same rock" $? "closest: $N m; rock strikes: $(grep -c '(rock)' "$L")"
stop_all
W=B${TAG}F
launch v_beach --couch-both --world=$W --scene=sea3d "--autowalk=steps:$BOARD;go:sea_north;go:sea_beach;wait:1"
set_tide $W 0.3
done_route "$OUT/v_beach.log" 7 90
L="$OUT/v_beach.log"
grep -qE "touched at .*\(bottom\)" "$L"
check "she grounds on the beach before she reaches the sand" $? "$(grep -oE '\[boat\] skiff touched at .*\(bottom\).*' "$L" | head -1)"
X=$(grep -oE "under way at [0-9.]+" "$L" | grep -oE "[0-9.]+$" | sort -n | tail -1); lt "${X:-99}" 56.0
check "and is never drawn up the sand" $? "furthest east she got: x=${X:-?} (the marker she was sent to is on dry sand at x=58)"
stop_all

echo
echo "=============================================================="
echo "AC5 — online: two machines, one boat"
echo "=============================================================="
W=B${TAG}G
launch v_on_a --slot=a --world=$W --scene=sea3d \
  "--autowalk=steps:go:sea_pier_head;tap;wait:9;go:sea_mid;wait:2;go:sea_berth;wait:3.5;tap;wait:6"
sleep 1
launch v_on_b --slot=b --world=$W --scene=sea3d \
  "--autowalk=steps:go:sea_pier_head;wait:5;tap;wait:26;tap;wait:3"
set_tide $W 0.3
done_route "$OUT/v_on_a.log" 8 80
done_route "$OUT/v_on_b.log" 5 40
A="$OUT/v_on_a.log"; B="$OUT/v_on_b.log"
grep -q "oars=keeper_a bow=keeper_b" "$A" && grep -q "oars=keeper_a bow=keeper_b" "$B"
check "both machines agree who sits where" $? "a: $(grep -c 'bow=keeper_b' "$A") lines, b: $(grep -c 'bow=keeper_b' "$B") lines"
grep -q "crew=2 rowed" "$A" && grep -q "crew=2 shown" "$B"
check "A's machine rows her; B's is shown her" $? "a: $(grep -c ' rowed' "$A") rowed, b: $(grep -c ' shown' "$B") shown"
NB=$(nearest "$B" 26 16); lt "$NB" 3.5
check "on B's screen she reaches the same mark" $? "came within $NB m of it on B's machine"
grep -q "keeper_b asks: ashore" "$B" && grep -qE "oars= bow=$" "$B"
check "both step ashore, each on their own button" $? "$(grep -oE '\[boat\] skiff at [0-9.,-]+ oars= bow=$' "$B" | tail -1)"
stop_all

echo
ERRS=$(cat "$OUT"/v_*.log | grep -cE "SCRIPT ERROR|Parse Error|Invalid (call|get|set)" || true)
[ "$ERRS" = "0" ]
check "no script errors in any run" $? "$ERRS"
(cd "$REPO/godot" && "$GODOT" --headless --check-only --quit 2>&1 | grep -v "resources still in use" | grep -ciE "error" ) >"$OUT/check.txt" || true
[ "$(cat "$OUT/check.txt")" = "0" ]
check "godot --check-only is clean" $? "$(cat "$OUT/check.txt") errors"
(cd "$REPO/nakama" && npx tsc --noEmit >/dev/null 2>&1)
check "tsc compiles clean" $? "nakama/"

echo
echo "M17: $pass passed, $fail failed"
[ "$fail" = "0" ]
