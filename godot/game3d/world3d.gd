extends Node3D
class_name PlayableWorld3D
## The base every 3D playable space is built on.
##
## PlayableWorld's job, unchanged: spawn both keeper identities, decide per slot
## whether this client drives it or mirrors it (from what the SERVER confirmed),
## frame them, and let a second couch player drop in. What it adds is the ground
## — a height profile read from the same file the terrain mesh was built from —
## and the switch that lets a 3D world render at the window's resolution while
## the UI stays on its 640x360 canvas (CLAUDE.md rendering law).

## Which place this is. Carried on every pose so the other screen knows whether
## to draw you.
@export var room_id := "feel3d"
## The terrain's data, written by art/blender/build_models.py beside its .glb.
@export_file("*.json") var terrain_data := ""
## For a room with no terrain file (an interior, whose floor is flat).
@export var room_size := Vector2.ZERO
## How far the camera leads out to sea near the west shore, and from what x
## (KeeperCamera3D). Zero: it does not.
@export var lookout_reach := 0.0
@export var lookout_from := 0.0

## Where the terrain script stood grass, and in which palette colours. The
## weather plants and leans it (weather_rig.gd).
var blades: Array = []
var blade_colors: Array = []
## Decorative tide pools on the beach: [x, z, radius] each (painted look).
var pools: Array = []
## Rocks lying under the surface, [x, z, radius], and how high their tops are.
## What a boat strikes when the water over them is thin (Boat3D).
var rocks: Array = []
var rock_top := 0.0

## The scene the keepers just walked out of, set by the session when a swap
## came through a door. A world with a marker named `From_<that scene>` puts
## them there — just outside the door they used — and not back at its spawn.
static var came_from := ""

@onready var _actors: Node3D = %Actors
@onready var _camera: KeeperCamera3D = %Camera
@onready var _spawn_a: Marker3D = %SpawnA
@onready var _spawn_b: Marker3D = %SpawnB
@onready var _safe_return: Marker3D = %SafeReturn

const DROPIN_ACTIONS: PackedStringArray = [
	"p2_move_left", "p2_move_right", "p2_move_up", "p2_move_down",
	"p2_interact", "p2_use_tool", "p2_menu_radial",
]
const DROPIN_RETRY := 2.0

## Room extent on the ground plane, and the ground's height along x.
var room := Rect2(0, 0, 48, 28)
var tide_rise := 1.6
var zone_lines: Dictionary = {}
var _profile: Array = []
## Or, for a world whose ground is not one slope: heights on a grid, and decks
## (piers, platforms) that stand above it — [x0, z0, x1, z1, y] each.
var _grid: PackedFloat32Array = []
var _grid_u: PackedFloat32Array = []
## phase -> how far inland the water reaches at it (metres from low water).
var flood_lines: Dictionary = {}
var _grid_nx := 0
var _grid_nz := 0
var _grid_step := 1.0
var _decks: Array = []
## Named points the terrain script chose, so the scene never repeats a number.
var places: Dictionary = {}

var _keepers: Dictionary = {}   ## slot -> Keeper3D
var _dropin_cooldown := 0.0
var _modal_open := false
var _scale_mode_before := Window.CONTENT_SCALE_MODE_VIEWPORT
var _trace: FileAccess = null
var _trace_clock := 0.0

func _ready() -> void:
	_load_terrain()
	# The world renders at the window's real resolution; the UI canvas keeps its
	# 640x360 logical size and is scaled over it. Put back on the way out, so the
	# 2D rooms that have not been ported yet are untouched by this.
	var window := get_window()
	_scale_mode_before = window.content_scale_mode
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	# The session draws a flat backdrop behind 2D rooms. A 2D backdrop sits in
	# front of everything 3D, so it steps aside while this world is up.
	_set_backdrop(false)
	_ground_everything()
	_spawn_keepers()
	_camera.lookout_reach = lookout_reach
	_camera.lookout_from = lookout_from
	_camera.apply_room_bounds(room)
	_camera.set_targets(_local_keepers())
	EventBus.net_slots_claimed.connect(_on_slots_claimed)
	EventBus.ui_modal_changed.connect(_on_ui_modal_changed)
	_open_trace()

func _exit_tree() -> void:
	# Walking through a door, the next room is already up before this one is
	# gone, and it has taken the window. Leave it be.
	for sibling in get_parent().get_children():
		if sibling != self and sibling is PlayableWorld3D:
			return
	get_window().content_scale_mode = _scale_mode_before
	_set_backdrop(true)

