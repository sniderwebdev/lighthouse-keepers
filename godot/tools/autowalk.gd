extends Node
## Debug only — never part of play. Added by boot.gd solely for `--autowalk`.
##
## Synthesises pad input through the REAL input actions rather than poking the
## keeper directly, so what the milestone verifiers exercise is the same path a
## thumbstick takes: action names, device prefixes, accel/decel and all.
##
## Routes are lists of STEPS. A step is either a place to walk to, named by its
## TestMarker, or a button to work. Movement is never timed (CLAUDE.md Testing
## law): a timed leg encodes the distance between two props, so moving either
## one breaks a test that has nothing to do with what changed — sometimes by
## arriving somewhere else that also happens to work, which passes and teaches
## you nothing.

const DIRS: PackedStringArray = ["move_right", "move_down", "move_left", "move_up"]

## How close counts as arrived. Markers sit ~20px from what they are for, so this
## has to be tight enough that ARRIVE_RADIUS + that offset stays inside
## Interactable.reach (34) — otherwise a keeper can "arrive" out of reach and the
## step after it fails for no visible reason.
const ARRIVE_RADIUS := 8.0
## Steps give up rather than hang forever. A marker you cannot reach is a real
## failure and should surface as one.
const WALK_TIMEOUT := 16.0
## A panel that never closes is a real failure; give up and let the verifier's
## own assertion be the one that reports it.
const READ_TIMEOUT := 12.0
## Long enough for is_action_just_pressed, short enough not to read as a hold.
const TAP_TIME := 0.25
## Stations want a hold rather than a tap.
const HOLD_TIME := 0.8

# Step kinds.
const GO := "go"            # [GO, marker_id]                 walk keeper A there
const GO_BOTH := "go_both"  # [GO_BOTH, a_marker, b_marker]   walk both (couch)
const TAP := "tap"          # [TAP]                           press interact once
const TAP_BOTH := "tap_both"
const AIM := "aim"          # [AIM, "up", seconds?]           hold interact AND a direction
const DPAD := "dpad"        # [DPAD, "right"]                 the same via a real d-pad button
const MASH := "mash"        # [MASH, seconds?]                press/release every frame
const UI := "ui"            # [UI, "ui_down"]                 send a UI action as an event
const TAP_B := "tap_b"      # [TAP_B]                         press the SECOND pad's interact once
const WAIT_LIFTED := "wait_lifted"   # [WAIT_LIFTED, object_id, want]  until the world says it is (not) carried by two
const STORM_RUN := "storm_run"  # [STORM_RUN, a_pump, b_store, b_pump]  A pumps, B carries oil, until the storm is over
const WAIT := "wait"        # [WAIT, seconds]                 the only timed step there is
const HOLD_DIR := "hold_dir"  # [HOLD_DIR, a_dir, b_dir, seconds]
## [READ] — tap until the open panel closes itself.
##
## Letters and dialogue are as long as the author wrote them. A fixed number of
## taps, or a timed wait, would encode the length of the prose into the test:
## write one more paragraph and an unrelated assertion starts failing. Same
## reasoning as the no-timed-legs law, applied to text.
const READ := "read"

