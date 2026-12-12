#!/usr/bin/env bash
# verify_m16.sh — M16, slice 1: the weather.
#
#   (cd nakama && npx tsc) && docker compose restart nakama && tools/verify_m16.sh
#
# Proves the weather is the SERVER's (one sky for two screens), that each kind
# of it arrives on the client as the air it should be, that it is heard indoors
# and out, and that drawing it neither breaks the three-warm-lights law nor
# loses the GPU. It does not prove any of it LOOKS right: that is judged from
# screenshots (.m16-evidence/*.png), by eye.
set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
OUT="${OUT:-$REPO/.m16-evidence}"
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
  -d '{"id":"verify-m16-device-000"}' | python3 -c 'import sys,json; print(json.load(sys.stdin)["token"])')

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

echo "=============================================================="
echo "AC1 — the server decides what blows in, and decides it fairly"
echo "=============================================================="
NODE_OUT=$(node - "$REPO/nakama/build/index.js" <<'JS'
const src = require("fs").readFileSync(process.argv[2], "utf8");
const grab = (re) => { const m = src.match(re); if (!m) throw new Error("missing " + re); return m[0]; };
eval(grab(/var WEATHER_KINDS = [^;]+;/) + grab(/var WEATHER_WEIGHTS = [^;]+;/)
  + grab(/var WEATHER_FAIR_HALVES = [^;]+;/) + grab(/var WEATHER_GALE_AFTER_HALVES = [^;]+;/)
  + grab(/function nextWeather\([\s\S]*?\n}/) + ";globalThis.nw = nextWeather; globalThis.K = WEATHER_KINDS;");
const out = [];
let fair = true; for (let r = 0; r < 1; r += 0.01) for (let h = 0; h < 2; h++) fair = fair && nw("clear", h, r) === "clear";
out.push("fair_first=" + fair);
let early = true; for (let r = 0; r < 1; r += 0.001) early = early && nw("clear", 3, r) !== "gale";
out.push("no_early_gale=" + early);
let rest = true; for (const k of K) if (k !== "clear") for (let r = 0; r < 1; r += 0.01) rest = rest && nw(k, 50, r) === "clear";
out.push("bad_never_follows_bad=" + rest);
const seen = {}; for (let r = 0; r < 1; r += 0.001) seen[nw("clear", 50, r)] = (seen[nw("clear", 50, r)] || 0) + 1;
out.push("all_kinds=" + K.every((k) => seen[k] > 0));
out.push("calm_is_commonest=" + K.every((k) => seen.clear >= seen[k]));
out.push("mix=" + K.map((k) => k + ":" + (seen[k] / 10).toFixed(0) + "%").join(","));
console.log(out.join(" "));
JS
)
echo "$NODE_OUT" | grep -q "fair_first=true"
check "a new world's first evening is always fair" $? "$NODE_OUT"
echo "$NODE_OUT" | grep -q "no_early_gale=true"
check "the first gale waits" $? "no gale before half-cycle 4"
echo "$NODE_OUT" | grep -q "bad_never_follows_bad=true"
check "bad weather is always followed by fair" $? "rain, mist and gale each hand over to clear"
echo "$NODE_OUT" | grep -q "all_kinds=true" && echo "$NODE_OUT" | grep -q "calm_is_commonest=true"
check "every kind can happen, and calm is the usual one" $? "$(echo "$NODE_OUT" | grep -oE 'mix=.*')"

W=$(world WA)
launch v_roll --couch-both --world=$W --scene=island3d
wait_log "$(L v_roll)" "\[weather\] clear \(on arrival\)" 30
check "a fresh world opens fair" $? "$(grep -oE '\[weather\] .*' "$(L v_roll)" | head -1)"
set_weather $W hail
echo "$RPC_OUT" | grep -q "unknown weather"
check "the server refuses a weather it does not know" $? "$RPC_OUT"
# The real roll, on a fast clock: ten-second cycles, so a half every five.
rpc debug_set_cycle_seconds "{\\\"world_code\\\":\\\"$W\\\",\\\"seconds\\\":10}"
wait_log "$(L v_roll)" "\[weather\] -> (mist|rain)" 90
check "left alone, the tide brings weather in by itself" $? "$(grep -oE '\[weather\] -> [a-z]+' "$(L v_roll)" | tr '\n' ' ')"
sleep 12
SERVER_TURNS=$(server_log | grep -cE "weather of $W turned" || true)
CLIENT_TURNS=$(grep -cE "\[weather\] -> " "$(L v_roll)" || true)
[ "$SERVER_TURNS" -ge 1 ] && [ $(( SERVER_TURNS - CLIENT_TURNS )) -le 1 ] && [ $(( CLIENT_TURNS - SERVER_TURNS )) -le 1 ]
check "every turn the client showed is one the server made" $? "server turned it $SERVER_TURNS times, the client showed $CLIENT_TURNS"
stop_all