func _set_backdrop(shown: bool) -> void:
	var backdrop := get_tree().root.find_child("BackdropLayer", true, false) as CanvasLayer
	if backdrop != null:
		backdrop.visible = shown

func _load_terrain() -> void:
	if room_size != Vector2.ZERO:
		room = Rect2(Vector2.ZERO, room_size)
	if terrain_data == "":
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(terrain_data))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("world3d: no terrain data at %s" % terrain_data)
		return
	var data: Dictionary = parsed
	var size: Array = data.get("room", [48.0, 28.0])
	room = Rect2(0, 0, float(size[0]), float(size[1]))
	tide_rise = float(data.get("tide_rise", tide_rise))
	_profile = data.get("profile", [])
	zone_lines = data.get("zones", {})
	places = data.get("places", {})
	_decks = data.get("decks", [])
	rocks = data.get("rocks", [])
	rock_top = float(data.get("rock_top", 0.0))
	blades = data.get("blades", [])
	blade_colors = data.get("blade_colors", [])
	pools = data.get("pools", [])
	var grid: Dictionary = data.get("grid", {})
	if not grid.is_empty():
		_grid_step = float(grid["step"])
		_grid_nx = int(grid["nx"])
		_grid_nz = int(grid["nz"])
		_grid = PackedFloat32Array(grid["h"])
		_grid_u = PackedFloat32Array(grid.get("u", []))
	flood_lines = data.get("flood", {})

## Height of the ground under a point. One profile along x, straight between its
## points — the same numbers the mesh was built from, so feet and sand agree.
func ground_y(x: float, z: float = 0.0) -> float:
	if _grid_nx > 0:
		var h := _grid_height(x, z)
		for deck: Array in _decks:
			if x >= float(deck[0]) and x <= float(deck[2]) and z >= float(deck[1]) and z <= float(deck[3]):
				h = maxf(h, float(deck[4]))
		return h
	if _profile.is_empty():
		return 0.0
	for i in range(_profile.size() - 1):
		var a: Array = _profile[i]
		var b: Array = _profile[i + 1]
		if x <= float(b[0]):
			var t := clampf((x - float(a[0])) / (float(b[0]) - float(a[0])), 0.0, 1.0)
			return lerpf(float(a[1]), float(b[1]), t)
	return float((_profile[-1] as Array)[1])

## The bed itself, ignoring anything built over it: what the sea feels.
## Things built over the water, [x0, z0, x1, z1, height].
func decks() -> Array:
	return _decks

func seabed_y(x: float, z: float) -> float:
	return _grid_height(x, z) if _grid_nx > 0 else ground_y(x, z)

## How far inland a point is, in metres from the low-water line. The same
## numbers the server uses to decide what the tide has covered.
func inland(x: float, z: float) -> float:
	if _grid_u.is_empty():
		return INF
	return _sample(_grid_u, x, z)

## True when a keeper standing here is on a deck above the ground, not on it.
func on_deck(x: float, z: float) -> bool:
	return _grid_nx > 0 and ground_y(x, z) > _grid_height(x, z) + 0.05

func _grid_height(x: float, z: float) -> float:
	return _sample(_grid, x, z)

func _sample(grid: PackedFloat32Array, x: float, z: float) -> float:
	var fx := clampf(x / _grid_step, 0.0, float(_grid_nx - 1) - 0.001)
	var fz := clampf(z / _grid_step, 0.0, float(_grid_nz - 1) - 0.001)
	var ix := int(fx)
	var iz := int(fz)
	var tx := fx - float(ix)
	var tz := fz - float(iz)
	var a := lerpf(grid[iz * _grid_nx + ix], grid[iz * _grid_nx + ix + 1], tx)
	var b := lerpf(grid[(iz + 1) * _grid_nx + ix], grid[(iz + 1) * _grid_nx + ix + 1], tx)
	return lerpf(a, b, tz)

## The inverse: how far up the shore a given height is. Where the sea's edge is.
func shore_x(y: float) -> float:
	for i in range(_profile.size() - 1):
		var a: Array = _profile[i]
		var b: Array = _profile[i + 1]
		if y <= float(b[1]) and float(b[1]) > float(a[1]):
			var t := clampf((y - float(a[1])) / (float(b[1]) - float(a[1])), 0.0, 1.0)
			return lerpf(float(a[0]), float(b[0]), t)
	return room.end.x

