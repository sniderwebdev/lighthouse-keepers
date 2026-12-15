extends Node
## Session bootstrap + debug readout.
##
## Owns the connection, then hosts the world under itself once the join lands.
##
## Shows connection status, the keeper slot(s) this connection claimed, and the
## authoritative tide. Everything here is read-only observation of WorldState;
## the only thing this scene sends is the initial join.
##
## Launch flags (either directly or after a `--` separator):
##   --couch              couch play: claim keeper A, keeper B drops in on input
##   --couch-both         claim BOTH slots immediately (harness; no waiting)
##   --dropin-selftest    with --couch: prove keeper B is absent, then joins
##   --slot=keeper_b      claim a specific slot (default keeper_a)
##   --world=TEST01       world code to join (default TEST01)
##   --host=127.0.0.1 --port=7350
##   --debug-hud          show the developer readout (off by default)
##   --net-verbose        dump the Nakama wire trace (noisy)
##   --scene=beach|room   which space to enter (default beach)
##   --autowalk[=route]   synthesise pad input along a named debug route
##   --debug-gather=a,b   gather these node ids straight away (debug seeding)
##   --ui-selftest        drive the basket with synthesised pad input and report
##   --tuning-selftest    open the tuning overlay and turn every value
##   --debug-advance=a,b  send ADVANCE_STEP directly, bypassing the board
##   --debug-craft=a,b    send CRAFT directly, at each recipe's own station
##   --debug-harvest      gather every node, and every node the tide brings back
##   --shot=/abs/path.png grab the 640x360 viewport, then quit
##   --shot-at=SECONDS    when to grab it (default 6)
##
## Every line is also printed to stdout, and the state is echoed on a heartbeat,
## so a headless run is verifiable without a window.

const DEFAULT_WORLD := "TEST01"
const HEARTBEAT_SECONDS := 2.0
## The beach is where the game is; the plain room is kept because M1's movement
## and camera evidence is measured against its geometry.
const SCENES := {
	# The old names, kept as aliases: the M0-M10 verifiers ask for them.
	"beach": "res://scenes/island_3d.tscn",
	"tower": "res://scenes/tower_3d.tscn",
	# Story-free, for tuning how it feels without spending Session 1 on it.
	"feel": "res://scenes/feel_test_3d.tscn",
	# The 3D world (DESIGN v3). Ported room by room; this is the first.
	"feel3d": "res://scenes/feel_test_3d.tscn",
	"island3d": "res://scenes/island_3d.tscn",
	"tower3d": "res://scenes/tower_3d.tscn",
	"cottage3d": "res://scenes/cottage_3d.tscn",
	# The test sea: story-free, where the boat is tuned (PLAN M17).
	"sea3d": "res://scenes/sea_test_3d.tscn",
	"shoal3d": "res://scenes/shoal_3d.tscn",
}
## Where somebody who starts from the title screen begins: the 3D island.
## Sessions started by flags keep DEFAULT_SCENE, which the M0-M10 verifiers are
## written against, until those are ported and the 2D rooms retired.
const TITLE_SCENE := "island3d"
const DEFAULT_SCENE := "island3d"

@onready var _status_label: Label = %StatusLabel
@onready var _slots_label: Label = %SlotsLabel
@onready var _world_label: Label = %WorldLabel
@onready var _tide_label: Label = %TideLabel
@onready var _presence_label: Label = %PresenceLabel
@onready var _hint_label: Label = %HintLabel

var _world_code := DEFAULT_WORLD
var _slots := Net.SLOTS_A
## Couch: allow the unclaimed keeper to be picked up mid-session.
var _dropin := false
var _connecting := false
var _heartbeat := 0.0
var _shot_path := ""
var _shot_at := 6.0
var _autowalk := false
var _autowalk_route := "tour"
var _debug_gather: PackedStringArray = []
var _ui_selftest := false
var _dropin_selftest := false
var _tuning_selftest := false
var _audio_selftest := false
var _debug_advance: PackedStringArray = []
var _debug_harvest := false
var _debug_craft: PackedStringArray = []
var _debug_visible := false
var _skip_title := false
var _scene := DEFAULT_SCENE
var _world: Node = null

