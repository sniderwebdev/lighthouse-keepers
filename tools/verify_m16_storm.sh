#!/usr/bin/env bash
# verify_m16_storm.sh — M16, slice 4: the storm night.
#
#   (cd nakama && npx tsc) && docker compose restart nakama && tools/verify_m16_storm.sh
#
# Proves the storm night's RULES: when one comes and when it must not, that the
# flame is the server's, that two keepers playing it properly hold the lamp and
# two who do nothing lose it, and that losing takes the flame and nothing else.
# It does not prove the night is any FUN, or that its numbers are right: those
# are feel, and feel is a logged playtest (PLAYTESTS.md).
set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
OUT="${OUT:-$REPO/.m16-evidence}"
HOST="http://127.0.0.1:7350"

mkdir -p "$OUT"
for f in "$OUT"/s_*.log "$OUT"/rpc.log; do [ -e "$f" ] && : >"$f"; done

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
L() { echo "$OUT/$1.log"; }
world() { printf '%s%s%s' "$1" "$TAG" "$RANDOM" | cut -c1-8; }

TOKEN=$(curl -s -X POST "$HOST/v2/account/authenticate/device?create=true" \
  -H "Authorization: Basic $(printf 'defaultkey:' | base64)" \
  -H "Content-Type: application/json" \
  -d '{"id":"verify-m16-storm-dev0"}' | python3 -c 'import sys,json; print(json.load(sys.stdin)["token"])')

RPC_OUT=""
rpc() { # rpc <id> <json-with-escaped-quotes>   — retried until the match is live
  local i
  for i in $(seq 1 20); do
    RPC_OUT=$(curl -s -X POST "$HOST/v2/rpc/$1" -H "Authorization: Bearer $TOKEN" \
      -H "Content-Type: application/json" -d "\"$2\"")
    echo "$1 $2 -> $RPC_OUT" >>"$OUT/rpc.log"
    case "$RPC_OUT" in *"no live match"*) sleep 1 ;; *) return 0 ;; esac
  done
  return 1
}
set_tide() { rpc debug_set_tide "{\\\"world_code\\\":\\\"$1\\\",\\\"t\\\":$2,\\\"cycle\\\":100000}"; }
set_flag() { rpc debug_set_flag "{\\\"world_code\\\":\\\"$1\\\",\\\"flag\\\":\\\"$2\\\"}"; }
set_weather() { rpc debug_set_weather "{\\\"world_code\\\":\\\"$1\\\",\\\"kind\\\":\\\"$2\\\"}"; }
server_log() { docker logs --since 5m lighthouse-keeper-nakama-1 2>&1; }


storm_setup() { # storm_setup <world> <logname>  — lamp lit, high water, then the gale
  wait_log "$(L $2)" "\[weather\] clear \(on arrival\)" 40
  set_flag $1 lamp_lit
  set_tide $1 0.51
  wait_log "$(L $2)" "flood line 22.0 \(phase=HIGH" 20
}
inv_of() { grep -oE "inv=.*" "$1" | tail -1; }

echo "=============================================================="
echo "AC1 — the flame is arithmetic, and the arithmetic is the server's"
echo "=============================================================="
NODE_OUT=$(node - "$REPO/nakama/build/index.js" <<'JS'
const src = require("fs").readFileSync(process.argv[2], "utf8");
const grab = (re) => { const m = src.match(re); if (!m) throw new Error("missing " + re); return m[0]; };
eval(grab(/var STORM_FALL_SECONDS = [^;]+;/) + grab(/var STORM_RISE_SECONDS = [^;]+;/)
  + grab(/function stormStep\([\s\S]*?\n}/) + ";globalThis.step = stormStep; globalThis.FALL = STORM_FALL_SECONDS;");
const run = (flame, oil, pumping, seconds) => { let s = { flame, oil }; for (let i = 0; i < seconds * 10; i++) s = step(s.flame, s.oil, pumping, 0.1); return s; };
const alone = run(1, 0, false, FALL + 0.5);
const dry = run(1, 0, true, 10);
const fed = run(0.5, 5, true, 5);
const spent = run(0.5, 5, true, 20);
console.log("alone_out=" + (alone.flame === 0), "dry_pump_falls=" + (dry.flame < 1), "fed_rises=" + (fed.flame > 0.5 && fed.oil < 0.01),
  "oil_runs_out=" + (spent.flame < fed.flame), "never_over=" + (run(0.99, 99, true, 30).flame === 1));
JS
)
[ "$NODE_OUT" = "alone_out=true dry_pump_falls=true fed_rises=true oil_runs_out=true never_over=true" ]
check "left alone it goes out; a pump with no oil does nothing; oil and a pump raise it" $? "$NODE_OUT"

