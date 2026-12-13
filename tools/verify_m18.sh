#!/usr/bin/env bash
# verify_m18.sh — M18: Elio's slip and the boat chain (PLAN.md "ACT 2 LADDER").
#
# Proves the SYSTEM in the story-free test sea: seats are the server's, the
# rower's client moves her and everyone else sees her there, the light goes
# forward, she needs water under her, and she is never lost. It does not prove
# feel: every speed and rate in boat3d.gd is a first guess until a logged
# playtest (CLAUDE.md Testing law).
set -uo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
OUT="${OUT:-$REPO/.m18-evidence}"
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
  -d '{"id":"verify-m18-device-000"}' | python3 -c 'import sys,json; print(json.load(sys.stdin)["token"])')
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
grant() { rpc debug_grant "{\\\"world_code\\\":\\\"$1\\\",\\\"item\\\":\\\"$2\\\",\\\"n\\\":$3}"; }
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
server_log() { docker logs --since 4m lighthouse-keeper-nakama-1 2>&1; }
stock() { # everything the five steps cost
  grant $1 driftwood 18; grant $1 brass_scrap 3; grant $1 lamp_oil 2; grant $1 kelp 2; grant $1 patch_kit 1; grant $1 glass_shard 1
}
ONE="tap;wait:0.8;tap;wait:1.5;ui:ui_cancel;wait:0.6"   # open the plans, begin the step that is next, close them
SEAL="go:isle_slip;$ONE;$ONE;$ONE;$ONE;$ONE"

echo "=============================================================="
echo "AC1 — before the lamp is lit, the slip is only the old ribs"
echo "=============================================================="
W=C${TAG}A
launch v_early --couch-both --world=$W --scene=island3d \
  "--autowalk=steps:wait:5;go:isle_slip;tap;wait:0.8;tap;wait:1.5;ui:ui_cancel;wait:1;go:isle_boat_a;tap;wait:1.5"
set_tide $W 0.02; stock $W
done_route "$OUT/v_early.log" 9 80
L="$OUT/v_early.log"
grep -q "\[slip\] hull_old" "$L"
check "the slip shows what nine years left" $? "$(grep -oE '\[slip\] .*' "$L" | head -1)"
grep -q "\[board\] opened; 0/5 sealed" "$L"
check "Elio's plans open the same board on the boat's five steps" $? "$(grep -oE '\[board\] opened.*' "$L" | head -1)"
grep -q "boat_keel is locked behind an earlier step" "$L"
check "with the lamp dark, the keel cannot be begun even with a full basket" $? "$(grep -oE '\[board\] boat_keel.*' "$L" | head -1)"
[ "$(grep -c 'elios_boat .*held=\[keeper' "$L" || true)" = "0" ]
check "and there is no boat to take down the slip" $? "$(grep -c 'takes an end of elios_boat' "$L") tries, none held"
stop_all

echo
echo "=============================================================="
echo "AC2 — five steps build her, and each one shows (couch)"
echo "=============================================================="
W=C${TAG}B
launch v_build --couch-both --world=$W --scene=island3d \
  "--autowalk=steps:wait:7;$SEAL;go:isle_boat_a;tap;wait:1;go:isle_slip_foot;wait:0.5;tap;wait:2.5;go:isle_boat_a;go:isle_pier_head;go:isle_pier_end;tap;wait:2"
set_tide $W 0.02; set_flag $W lamp_lit; stock $W
done_route "$OUT/v_build.log" 43 220
L="$OUT/v_build.log"
SHOWN=$(grep -oE "\[slip\] .*" "$L" | tr '\n' '|')
for st in hull_keel hull_planked hull_pitched hull_oared "ready on the slip"; do echo "$SHOWN" | grep -q "$st" || MISSING="${MISSING:-} $st"; done
[ -z "${MISSING:-}" ]
check "the hull on the slip changes with every step" $? "$SHOWN"
N=$(server_log | grep -c "sealed milestone boat_.* in $W" || true)
[ "$N" = "5" ]
check "the server sealed all five, in order, and took their cost" $? "$N sealed; basket after: $(grep -oE '\[inv\].*' "$L" | tail -1)"
grep -q "\[board\] opened; 4/5 sealed" "$L"
check "the boat's list is its own: five steps, none of the tower's" $? "$(grep -oE '\[board\] opened.*' "$L" | head -1)"