func _ready() -> void:
	_parse_flags()
	PaintedLook.warm()
	EventBus.net_status_changed.connect(_on_status_changed)
	EventBus.net_slots_claimed.connect(_on_slots_claimed)
	EventBus.net_error.connect(_on_net_error)
	EventBus.keeper_presence_changed.connect(_on_presence_changed)
	EventBus.inventory_changed.connect(_on_inventory_changed)
	EventBus.inventory_batch_applied.connect(_on_inventory_batch)
	# Dev furniture gets out of the way of real UI rather than sitting on top of
	# it — the readout is a lens on the world, not part of the game.
	EventBus.ui_modal_changed.connect(_on_ui_modal_changed)
	EventBus.room_change_requested.connect(_on_room_change_requested)
	EventBus.node_changed.connect(_on_node_changed)

	%DebugLayer.visible = _debug_visible
	_world_label.text = "world:    %s" % _world_code
	_hint_label.text = "requesting: %s" % _slots
	_log("boot: world=%s slots=%s host=%s:%d" % [_world_code, _slots, Net.host, Net.port])
	_log_pads()
	# Pads get paired mid-session more often than not — somebody wanders in and
	# picks one up. Logging the arrival is how a playtest report can say which
	# device a keeper was actually on.
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	if _shot_path != "":
		_grab_screenshot.call_deferred()
	# A session started from the command line skips the title: the flags already
	# say everything the title screen would ask. Without a world named, this is a
	# human at a controller, and they get the front door.
	if _skip_title:
		await _join()
	else:
		_show_title()

## Which pads exist and what device index they landed on. Device 0 drives the
## unprefixed actions (keeper A) and device 1 the p2_ set (keeper B), so the index
## is the whole story about who a pad will move.
func _log_pads() -> void:
	var pads := Input.get_connected_joypads()
	if pads.is_empty():
		_log("pads: none connected (keyboard only — WASD is keeper A, arrows keeper B)")
		return
	var parts: PackedStringArray = []
	for device in pads:
		parts.append("device %d = %s -> %s" % [
			device, Input.get_joy_name(device),
			"keeper A" if device == 0 else ("keeper B" if device == 1 else "unused"),
		])
	_log("pads: %s" % "; ".join(parts))

func _on_joy_connection_changed(device: int, connected: bool) -> void:
	_log("pad %s: device %d%s" % [
		"connected" if connected else "disconnected", device,
		" (%s)" % Input.get_joy_name(device) if connected else "",
	])
	_log_pads()

func _show_title() -> void:
	var title: TitleScreen = preload("res://ui/title_screen.tscn").instantiate()
	%TitleLayer.add_child(title)
	title.start_requested.connect(_on_title_start)
	title.focus_first()
	_hint_label.text = "pick a world and a keeper"
	# The debug readout is a lens on a world; there is not one yet.
	%DebugLayer.visible = false

func _on_title_start(world_code: String, slots: String) -> void:
	_world_code = world_code
	_scene = TITLE_SCENE
	# Picking couch on the title screen means "two of us here", not "both of us
	# are already holding something" — so it takes keeper A and leaves B to be
	# dropped into, same as the --couch flag.
	if slots == Net.SLOTS_BOTH:
		_slots = Net.SLOTS_A
		_dropin = true
	else:
		_slots = slots
	%DebugLayer.visible = _debug_visible
	_world_label.text = "world:    %s" % _world_code
	%TitleLayer.get_child(0).queue_free()
	%DebugLayer.visible = _debug_visible
	await _join()

## Debug affordance: prove the 640x360 viewport actually renders what the labels
## say. Windowed only — headless has no framebuffer.
func _grab_screenshot() -> void:
	await get_tree().create_timer(_shot_at).timeout
	var image := get_viewport().get_texture().get_image()
	var err := image.save_png(_shot_path)
	_log("screenshot %s -> %s (%dx%d)" % [
		"ok" if err == OK else "FAILED", _shot_path, image.get_width(), image.get_height(),
	])
	get_tree().quit(0 if err == OK else 1)

