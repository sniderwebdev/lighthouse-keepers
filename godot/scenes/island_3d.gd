extends PlayableWorld3D
## The island, in the v3 world: the tower on its rise, home beside it, the pier,
## the L of beach the tide takes twice a cycle.
##
## This is the stage Act 1 will be ported onto (PLAN.md M15) and, until then, a
## place to walk the models in the light they were made for. It holds no story:
## no bottles, no milestones, no dialogue. The tower reads `lamp_lit` and stays
## dark without it.

@onready var _tide: TideClock = %TideClock
@onready var _sky: TideSky = %Sky
@onready var _window_light: OmniLight3D = %WindowLight
@onready var _tower: Tower3D = $Tower

func _ready() -> void:
	super()
	_sky.tide_rise = tide_rise
	_tide.phase_changed.connect(_on_phase_changed)
	_on_phase_changed(_tide.phase)
	EventBus.ambient_changed.emit(DuskRamp.ambient_for(_tide.t))
	print("%.3f [island] open · %s" % [Time.get_unix_time_from_system(), Tuning.summary()])
	EventBus.flag_changed.connect(_on_flag_changed)
	EventBus.weather_changed.connect(_say_flood_line)
	EventBus.storm_changed.connect(_on_storm_changed)
	_on_storm_changed(WorldState.storm)
	_tide.phase_changed.connect(_say_flood_line)
	_budget_lights.call_deferred()
	_show_slip.call_deferred()

func _on_flag_changed(_flag: String, _value: bool) -> void:
	_budget_lights.call_deferred()
	_show_slip()

## Elio's slip (PLAN M18): which state of the hull is on it, whether she is
## there to be taken down, and whether she is in the water. Read straight from
## the world's flags, like every other restoration (DESIGN §4).
const HULL_STATES: Array = [
	["hull_oared", "boat_oared"], ["hull_pitched", "boat_pitched"],
	["hull_planked", "boat_planked"], ["hull_keel", "boat_keel_laid"],
]

func _show_slip() -> void:
	var slip := get_node_or_null("Slip") as Node3D
	if slip == null:
		return
	var ready := WorldState.has_flag("boat_ready")
	var launched := WorldState.has_flag("boat_launched")
	var showing := "hull_old"
	if ready:
		showing = ""
	else:
		for pair: Array in HULL_STATES:
			if WorldState.has_flag(String(pair[1])):
				showing = String(pair[0])
				break
	for part in ["hull_old", "hull_keel", "hull_planked", "hull_pitched", "hull_oared"]:
		var node := slip.find_child(part, true, false) as Node3D
		if node != null:
			node.visible = part == showing
	var on_slip := get_node_or_null("Actors/elios_boat") as Node3D
	if on_slip != null:
		on_slip.visible = ready and not launched
	var afloat := get_node_or_null("EliosBoat") as Node3D
	if afloat != null:
		afloat.visible = launched
	var state := "afloat at the pier" if launched else ("ready on the slip" if ready else showing)
	if state != _slip_state:
		_slip_state = state
		print("%.3f [slip] %s" % [Time.get_unix_time_from_system(), state])

var _slip_state := ""

## Three warm lights, never four. Once the lamp is lit it floods the yard, so
## the cottage's window stops being a light SOURCE (the glass still glows) and
## the budget stays: lamp, and the two lanterns the keepers carry.
func _budget_lights() -> void:
	var b := keeper_for(Command.SLOT_B)
	var carried := 1 + (1 if b != null and b.has_lantern() else 0)
	_window_light.visible = carried + (1 if _tower.is_lit() else 0) < 3
	_report_lights()

func _on_phase_changed(phase: String) -> void:
	print("%.3f [beach] phase=%s t=%.4f water_y=%.2f" % [
		Time.get_unix_time_from_system(), phase, _tide.t, _tide.water_level * tide_rise,
	])

# --- the storm night ---

const CAN_MODEL := "res://assets/models/oil_can.glb"
var _storm_was := false

