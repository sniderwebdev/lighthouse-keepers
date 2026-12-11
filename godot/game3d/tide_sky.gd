extends Node3D
class_name TideSky
## The sky, the light and the sea — which are one thing, and it is the tide.
##
## DESIGN §2: the sky IS the tide clock. There is no meter. LOW water is golden
## dusk with long shadows; HIGH water is night, and the only warmth left is what
## the keepers carry and what they have lit. In the 3D world that is no longer a
## tint multiplied over the screen — it is the actual sun going down and the
## actual water coming up the sand.
##
## Presentation only. Reads the TideClock, writes nothing shared.

@export var tide_clock: NodePath
## How far the water rises between lowest and highest, in metres. Set by the
## world from the terrain's own data so the shoreline lands where the zones are.
@export var tide_rise := 1.6

const C_SUN_DUSK := Color("#f2ae80")
const C_MOON := Color("#d8ecdf")
const C_SEA := Color("#2c5d6b")
const C_SEA_DEEP := Color("#244b58")

## Sun height above the horizon in degrees: low at dusk for long shadows, higher
## as the moon takes over so the night is readable rather than raked.
const ELEVATION_DUSK := 24.0
const ELEVATION_NIGHT := 52.0
const ENERGY_DUSK := 2.4
const ENERGY_NIGHT := 0.55
const AMBIENT_DUSK := 1.15
const AMBIENT_NIGHT := 0.8

var _clock: TideClock
var _sun: DirectionalLight3D
var _env: Environment
var _water: MeshInstance3D
var _water_mat: ShaderMaterial
## Middle of the world on the ground plane; the sea is centred on it.
var centre := Vector2(24, 14)

func _ready() -> void:
	_clock = get_node_or_null(tide_clock) as TideClock
	_build()
	_apply()

func _build() -> void:
	_sun = DirectionalLight3D.new()
	_sun.shadow_enabled = true
	_sun.shadow_blur = 1.6
	_sun.directional_shadow_max_distance = 120.0
	add_child(_sun)

	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_env.tonemap_white = 4.0
	_env.glow_enabled = true
	_env.glow_intensity = 0.5
	_env.glow_bloom = 0.05
	_env.glow_hdr_threshold = 1.1
	_env.ssao_enabled = true
	_env.ssao_intensity = 1.4
	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)

	_water = MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(240, 240)
	plane.subdivide_width = 96
	plane.subdivide_depth = 96
	_water.mesh = plane
	_water_mat = ShaderMaterial.new()
	_water_mat.shader = preload("res://game3d/sea.gdshader")
	_water.material_override = _water_mat
	_water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Sits wherever the world is, so a room far from the origin still has a sea.
	_water.position = Vector3(centre.x, 0.0, centre.y)
	add_child(_water)

func _process(_delta: float) -> void:
	_apply()

## 1 at lowest water (golden dusk), 0 at highest (deep night).
func _dusk() -> float:
	var t := _clock.t if _clock != null else 0.0
	return 2.0 * absf(fposmod(t, 1.0) - 0.5)

func _apply() -> void:
	var dusk := _dusk()
	var level := _clock.water_level if _clock != null else TideClock.LOW_LEVEL

	_sun.light_color = C_MOON.lerp(C_SUN_DUSK, dusk)
	_sun.light_energy = lerpf(ENERGY_NIGHT, ENERGY_DUSK, dusk)
	# From the west — out over the sea — so shadows fall inland, toward home.
	_sun.rotation_degrees = Vector3(-lerpf(ELEVATION_NIGHT, ELEVATION_DUSK, dusk), -68.0, 0.0)

	# Ambient is the cool end of the sky and the sun is the warm end: lit faces
	# go gold, shadows go violet. That split is the whole look.
	var sky := _sky_color(dusk * 0.55)
	_env.ambient_light_color = sky
	_env.ambient_light_energy = lerpf(AMBIENT_NIGHT, AMBIENT_DUSK, dusk)
	_env.background_color = C_SEA_DEEP.darkened(lerpf(0.55, 0.1, dusk))

	_water.position.y = level * tide_rise
	var sea := C_SEA_DEEP.lerp(C_SEA, dusk)
	_water_mat.set_shader_parameter("sea", sea)
	_water_mat.set_shader_parameter("foam", Color("#ece2d0").lerp(Color("#3f818b"), 1.0 - dusk * 0.6 - 0.25))

## The dusk ramp, read continuously. The 2D game stepped it because its dither
## law forbade gradients; v3 retired that law, and a real sunset does not step.
func _sky_color(dusk: float) -> Color:
	var ramp := DuskRamp.RAMP
	var f := clampf(dusk, 0.0, 1.0) * float(ramp.size() - 1)
	var i := int(floor(f))
	var j := mini(i + 1, ramp.size() - 1)
	return Color(ramp[i]).lerp(Color(ramp[j]), f - float(i))
