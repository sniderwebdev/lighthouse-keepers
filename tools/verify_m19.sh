#!/usr/bin/env bash
# verify_m19.sh — M19 slice 1: crossing the shoal (PLAN.md "ACT 2 LADDER").
#
# Proves the SYSTEM: Elio's boat is rowed off the island's pier end into a
# second place (the shoal) and home again; the screen goes with her; the bar
# needs the tide and the channel does not; the author's crossing rule (alone
# in fair daylight, two in mist or at night, nobody in a gale) is the
# server's; and a boat left empty at sea comes home. It does not prove feel.
set -uo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
OUT="${OUT:-$REPO/.m19-evidence}"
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
  -d '{"id":"verify-m19-device-000"}' | python3 -c 'import sys,json; print(json.load(sys.stdin)["token"])')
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
set_weather() { rpc debug_set_weather "{\\\"world_code\\\":\\\"$1\\\",\\\"kind\\\":\\\"$2\\\"}"; }
srv() { (cd "$REPO" && docker compose logs --since 15m nakama 2>/dev/null | grep "$1" | grep -E "$2" | tail -1 | grep -oE '"msg":"[^"]*"'); }
OUTR="wait:5;go_both:isle_pier_head,isle_pier_head;go_both:isle_pier_end,isle_pier_end;tap;wait:0.8;tap_b;wait:1;go:isle_sea"
SOLO="wait:5;go:isle_pier_head;go:isle_pier_end;tap;wait:1;go:isle_sea"
CH="go:shoal_east;go:shoal_ch0;go:shoal_ch1;go:shoal_ch2;go:shoal_ch3;go:shoal_ch4;go:shoal_ch5;go:shoal_ch6;go:shoal_ch7;go:shoal_ch8;go:shoal_west"
world() { set_flag $1 boat_launched; set_tide $1 $2; [ -n "${3:-}" ] && set_weather $1 $3; }

echo "=============================================================="
echo "AC1 — out through the passage, through the channel at LOW water"
echo "=============================================================="
W=S${TAG}A
launch v_low --couch-both --world=$W --scene=island3d "--autowalk=steps:$OUTR;$CH;wait:1"
world $W 0.02
done_route "$OUT/v_low.log" 19 120
L="$OUT/v_low.log"
grep -q "asks passage to shoal3d" "$L" && grep -q "in shoal3d oars=keeper_a bow=keeper_b" "$L"
check "rowing south off the pier end takes her to the shoal, crew and all" $? "$(grep -oE '\[boat\] elios_boat lies at [0-9.,]+ in shoal3d.*' "$L" | head -1)"
grep -q "room -> shoal3d" "$L"
check "the screen goes with her" $? "$(grep -oE 'room -> [a-z0-9]+' "$L" | tr '\n' ' ')"
srv $W "took her island3d -> shoal3d" >/dev/null
check "the server moved her (it is the server's boat)" $? "$(srv $W 'took her')"
T=$(sed -n '/room -> shoal3d/,$p' "$L" | grep -cE "touched .*\((bottom|rock)\)" || true)
[ "$T" = "0" ]
check "the channel carries her through at dead low water without touching" $? "$T touches after entering the shoal"
N=$(nearest "$L" 28 23.5); lt "$N" 4
check "she comes out west of the bar" $? "came within $N m of the west mark"
stop_all

echo
echo "=============================================================="
echo "AC2 — the bar needs the tide"
echo "=============================================================="
W=S${TAG}B
launch v_bar_low --couch-both --world=$W --scene=island3d "--autowalk=steps:$OUTR;go:shoal_east;go:shoal_bar;wait:1"
world $W 0.02
wait_log "$OUT/v_bar_low.log" "touched .*\(bottom\)|step 9 go done" 90
grep -qE "touched .*\(bottom\)" "$OUT/v_bar_low.log"
check "at LOW water she grounds on the bar outside the channel" $? "$(grep -oE 'touched at [0-9.,]+ \([a-z]+\)' "$OUT/v_bar_low.log" | tail -1)"
grep -qE "in shoal3d oars=keeper_a bow=keeper_b" "$OUT/v_bar_low.log"
check "and grounding costs nothing: both still aboard, still at sea" $? "$(grep -oE 'oars=[a-z_]* bow=[a-z_]*' "$OUT/v_bar_low.log" | tail -1)"
stop_all
W=S${TAG}C
launch v_bar_up --couch-both --world=$W --scene=island3d "--autowalk=steps:$OUTR;go:shoal_east;go:shoal_bar;wait:1"
world $W 0.42
done_route "$OUT/v_bar_up.log" 9 90
T=$(sed -n '/room -> shoal3d/,$p' "$OUT/v_bar_up.log" | grep -cE "touched .*\((bottom|rock)\)" || true)
N=$(nearest "$OUT/v_bar_up.log" 49 8); [ "$T" = "0" ] && lt "$N" 3.5
check "with the tide up she goes straight over it" $? "$T touches; came within $N m of the mark on the bar"
stop_all