const ROUTES: Dictionary = {
	# The camera tour. Distances here ARE the subject — this route measures
	# framing, not interaction — so it is the one place held directions are the
	# honest expression.
	"tour": [
		[HOLD_DIR, "move_right", "move_right", 6.0],
		[HOLD_DIR, "move_down", "move_down", 4.0],
		[HOLD_DIR, "move_left", "move_left", 6.0],
		[HOLD_DIR, "move_up", "move_up", 4.0],
		[HOLD_DIR, "move_right", "move_left", 3.6],
		# Stand apart for a beat: the camera eases rather than snapping, so a
		# separation held for an instant never reaches its widest framing.
		[WAIT, 1.4],
		[HOLD_DIR, "move_left", "move_right", 3.6],
	],
	"to_sandbar": [[GO, "isle_pier_head"], [GO, "isle_west"], [WAIT, 8.0]],
	"gather_once": [[GO, "driftwood_01"], [TAP], [WAIT, 3.0]],
	# The arrival (M9): the crates are the first thing in reach, so this route is
	# the shortest one in the game on purpose.
	"gather_crate": [[GO, "arrival_crate_01"], [TAP], [WAIT, 3.0]],
	"gather_spam": [[GO, "driftwood_01"], [MASH, 2.5], [WAIT, 3.0]],
	"craft_at_bench": [[GO, "workbench"], [AIM, "right", 6.0, 1.5], [WAIT, 3.0]],
	"craft_unaffordable": [[GO, "workbench"], [AIM, "up", 6.0, 1.5], [WAIT, 3.0]],
	"craft_dpad": [[GO, "workbench"], [DPAD, "right"], [WAIT, 3.0]],
	"wheel_pose": [[GO, "workbench"], [AIM, "right", 12.0]],
	"wheel_pose_short": [[GO, "workbench"], [AIM, "up", 12.0]],
	"wheel_stove": [[GO, "stove"], [AIM, "up", 10.0]],
	# The one recipe nobody has to be taught. kelp_01 yields exactly the 2 kelp
	# kelp_tea costs, so this proves the ungated path end to end from a world
	# that has never met the crab: pick the kelp up, walk to the stove, aim right
	# (slot 1 of the stove wheel — chowder is slot 0), let go.
	"craft_kelp_tea": [
		[GO, "kelp_01"], [TAP], [WAIT, 1.5],
		# Settle before reaching: the walk to the stove is the longest in any
		# route, and a keeper still deciding it has arrived is not yet facing the
		# thing it arrived at.
		# kelp_tea is slot 1, which is to the RIGHT — and the stove is above the
		# keeper, so pushing right is pushing away from it. Hold still until the
		# wheel is up, then aim.
		[GO, "stove"], [AIM, "right", 6.0, 1.5], [WAIT, 3.0],
	],
	"read_bottle": [[GO, "bottle_01"], [TAP], [WAIT, 0.8], [READ], [WAIT, 4.0]],
	"read_bottle_pose": [[GO, "bottle_01"], [TAP], [WAIT, 12.0]],
	"talk_crab": [[GO, "hermit_crab"], [TAP], [WAIT, 1.2], [READ], [WAIT, 3.0]],
	# Fetch what he asks for, then hand it over. Each TALK advances one stage, so
	# the ask and the delivery are two conversations, not one.
	"crab_stone": [
		[GO, "smooth_stone_01"], [TAP], [WAIT, 1.5],
		[GO, "hermit_crab"],
		[TAP], [WAIT, 1.2], [READ], [WAIT, 1.5],
		[TAP], [WAIT, 1.2], [READ], [WAIT, 2.5],
	],
	"crab_fish": [
		[GO, "fish_stub_01"], [TAP], [WAIT, 1.5],
		[GO, "hermit_crab"],
		[TAP], [WAIT, 1.2], [READ], [WAIT, 1.5],
		[TAP], [WAIT, 1.2], [READ], [WAIT, 2.5],
	],
	"seal_step": [[GO, "milestone_board"], [TAP], [WAIT, 0.7], [TAP], [WAIT, 3.0]],
	"seal_locked": [
		[GO, "milestone_board"], [TAP], [WAIT, 0.7],
		[UI, "ui_down"], [UI, "ui_down"], [WAIT, 0.4], [TAP], [WAIT, 3.0],
	],
	"turn_in": [[GO, "bed"], [TAP], [WAIT, 5.0]],
	"turn_in_b": [[GO, "bed"], [TAP], [WAIT, 5.0]],
	"to_tower": [[GO, "tower_door"], [TAP], [WAIT, 6.0]],
	"to_hearth": [[GO, "hearth"], [WAIT, 12.0]],
	"crank_a": [[GO, "crank"], [TAP], [WAIT, 12.0]],
	"crank_b": [[GO, "crank"], [TAP], [WAIT, 12.0]],
	"crank_alone": [[GO, "crank"], [TAP], [WAIT, 14.0]],
	"crank_couch": [[GO_BOTH, "crank", "crank_b"], [TAP_BOTH], [WAIT, 12.0]],
	# The feel room, 2D or 3D — the marker ids are the same in both.
	"feel_far": [[GO, "feel_far"], [WAIT, 30.0]],
	"feel_crank_couch": [[GO_BOTH, "feel_crank", "feel_crank_b"], [TAP_BOTH], [WAIT, 6.0]],
	# The 3D island.
	"isle_pier": [[GO, "isle_pier_head"], [GO, "isle_pier_end"], [WAIT, 60.0]],
	"isle_beach": [[GO, "isle_pier_head"], [GO, "isle_beach"], [WAIT, 60.0]],
	"isle_tower": [[GO, "isle_tower"], [WAIT, 60.0]],
	"isle_tour": [[GO, "isle_tower"], [GO, "isle_home"], [GO, "isle_pier_head"], [GO, "isle_pier_end"], [WAIT, 2.0]],
	# The two-person carry (M14).
	"feel_carry": [[GO_BOTH, "feel_carry_a", "feel_carry_b"], [TAP_BOTH], [WAIT_LIFTED, "feel_crate", true],
		[GO_BOTH, "feel_set_a", "feel_set_b"], [TAP], [WAIT_LIFTED, "feel_crate", false], [WAIT, 2.0]],
	"feel_carry_alone": [[GO, "feel_carry_a"], [TAP], [WAIT, 1.5], [GO, "feel_far"], [WAIT, 2.0]],
	"feel_carry_apart": [[GO_BOTH, "feel_carry_a", "feel_carry_b"], [TAP_BOTH], [WAIT_LIFTED, "feel_crate", true],
		[GO_BOTH, "feel_mid_a", "feel_mid_b"], [GO, "feel_far"], [WAIT, 2.0]],
	# Online: each instance drives its own keeper to its own end.
	"feel_carry_end_a": [[GO, "feel_carry_a"], [TAP], [WAIT_LIFTED, "feel_crate", true], [GO, "feel_set_a"],
		[WAIT, 1.5], [TAP], [WAIT_LIFTED, "feel_crate", false], [WAIT, 2.0]],
	"feel_carry_end_b": [[GO, "feel_carry_b"], [TAP], [WAIT_LIFTED, "feel_crate", true], [GO, "feel_set_b"],
		[WAIT, 6.0]],
	# Act 1 on the island (M15 slice 2). Marker ids are the 2D ones wherever the
	# thing is the same thing, so `gather_once`, `talk_crab`, `read_bottle`,
	# `crab_stone` and `crab_fish` run on the island as written.
	"isle_into_tower": [[GO, "tower_door"], [TAP], [WAIT, 1.0], [GO, "tower_mid"], [WAIT, 60.0]],
	"isle_tower_and_back": [[GO, "tower_door"], [TAP], [WAIT, 1.0], [GO, "tower_mid"], [GO, "tower_exit"], [TAP], [WAIT, 4.0]],
	"isle_into_cottage": [[GO, "isle_yard"], [GO, "cottage_door"], [TAP], [WAIT, 60.0]],
	"isle_cottage_and_back": [[GO, "isle_yard"], [GO, "cottage_door"], [TAP], [WAIT, 1.0], [GO, "cottage_exit"], [TAP], [WAIT, 4.0]],
	"isle_kelp_tea": [[GO, "kelp_01"], [TAP], [WAIT, 1.5], [GO, "isle_yard"], [GO, "cottage_door"], [TAP], [WAIT, 1.0],
		[GO, "stove"], [AIM, "right", 6.0, 1.5], [WAIT, 3.0]],
	"isle_wheel_pose": [[GO, "isle_yard"], [GO, "cottage_door"], [TAP], [WAIT, 1.0], [GO, "workbench"], [AIM, "up", 60.0, 1.5]],
	"isle_seal": [[GO, "tower_door"], [TAP], [WAIT, 1.0], [GO, "milestone_board"], [TAP], [WAIT, 0.7], [TAP], [WAIT, 4.0]],
	"isle_board_pose": [[GO, "tower_door"], [TAP], [WAIT, 1.0], [GO, "milestone_board"], [TAP], [WAIT, 60.0]],
	"isle_crank": [[GO, "tower_door"], [TAP], [WAIT, 1.0], [GO_BOTH, "crank", "crank_b"], [TAP_BOTH], [WAIT, 12.0]],
	"isle_turn_in": [[GO, "tower_door"], [TAP], [WAIT, 1.0], [GO, "bed"], [TAP], [WAIT, 5.0]],
	"isle_tower_stay_then_back": [[GO, "tower_door"], [TAP], [WAIT, 1.0], [GO, "tower_mid"], [WAIT, 5.0], [GO, "tower_exit"], [TAP], [WAIT, 5.0]],
	"isle_bottle_pose": [[GO, "bottle_01"], [TAP], [WAIT, 60.0]],
	"isle_crab_pose": [[GO, "hermit_crab"], [TAP], [WAIT, 60.0]],
	"isle_gather_pose": [[GO, "driftwood_02"], [WAIT, 60.0]],
	"isle_glimmer": [[GO, "bottle_03"], [WAIT, 60.0]],
	# Weather (M16): out along the pier, where the sea is all round you.
	"isle_pier_pose": [[GO, "pier_start"], [GO, "pier_end"], [WAIT, 120.0]],
	"isle_pier_mid_pose": [[GO, "pier_start"], [GO, "pier_mid"], [WAIT, 120.0]],
	# Sand the tide leaves dry at MID and a gale does not (12 m inland).
	"isle_surge_pose": [[GO, "surge_band"], [WAIT, 120.0]],
	# The storm night, played properly: A on the pump, B on the oil.
	"isle_storm": [[GO_BOTH, "storm_pump_a", "storm_pump_b"], [STORM_RUN, "storm_pump_a", "oil_store", "storm_pump_b"], [WAIT, 6.0]],
	# ...and not played at all: both stand in the yard and watch it go out.
	"isle_storm_pump": [[GO, "storm_pump_a"], [MASH, 40.0], [WAIT, 60.0]],
	"isle_storm_idle": [[GO_BOTH, "storm_pump_a", "storm_pump_b"], [WAIT, 120.0]],
	"isle_bell_rope": [[GO, "bell_rope_01"], [TAP], [WAIT, 4.0]],
	"isle_yard_pose": [[GO, "isle_yard"], [WAIT, 120.0]],
	# Elio's sea chest (M15): up from the west bar to the cottage door.
	"isle_chest": [[GO_BOTH, "isle_chest_a", "isle_chest_b"], [TAP_BOTH], [WAIT_LIFTED, "sea_chest", true],
		[GO_BOTH, "isle_door_a", "isle_door_b"], [TAP], [WAIT_LIFTED, "sea_chest", false], [WAIT, 3.0]],
	"isle_chest_fumble": [[GO_BOTH, "isle_chest_a", "isle_chest_b"], [TAP_BOTH], [WAIT_LIFTED, "sea_chest", true],
		[GO_BOTH, "isle_bar_a", "isle_bar_b"], [TAP], [WAIT_LIFTED, "sea_chest", false], [WAIT, 60.0]],
	"isle_chest_end_a": [[GO, "isle_chest_a"], [TAP], [WAIT_LIFTED, "sea_chest", true], [GO, "isle_door_a"],
		[WAIT, 1.5], [TAP], [WAIT_LIFTED, "sea_chest", false], [WAIT, 3.0]],
	"isle_chest_end_b": [[GO, "isle_chest_b"], [TAP], [WAIT_LIFTED, "sea_chest", true], [GO, "isle_door_b"],
		[WAIT, 8.0]],
	"isle_chest_hold": [[GO_BOTH, "isle_chest_a", "isle_chest_b"], [TAP_BOTH], [WAIT_LIFTED, "sea_chest", true],
		[WAIT, 60.0]],
	"feel_walkabout": [[GO, "feel_far"], [GO, "feel_home"], [WAIT, 2.0]],
}