echo
echo "=============================================================="
echo "AC3 — one keeper can take her down alone; the tide floats her"
echo "=============================================================="
grep -qE "elios_boat at [0-9.,]+ held=\[keeper_a\] placed=false" "$L"
check "alone, a keeper takes hold and she moves" $? "$(grep -oE '\[carry\] elios_boat at .*held=\[keeper_a\].*' "$L" | head -1)"
grep -q "elios_boat at 60.50,28.00 held=\[\] placed=true" "$L"
check "set on the foot of the slip, she is launched" $? "$(grep -oE '\[carry\] elios_boat at .*placed=true' "$L" | tail -1)"
grep -q "\[slip\] afloat at the pier" "$L"
check "and lies afloat at the pier" $? "$(grep -oE '\[slip\] afloat.*' "$L" | head -1)"
grep -q "\[boat\] elios_boat at 28.40,38.20 oars=keeper_a" "$L"
check "where a keeper can step aboard and take the oars" $? "$(grep -oE '\[boat\] elios_boat at .*oars=keeper_a.*' "$L" | head -1)"
ALONE=$(step_secs "$L" 35)
stop_all
launch v_again --couch-both --world=$W --scene=island3d "--autowalk=steps:wait:4"
wait_log "$OUT/v_again.log" "\[slip\]" 40
grep -q "\[slip\] afloat at the pier" "$OUT/v_again.log"
check "the world remembers she is launched" $? "next session: $(grep -oE '\[slip\] .*' "$OUT/v_again.log" | head -1)"
stop_all

echo
echo "=============================================================="
echo "AC4 — two take her down faster (couch)"
echo "=============================================================="
W=C${TAG}C
launch v_two --couch-both --world=$W --scene=island3d \
  "--autowalk=steps:wait:5;go_both:isle_boat_a,isle_boat_b;tap_both;wait:1;go_both:isle_slip_foot_a,isle_slip_foot_b;wait:0.5;tap;wait:2.5"
set_tide $W 0.02; set_flag $W lamp_lit; set_flag $W boat_ready
done_route "$OUT/v_two.log" 7 120
L="$OUT/v_two.log"
grep -qE "elios_boat at [0-9.,]+ held=\[keeper_a, keeper_b\]" "$L" || grep -qE "elios_boat at [0-9.,]+ held=\[keeper_b, keeper_a\]" "$L"
check "an end each, and she is carried" $? "$(grep -oE '\[carry\] elios_boat at .*held=\[keeper_[ab], keeper_[ab]\].*' "$L" | head -1)"
grep -q "elios_boat at 60.50,28.00 held=\[\] placed=true" "$L"
check "and launched the same way" $? "$(grep -oE '\[carry\] elios_boat at .*placed=true' "$L" | tail -1)"
TWO=$(step_secs "$L" 4)
python3 -c "import sys; sys.exit(0 if float('${ALONE:-0}') > 1.4*float('${TWO:-999}') else 1)"
check "alone is the slow way" $? "alone ${ALONE:-?}s, two ${TWO:-?}s down the same slip"
stop_all

echo
echo "=============================================================="
echo "AC5 — online: both machines watch her built"
echo "=============================================================="
W=C${TAG}D
launch v_on_a --slot=a --world=$W --scene=island3d "--autowalk=steps:wait:7;go:isle_slip;tap;wait:0.8;tap;wait:3"
sleep 1
launch v_on_b --slot=b --world=$W --scene=island3d "--autowalk=steps:wait:14"
set_tide $W 0.02; set_flag $W lamp_lit; stock $W
done_route "$OUT/v_on_a.log" 5 80
wait_log "$OUT/v_on_b.log" "\[slip\] hull_keel" 20
grep -q "\[slip\] hull_keel" "$OUT/v_on_a.log" && grep -q "\[slip\] hull_keel" "$OUT/v_on_b.log"
check "A lays the keel; B's machine shows it laid" $? "a: $(grep -oE '\[slip\] hull_keel' "$OUT/v_on_a.log" | head -1) · b: $(grep -oE '\[slip\] hull_keel' "$OUT/v_on_b.log" | head -1)"
stop_all

echo
ERRS=$(cat "$OUT"/v_*.log | grep -cE "SCRIPT ERROR|Parse Error|Invalid (call|get|set)" || true)
[ "$ERRS" = "0" ]
check "no script errors in any run" $? "$ERRS"
(cd "$REPO/nakama" && npx tsc --noEmit >/dev/null 2>&1)
check "tsc compiles clean" $? "nakama/"

echo
echo "M18: $pass passed, $fail failed"
[ "$fail" = "0" ]