echo
echo "=============================================================="
echo "AC3 — and home again"
echo "=============================================================="
W=S${TAG}D
launch v_home --couch-both --world=$W --scene=island3d \
  "--autowalk=steps:$OUTR;go:shoal_east;go:shoal_arrive;go:shoal_gate;wait:2;tap;wait:0.8;tap_b;wait:2"
world $W 0.3
done_route "$OUT/v_home.log" 14 120
L="$OUT/v_home.log"
grep -q "asks passage to island3d" "$L" && grep -q "room -> island3d" "$L"
check "rowing east off the shoal brings her home" $? "$(grep -oE 'room -> [a-z0-9]+' "$L" | tr '\n' ' ')"
grep -qE "at 28\.[0-9]+,38\.[0-9]+ in island3d oars=keeper_a" "$L"
check "to her berth at the pier end" $? "$(grep -oE '\[boat\] elios_boat lies at [0-9.,]+ in island3d oars=keeper_a[^ ]* bow=[a-z_]*' "$L" | tail -1)"
grep -qE "in island3d oars= bow=$" "$L"
check "and both step ashore" $? "$(grep -oE 'in island3d oars=[a-z_]* bow=[a-z_]*$' "$L" | tail -1)"
stop_all

echo
echo "=============================================================="
echo "AC4 — the crossing rule is the author's, and the server's"
echo "=============================================================="
W=S${TAG}E
launch v_gale --couch-both --world=$W --scene=island3d "--autowalk=steps:$OUTR;wait:4"
world $W 0.3 gale
done_route "$OUT/v_gale.log" 8 60
grep -q "passage refused: A gale" "$OUT/v_gale.log" && ! grep -q "room -> shoal3d" "$OUT/v_gale.log"
check "a gale closes the sea, and the keepers are told why" $? "$(grep -oE 'passage refused: .*' "$OUT/v_gale.log" | head -1)"
stop_all
W=S${TAG}F
LK_ASK_ANYWAY=1 launch v_gale_srv --couch-both --world=$W --scene=island3d "--autowalk=steps:$OUTR;wait:4"
world $W 0.3 gale
done_route "$OUT/v_gale_srv.log" 8 60
srv $W "refused \(gale\)" >/dev/null && ! grep -q "room -> shoal3d" "$OUT/v_gale_srv.log"
check "a client that asks anyway is refused by the server" $? "$(srv $W 'refused')"
stop_all
W=S${TAG}G
launch v_mist2 --couch-both --world=$W --scene=island3d "--autowalk=steps:$OUTR;wait:3"
world $W 0.3 mist
done_route "$OUT/v_mist2.log" 8 60
grep -q "room -> shoal3d" "$OUT/v_mist2.log"
check "mist: two may cross" $? "$(grep -oE 'room -> [a-z0-9]+' "$OUT/v_mist2.log" | tr '\n' ' ')"
stop_all
W=S${TAG}H
launch v_mist1 --slot=a --world=$W --scene=island3d "--autowalk=steps:$SOLO;wait:4"
world $W 0.3 mist
done_route "$OUT/v_mist1.log" 5 60
grep -q "passage refused: Mist" "$OUT/v_mist1.log" && ! grep -q "room -> shoal3d" "$OUT/v_mist1.log"
check "mist: one may not" $? "$(grep -oE 'passage refused: .*' "$OUT/v_mist1.log" | head -1)"
stop_all
W=S${TAG}I
launch v_night1 --slot=a --world=$W --scene=island3d "--autowalk=steps:$SOLO;wait:4"
world $W 0.51
done_route "$OUT/v_night1.log" 5 60
grep -q "passage refused: Night" "$OUT/v_night1.log" && ! grep -q "room -> shoal3d" "$OUT/v_night1.log"
check "night: one may not" $? "$(grep -oE 'passage refused: .*' "$OUT/v_night1.log" | head -1)"
stop_all
W=S${TAG}J
launch v_day1 --slot=a --world=$W --scene=island3d "--autowalk=steps:$SOLO;wait:3"
world $W 0.3
done_route "$OUT/v_day1.log" 5 60
grep -q "room -> shoal3d" "$OUT/v_day1.log" && grep -q "in shoal3d oars=keeper_a bow=$" "$OUT/v_day1.log"
check "fair daylight: one keeper may cross alone" $? "$(grep -oE 'in shoal3d oars=[a-z_]* bow=[a-z_]*$' "$OUT/v_day1.log" | tail -1)"
stop_all
W=S${TAG}K
launch v_couch1 --couch-both --world=$W --scene=island3d "--autowalk=steps:$SOLO;wait:4"
world $W 0.3
done_route "$OUT/v_couch1.log" 5 60
grep -q "passage refused: Both aboard" "$OUT/v_couch1.log" && ! grep -q "room -> shoal3d" "$OUT/v_couch1.log"
check "one screen: nobody is left standing on the pier" $? "$(grep -oE 'passage refused: .*' "$OUT/v_couch1.log" | head -1)"
stop_all