## Who is carrying a can is the server's to say; this puts one in their hand.
## Said out loud each time so a verifier can follow the night.
func _on_storm_changed(state: Dictionary) -> void:
	var active := bool(state.get("active", false))
	var cans: Dictionary = state.get("cans", {})
	for slot in [Command.SLOT_A, Command.SLOT_B]:
		var keeper := keeper_for(slot)
		if keeper == null:
			continue
		var can := keeper.get_node_or_null("OilCan") as Node3D
		var has := active and bool(cans.get(slot, false))
		if can == null and has:
			can = (load(CAN_MODEL) as PackedScene).instantiate() as Node3D
			can.name = "OilCan"
			can.position = Vector3(0.34, 0.5, 0.12)
			keeper.add_child(can)
		if can != null:
			can.visible = has
	if active:
		if not _storm_was:
			print("%.3f [storm] begins" % Time.get_unix_time_from_system())
		print("%.3f [storm] flame=%.2f oil=%.1f pumping=%s can_a=%s can_b=%s left=%d" % [
			Time.get_unix_time_from_system(), float(state.get("flame", 0.0)), float(state.get("oil", 0.0)),
			String(state.get("pumping", "")), bool(cans.get(Command.SLOT_A, false)),
			bool(cans.get(Command.SLOT_B, false)), int(state.get("left", 0)),
		])
	elif _storm_was or state.has("result"):
		print("%.3f [storm] over: %s" % [Time.get_unix_time_from_system(), String(state.get("result", "passed"))])
	_storm_was = active

# --- the tide takes the beach ---

const CAUGHT_RETRY := 1.0
## A gale drives the sea this much further up the sand (metres). Mirrors
## WEATHER_SURGE in nakama/match_handler.ts — change them together.
const SURGE := { "gale": 2.0 }
var _caught_cooldown: Dictionary = {}

## The shore here is an L, so there is no box to stand a zone in and no wall to
## raise: the sea itself is the edge. A local keeper standing on sand the water
## has covered says so; the SERVER decides whether that is true (it owns the
## tide) and what happens. Standing on the pier is standing above it.
func _physics_process(delta: float) -> void:
	super(delta)
	var line := flood_line()
	var bar := float(flood_lines.get("MID", 11.0)) + surge()
	for slot in [Command.SLOT_A, Command.SLOT_B]:
		_caught_cooldown[slot] = maxf(0.0, float(_caught_cooldown.get(slot, 0.0)) - delta)
		var keeper := keeper_for(slot)
		if keeper == null or not keeper.is_local or keeper.is_soaked or _caught_cooldown[slot] > 0.0:
			continue
		var at := keeper.plane_position()
		var u := inland(at.x, at.y)
		if u >= line or on_deck(at.x, at.y):
			continue
		_caught_cooldown[slot] = CAUGHT_RETRY
		Net.send_command(Command.caught(slot, "sandbar" if u < bar else "mid_beach"))

func surge() -> float:
	return float(SURGE.get(String(WorldState.weather.get("kind", "clear")), 0.0))

## How far inland the water reaches right now: the tide's line, and in a gale
## a few metres more. The server holds the same two numbers.
func flood_line() -> float:
	if not flood_lines.has(_tide.phase):
		return -INF
	return float(flood_lines[_tide.phase]) + surge()

func _say_flood_line(_kind: String = "") -> void:
	print("%.3f [island] flood line %.1f (phase=%s weather=%s)" % [
		Time.get_unix_time_from_system(), flood_line(), _tide.phase, WorldState.weather.get("kind", "clear"),
	])

## CLAUDE.md: at most three warm lights in a scene besides the sky. Said out
## loud so a verifier can hold the scene to it.
func _report_lights() -> void:
	var lit: PackedStringArray = []
	for node in find_children("*", "Light3D", true, false):
		var light := node as Light3D
		if light is DirectionalLight3D or not light.is_visible_in_tree():
			continue
		# A sweeping beam and the lamp it comes from are one source.
		if light is SpotLight3D and light.get_parent() is Tower3D:
			continue
		lit.append(String(light.get_parent().name) if light.name.begins_with("@") else String(light.name))
	print("%.3f [island] warm lights: %d (%s)" % [
		Time.get_unix_time_from_system(), lit.size(), ", ".join(lit),
	])