echo
echo "=============================================================="
echo "AC2 — each weather arrives as the air it should be (couch)"
echo "=============================================================="
W=$(world WB)
launch v_kinds --couch-both --world=$W --scene=island3d
wait_log "$(L v_kinds)" "\[weather\] clear \(on arrival\)" 30
set_tide $W 0.3
for kind in mist rain gale clear; do
  set_weather $W $kind
  wait_log "$(L v_kinds)" "\[weather\] settled $kind " 30
  LINE=$(grep -oE "\[weather\] settled $kind .*" "$(L v_kinds)" | tail -1)
  case $kind in
    mist) echo "$LINE" | grep -q "fog=1.00 rain=0.00" ;;
    rain) echo "$LINE" | grep -qE "rain=0\.[5-9]" && echo "$LINE" | grep -q "cloud=0.85" ;;
    gale) echo "$LINE" | grep -q "rain=1.00 wind=1.00 swell=1.00" ;;
    clear) echo "$LINE" | grep -q "fog=0.00 rain=0.00" ;;
  esac
  check "$kind settles" $? "${LINE:-never settled}"
  if [ "$kind" = "gale" ]; then
    wait_log "$(L v_kinds)" "\[weather\] lightning" 30
    check "a gale brings lightning" $? "$(grep -c '\[weather\] lightning' "$(L v_kinds)") strike(s)"
    wait_log "$(L v_kinds)" "\[audio\] sfx thunder" 6
    check "and the thunder follows it" $? "$(grep -oE '\[audio\] sfx thunder' "$(L v_kinds)" | head -1)"
  fi
done
FIRST=$(grep -nE "\[weather\] -> mist" "$(L v_kinds)" | head -1 | cut -d: -f2 | cut -d' ' -f1)
DONE=$(grep -nE "\[weather\] settled mist" "$(L v_kinds)" | head -1 | cut -d: -f2 | cut -d' ' -f1)
python3 -c "import sys; d=float('$DONE')-float('$FIRST'); sys.exit(0 if 3.0 < d < 20.0 else 1)"
check "weather arrives, it does not switch" $? "mist took $(python3 -c "print(round(float('$DONE')-float('$FIRST'),1))")s to come in"
grep -qE "\[audio\] weather -> gale \(rain=-2dB surf=-3dB room=" "$(L v_kinds)"
check "you hear it: rain and heavy surf over the bed" $? "$(grep -oE '\[audio\] weather -> gale.*' "$(L v_kinds)" | head -1)"
grep -qE "\[audio\] weather -> clear \(rain=-80dB surf=-80dB" "$(L v_kinds)"
check "and it goes quiet again when the sky clears" $? "$(grep -oE '\[audio\] weather -> clear.*' "$(L v_kinds)" | tail -1)"
stop_all

echo
echo "=============================================================="
echo "AC3 — one sky for two screens (online)"
echo "=============================================================="
W=$(world WC)
launch v_on_a --slot=keeper_a --world=$W --scene=island3d
launch v_on_b --slot=keeper_b --world=$W --scene=island3d
wait_log "$(L v_on_a)" "\[weather\] clear \(on arrival\)" 30
wait_log "$(L v_on_b)" "\[weather\] clear \(on arrival\)" 30
set_weather $W gale
wait_log "$(L v_on_a)" "\[weather\] settled gale" 30
wait_log "$(L v_on_b)" "\[weather\] settled gale" 30
A=$(grep -oE "\[weather\] settled gale.*" "$(L v_on_a)" | head -1)
B=$(grep -oE "\[weather\] settled gale.*" "$(L v_on_b)" | head -1)
[ -n "$A" ] && [ "$A" = "$B" ]
check "both keepers are standing in the same gale" $? "A: ${A:-nothing} | B: ${B:-nothing}"
stop_all
# Someone who arrives late walks into the weather that is already there.
launch v_on_late --slot=keeper_a --world=$W --scene=island3d
wait_log "$(L v_on_late)" "\[weather\] " 30
sleep 2
grep -qE "\[weather\] (gale \(on arrival\)|-> gale)" "$(L v_on_late)"
check "a keeper who joins late joins the weather in progress" $? "$(grep -oE '\[weather\] .*' "$(L v_on_late)" | head -2 | tr '\n' ' ')"
stop_all