func _parse_flags() -> void:
	var args: PackedStringArray = OS.get_cmdline_args()
	args.append_array(OS.get_cmdline_user_args())
	for arg in args:
		if arg == "--couch":
			# Couch play, second player not necessarily sitting down yet: take
			# keeper A now and let keeper B be claimed by whoever picks up the
			# second pad or the arrow keys.
			_slots = Net.SLOTS_A
			_dropin = true
			_skip_title = true
		elif arg == "--couch-both":
			# Both keepers up front. The harness needs this: synthesized input
			# drives both slots from frame one and has no hands to wait for.
			_slots = Net.SLOTS_BOTH
			_dropin = false
			_skip_title = true
		elif arg.begins_with("--slot="):
			_slots = _normalize_slot(arg.split("=", true, 1)[1])
			_skip_title = true
		elif arg.begins_with("--world="):
			_world_code = arg.split("=", true, 1)[1].to_upper()
			_skip_title = true
		elif arg.begins_with("--host="):
			Net.host = arg.split("=", true, 1)[1]
		elif arg.begins_with("--port="):
			Net.port = int(arg.split("=", true, 1)[1])
		elif arg == "--debug-hud":
			_debug_visible = true
		elif arg == "--net-verbose":
			Net.log_level = NakamaLogger.LOG_LEVEL.DEBUG
		elif arg.begins_with("--shot="):
			_shot_path = arg.split("=", true, 1)[1]
		elif arg.begins_with("--shot-at="):
			_shot_at = float(arg.split("=", true, 1)[1])
		elif arg == "--autowalk":
			_autowalk = true
		elif arg.begins_with("--autowalk="):
			_autowalk = true
			_autowalk_route = arg.split("=", true, 1)[1]
		elif arg.begins_with("--debug-gather="):
			_debug_gather = arg.split("=", true, 1)[1].split(",")
		elif arg == "--tuning-selftest":
			_tuning_selftest = true
		elif arg == "--audio-selftest":
			_audio_selftest = true
		elif arg == "--ui-selftest":
			_ui_selftest = true
		elif arg == "--dropin-selftest":
			_dropin_selftest = true
		elif arg == "--debug-harvest":
			_debug_harvest = true
		elif arg.begins_with("--debug-craft="):
			_debug_craft = arg.split("=", true, 1)[1].split(",")
		elif arg.begins_with("--debug-advance="):
			_debug_advance = arg.split("=", true, 1)[1].split(",")
		elif arg.begins_with("--scene="):
			var wanted := arg.split("=", true, 1)[1]
			if SCENES.has(wanted):
				_scene = wanted
			else:
				push_warning("unknown --scene=%s; using %s" % [wanted, _scene])

func _normalize_slot(raw: String) -> String:
	match raw.to_lower():
		"b", "keeper_b":
			return Net.SLOTS_B
		"both", "couch":
			return Net.SLOTS_BOTH
		_:
			return Net.SLOTS_A

func _join() -> void:
	if _connecting:
		return
	_connecting = true
	Net.couch_dropin = _dropin
	var joined: bool = await Net.connect_and_join(_world_code, _slots)
	_connecting = false
	_log("join %s" % ("ok" if joined else "FAILED: " + Net.last_error))
	if joined:
		_enter_world()

