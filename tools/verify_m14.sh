#!/usr/bin/env bash
# verify_m14.sh — runs the M14 acceptance criteria against a live local stack.
#
#   (cd nakama && npx tsc) && docker compose restart nakama && tools/verify_m14.sh
#
# M14 is the two-person carry: the first of the three sanctioned sources of
# challenge. This proves the RULES — one keeper cannot lift it, two can, pulling
# apart sets it down, nothing is ever lost, the world remembers — in both play
# modes. Whether carrying something together is FUN, and whether 0.6x speed and
# a 3.4 m tether are right, is for two people to say.
set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
OUT="${OUT:-$REPO/.m14-evidence}"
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
  -d '{"id":"verify-m14-device-000"}' | python3 -c 'import sys,json; print(json.load(sys.stdin)["token"])')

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


server_log() { docker logs --since 3m lighthouse-keeper-nakama-1 2>&1; }
last_carry() { grep -oE "\[carry\] feel_crate at .*" "$1" | tail -1; }

echo "=============================================================="
echo "AC1 — one keeper cannot lift it"
echo "=============================================================="
W=A${TAG}A
launch v_alone --couch-both --world=$W --scene=feel3d --autowalk=feel_carry_alone
wait_log "$OUT/v_alone.log" "route 'feel_carry_alone' complete" 40
grep -q "feel_crate at 34.50,12.50 held=\[keeper_a\] placed=false" "$OUT/v_alone.log"
check "keeper A takes an end and the world says so" $? \
  "$(grep -oE '\[carry\] feel_crate at .*held=\[keeper_a\].*' "$OUT/v_alone.log" | head -1)"
LIFTS=$(server_log | grep -c "carry feel_crate lifted in $W" || true)
[ "$LIFTS" = "0" ]
check "and it never leaves the ground" $? "$LIFTS lifts logged by the server"
[ "$(last_carry "$OUT/v_alone.log")" = "[carry] feel_crate at 34.50,12.50 held=[] placed=false" ]
check "walking off is letting go; it is where it was" $? "$(last_carry "$OUT/v_alone.log")"
stop_all

echo
echo "=============================================================="
echo "AC2 — two keepers carry it to its mark (couch)"
echo "=============================================================="
W=B${TAG}A
launch v_carry --couch-both --world=$W --scene=feel3d --autowalk=feel_carry --trace="$OUT/v_carry.csv"
wait_log "$OUT/v_carry.log" "route 'feel_carry' complete" 60
check "the route ran: both take an end, walk, one sets it down" $? \
  "$(grep -E "route 'feel_carry'" "$OUT/v_carry.log" | tail -1)"
[ "$(last_carry "$OUT/v_carry.log")" = "[carry] feel_crate at 44.00,16.00 held=[] placed=true" ]
check "it came down ON the mark and the world calls it placed" $? "$(last_carry "$OUT/v_carry.log")"
PLACED=$(server_log | grep -c "carry feel_crate placed (feel_crate_placed) in $W" || true)
[ "$PLACED" = "1" ]
check "the SERVER granted the flag, once" $? "$PLACED grant(s)"
# Carrying is slower than walking: measure it rather than trust the constant.
SPEED=$(python3 - "$OUT/v_carry.csv" <<'PY'
import csv, sys
rows = [r for r in csv.DictReader(open(sys.argv[1])) if r["slot"] == "keeper_a"]
# The carry leg starts once A has been to the crate's west end (x < 33.6).
start = next((i for i, r in enumerate(rows) if float(r["x"]) < 33.6), len(rows))
rows = rows[start:]
best = 0.0
for a, b in zip(rows, rows[30:]):
    dt = float(b["t"]) - float(a["t"])
    if dt > 0:
        d = ((float(b["x"]) - float(a["x"])) ** 2 + (float(b["z"]) - float(a["z"])) ** 2) ** 0.5
        best = max(best, d / dt)
print("%.2f" % best)
PY
)
python3 -c "import sys; v=float('${SPEED:-0}'); sys.exit(0 if 1.5 < v < 3.0 else 1)"
check "carrying is slower than walking (3.75 m/s) and still moving" $? "top speed on the carry leg: $SPEED m/s"
stop_all