echo
echo "=============================================================="
echo "AC4 — indoors you hear it through the roof"
echo "=============================================================="
W=$(world WD)
launch v_in --couch-both --world=$W --scene=island3d --autowalk=isle_into_tower
wait_log "$(L v_in)" "\[weather\] clear \(on arrival\)" 30
set_weather $W rain
wait_log "$(L v_in)" "\[audio\] weather -> rain \(rain=-18dB surf=-23dB room=tower3d\)" 60
check "inside the tower the rain is still there, and further away" $? "$(grep -oE '\[audio\] weather -> rain.*' "$(L v_in)" | tail -1)"
stop_all

echo
echo "=============================================================="
echo "AC5 — drawn for real: no shader fails, the GPU survives a gale"
echo "=============================================================="
W=$(world WE)
launch v_draw --windowed --couch-both --world=$W --scene=island3d --autowalk=isle_pier_pose \
  --shot="$OUT/v_gale.png" --shot-at=32
wait_log "$(L v_draw)" "\[weather\] clear \(on arrival\)" 30
set_tide $W 0.3
set_flag $W lamp_lit
set_weather $W gale
wait_log "$(L v_draw)" "screenshot ok" 60
check "a gale at the pier, lamp lit, ran for half a minute and drew a frame" $? "$(grep -oE 'screenshot ok.*' "$(L v_draw)" | head -1)"
! grep -qE "SHADER ERROR|Shader compilation failed" "$(L v_draw)"
check "every weather shader compiled" $? "$(grep -cE 'SHADER ERROR' "$(L v_draw)") shader errors"
! grep -qE "device was lost|VK_TIMEOUT" "$(L v_draw)"
check "the GPU was not lost" $? "$(grep -cE 'device was lost|VK_TIMEOUT' "$(L v_draw)") device losses"
LIGHTS=$(grep -oE "\[island\] warm lights: [0-9]+ \([^)]*\)" "$(L v_draw)" | tail -1)
N=$(echo "$LIGHTS" | grep -oE "lights: [0-9]+" | grep -oE "[0-9]+")
[ -n "$N" ] && [ "$N" -le 3 ]
check "the weather added no light: still three warm lights at most" $? "${LIGHTS:-no light report}"
grep -qE "\[weather\] grass: [1-9][0-9]* materials take the wind" "$(L v_draw)"
check "the island's grass takes the wind" $? "$(grep -oE '\[weather\] grass:.*' "$(L v_draw)" | tail -1)"
stop_all

echo
echo "=============================================================="
echo "AC8 — polish: rain runs down the cottage window, and only when it rains"
echo "=============================================================="
W=$(world WP)
launch v_pane --couch-both --world=$W --scene=island3d "--autowalk=steps:go:cottage_door;tap;wait:40"
wait_log "$(L v_pane)" "\[cottage3d\] rain on the glass: 0\.00 on 1 panes" 60
check "in fair weather the glass is dry" $? "$(grep -oE '\[cottage3d\] rain on the glass.*' "$(L v_pane)" | tail -1)"
set_weather $W gale
wait_log "$(L v_pane)" "\[cottage3d\] rain on the glass: 1\.00 on 1 panes" 40
check "a gale puts rain on it, eased in" $? "$(grep -oE '\[cottage3d\] rain on the glass.*' "$(L v_pane)" | tail -1)"
PL=$(grep -oE "\[cottage3d\] warm lights: [0-9]+" "$(L v_pane)" | tail -1 | grep -oE "[0-9]+$")
[ -n "$PL" ] && [ "$PL" -le 3 ]
check "the rain on the glass is not a light" $? "cottage warm lights: ${PL:-none reported}"
stop_all

# The tower's window is boarded until the glass milestone; only glass gets rain.
W=$(world WQ)
launch v_tpane --couch-both --world=$W --scene=island3d "--autowalk=steps:go:tower_door;tap;wait:40"
wait_log "$(L v_tpane)" "\[tower3d\] entered" 60
set_weather $W gale
wait_log "$(L v_tpane)" "\[tower3d\] rain on the glass: 1\.00 on 1 panes" 40
check "the tower has a pane for the rain too" $? "$(grep -oE '\[tower3d\] rain on the glass.*' "$(L v_tpane)" | tail -1)"
stop_all

echo
echo "=============================================================="
echo "AC7 — weather with teeth: a gale takes more beach, and bad weather pays"
echo "=============================================================="
NODE_OUT=$(node - "$REPO/nakama/build/index.js" <<'JS'
const src = require("fs").readFileSync(process.argv[2], "utf8");
const grab = (re) => { const m = src.match(re); if (!m) throw new Error("missing " + re); return m[0]; };
eval(grab(/var FLOOD_LINE = [^;]+;/) + grab(/var WEATHER_SURGE = [^;]+;/) + grab(/function floodLine\([\s\S]*?\n}/) + ";globalThis.fl = floodLine;");
console.log(["LOW", "MID", "HIGH"].map((p) => p + ":" + fl(p, "clear") + "/" + fl(p, "gale")).join(" "),
  "others=" + ["mist", "rain"].every((k) => fl("MID", k) === fl("MID", "clear")));
JS
)
echo "$NODE_OUT" | grep -q "LOW:-1000/-1000 MID:11/13 HIGH:22/24 others=true"
check "a gale takes two metres more beach at mid and high water, and only a gale" $? "clear/gale $NODE_OUT"