echo
echo "=============================================================="
echo "AC5 — never lost: a boat left empty at sea comes home"
echo "=============================================================="
W=S${TAG}L
launch v_lost --couch-both --world=$W --scene=island3d "--autowalk=steps:$OUTR;go:shoal_east;wait:60"
world $W 0.3
done_route "$OUT/v_lost.log" 8 90
stop_all
sleep 2
launch v_found --couch-both --world=$W --scene=island3d "--autowalk=steps:wait:6"
wait_log "$OUT/v_found.log" "\[boat\] elios_boat lies at" 30
grep -qE "elios_boat lies at 28\.40,38\.20 in island3d oars= bow=" "$OUT/v_found.log"
check "the crew left the session out on the shoal; she is at her berth when they return" $? "$(grep -oE '\[boat\] elios_boat lies at .*' "$OUT/v_found.log" | head -1)"
srv $W "came home on the tide" >/dev/null
check "because the server brought her home" $? "$(srv $W 'came home')"
stop_all

echo
echo "=============================================================="
echo "AC6 — online: two machines, one boat, two places"
echo "=============================================================="
W=S${TAG}M
launch v_on_a --slot=a --world=$W --scene=island3d \
  "--autowalk=steps:wait:5;go:isle_pier_head;go:isle_pier_end;tap;wait:8;go:isle_sea;go:shoal_east;wait:2"
sleep 1
launch v_on_b --slot=b --world=$W --scene=island3d \
  "--autowalk=steps:wait:5;go:isle_pier_head;go:isle_pier_end;wait:2;tap;wait:30"
world $W 0.3
done_route "$OUT/v_on_a.log" 7 90
A="$OUT/v_on_a.log"; B="$OUT/v_on_b.log"
grep -q "room -> shoal3d" "$A" && grep -q "room -> shoal3d" "$B"
check "the rower's machine and the bow keeper's both go to the shoal" $? "a: $(grep -oE 'room -> [a-z0-9]+' "$A" | tr '\n' ' ') b: $(grep -oE 'room -> [a-z0-9]+' "$B" | tr '\n' ' ')"
sed -n '/room -> shoal3d/,$p' "$B" | grep -q "crew=2 shown"
check "and B is shown her under way there" $? "$(sed -n '/room -> shoal3d/,$p' "$B" | grep -c ' shown') shown lines on B after the crossing"
stop_all

echo
ERRS=$(cat "$OUT"/v_*.log | grep -cE "SCRIPT ERROR|Parse Error|Invalid (call|get|set)" || true)
[ "$ERRS" = "0" ]
check "no script errors in any run" $? "$ERRS"
grep -q "ENTER_ZONE: 12" "$REPO/nakama/match_handler.ts" && grep -qE "ENTER_ZONE +=+ 12" "$REPO/godot/game/command.gd"
check "opcode 12 is ENTER_ZONE on both sides" $? "match_handler.ts and command.gd"
(cd "$REPO/godot" && "$GODOT" --headless --check-only --quit 2>&1 | grep -v "resources still in use" | grep -ciE "error" ) >"$OUT/check.txt" || true
[ "$(cat "$OUT/check.txt")" = "0" ]
check "godot --check-only is clean" $? "$(cat "$OUT/check.txt") errors"
(cd "$REPO/nakama" && npx tsc --noEmit >/dev/null 2>&1)
check "tsc compiles clean" $? "nakama/"

echo
echo "M19 (slice 1): $pass passed, $fail failed"
[ "$fail" = "0" ]