@export var route: String = "tour"

var _steps: Array = []
var _index := 0
var _elapsed := 0.0
var _step_time := 0.0
var _finished := false
## Whether a panel (reader, dialogue, board) currently owns the screen. READ
## steps page until this goes false.
var _modal_open := false
var _storm_seen := false

func _ready() -> void:
	_steps = _parse(route.trim_prefix("steps:")) if route.begins_with("steps:") else ROUTES.get(route, ROUTES["tour"])
	EventBus.ui_modal_changed.connect(func(open: bool) -> void: _modal_open = open)

## A route written on the command line, so a long playthrough can be scripted
## from a verifier without a named route for every leg:
##   --autowalk=steps:go:kelp_01;tap;wait:1.5;go_both:crank,crank_b;tap_both
## Arguments are split on ":" (and "," for the two markers of go_both); numbers
## become numbers, true/false become booleans.
func _parse(text: String) -> Array:
	var out: Array = []
	for chunk in text.split(";", false):
		var step: Array = []
		for part in chunk.strip_edges().replace(",", ":").split(":", false):
			if part.is_valid_float():
				step.append(part.to_float())
			elif part == "true" or part == "false":
				step.append(part == "true")
			else:
				step.append(part)
		if not step.is_empty():
			out.append(step)
	return out