## The world is hosted UNDER boot rather than swapping scenes, so the debug
## readout and its stdout heartbeat survive into play — that heartbeat is how the
## milestone verifiers see what a headless client is doing.
func _enter_world() -> void:
	if _world != null:
		return
	_world = (load(SCENES[_scene]) as PackedScene).instantiate()
	%WorldHost.add_child(_world)
	var menus: GameMenus = preload("res://ui/game_menus.tscn").instantiate()
	add_child(menus)
	# Both live above the world and survive walking between rooms: the gate can
	# be half-submitted while one of you is still on the stairs.
	add_child(preload("res://ui/tandem_shimmer.tscn").instantiate())
	add_child(preload("res://ui/relight_beat.tscn").instantiate())
	menus.debug_toggle_requested.connect(_toggle_debug_readout)
	# Loaded rather than preloaded: a build that strips the debug tools must still
	# boot, and a hard preload of a missing script fails at parse time — before
	# anything gets a chance to check the flag.
	if _autowalk and ResourceLoader.exists("res://tools/autowalk.gd"):
		var walker: Node = (load("res://tools/autowalk.gd") as GDScript).new()
		walker.name = "AutoWalk"
		walker.route = _autowalk_route
		add_child(walker)
		_log("autowalk engaged: route '%s' (debug input synthesis)" % _autowalk_route)
	for node_id in _debug_gather:
		Net.send_command(Command.gather(node_id))
	if not _debug_gather.is_empty():
		_log("debug: gathered %s" % ", ".join(_debug_gather))
	# Straight past the board, to prove the ORDER is the server's rule and not
	# just something the UI declines to offer.
	for milestone_id in _debug_advance:
		Net.send_command(Command.advance_step(milestone_id))
	if not _debug_advance.is_empty():
		_log("debug: sent advance_step for %s" % ", ".join(_debug_advance))
	for recipe_id in _debug_craft:
		var def := RecipeRegistry.get_def(recipe_id)
		if def != null:
			Net.send_command(Command.craft(def.id, def.station))
	if not _debug_craft.is_empty():
		_log("debug: sent craft for %s" % ", ".join(_debug_craft))
	if _debug_harvest:
		# Take everything the shore is offering, and keep taking it as the tide
		# brings it back. Real GATHER commands; only the walking is skipped.
		EventBus.node_changed.connect(_on_harvest_node)
		_harvest_all()
		_log("debug: harvesting whatever washes in")
	if _ui_selftest:
		_run_ui_selftest(menus)
	if _dropin_selftest:
		_run_dropin_selftest()
	if _tuning_selftest:
		_run_tuning_selftest(menus)
	if _audio_selftest:
		_run_audio_selftest(menus)
	_log("world entered: %s (%s)" % [_scene, _mode_label()])

## What kind of session this is, for the log. "couch, solo so far" is the drop-in
## state: this machine expects a second player who has not arrived.
func _mode_label() -> String:
	if Net.is_couch():
		return "couch"
	return "couch, solo so far" if Net.couch_dropin else "online"

## Drives the basket with the REAL actions a pad would send, so what it proves is
## that the grid answers a d-pad rather than that some method could be called.
## Couch drop-in, start to finish, without hands: report the world with one
## keeper in it, synthesize a press on the second input set, report it again.
## Both reports name is_local and visible, because "the twin is gone" is a claim
## about what is ON SCREEN and presence alone would not prove it.
func _run_dropin_selftest() -> void:
	await get_tree().create_timer(1.0).timeout
	_report_dropin("before")
	var slot := Net.unclaimed_slot()
	if slot == "":
		_log("[dropin] nothing to claim — is this --couch? (got slots=%s dropin=%s)" % [
			", ".join(Net.claimed_slots), Net.couch_dropin,
		])
		return
	# A real input EVENT, not Input.action_press: the watcher reads
	# is_action_just_pressed, which is edge-triggered and never sees a state poke.
	# A physical button produces an event, so the test has to produce one too.
	var down := InputEventAction.new()
	down.action = "p2_interact"
	down.pressed = true
	Input.parse_input_event(down)
	await get_tree().process_frame
	await get_tree().process_frame
	var up := InputEventAction.new()
	up.action = "p2_interact"
	up.pressed = false
	Input.parse_input_event(up)
	await get_tree().create_timer(1.5).timeout
	_report_dropin("after")

func _report_dropin(label: String) -> void:
	# Untyped on purpose: the keeper is a Keeper in a 2D room and a Keeper3D in a
	# 3D one, and this report only reads three properties both have.
	var keeper: Node = null
	if _world != null and _world.has_method("keeper_for"):
		keeper = _world.keeper_for(Command.SLOT_B)
	_log("[dropin:%s] claimed=[%s] presence=[a=%s b=%s] keeper_b.is_local=%s keeper_b.visible=%s keeper_b.input=%s" % [
		label, ", ".join(Net.claimed_slots),
		WorldState.presence.get(Command.SLOT_A, false),
		WorldState.presence.get(Command.SLOT_B, false),
		keeper != null and keeper.is_local,
		keeper != null and keeper.visible,
		"none" if keeper == null else ("p2_" if keeper.input_prefix == "p2_" else "default"),
	])