echo
echo "=============================================================="
echo "AC2 — a storm night never comes when it should not"
echo "=============================================================="
W=$(world SA)
launch s_nolamp --couch-both --world=$W --scene=island3d --autowalk=isle_storm_idle
wait_log "$(L s_nolamp)" "\[weather\] clear \(on arrival\)" 40
set_tide $W 0.51
wait_log "$(L s_nolamp)" "flood line 22.0 \(phase=HIGH" 20
set_weather $W gale
wait_log "$(L s_nolamp)" "\[weather\] settled gale" 25
! grep -q "\[storm\] begins" "$(L s_nolamp)"
check "no lamp, no storm night: a gale at high water is only a gale" $? "$(grep -c '\[storm\] begins' "$(L s_nolamp)") storms"
stop_all

W=$(world SB)
launch s_solo --couch --world=$W --scene=island3d --autowalk=isle_yard_pose
storm_setup $W s_solo
set_weather $W gale
wait_log "$(L s_solo)" "\[weather\] settled gale" 25
! grep -q "\[storm\] begins" "$(L s_solo)"
check "one keeper alone is never asked for a two-person night" $? "$(grep -c '\[storm\] begins' "$(L s_solo)") storms with keeper A alone"
stop_all

W=$(world SC)
launch s_mid --couch-both --world=$W --scene=island3d --autowalk=isle_storm_idle
wait_log "$(L s_mid)" "\[weather\] clear \(on arrival\)" 40
set_flag $W lamp_lit
set_tide $W 0.3
wait_log "$(L s_mid)" "flood line 11.0 \(phase=MID" 20
set_weather $W gale
wait_log "$(L s_mid)" "\[weather\] settled gale" 25
! grep -q "\[storm\] begins" "$(L s_mid)"
check "nor at mid tide: it comes in on high water" $? "$(grep -c '\[storm\] begins' "$(L s_mid)") storms at MID"
stop_all

echo
echo "=============================================================="
echo "AC3 — two keepers who do nothing lose the flame, and only the flame"
echo "=============================================================="
W=$(world SD)
launch s_lost --couch-both --world=$W --scene=island3d --autowalk=isle_storm_idle
storm_setup $W s_lost
wait_log "$(L s_lost)" "step 0 go_both done" 40
INV_BEFORE=$(inv_of "$(L s_lost)")
set_weather $W gale
wait_log "$(L s_lost)" "\[storm\] begins" 15
check "lamp lit, both here, a gale on high water: the storm night begins" $? "$(grep -oE '\[storm\] begins' "$(L s_lost)" | head -1)"
wait_log "$(L s_lost)" "\[storm\] flame=0\.[0-4]" 40
check "the flame drops with nobody at the pump" $? "$(grep -oE '\[storm\] flame=0\.[0-4][0-9]? .*' "$(L s_lost)" | head -1)"
wait_log "$(L s_lost)" "\[storm\] over: lost" 40
check "and goes out" $? "$(grep -oE '\[storm\] over: [a-z]+' "$(L s_lost)" | head -1)"
wait_log "$(L s_lost)" "\[tower\] lamp dark" 10
AFTER_LIT=$(grep -n "\[tower\] lamp" "$(L s_lost)" | tail -1)
echo "$AFTER_LIT" | grep -q "dark"
check "the lamp is dark" $? "$(echo "$AFTER_LIT" | grep -oE '\[tower\] lamp [A-Za-z]+')"
sleep 6
INV_AFTER=$(inv_of "$(L s_lost)")
[ -n "$INV_BEFORE" ] && [ "$INV_BEFORE" = "$INV_AFTER" ]
check "nothing banked was taken" $? "before $INV_BEFORE / after $INV_AFTER"
server_log | grep -q "storm night lost in $W"
check "and that was the server's ruling" $? "$(server_log | grep -oE "storm night lost in $W" | head -1)"
stop_all