func _process(delta: float) -> void:
	if _finished:
		return
	if _index >= _steps.size():
		_release_all("")
		_release_all("p2_")
		_finished = true
		print("[autowalk] route '%s' complete after %.1fs" % [route, _elapsed])
		return

	_elapsed += delta
	_step_time += delta
	if _run_step(_steps[_index], delta):
		print("[autowalk] step %d %s done in %.1fs" % [
			_index, String(_steps[_index][0]), _step_time,
		])
		_release_all("")
		_release_all("p2_")
		_index += 1
		_step_time = 0.0

## Returns true when the step is finished.
func _run_step(step: Array, delta: float) -> bool:
	match String(step[0]):
		GO:
			return _walk_to("", String(step[1]))
		GO_BOTH:
			# Both, and neither is done until both are: the gate needs two
			# keepers standing at it, not one waiting while the other walks.
			var a := _walk_to("", String(step[1]))
			var b := _walk_to("p2_", String(step[2]))
			return a and b
		TAP:
			_press("", true)
			return _step_time >= TAP_TIME
		TAP_BOTH:
			_press("", true)
			_press("p2_", true)
			return _step_time >= TAP_TIME
		TAP_B:
			_press("p2_", true)
			return _step_time >= TAP_TIME
		WAIT_LIFTED:
			# A condition, not a guess: two instances start walking on the same
			# diff, however long each took to get to the crate.
			var held: Array = WorldState.carry.get(String(step[1]), {}).get("held", [])
			return (held.size() == 2) == bool(step[2])
		AIM:
			# Hold interact AND push a direction: the wheel gesture is one hand
			# doing two things, so a step has to be able to say that.
			#
			# The optional fourth value is how long to hold STILL before pushing.
			# Pushing from the first frame is a race against the station: until
			# the wheel is open the keeper is still a keeper, and a direction
			# walks them out of reach before the hold completes. Once it is open
			# the UI is modal, movement is blocked, and the stick only aims.
			# Needed wherever the slot you want is not on the side the station is.
			_press("", true)
			var settle: float = float(step[3]) if step.size() > 3 else 0.0
			if _step_time >= settle:
				_hold_dir("", "move_" + String(step[1]))
			return _step_time >= (float(step[2]) if step.size() > 2 else HOLD_TIME + 1.2)
		DPAD:
			# Hold still until the wheel is up, as AIM does: until then the
			# d-pad is a direction to walk in, and it walks away from the bench.
			_press("", true)
			if _step_time >= 1.5:
				_send_dpad("move_" + String(step[1]))
			return _step_time >= HOLD_TIME + 2.7
		MASH:
			_press("", not Input.is_action_pressed("interact"))
			return _step_time >= (float(step[1]) if step.size() > 1 else 2.5)
		UI:
			if _step_time <= delta:
				_send_action(String(step[1]), true)
				_send_action(String(step[1]), false)
			return _step_time >= 0.25
		READ:
			if not _modal_open or _step_time >= READ_TIMEOUT:
				_press("", false)
				return true
			# Tap on a cadence: press, release, press. A held button is not a
			# page turn.
			_press("", fmod(_step_time, TAP_TIME * 2.0) < TAP_TIME)
			return false
		STORM_RUN:
			# Ends on a condition (the world says the storm is over), never a
			# clock. A stays and strokes; B goes wherever a keeper with, or
			# without, a can should be going.
			var storm_on := bool(WorldState.storm.get("active", false))
			if storm_on:
				_storm_seen = true
			elif _storm_seen:
				return true
			if _walk_to("", String(step[1]), true):
				_release_dirs("")
				_press("", fmod(_step_time, 1.2) < TAP_TIME)
			var has_can := bool(WorldState.storm.get("cans", {}).get(Command.SLOT_B, false))
			if _walk_to("p2_", String(step[3] if has_can else step[2]), true):
				_release_dirs("p2_")
				_press("p2_", fmod(_step_time, 0.5) < TAP_TIME)
			else:
				_press("p2_", false)
			return false
		WAIT:
			return _step_time >= float(step[1])
		HOLD_DIR:
			_hold_dir("", String(step[1]))
			_hold_dir("p2_", String(step[2]))
			return _step_time >= float(step[3])
	push_warning("autowalk: unknown step %s" % step[0])
	return true