func _run_ui_selftest(menus: GameMenus) -> void:
	await get_tree().create_timer(2.0).timeout
	_log("uitest: holding menu_radial")
	Input.action_press("menu_radial")
	await get_tree().create_timer(0.5).timeout
	Input.action_release("menu_radial")
	await get_tree().create_timer(0.4).timeout
	_log("uitest: inventory open=%s" % menus.any_open())

	# Focus navigation is EVENT driven, so poking the action state the way the
	# movement autowalk does would prove nothing — these have to travel the same
	# path a real button press does.
	for step in ["ui_right", "ui_right", "ui_left"]:
		_send_action(step)
		await get_tree().create_timer(0.35).timeout
		_log("uitest: pressed %s" % step)

	_log("uitest: cancelling")
	_send_action("cancel")
	await get_tree().create_timer(0.5).timeout
	_log("uitest: inventory open=%s (expected false)" % menus.any_open())

## Opens the tuning overlay the way a player would — pause, then the entry — and
## turns each value with real direction events.
func _run_tuning_selftest(menus: GameMenus) -> void:
	await get_tree().create_timer(2.0).timeout
	_log("tunetest: before %s" % Tuning.summary())
	_send_action("menu_pause")
	await get_tree().create_timer(0.5).timeout
	# The pause menu's third entry is the tuning overlay.
	for i in 2:
		_send_action("ui_down")
		await get_tree().create_timer(0.25).timeout
	_send_action("ui_accept")
	await get_tree().create_timer(0.6).timeout
	_log("tunetest: overlay open=%s" % menus.any_open())

	for key in Tuning.DEFAULTS:
		_send_action("ui_right")
		await get_tree().create_timer(0.3).timeout
		_log("tunetest: %s now %s" % [key, Tuning.format(key)])
		_send_action("ui_down")
		await get_tree().create_timer(0.25).timeout

	_log("tunetest: after %s" % Tuning.summary())
	_send_action("cancel")
	await get_tree().create_timer(0.5).timeout
	_log("tunetest: overlay open=%s (expected false)" % menus.any_open())

## Opens the volume panel the way a player would — pause, then the entry — and
## turns every bus with real direction events. Same shape as the tuning selftest
## because it is the same gesture on a different list.
func _run_audio_selftest(menus: GameMenus) -> void:
	await get_tree().create_timer(2.0).timeout
	_log("audiotest: before %s" % Audio.summary())
	_send_action("menu_pause")
	await get_tree().create_timer(0.5).timeout
	# The pause menu's fourth entry is the volume panel.
	for i in 3:
		_send_action("ui_down")
		await get_tree().create_timer(0.25).timeout
	_send_action("ui_accept")
	await get_tree().create_timer(0.6).timeout
	_log("audiotest: overlay open=%s" % menus.any_open())

	for bus in Audio.BUSES:
		# Left, not right: the defaults are high enough that Master would clip at
		# the top of its range and the turn would be a no-op that reads as a bug.
		_send_action("ui_left")
		await get_tree().create_timer(0.3).timeout
		_log("audiotest: %s now %d%%" % [bus, roundi(Audio.get_volume(bus) * 100.0)])
		_send_action("ui_down")
		await get_tree().create_timer(0.25).timeout

	_log("audiotest: after %s" % Audio.summary())
	_send_action("cancel")
	await get_tree().create_timer(0.5).timeout
	_log("audiotest: overlay open=%s (expected false)" % menus.any_open())

func _send_action(action: String) -> void:
	var down := InputEventAction.new()
	down.action = action
	down.pressed = true
	Input.parse_input_event(down)
	var up := InputEventAction.new()
	up.action = action
	up.pressed = false
	Input.parse_input_event(up)

## Swapping rooms replaces the hosted world and nothing else — the connection,
## the claim and the mirror all carry straight on, because none of them ever
## cared which room anybody was standing in.
func _on_room_change_requested(scene_key: String) -> void:
	if not SCENES.has(scene_key) or _world == null:
		return
	PlayableWorld3D.came_from = _scene
	_world.queue_free()
	_world = null
	_scene = scene_key
	_world = (load(SCENES[_scene]) as PackedScene).instantiate()
	%WorldHost.add_child(_world)
	EventBus.room_changed.emit(scene_key)
	_log("room -> %s" % scene_key)

