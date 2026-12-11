#!/usr/bin/env bash
# verify_m15.sh — M15, slice 1: the island has a tide that matters and a reason
# to cross it together.
#
#   (cd nakama && npx tsc) && docker compose restart nakama && tools/verify_m15.sh
#
# Elio's sea chest lies on the west sandbar. An end each brings it home; left on
# the sand, the tide takes it back; home, it lights keeper B's lantern. This
# proves those rules, in both play modes. It does not prove the walk up the
# beach is tense or that the payoff lands — that is for two people to say.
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
last_carry() { grep -oE "\[carry\] sea_chest at .*" "$1" | tail -1; }
HOME_LINE="[carry] sea_chest at 12.00,17.00 held=[] placed=false"

echo "=============================================================="
echo "AC1 — before the chest: keeper B carries no light"
echo "=============================================================="
W=A${TAG}A
launch v_home --couch-both --world=$W --scene=island3d --autowalk=isle_chest
wait_log "$OUT/v_home.log" "\[island\] warm lights" 20
set_tide $W 0.0
FIRST=$(grep -oE "warm lights: [0-9]+ .*" "$OUT/v_home.log" | head -1)
echo "$FIRST" | grep -q "keeper_a" && ! echo "$FIRST" | grep -q "keeper_b"
check "the island opens with the window and ONE lantern" $? "$FIRST"
[ "$(grep -oE '\[carry\] sea_chest at .*' "$OUT/v_home.log" | head -1)" = "$HOME_LINE" ]
check "the chest lies on the west sandbar" $? "$(grep -oE '\[carry\] sea_chest at .*' "$OUT/v_home.log" | head -1)"

echo
echo "=============================================================="
echo "AC2 — an end each, up the beach, home (couch)"
echo "=============================================================="
wait_log "$OUT/v_home.log" "route 'isle_chest' complete" 90
check "the route ran: lift, carry, set down at the door" $? \
  "$(grep -E "route 'isle_chest'" "$OUT/v_home.log" | tail -1)"
[ "$(last_carry "$OUT/v_home.log")" = "[carry] sea_chest at 36.80,9.40 held=[] placed=true" ]
check "it is home, and the world calls it placed" $? "$(last_carry "$OUT/v_home.log")"
GRANT=$(server_log | grep -c "carry sea_chest placed (second_lantern) in $W" || true)
[ "$GRANT" = "1" ]
check "the SERVER granted the second lantern, once" $? "$GRANT grant(s)"
grep -q "\[warmth\] keeper_b lantern LIT" "$OUT/v_home.log"
check "keeper B's lantern lights on the client" $? \
  "$(grep -oE '\[warmth\] keeper_b lantern .*' "$OUT/v_home.log" | tail -1)"
INV=$(grep -oE 'inv=\{.*' "$OUT/v_home.log" | tail -1)
echo "$INV" | grep -q '"brass_scrap":3' && echo "$INV" | grep -q '"glass_shard":2'
check "and what was inside it is in the shared basket" $? "$INV"
LAST=$(grep -oE "warm lights: [0-9]+ .*" "$OUT/v_home.log" | tail -1)
N=$(echo "$LAST" | grep -oE "[0-9]+" | head -1)
echo "$LAST" | grep -q "keeper_b" && [ "$N" -le 3 ]
check "two lanterns now, and still no more than three lights" $? "$LAST"
stop_all

echo
echo "=============================================================="
echo "AC3 — leave it on the sand and the tide takes it back"
echo "=============================================================="
W=B${TAG}A
launch v_fumble --couch-both --world=$W --scene=island3d --autowalk=isle_chest_fumble
wait_log "$OUT/v_fumble.log" "\[island\] open" 20
set_tide $W 0.0
wait_log "$OUT/v_fumble.log" "step 5 wait_lifted done" 90
REST=$(last_carry "$OUT/v_fumble.log")
echo "$REST" | grep -q "held=\[\] placed=false" && [ "$REST" != "$HOME_LINE" ]
check "set down part-way up the bar: it stays where it was put" $? "$REST"
INV_BEFORE=$(grep -oE 'inv=\{.*' "$OUT/v_fumble.log" | tail -1)
set_tide $W 0.25
wait_log "$OUT/v_fumble.log" "sea_chest at 12.00,17.00 held=\[\] placed=false" 2 >/dev/null
sleep 3
TAKEN=$(server_log | grep -c "carry sea_chest taken back by the tide in $W" || true)
[ "$TAKEN" = "1" ] && [ "$(last_carry "$OUT/v_fumble.log")" = "$HOME_LINE" ]
check "mid water: the sea takes it back to where it lay — not gone" $? \
  "$TAKEN take-back(s); $(last_carry "$OUT/v_fumble.log")"
wait_log "$OUT/v_fumble.log" 'caught=\{[^}]*keeper_' 10
check "and the keepers standing there are caught, by the server's say-so" $? \
  "$(grep -oE 'caught=\{[^}]*\}' "$OUT/v_fumble.log" | grep keeper | tail -1)"
INV_AFTER=$(grep -oE 'inv=\{.*' "$OUT/v_fumble.log" | tail -1)
[ -n "$INV_BEFORE" ] && [ "$INV_BEFORE" = "$INV_AFTER" ]
check "none of it cost anything they had banked" $? "before ${INV_BEFORE:-?} · after ${INV_AFTER:-?}"
stop_all