# --- walking to a place ---

## Steers the keeper toward a named marker and reports arrival. Facing is part of
## arriving: the interactor picks by facing as well as distance, so a keeper who
## walked past something has not arrived at it.
func _walk_to(prefix: String, marker_id: String, patient: bool = false) -> bool:
	var keeper := _keeper_for(prefix)
	var marker := _marker(marker_id)
	if keeper != null and marker == null and _world() is PlayableWorld3D:
		# The 3D world keeps its stations behind doors. A route written as "go
		# to the workbench" means it wherever the keeper is standing: find the
		# door between here and there and go through it.
		var door := _door_toward(marker_id)
		if door != "":
			_through_door(prefix, keeper, door)
			_step_time = 0.0   # the walk's own clock starts on the far side
			return false
	if _door_clock.has(prefix):
		# Through. Let go of the button the door was opened with, or the keeper
		# arrives at the station already holding it.
		_door_clock.erase(prefix)
		_press(prefix, false)
		return false
	if keeper == null or marker == null:
		if _step_time > 1.5:
			push_warning("autowalk: no local keeper, or no marker '%s'" % marker_id)
			return true
		return false
	if _step_time >= WALK_TIMEOUT and not patient:
		push_warning("autowalk: could not reach '%s' within %ds" % [marker_id, WALK_TIMEOUT])
		return true

	# Steered on the ground plane, in whatever units this world uses: pixels in a
	# 2D room, metres in a 3D one. Both kinds of keeper and marker answer
	# plane_position(), and the marker says how close counts as there.
	var to: Vector2 = marker.plane_position() - keeper.plane_position()
	if to.length() > float(marker.arrive_radius()):
		_steer(prefix, to)
		return false
	# Arrived. Turn to whatever the marker says to face, so the thing we came for
	# is actually selectable.
	if marker.face == Vector2.ZERO or keeper.facing == _dir_index(marker.face):
		return true
	_hold_dir(prefix, _dir_action(marker.face))
	return false