echo
echo "=============================================================="
echo "AC4 — one on the pump, one on the oil: the lamp holds"
echo "=============================================================="
W=$(world SE)
launch s_held --couch-both --world=$W --scene=island3d --autowalk=isle_storm
storm_setup $W s_held
wait_log "$(L s_held)" "step 0 go_both done" 40
set_weather $W gale
wait_log "$(L s_held)" "\[storm\] begins" 15
wait_log "$(L s_held)" "can_b=true" 30
check "keeper B takes a can from the store" $? "$(grep -oE '\[storm\] flame=.* can_b=true.*' "$(L s_held)" | head -1)"
wait_log "$(L s_held)" "oil=[1-9]" 30
check "and pours it at the pump" $? "$(grep -oE '\[storm\] flame=[0-9.]+ oil=[1-9][0-9.]*' "$(L s_held)" | head -1)"
grep -q "pumping=keeper_a" "$(L s_held)"
check "keeper A works the pump" $? "$(grep -c 'pumping=keeper_a' "$(L s_held)") reports with A pumping"
wait_log "$(L s_held)" "\[storm\] over: " 110
RESULT=$(grep -oE "\[storm\] over: [a-z]+" "$(L s_held)" | head -1)
[ "$RESULT" = "[storm] over: held" ]
check "the lamp is held to the end of the storm" $? "$RESULT"
LOW=$(grep -oE "\[storm\] flame=[0-9.]+" "$(L s_held)" | cut -d= -f2 | sort -n | head -1)
python3 -c "import sys; sys.exit(0 if float('$LOW' or 0) > 0.15 else 1)"
check "with room to spare (a harness plays it perfectly; people will not)" $? "lowest flame $LOW"
grep "\[tower\] lamp" "$(L s_held)" | tail -1 | grep -q "LIT"
check "the lamp is still lit" $? "$(grep -oE '\[tower\] lamp [A-Za-z]+' "$(L s_held)" | tail -1)"
wait_log "$(L s_held)" "\[node\] bell_rope_01 visible=true" 10
check "and the sea leaves the bell rope on the bar" $? "$(grep -oE '\[node\] bell_rope_01 visible=[a-z]+' "$(L s_held)" | tail -1)"
stop_all

launch s_rope --couch --world=$W --scene=island3d --autowalk=isle_bell_rope
wait_log "$(L s_rope)" "\[weather\]" 40
set_weather $W clear
set_tide $W 0.02
wait_log "$(L s_rope)" "\[node\] bell_rope_01 visible=false" 40
check "which can be picked up at low water" $? "$(grep -oE '\[node\] bell_rope_01 visible=false' "$(L s_rope)" | head -1)"
sleep 5
inv_of "$(L s_rope)" | grep -q "bell_rope"
check "and is in the basket" $? "$(inv_of "$(L s_rope)")"
stop_all

echo
echo "=============================================================="
echo "AC5 — online: one storm for two screens"
echo "=============================================================="
W=$(world SF)
launch s_on_a --slot=a --world=$W --scene=island3d --autowalk=isle_storm_pump
launch s_on_b --slot=b --world=$W --scene=island3d --autowalk=isle_yard_pose
storm_setup $W s_on_a
wait_log "$(L s_on_b)" "\[weather\]" 40
wait_log "$(L s_on_a)" "step 0 go done" 40
set_weather $W gale
wait_log "$(L s_on_a)" "\[storm\] begins" 15; A=$?
wait_log "$(L s_on_b)" "\[storm\] begins" 15; B=$?
[ $A = 0 ] && [ $B = 0 ]
check "the storm begins on both" $? "a=$A b=$B (0 is seen)"
wait_log "$(L s_on_b)" "pumping=keeper_a" 20
check "B's screen sees A at the pump" $? "$(grep -oE '\[storm\] flame=.* pumping=keeper_a' "$(L s_on_b)" | head -1)"
stop_all

echo
echo "=============================================================="
echo "AC6 — the law holds"
echo "=============================================================="
N=$(grep -n "WorldState\.\(storm\|flags\|inventory\)\(\[.*\]\)\? *=[^=]" "$REPO"/godot/game3d/storm_station3d.gd "$REPO"/godot/game3d/tower3d.gd "$REPO"/godot/scenes/island_3d.gd | wc -l | tr -d ' ')
[ "$N" = "0" ]
check "the client writes nothing shared: the flame is read, never set" $? "$N writes"
grep -q "STORM: 13" "$REPO/nakama/match_handler.ts" && grep -q "STORM        = 13" "$REPO/godot/game/command.gd"
check "the opcode is the same number on both sides" $? "STORM = 13"
N=$(grep -c "Light3D.new\|OmniLight3D\|SpotLight3D" "$REPO/godot/game3d/storm_station3d.gd" || true)
[ "$N" = "0" ]
check "the pump and the store are not lights" $? "$N lights made"
ERRS=$(cat "$OUT"/s_*.log | grep -cE "SCRIPT ERROR|Parse Error|ERROR: .*(gdshader|\.gd)" || true)
[ "$ERRS" = "0" ]
check "no script errors in any run" $? "$ERRS"

echo
echo "M16 storm night: $pass passed, $fail failed"
[ "$fail" = "0" ]