func _on_ui_modal_changed(open: bool) -> void:
	if _debug_visible:
		%DebugLayer.visible = not open

func _on_harvest_node(node_id: String, ready: bool) -> void:
	if ready:
		Net.send_command(Command.gather(node_id))

func _harvest_all() -> void:
	for node_id in WorldState.nodes:
		if WorldState.node_ready(node_id):
			Net.send_command(Command.gather(node_id))

func _toggle_debug_readout() -> void:
	_debug_visible = not _debug_visible
	%DebugLayer.visible = _debug_visible

func _process(delta: float) -> void:
	# WorldState is a read-only mirror; reading it every frame is the intended use.
	var tide: Dictionary = WorldState.tide
	_tide_label.text = "tide:     %s  t=%.4f  cycle=%d" % [
		tide.get("phase", "?"), float(tide.get("t", 0.0)), int(tide.get("cycle", 0)),
	]
	_heartbeat += delta
	if _heartbeat >= HEARTBEAT_SECONDS:
		_heartbeat = 0.0
		_log("HEARTBEAT status=%s claimed=[%s] %s presence=[a=%s b=%s] caught=%s inv=%s" % [
			Net.status, ", ".join(Net.claimed_slots), _tide_label.text.replace("tide:     ", "tide="),
			WorldState.presence.get("keeper_a", false), WorldState.presence.get("keeper_b", false),
			JSON.stringify(WorldState.caught), JSON.stringify(WorldState.inventory),
		])

## Prompts show the glyph for whatever the player last actually touched, so the
## whole game asks one helper and one place watches the input stream.
func _input(event: InputEvent) -> void:
	ButtonGlyphs.note_event(event)

func _unhandled_input(event: InputEvent) -> void:
	# Controller-first: buttons only, no cursor anywhere in this path.
	if event.is_action_pressed("interact") or event.is_action_pressed("p2_interact"):
		if Net.status == "offline" or Net.status == "error":
			_log("retry requested")
			await _join()

# --- signal handlers ---

func _on_status_changed(status: String) -> void:
	_status_label.text = "status:   %s" % status
	_log("status -> %s" % status)

func _on_slots_claimed(slots: PackedStringArray) -> void:
	var mode := "couch (both pads)" if slots.size() == 2 else (
		"couch (waiting for player 2)" if Net.couch_dropin else "online"
	)
	_slots_label.text = "claimed:  %s  [%s]" % [", ".join(slots), mode]
	_hint_label.text = "%s  ·  hold %s for the basket" % [
		ButtonGlyphs.prompt("menu_pause", "menu"), ButtonGlyphs.label_for("menu_radial"),
	]
	_log("claimed slots %s (%s)" % [", ".join(slots), mode])

func _on_inventory_changed(item_id: String, new_count: int) -> void:
	_log("inventory %s=%d" % [item_id, new_count])

## One line per diff, so "these arrived together" is something the log states
## rather than something a reader has to infer from timestamps that may straddle
## a millisecond.
func _on_inventory_batch(changed: Dictionary) -> void:
	var parts: PackedStringArray = []
	for item_id in changed:
		parts.append("%s=%d" % [item_id, int(changed[item_id])])
	parts.sort()
	_log("inventory-batch [%s]" % " ".join(parts))

func _on_node_changed(node_id: String, ready: bool) -> void:
	_log("node %s %s" % [node_id, "restocked" if ready else "emptied"])

func _on_net_error(message: String) -> void:
	_hint_label.text = "error: %s — press interact to retry" % message
	_log("error: %s" % message)

func _on_presence_changed(keeper_id: String, present: bool) -> void:
	var parts: PackedStringArray = []
	for slot in ["keeper_a", "keeper_b"]:
		parts.append("%s=%s" % [slot, "yes" if WorldState.presence.get(slot, false) else "no"])
	_presence_label.text = "presence: %s" % " ".join(parts)
	_log("presence %s=%s" % [keeper_id, present])

## Wall-clock stamped: the milestone verifiers compare WHEN two clients reacted
## to the same broadcast, which needs a clock both processes share.
func _log(line: String) -> void:
	print("%.3f [boot:%s] %s" % [Time.get_unix_time_from_system(), _slots, line])
