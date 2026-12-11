extends Node3D
class_name Tower3D
## The lighthouse. Dark until the two of you have relit it.
##
## The lamp is the reason the game exists, so it is not scenery that happens to
## glow: it reads `lamp_lit` from the world and is a light only when that is
## true (CLAUDE.md warm/cool law — a warm light means something). Read-only:
## this never writes a flag.

@export var lit_flag := "lamp_lit"

const C_LAMP := Color("#ffd97a")
const C_CORE := Color("#fff3c4")
const LAMP_HEIGHT := 8.9
const TURN_SECONDS := 9.0

var _lamp: MeshInstance3D
var _windows: MeshInstance3D
var _light: OmniLight3D
var _beam: SpotLight3D
var _lit_mat: StandardMaterial3D

func _ready() -> void:
	_lamp = find_child("lamp", true, false) as MeshInstance3D
	_windows = find_child("windows", true, false) as MeshInstance3D
	_lit_mat = StandardMaterial3D.new()
	_lit_mat.albedo_color = C_CORE
	_lit_mat.emission_enabled = true
	_lit_mat.emission = C_LAMP
	_lit_mat.emission_energy_multiplier = 4.0
	_light = OmniLight3D.new()
	_light.light_color = C_LAMP
	_light.omni_range = 30.0
	_light.light_energy = 3.0
	_light.position.y = LAMP_HEIGHT
	add_child(_light)
	# The beam is the same lamp, seen from further away — one light source that
	# sweeps, not a second one.
	_beam = SpotLight3D.new()
	_beam.light_color = C_LAMP
	_beam.spot_range = 70.0
	_beam.spot_angle = 14.0
	_beam.light_energy = 6.0
	_beam.position.y = LAMP_HEIGHT
	_beam.rotation_degrees.x = -9.0
	add_child(_beam)
	EventBus.flag_changed.connect(_on_flag_changed)
	_apply()

func _process(delta: float) -> void:
	if _beam.visible:
		_beam.rotate_y(delta * TAU / TURN_SECONDS)

func is_lit() -> bool:
	return WorldState.has_flag(lit_flag)

func _on_flag_changed(flag: String, _value: bool) -> void:
	if flag == lit_flag:
		_apply()

func _apply() -> void:
	var lit := is_lit()
	_light.visible = lit
	_beam.visible = lit
	if _lamp != null:
		_lamp.material_override = _lit_mat if lit else null
	if _windows != null:
		_windows.material_override = _lit_mat if lit else null
	print("%.3f [tower] lamp %s" % [Time.get_unix_time_from_system(), "LIT" if lit else "dark"])