W=$(world WF)
launch v_surge --couch-both --world=$W --scene=island3d --autowalk=isle_surge_pose
wait_log "$(L v_surge)" "\[weather\] clear \(on arrival\)" 30
wait_log "$(L v_surge)" "step 0 go done" 40
set_tide $W 0.3
wait_log "$(L v_surge)" "flood line 11.0 \(phase=MID weather=clear\)" 20
sleep 4
DRY=$(grep -c "\[caught\]\|caught={keeper_a" "$(L v_surge)" || true)
[ "$DRY" = "0" ]
check "twelve metres up the sand is dry at mid tide on a fair evening" $? "$DRY caught in 4 s standing there"
set_weather $W gale
wait_log "$(L v_surge)" "flood line 13.0 \(phase=MID weather=gale\)" 20
check "the gale moves the line on the client" $? "$(grep -oE 'flood line 13.0.*' "$(L v_surge)" | head -1)"
wait_log "$(L v_surge)" "caught=\{[^}]*keeper_a" 20
check "and the same spot is the sea's now: the keeper standing there is caught" $? "$(grep -oE 'caught=\{[^}]*\}' "$(L v_surge)" | grep keeper_a | head -1)"
stop_all

W=$(world WG)
launch v_pay --couch-both --world=$W --scene=island3d --autowalk=gather_once
wait_log "$(L v_pay)" "\[node\] driftwood_01 visible=false" 40
check "the driftwood is taken" $? "$(grep -oE '\[node\] driftwood_01 visible=false' "$(L v_pay)" | head -1)"
# The node says "visible=true" once when the world opens; count from there.
BACK() { grep -c "\[node\] driftwood_01 visible=true" "$(L v_pay)" || true; }
BEFORE=$(BACK)
set_weather $W rain
sleep 3
[ "$(BACK)" = "$BEFORE" ]
check "rain does not bring driftwood (it fills the pools, nothing else)" $? "still gone under rain"
set_weather $W gale
sleep 2
[ "$(BACK)" = "$BEFORE" ]
check "a gale brings nothing while it is still blowing" $? "still gone in the gale"
set_weather $W clear
for i in $(seq 1 30); do [ "$(BACK)" != "$BEFORE" ] && break; sleep 0.5; done
[ "$(BACK)" != "$BEFORE" ]
check "when the gale has blown out, the sand is full again" $? "$(grep -oE '\[node\] driftwood_01 visible=true' "$(L v_pay)" | head -1)"
server_log | grep -q "weather gale -> clear restocked .*driftwood_01.* in $W"
check "and that was the server's doing" $? "$(server_log | grep -oE "weather gale -> clear restocked [a-z0-9_,]+ in $W" | head -1)"
grep -q '"weather:gale"' "$REPO/godot/content/log/entries.tres" && grep -q 'note(s, "weather:gale")' "$REPO/nakama/match_handler.ts"
check "the keeper's log remembers the gale" $? "weather:gale has a line"
stop_all

echo
echo "=============================================================="
echo "AC6 — the law holds"
echo "=============================================================="
WRITES=$(grep -nE "WorldState\.[a-z_]+(\[[^]]*\])? *=[^=]|Net\.send_command" "$REPO"/godot/game3d/weather_rig.gd "$REPO"/godot/game3d/tide_sky.gd | wc -l | tr -d ' ')
[ "$WRITES" = "0" ]
check "the weather is presentation: it writes nothing shared and sends nothing" $? "$WRITES writes or commands"
LIGHTNODES=$(grep -cE "OmniLight3D\.new|SpotLight3D\.new" "$REPO"/godot/game3d/weather_rig.gd || true)
[ "$LIGHTNODES" = "0" ]
check "lightning is the sky's own light, not a fourth lamp" $? "$LIGHTNODES point lights made by the weather"
grep -q "weather: normaliseWeather(stored.weather)" "$REPO/nakama/match_handler.ts"
check "the weather is part of the saved world" $? "loadWorld reads it back"
ERRS=$(cat "$OUT"/v_*.log | grep -cE "SCRIPT ERROR|Parse Error|Invalid call|Invalid access|ERROR: Condition" || true)
[ "$ERRS" = "0" ]
check "no script or engine errors in any run" $? "$ERRS"

echo
echo "M16 (slices 1-2): $pass passed, $fail failed"
[ "$fail" = "0" ]
