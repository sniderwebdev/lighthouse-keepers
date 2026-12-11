extends Node3D
class_name ShoalGlimmer3D
## The light out past the shoal, answering — in the 3D world.
##
## CONTENT.md, bottle_2: "Three flashes. A pause, long as a held breath. Three
## more." It does not exist until you have read the letter, and it only speaks
## on the low tide. PURELY PRESENTATIONAL: it reads WorldState and the tide and
## draws. It is a glow on the water, not a Light3D — it lights nothing and so
## does not spend one of the scene's three warm lights.

const REQUIRES_FLAG := "read_bottle_02"
const SPEAKS_IN_PHASE := "LOW"
## Lit / dark spans in seconds, starting lit. FEEL VALUES carried over from the
## 2D glimmer unchanged; the author's to change from a logged playtest.
const PATTERN: PackedFloat32Array = [
	0.5, 0.7, 0.5, 0.7, 0.5, 1.8,
	0.5, 0.7, 0.5, 0.7, 0.5, 6.0,
]
const C_CORE := Color("#f2ae80")
const C_HALO := Color("#d98d78")

var _armed := false
var _phase := ""
var _step := 0
var _elapsed := 0.0
var _flashes := 0
var _glow: Node3D

func _ready() -> void:
	_glow = Node3D.new()
	add_child(_glow)
	for spec in [[0.34, C_CORE, 1.0, 5.0], [0.8, C_HALO, 0.35, 2.0]]:
		var mesh := MeshInstance3D.new()
		var ball := SphereMesh.new()
		ball.radius = float(spec[0])
		ball.height = float(spec[0]) * 2.0
		ball.radial_segments = 8
		ball.rings = 4
		mesh.mesh = ball
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(spec[1], float(spec[2]))
		m.emission_enabled = true
		m.emission = spec[1]
		m.emission_energy_multiplier = float(spec[3])
		if float(spec[2]) < 1.0:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mesh.material_override = m
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_glow.add_child(mesh)
	EventBus.tide_changed.connect(_on_tide_changed)
	EventBus.flag_changed.connect(_on_flag_changed)
	_armed = WorldState.has_flag(REQUIRES_FLAG)
	_phase = String(WorldState.tide.get("phase", ""))
	_reset()
	_refresh()

func _on_flag_changed(flag: String, value: bool) -> void:
	if flag != REQUIRES_FLAG:
		return
	_armed = value
	_reset()
	_refresh()

func _on_tide_changed(phase: String, _t: float) -> void:
	if phase == _phase:
		return
	_phase = phase
	_reset()
	_refresh()

func _reset() -> void:
	_step = 0
	_elapsed = 0.0
	_flashes = 0

func _watching() -> bool:
	return _armed and _phase == SPEAKS_IN_PHASE

func _refresh() -> void:
	visible = _watching()
	set_process(visible)
	_glow.visible = _is_lit()
	print("%.3f [glimmer] %s (flag=%s phase=%s)" % [
		Time.get_unix_time_from_system(), "watching" if visible else "dark",
		"set" if _armed else "unset", _phase if _phase != "" else "?",
	])

func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed < PATTERN[_step]:
		return
	_elapsed -= PATTERN[_step]
	var was_lit := _is_lit()
	_step = (_step + 1) % PATTERN.size()
	if was_lit:
		_flashes += 1
		print("%.3f [glimmer] flash %d of %d" % [
			Time.get_unix_time_from_system(), _flashes, PATTERN.size() / 2,
		])
	if _step == 0:
		_flashes = 0
	_glow.visible = _is_lit()

func _is_lit() -> bool:
	return _step % 2 == 0
