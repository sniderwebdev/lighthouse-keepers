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
## How much of the flame there is. 1 on any ordinary night; a storm night
## drags it down and the two of you hold it up (WorldState.storm).
var _flame := 1.0
var _clock := 0.0

const LIGHT_ENERGY := 3.0
const BEAM_ENERGY := 6.0
const GLOW_ENERGY := 4.0
const SHAFT_LENGTH := 46.0
const SHAFT_HALF_ANGLE := 6.0
var _shaft_mat: ShaderMaterial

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
	_build_shaft()
	EventBus.flag_changed.connect(_on_flag_changed)
	EventBus.storm_changed.connect(_on_storm_changed)
	_on_storm_changed(WorldState.storm)
	_apply()

func _process(delta: float) -> void:
	if not _beam.visible:
		return
	_beam.rotate_y(delta * TAU / TURN_SECONDS)
	# A low flame is not a dim bulb: it gutters. The lamp is the only meter a
	# storm night has, so how it burns has to be readable from across the yard.
	_clock += delta
	var gutter := 1.0 - (1.0 - _flame) * 0.45 * (0.5 + 0.5 * sin(_clock * 23.0) * sin(_clock * 7.3))
	var level := lerpf(0.12, 1.0, _flame) * gutter
	_light.light_energy = LIGHT_ENERGY * level
	_beam.light_energy = BEAM_ENERGY * level
	# Mist shows the beam most, rain some, clear air barely.
	var rig := get_tree().get_first_node_in_group("weather_rig") as WeatherRig
	var air := 0.02
	if rig != null:
		air += rig.fog * 0.2 + rig.rain * 0.09
	_shaft_mat.set_shader_parameter("strength", air * level)
	_lit_mat.emission_energy_multiplier = GLOW_ENERGY * lerpf(0.35, 1.0, _flame) * gutter

## What the wet air shows of the beam: a cone riding the spot light, so it
## sweeps with it. A mesh, not a light — it lights nothing.
func _build_shaft() -> void:
	var cone := CylinderMesh.new()
	cone.top_radius = 0.3
	cone.bottom_radius = SHAFT_LENGTH * tan(deg_to_rad(SHAFT_HALF_ANGLE))
	cone.height = SHAFT_LENGTH
	cone.radial_segments = 20
	cone.rings = 1
	cone.cap_top = false
	cone.cap_bottom = false
	_shaft_mat = ShaderMaterial.new()
	_shaft_mat.shader = preload("res://game3d/beam_shaft.gdshader")
	_shaft_mat.set_shader_parameter("tint", C_LAMP)
	_shaft_mat.set_shader_parameter("length_m", SHAFT_LENGTH)
	var shaft := MeshInstance3D.new()
	shaft.name = "BeamShaft"
	shaft.mesh = cone
	# Drawn after the mist sheets (weather_rig.gd gives those 2..5), or the mist
	# it is lighting would cover it.
	_shaft_mat.render_priority = 8
	shaft.material_override = _shaft_mat
	shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The cylinder's axis is Y and the beam looks down -Z: narrow end at the lamp.
	shaft.rotation_degrees.x = 90.0
	shaft.position.z = -SHAFT_LENGTH * 0.5
	_beam.add_child(shaft)

func _on_storm_changed(state: Dictionary) -> void:
	_flame = clampf(float(state.get("flame", 1.0)), 0.0, 1.0) if bool(state.get("active", false)) else 1.0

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
