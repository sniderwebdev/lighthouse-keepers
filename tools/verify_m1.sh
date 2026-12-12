#!/usr/bin/env bash
# verify_m1.sh — runs the M1 acceptance criteria against a live local stack.
#
#   docker compose up -d && (cd nakama && npx tsc) && tools/verify_m1.sh
#
# Clients are driven headlessly by --autowalk, which synthesises input through
# the real action map, and record a per-frame CSV via --trace. They run in the
# plain room rather than the beach: movement and camera numbers are measured
# against that geometry, and a tide that flooded a zone mid-run would teleport a
# keeper and look exactly like the mirror stutter this is trying to detect. The assertions are
# made against those traces, so the evidence for each AC is a file you can plot.
set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
OUT="${OUT:-$REPO/.m1-evidence}"

mkdir -p "$OUT"
rm -f "$OUT"/*.log "$OUT"/*.csv

pass=0
fail=0
check() {
  if [ "$2" = "0" ]; then echo "  PASS  $1"; pass=$((pass + 1))
  else echo "  FAIL  $1"; fail=$((fail + 1)); fi
  echo "        $3"
}

launch() {
  local name="$1"; shift
  "$GODOT" --headless --path "$REPO/godot" -- "$@" >"$OUT/$name.log" 2>&1 &
  echo $!
}

kill_all() { pkill -f "Godot --headless --path $REPO/godot" 2>/dev/null; sleep 2; }
trap kill_all EXIT
kill_all

echo "=============================================================="
echo "AC1 — online: each instance moves its own keeper; the other's"
echo "      mirror moves smoothly (no teleporting at 10Hz)"
echo "=============================================================="
# A walks. B does not, and only traces — so B's keeper_a row is purely the
# mirrored, interpolated remote.
launch m1_online_a --slot=keeper_a --world=ONLINE1 --scene=feel3d --autowalk >/dev/null
sleep 3
launch m1_online_b --slot=keeper_b --world=ONLINE1 --scene=feel3d "--trace=$OUT/online_b.csv" >/dev/null
sleep 26
kill_all

# Metres now (ported to the 3D feel room 2026-12-11; the 2D room is retired).
# A keeper at ~2.9 m/s covers ~0.05 m per 60Hz frame. Replaying 10Hz samples
# without interpolation would instead show ~0.29 m hops separated by dead frames,
# so the per-frame step distribution is what separates the two outright.
ONLINE=$(python3 - "$OUT/online_b.csv" <<'PY'
import sys, math
def rows_of(path, *fields):
    import csv
    out = []
    for r in csv.DictReader(open(path)):
        try:
            for f in fields:
                float(r[f])
        except (ValueError, TypeError, KeyError):
            continue   # truncated final row from a killed process
        out.append(r)
    return out
rows=rows_of(sys.argv[1], 'x', 'z', 'cam_size')
rem=[r for r in rows if r['slot']=='keeper_a' and r['is_local']=='0']
loc=[r for r in rows if r['slot']=='keeper_b' and r['is_local']=='1']
if not rem: print("0 0 0 0"); sys.exit()
xs=[float(r['x']) for r in rem]; ys=[float(r['z']) for r in rem]
travel=(max(xs)-min(xs))+(max(ys)-min(ys))
steps=[math.dist((float(a['x']),float(a['z'])),(float(b['x']),float(b['z']))) for a,b in zip(rem,rem[1:])]
jumps=sum(1 for s in steps if s>0.19)
lx=[float(r['x']) for r in loc]; lt=(max(lx)-min(lx)) if lx else 0
print(f"{travel:.1f} {max(steps):.3f} {jumps} {lt:.2f}")
PY
)
set -- $ONLINE
R_TRAVEL=$1; R_MAXSTEP=$2; R_JUMPS=$3; B_TRAVEL=$4

awk "BEGIN{exit !($R_TRAVEL > 6)}"
check "the remote keeper actually moved on the observer" $? "mirrored travel ${R_TRAVEL} m over the run"

[ "$R_JUMPS" = "0" ]
check "no teleporting: every mirrored step under 0.19 m (a 10Hz hop would be 0.29)" $? "largest single-frame step ${R_MAXSTEP} m, ${R_JUMPS} steps over 0.19 m"

awk "BEGIN{exit !($B_TRAVEL < 2)}"
check "each instance moves ONLY its own keeper" $? "observer's own keeper_b travelled ${B_TRAVEL} m while idle"

echo
echo "=============================================================="
echo "AC2 — couch: both pads move their own keeper simultaneously;"
echo "      camera keeps both on screen across the test room"
echo "=============================================================="
# On the island, by markers: the feel room is too small to pull two keepers far
# enough apart for the camera to have to back off.
launch m1_couch --couch-both --world=CCH${RANDOM:0:4} --scene=island3d "--autowalk=steps:go_both:isle_pier_head,isle_yard;go_both:isle_west,isle_tower;wait:3;go_both:isle_pier_head,isle_yard;wait:2" "--trace=$OUT/couch.csv" >/dev/null
for _ in $(seq 1 90); do
  grep -q "\[autowalk\] route .* complete" "$OUT/m1_couch.log" 2>/dev/null && break
  sleep 1
done
kill_all

COUCH=$(python3 - "$OUT/couch.csv" <<'PY'
import sys, math
def rows_of(path, *fields):
    import csv
    out = []
    for r in csv.DictReader(open(path)):
        try:
            for f in fields:
                float(r[f])
        except (ValueError, TypeError, KeyError):
            continue   # truncated final row from a killed process
        out.append(r)
    return out
rows=rows_of(sys.argv[1], 'x', 'z', 'cam_size')
ka=[r for r in rows if r['slot']=='keeper_a']
kb=[r for r in rows if r['slot']=='keeper_b']
n=min(len(ka),len(kb))
ka,kb=ka[:n],kb[:n]
def travel(rs):
    xs=[float(r['x']) for r in rs]; ys=[float(r['z']) for r in rs]
    return (max(xs)-min(xs))+(max(ys)-min(ys))
off=sum(1 for r in rows if r['on_screen']=='0')
zs=[float(r['cam_size']) for r in ka]
cam=0
seps=[math.dist((float(a['x']),float(a['z'])),(float(b['x']),float(b['z']))) for a,b in zip(ka,kb)]
# how far apart did they get while BOTH stayed framed
framed=[d for d,a,b in zip(seps,ka,kb) if a['on_screen']=='1' and b['on_screen']=='1']
print(f"{travel(ka):.1f} {travel(kb):.1f} {off} {min(zs):.3f} {max(zs):.3f} {cam:.0f} {max(framed):.1f} {max(seps):.1f}")
PY
)
set -- $COUCH
A_TRAVEL=$1; B_TRAVEL2=$2; OFFSCREEN=$3; ZMIN=$4; ZMAX=$5; CAM_TRAVEL=$6; MAX_FRAMED=$7; MAX_SEP=$8

awk "BEGIN{exit !($A_TRAVEL > 9 && $B_TRAVEL2 > 9)}"
check "both pads drive their own keeper simultaneously" $? "keeper_a travelled ${A_TRAVEL} m, keeper_b ${B_TRAVEL2} m"

[ "$OFFSCREEN" = "0" ]
check "camera keeps both on screen for the whole route" $? "${OFFSCREEN} off-screen samples"

# The 2D camera zoomed 1.0x-1.5x; the 3D one widens its view from 14 m. What
# this guarded: closest framing when together, and backing off as they part.
awk "BEGIN{exit !($ZMIN <= 14.01 && $ZMAX >= 15.5)}"
check "the camera frames close together and backs off as they separate" $? "view height spanned ${ZMIN} m - ${ZMAX} m; widest framed separation ${MAX_FRAMED} m (route peaked at ${MAX_SEP} m)"

echo
echo "=============================================================="
echo "AC3 — gamepad-only: no mouse handler in the player path"
echo "=============================================================="
PLAYER_PATH="$REPO/godot/game3d/keeper3d.gd $REPO/godot/game3d/keeper_camera3d.gd $REPO/godot/game3d/world3d.gd $REPO/godot/scenes/boot.gd"
HITS=$(grep -nE "InputEventMouse|InputEventScreenTouch|get_global_mouse_position|get_local_mouse_position|MOUSE_BUTTON" $PLAYER_PATH || true)
[ -z "$HITS" ]
check "no mouse/touch API anywhere in the player path" $? "${HITS:-none found in keeper3d.gd, keeper_camera3d.gd, world3d.gd, boot.gd}"

RAWKEYS=$(grep -nE "Input\.is_key_pressed|Input\.is_joy_button_pressed|Input\.get_joy_axis" $PLAYER_PATH || true)
[ -z "$RAWKEYS" ]
check "input goes through named actions, never raw keys or buttons" $? "${RAWKEYS:-no raw key/button reads}"

echo
echo "=============================================================="
echo "AC4 (standing) — tsc clean; GDScript compiles clean"
echo "=============================================================="
(cd "$REPO/nakama" && npx tsc) >"$OUT/tsc.log" 2>&1
check "tsc compiles clean" $? "$(wc -l <"$OUT/tsc.log" | tr -d ' ') lines of output"

"$GODOT" --headless --path "$REPO/godot" --editor --quit-after 60 >"$OUT/gdcheck.log" 2>&1
GD=$?
grep -qiE "SCRIPT ERROR|Parse Error|Compile Error" "$OUT/gdcheck.log"; GREPHIT=$?
[ "$GD" = "0" ] && [ "$GREPHIT" != "0" ]
check "GDScript compiles clean (headless editor pass)" $? "exit=$GD, no script/parse/compile errors"

echo
echo "=============================================================="
echo "M1 result: $pass passed, $fail failed   (evidence in $OUT/)"
echo "=============================================================="
[ "$fail" = "0" ]