## Scenes place things in x and z only; anything in the "grounded" group is set
## on the sand here, so a prop can be moved without anybody redoing its height.
func _ground_everything() -> void:
	for node in get_tree().get_nodes_in_group("grounded"):
		var n := node as Node3D
		if n != null and is_ancestor_of(n):
			n.global_position.y = ground_y(n.global_position.x, n.global_position.z)

func _process(delta: float) -> void:
	_dropin_cooldown = maxf(0.0, _dropin_cooldown - delta)
	_watch_for_second_player()

func _watch_for_second_player() -> void:
	if _dropin_cooldown > 0.0 or _modal_open:
		return
	var slot := Net.unclaimed_slot()
	if slot == "":
		return
	for action in DROPIN_ACTIONS:
		if Input.is_action_just_pressed(action):
			_dropin_cooldown = DROPIN_RETRY
			print("%.3f [dropin] second player pressed %s, claiming %s" % [
				Time.get_unix_time_from_system(), action, slot,
			])
			Net.send_claim(slot)
			return

func _on_ui_modal_changed(open: bool) -> void:
	_modal_open = open

func _on_slots_claimed(_slots: PackedStringArray) -> void:
	_dropin_cooldown = 0.0
	for slot in [Command.SLOT_A, Command.SLOT_B]:
		var keeper: Keeper3D = _keepers.get(slot)
		if keeper == null or keeper.is_local or not Net.has_slot(slot):
			continue
		keeper.position = _spawn_for(slot)
		keeper.become_local(_input_prefix_for(slot))
		print("%.3f [dropin] %s is local now (input %s)" % [
			Time.get_unix_time_from_system(), slot,
			"pad 2 / arrows" if keeper.input_prefix == "p2_" else "pad 1 / WASD",
		])
	_camera.set_targets(_local_keepers())

func _spawn_for(slot: String) -> Vector3:
	var at := _spawn_a.position if slot == Command.SLOT_A else _spawn_b.position
	var door := get_node_or_null("From_" + came_from) as Node3D if came_from != "" else null
	if door != null:
		at = door.position + (Vector3.ZERO if slot == Command.SLOT_A else Vector3(1.0, 0, 0.25))
	at.y = ground_y(at.x, at.z)
	return at

func _spawn_keepers() -> void:
	for slot in [Command.SLOT_A, Command.SLOT_B]:
		var keeper := Keeper3D.new()
		keeper.slot = slot
		keeper.is_local = Net.has_slot(slot)
		keeper.input_prefix = _input_prefix_for(slot)
		keeper.room = room_id
		keeper.name = slot
		keeper.ground_y = ground_y
		var home := _safe_return.position
		keeper.safe_return = Vector3(home.x, ground_y(home.x, home.z), home.z)
		keeper.position = _spawn_for(slot)
		_actors.add_child(keeper)
		_keepers[slot] = keeper

func _input_prefix_for(slot: String) -> String:
	if not Net.is_couch() and not Net.couch_dropin:
		return ""
	return "" if slot == Command.SLOT_A else "p2_"

func keeper_for(slot: String) -> Keeper3D:
	return _keepers.get(slot)

func _local_keepers() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for slot in [Command.SLOT_A, Command.SLOT_B]:
		var keeper: Keeper3D = _keepers.get(slot)
		if keeper != null and keeper.is_local:
			out.append(keeper)
	return out

# --- debug trace (milestone verification only) ---

## `--trace=/abs/path.csv`: every physics frame, where each keeper is on the
## ground plane and whether the camera is holding them in view.
func _open_trace() -> void:
	var path := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--trace="):
			path = arg.split("=", true, 1)[1]
	if path == "":
		return
	_trace = FileAccess.open(path, FileAccess.WRITE)
	if _trace == null:
		push_warning("world3d: cannot open trace %s" % path)
		return
	_trace.store_line("t,slot,is_local,x,z,y,cam_size,on_screen")

func _physics_process(delta: float) -> void:
	if _trace == null:
		return
	_trace_clock += delta
	var frame := _camera.view_rect()
	for slot in _keepers:
		var keeper: Keeper3D = _keepers[slot]
		if not keeper.visible:
			continue
		_trace.store_line("%.4f,%s,%d,%.3f,%.3f,%.3f,%.3f,%d" % [
			_trace_clock, slot, 1 if keeper.is_local else 0,
			keeper.position.x, keeper.position.z, keeper.position.y, _camera.size,
			1 if frame.has_point(keeper.plane_position()) else 0,
		])
	# Flushed every frame: a verifier reads the last row the moment a log line
	# appears, and a buffered trace answers with where the keeper WAS.
	_trace.flush()