echo
echo "=============================================================="
echo "AC4 — caught with it in your hands"
echo "=============================================================="
W=D${TAG}A
launch v_hold --couch-both --world=$W --scene=island3d --autowalk=isle_chest_hold
wait_log "$OUT/v_hold.log" "\[island\] open" 20
set_tide $W 0.0
wait_log "$OUT/v_hold.log" "step 2 wait_lifted done" 60
set_tide $W 0.25
sleep 4
DROPPED=$(server_log | grep -c "carry sea_chest set down at .* caught by the tide) in $W" || true)
TAKEN=$(server_log | grep -c "carry sea_chest taken back by the tide in $W" || true)
[ "$DROPPED" = "1" ] && [ "$TAKEN" -ge 1 ] && [ "$(last_carry "$OUT/v_hold.log")" = "$HOME_LINE" ]
check "the tide takes the keepers, the chest comes down, the sea has it back" $? \
  "$DROPPED drop(s), $TAKEN take-back(s); $(last_carry "$OUT/v_hold.log")"
stop_all

echo
echo "=============================================================="
echo "AC5 — the pier is above the water"
echo "=============================================================="
W=E${TAG}A
launch v_pier --couch-both --world=$W --scene=island3d --autowalk=isle_pier
wait_log "$OUT/v_pier.log" "\[island\] open" 20
set_tide $W 0.0
wait_log "$OUT/v_pier.log" "step 1 go done" 60
set_tide $W 0.3
sleep 6
CAUGHT=$(grep -oE 'caught=\{[^}]*\}' "$OUT/v_pier.log" | grep -c "keeper_a" || true)
[ "$CAUGHT" = "0" ]
check "keeper A at the end of the pier at mid water is not caught" $? "$CAUGHT heartbeats with keeper A caught"
stop_all

echo
echo "=============================================================="
echo "AC6 — online: an end each, from two connections"
echo "=============================================================="
W=F${TAG}A
launch v_on_b --slot=b --world=$W --scene=island3d --autowalk=isle_chest_end_b
wait_log "$OUT/v_on_b.log" "\[island\] open" 20
set_tide $W 0.0
launch v_on_a --slot=a --world=$W --scene=island3d --autowalk=isle_chest_end_a
wait_log "$OUT/v_on_a.log" "route 'isle_chest_end_a' complete" 90
[ "$(last_carry "$OUT/v_on_a.log")" = "[carry] sea_chest at 36.80,9.40 held=[] placed=true" ] && \
  [ "$(last_carry "$OUT/v_on_b.log")" = "[carry] sea_chest at 36.80,9.40 held=[] placed=true" ]
check "both instances: the chest is home" $? "A: $(last_carry "$OUT/v_on_a.log")"
grep -q "\[warmth\] keeper_b lantern LIT" "$OUT/v_on_b.log" && grep -q "\[warmth\] keeper_b lantern LIT" "$OUT/v_on_a.log"
check "and B's lantern lights on both screens" $? "$(grep -oE '\[warmth\] keeper_b lantern .*' "$OUT/v_on_b.log" | tail -1)"
stop_all

echo
echo "=============================================================="
echo "AC7 — the story is written down, and the law holds"
echo "=============================================================="
grep -q '"carry:sea_chest":' "$REPO/godot/content/log/entries.tres" && grep -q '"carry:"' "$REPO/godot/ui/log_book.gd"
check "the keeper's log has a sentence for the night the chest came home" $? "carry:sea_chest"
grep -q "^### The sea chest" "$REPO/CONTENT.md" && grep -q "^## Lead-authored content" "$REPO/CONTENT.md"
check "CONTENT.md records it, under a heading that says who wrote it" $? "Lead-authored content"
! grep -A3 "FINAL CARD" "$REPO/CONTENT.md" | grep -qv "PERSONAL\|FINAL CARD\|in-fiction\|^$" 
check "the PERSONAL final card is still unwritten" $? "$(grep -c 'PERSONAL — the author' "$REPO/CONTENT.md") placeholder(s) intact"
PY=$(python3 - "$REPO/godot/assets/models/island.json" <<'PY'
import json, math, sys
g = json.load(open(sys.argv[1]))["grid"]
def server(x, z):      # ROOM_INLAND.island3d in match_handler.ts, transcribed
    a = 36.0 - z + 2.0 * math.sin(x * 0.17); b = x - 6.0 + 1.5 * math.sin(z * 0.23); k = 3.0; m = min(a, b)
    return m - k * math.log(math.exp(-(a - m) / k) + math.exp(-(b - m) / k))
worst = max(abs(server(i * g["step"], j * g["step"]) - g["u"][j * g["nx"] + i])
            for j in range(0, g["nz"], 7) for i in range(0, g["nx"], 7))
print("%.3f" % worst)
PY
)
grep -q "36.0 - z + 2.0 \* Math.sin(x \* 0.17)" "$REPO/nakama/match_handler.ts" && python3 -c "import sys; sys.exit(0 if float('$PY') < 0.01 else 1)"
check "the server's idea of the shore matches the terrain the client walks" $? "worst disagreement $PY m"
ERRS=$(cat "$OUT"/v_*.log | grep -cE "SCRIPT ERROR|Parse Error|Invalid call|Invalid access" || true)
[ "$ERRS" = "0" ]
check "no script errors in any run" $? "$ERRS"

echo
echo "M15 (slice 1): $pass passed, $fail failed"
[ "$fail" = "0" ]