echo
echo "=============================================================="
echo "AC3 — pull apart and it is set down, not lost"
echo "=============================================================="
W=D${TAG}A
launch v_apart --couch-both --world=$W --scene=feel3d --autowalk=feel_carry_apart
wait_log "$OUT/v_apart.log" "route 'feel_carry_apart' complete" 60
APART=$(server_log | grep -c "carry feel_crate set down at .* (pulled apart) in $W" || true)
[ "$APART" = "1" ]
check "the server set it down when they separated" $? "$APART 'pulled apart' set-down(s)"
REST=$(last_carry "$OUT/v_apart.log")
echo "$REST" | grep -q "held=\[\] placed=false" && ! echo "$REST" | grep -q "at 34.50,12.50" && ! echo "$REST" | grep -q "at 44.00,16.00"
check "it rests where it came down — not home, not the mark, not gone" $? "$REST"
stop_all

echo
echo "=============================================================="
echo "AC4 — the world remembers where you left it"
echo "=============================================================="
sleep 2
launch v_again --couch-both --world=$W --scene=feel3d
wait_log "$OUT/v_again.log" "\[carry\] feel_crate at" 20
[ -n "$REST" ] && [ "$(last_carry "$OUT/v_again.log")" = "$REST" ]
check "a fresh client joining the same world finds it in the same place" $? "$(last_carry "$OUT/v_again.log")"
stop_all

echo
echo "=============================================================="
echo "AC5 — online: an end each, from two connections"
echo "=============================================================="
W=E${TAG}A
launch v_on_b --slot=b --world=$W --scene=feel3d --autowalk=feel_carry_end_b
wait_log "$OUT/v_on_b.log" "\[feeltest\] room open" 20
launch v_on_a --slot=a --world=$W --scene=feel3d --autowalk=feel_carry_end_a
wait_log "$OUT/v_on_a.log" "route 'feel_carry_end_a' complete" 60
[ "$(last_carry "$OUT/v_on_a.log")" = "[carry] feel_crate at 44.00,16.00 held=[] placed=true" ]
check "A's instance: carried to the mark and placed" $? "$(last_carry "$OUT/v_on_a.log")"
[ "$(last_carry "$OUT/v_on_b.log")" = "[carry] feel_crate at 44.00,16.00 held=[] placed=true" ]
check "B's instance agrees" $? "$(last_carry "$OUT/v_on_b.log")"
stop_all

echo
echo "=============================================================="
echo "AC6 — the law"
echo "=============================================================="
grep -q '"hold": hold' "$REPO/godot/game/command.gd" && grep -q "data.hold === true" "$REPO/nakama/match_handler.ts"
check "the CARRY_ASSIST payload has the same shape on both sides" $? "object_id, slot, hold"
WRITES=$(grep -nE "WorldState\.carry\[.*\] *=|WorldState\.carry\.(erase|clear|merge)" -r "$REPO/godot" --include=*.gd | grep -v "autoload/world_state.gd" || true)
[ -z "$WRITES" ]
check "no client code writes WorldState.carry" $? "${WRITES:-none}"
(cd "$REPO/nakama" && npx tsc) >"$OUT/v_tsc.log" 2>&1
check "tsc compiles clean" $? "$(wc -l <"$OUT/v_tsc.log" | tr -d ' ') lines of output"
ERRS=$(cat "$OUT"/v_*.log | grep -cE "SCRIPT ERROR|Parse Error|Invalid call|Invalid access" || true)
[ "$ERRS" = "0" ]
check "no script errors in any run" $? "$ERRS"

echo
echo "M14: $pass passed, $fail failed"
[ "$fail" = "0" ]