## Moves on whichever axis is furthest out, one at a time: the keeper walks like
## somebody told "over there" rather than on a diagonal that grazes props.
func _steer(prefix: String, to: Vector2) -> void:
	if absf(to.x) > absf(to.y):
		_hold_dir(prefix, "move_right" if to.x > 0.0 else "move_left")
	else:
		_hold_dir(prefix, "move_down" if to.y > 0.0 else "move_up")

func _dir_action(face: Vector2) -> String:
	if absf(face.x) > absf(face.y):
		return "move_right" if face.x > 0.0 else "move_left"
	return "move_down" if face.y > 0.0 else "move_up"

func _dir_index(face: Vector2) -> int:
	return int(round(atan2(-face.y, face.x) / (TAU / 8.0))) & 7

func _keeper_for(prefix: String) -> Node:
	var world := _world()
	if world == null:
		return null
	# On the couch the second pad drives keeper_b. Online there is one local
	# keeper and it answers the first column whichever slot it claimed.
	var slot := Command.SLOT_A
	if prefix == "p2_":
		slot = Command.SLOT_B
	elif not Net.is_couch() and not Net.claimed_slots.is_empty():
		slot = Net.claimed_slots[0]
	var keeper: Node = world.keeper_for(slot)
	return keeper if keeper != null and keeper.is_local else null

## Either kind of world. Untyped because a 2D room and a 3D room share a
## contract (keeper_for) but not a base class.
func _world() -> Node:
	var host := get_tree().root.find_child("WorldHost", true, false)
	if host == null:
		return null
	for child in host.get_children():
		if child is PlayableWorld or child is PlayableWorld3D:
			return child
	return null

## Which room a marker that is not on the island lives in.
const INDOORS := {
	"milestone_board": "tower3d", "bed": "tower3d", "crank": "tower3d", "crank_b": "tower3d",
	"hearth": "tower3d", "tower_mid": "tower3d", "tower_exit": "tower3d",
	"stove": "cottage3d", "workbench": "cottage3d", "cottage_exit": "cottage3d",
}
const DOOR_IN := {"tower3d": "tower_door", "cottage3d": "cottage_door"}
const DOOR_OUT := {"tower3d": "tower_exit", "cottage3d": "cottage_exit"}
var _door_clock := {}

## The marker of the door to use next, or "" when the marker should be here.
func _door_toward(marker_id: String) -> String:
	var want := String(INDOORS.get(marker_id, "island3d"))
	var here := "island3d"
	for room: String in DOOR_OUT:
		if _marker(String(DOOR_OUT[room])) != null:
			here = room
	if here == want:
		return ""
	return String(DOOR_OUT[here]) if here != "island3d" else String(DOOR_IN[want])

## Walk to a door and press interact at it: a short press, then a pause for
## the room to change before pressing again.
func _through_door(prefix: String, keeper: Node, door_id: String) -> void:
	var door := _marker(door_id)
	if door == null:
		return
	var to: Vector2 = door.plane_position() - keeper.plane_position()
	if to.length() > float(door.arrive_radius()):
		_door_clock[prefix] = 0.0
		_press(prefix, false)
		_steer(prefix, to)
		return
	if door.face != Vector2.ZERO and keeper.facing != _dir_index(door.face):
		_hold_dir(prefix, _dir_action(door.face))
		return
	_release_dirs(prefix)
	var t: float = float(_door_clock.get(prefix, 0.0)) + get_process_delta_time()
	_door_clock[prefix] = t if t < 2.0 else 0.0
	_press(prefix, t < TAP_TIME)

func _marker(marker_id: String) -> Node:
	var world := _world()
	if world == null:
		return null
	for node in world.find_children("*", "", true, false):
		if (node is TestMarker or node is TestMarker3D) and node.marker_id == marker_id:
			return node
	return null

# --- input ---

func _hold_dir(prefix: String, action: String) -> void:
	for dir in DIRS:
		var full := prefix + dir
		if dir == action:
			if not Input.is_action_pressed(full):
				Input.action_press(full)
		elif Input.is_action_pressed(full):
			Input.action_release(full)

## Sent as an EVENT rather than by poking action state. Both reach code that
## polls Input, but only an event reaches code that listens for one — and menus
## listen. Poking the state alone opens a panel and then cannot press anything on
## it.
func _press(prefix: String, down: bool) -> void:
	var action := prefix + "interact"
	if Input.is_action_pressed(action) != down:
		_send_action(action, down)

func _send_action(action: String, pressed: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = pressed
	Input.parse_input_event(ev)

## The physical d-pad button rather than the action, so what is exercised is the
## binding in the input map and not just our own bookkeeping.
func _send_dpad(dir: String) -> void:
	const BUTTONS := {
		"move_up": JOY_BUTTON_DPAD_UP, "move_down": JOY_BUTTON_DPAD_DOWN,
		"move_left": JOY_BUTTON_DPAD_LEFT, "move_right": JOY_BUTTON_DPAD_RIGHT,
	}
	var ev := InputEventJoypadButton.new()
	ev.device = 0
	ev.button_index = BUTTONS[dir]
	ev.pressed = true
	Input.parse_input_event(ev)

func _release_dirs(prefix: String) -> void:
	for dir in DIRS:
		if Input.is_action_pressed(prefix + dir):
			Input.action_release(prefix + dir)

func _release_all(prefix: String) -> void:
	for dir in DIRS:
		Input.action_release(prefix + dir)
	if Input.is_action_pressed(prefix + "interact"):
		_send_action(prefix + "interact", false)
