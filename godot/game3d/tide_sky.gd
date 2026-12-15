extends Node3D
class_name TideSky
## The sky, the light and the sea — which are one thing, and it is the tide.
##
## DESIGN §2: the sky IS the tide clock. There is no meter. LOW water is golden
## dusk with long shadows; HIGH water is night, and the only warmth left is what
## the keepers carry and what they have lit. It is the actual sun going down and
## the actual water coming up the sand.
##
## DESIGN §6a adds the weather: the same sky under cloud, the same sea with a
## gale on it. The tide says how much evening is left; the weather says what
## kind of evening it is. Both arrive from the server and neither is decided
## here.
##
## Presentation only. Reads the TideClock and the WeatherRig, writes nothing
## shared.

@export var tide_clock: NodePath
## How far the water rises between lowest and highest, in metres. Set by the
## world from the terrain's own data so the shoreline lands where the zones are.
@export var tide_rise := 1.6

const C_SUN_DUSK := Color("#f2ae80")
const C_MOON := Color("#d8ecdf")
const C_SEA := Color("#2c5d6b")
const C_SEA_DEEP := Color("#244b58")
const C_SHALLOW_DUSK := Color("#3f818b")
const C_SHALLOW_NIGHT := Color("#35707c")
const C_FOAM := Color("#ece2d0")
## What cloud does to the light: the rock ramp's cool greys.
const C_CLOUD_DUSK := Color("#565070")
const C_CLOUD_NIGHT := Color("#322c3d")
const C_FLASH := Color("#e9f1ff")

## Sun height above the horizon in degrees: low at dusk for long shadows, higher
## as the moon takes over so the night is readable rather than raked.
const ELEVATION_DUSK := 24.0
const ELEVATION_NIGHT := 52.0
const ENERGY_DUSK := 2.4
const ENERGY_NIGHT := 0.55
const AMBIENT_DUSK := 1.15
const AMBIENT_NIGHT := 0.8

## The sea's mesh is fine where the shore is and coarse where nobody looks.
const WATER_FINE := 0.3
const WATER_REACH := 110.0
const TERRAIN_STEP := 0.5

var weather: WeatherRig

var _clock: TideClock
var _sun: DirectionalLight3D
var _env: Environment
var _painted_lift := 1.6 if PaintedLook.on() else 1.0   # painted surfaces are darker than flat ones
var _water: MeshInstance3D
var _water_mat: ShaderMaterial
var _world: PlayableWorld3D
## Middle of the world on the ground plane; the sea is centred on it.
var centre := Vector2(24, 14)

func _ready() -> void:
	_clock = get_node_or_null(tide_clock) as TideClock
	_build()
	_apply()
	# The world this sits in loads its terrain in its own _ready, which runs
	# after this one. The sea needs that terrain to know where the shore is.
	_bind_world.call_deferred()

func _build() -> void:
	_sun = DirectionalLight3D.new()
	_sun.shadow_enabled = true
	_sun.shadow_blur = 1.6
	_sun.directional_shadow_max_distance = 120.0
	add_child(_sun)

	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	# The sea mirrors a sky it is told about; nothing else here is shiny.
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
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
	_water_mat = ShaderMaterial.new()
	_water_mat.shader = preload("res://game3d/sea.gdshader")
	_water_mat.set_shader_parameter("foam_noise", _noise(FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 0.012, 4, false, 11))
	_water_mat.set_shader_parameter("cell_noise", _noise(FastNoiseLite.TYPE_CELLULAR, 0.03, 2, false, 23))
	_water_mat.set_shader_parameter("detail_a", _noise(FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 0.02, 4, true, 37))
	_water_mat.set_shader_parameter("detail_b", _noise(FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 0.035, 3, true, 53))
	_water.material_override = _water_mat
	_water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_water)

	weather = WeatherRig.new()
	weather.name = "Weather"
	add_child(weather)

## Procedural, tiling, made here: the rendering law has no photo textures.
static func _noise(type: FastNoiseLite.NoiseType, frequency: float, octaves: int, normal: bool, seed_value: int) -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.noise_type = type
	n.frequency = frequency
	n.fractal_octaves = octaves
	n.seed = seed_value
	if type == FastNoiseLite.TYPE_CELLULAR:
		n.cellular_return_type = FastNoiseLite.RETURN_DISTANCE
		n.fractal_type = FastNoiseLite.FRACTAL_NONE
	var tex := NoiseTexture2D.new()
	tex.width = 512
	tex.height = 512
	tex.seamless = true
	tex.generate_mipmaps = true
	tex.as_normal_map = normal
	tex.bump_strength = 5.0
	tex.noise = n
	return tex

func _bind_world() -> void:
	_world = get_parent() as PlayableWorld3D
	var room := _world.room if _world != null else Rect2(0, 0, 48, 28)
	centre = room.get_center()
	_water.mesh = _sea_mesh(room)
	_water.position = Vector3.ZERO
	if _world != null:
		_bind_terrain(room)
	weather.bind(_world, self)
	_apply()

## Where the bed is and how far inland every point lies, as a texture the sea
## can read: it is what lets a wave know it has reached the shallows.
func _bind_terrain(room: Rect2) -> void:
	var nx := int(room.size.x / TERRAIN_STEP) + 1
	var nz := int(room.size.y / TERRAIN_STEP) + 1
	var img := Image.create(nx, nz, false, Image.FORMAT_RGF)
	var low_x := _world.shore_x(TideClock.LOW_LEVEL * tide_rise)
	for j in nz:
		for i in nx:
			var x := room.position.x + float(i) * TERRAIN_STEP
			var z := room.position.y + float(j) * TERRAIN_STEP
			var u := _world.inland(x, z)
			if is_inf(u):
				u = x - low_x          # a room with one straight shore
			img.set_pixel(i, j, Color(_world.seabed_y(x, z), u, 0.0))
	_water_mat.set_shader_parameter("terrain", ImageTexture.create_from_image(img))
	_water_mat.set_shader_parameter("terrain_origin", room.position - Vector2.ONE * TERRAIN_STEP * 0.5)
	_water_mat.set_shader_parameter("terrain_size", Vector2(nx, nz) * TERRAIN_STEP)

func _sea_mesh(room: Rect2) -> ArrayMesh:
	var xs := _axis(room.position.x, room.end.x)
	var zs := _axis(room.position.y, room.end.y)
	var verts := PackedVector3Array()
	verts.resize(xs.size() * zs.size())
	for j in zs.size():
		for i in xs.size():
			verts[j * xs.size() + i] = Vector3(xs[i], 0.0, zs[j])
	var idx := PackedInt32Array()
	idx.resize((xs.size() - 1) * (zs.size() - 1) * 6)
	var k := 0
	for j in zs.size() - 1:
		for i in xs.size() - 1:
			var a := j * xs.size() + i
			var b := a + xs.size()
			idx[k] = a; idx[k + 1] = a + 1; idx[k + 2] = b
			idx[k + 3] = a + 1; idx[k + 4] = b + 1; idx[k + 5] = b
			k += 6
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.custom_aabb = AABB(
		Vector3(xs[0], -4.0, zs[0]), Vector3(xs[-1] - xs[0], 8.0, zs[-1] - zs[0]))
	return mesh

## Fine steps across the room and a margin, then steps that grow out to sea.
func _axis(lo: float, hi: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var left := PackedFloat32Array()
	var at := lo - 8.0
	var step := WATER_FINE
	while at > lo - WATER_REACH:
		step *= 1.3
		at -= step
		left.append(at)
	left.reverse()
	out.append_array(left)
	at = lo - 8.0
	while at <= hi + 8.0:
		out.append(at)
		at += WATER_FINE
	step = WATER_FINE
	while at < hi + WATER_REACH:
		step *= 1.3
		at += step
		out.append(at)
	return out

func _process(_delta: float) -> void:
	_apply()

## 1 at lowest water (golden dusk), 0 at highest (deep night).
var _said_t := -1.0

func _dusk() -> float:
	var t := _clock.t if _clock != null else 0.0
	return 2.0 * absf(fposmod(t, 1.0) - 0.5)

## World height of still water right now.
func water_y() -> float:
	var level := _clock.water_level if _clock != null else TideClock.LOW_LEVEL
	return level * tide_rise

func _apply() -> void:
	var dusk := _dusk()
	var cloud := weather.cloud if weather != null else 0.0
	var flash := weather.flash if weather != null else 0.0
	var veil := C_CLOUD_NIGHT.lerp(C_CLOUD_DUSK, dusk)

	# Cloud takes the sun's colour before it takes its strength; lightning is
	# the same light, briefly, from everywhere.
	var sun_color := C_MOON.lerp(C_SUN_DUSK, dusk).lerp(C_MOON, cloud * 0.7)
	_sun.light_color = sun_color.lerp(C_FLASH, clampf(flash, 0.0, 1.0))
	_sun.light_energy = lerpf(ENERGY_NIGHT, ENERGY_DUSK, dusk) * lerpf(1.0, 0.3, cloud) * (1.15 if _painted_lift > 1.0 else 1.0) + flash * 5.0
	_sun.shadow_opacity = 0.72 if _painted_lift > 1.0 else 1.0
	# Softer under cloud, by blur. NOT by angular distance: the penumbra search it
	# turns on timed the GPU out on this Mac (Metal, a sheet the size of the sea).
	_sun.shadow_blur = lerpf(1.6, 3.6, cloud)
	_sun.shadow_opacity = lerpf(1.0, 0.55, cloud) + flash * 0.4
	# From the west — out over the sea — so shadows fall inland, toward home.
	_sun.rotation_degrees = Vector3(-lerpf(ELEVATION_NIGHT, ELEVATION_DUSK, dusk), -68.0, 0.0)

	# Ambient is the cool end of the sky and the sun is the warm end: lit faces
	# go gold, shadows go violet. That split is the whole look — and cloud is
	# what closes it, by greying both ends toward each other.
	var sky := _sky_color(dusk * 0.55).lerp(veil, cloud * 0.7)
	if _painted_lift > 1.0:                     # painted sand takes the sky's violet too literally
		var grey := sky.get_luminance()
		sky = sky.lerp(Color(grey * 1.06, grey * 1.0, grey * 0.98), 0.5)
	_env.ambient_light_color = sky.lerp(C_FLASH, clampf(flash * 0.5, 0.0, 1.0))
	_env.ambient_light_energy = lerpf(AMBIENT_NIGHT, AMBIENT_DUSK, dusk) * lerpf(1.0, 1.12, cloud) * lerpf(minf(_painted_lift, 1.2), _painted_lift, dusk) + flash * 1.4
	_env.background_color = C_SEA_DEEP.darkened(lerpf(0.55, 0.1, dusk))
	# The sky is the only tide readout there is, so say it out loud in a
	# headless run — each time the tide has moved enough to see.
	var t_now := _clock.t if _clock != null else 0.0
	if absf(t_now - _said_t) >= 0.01:
		_said_t = t_now
		print("%.3f [sky] ambient t=%.4f dusk=%.3f rgb=%.3f,%.3f,%.3f v=%.3f" % [
			Time.get_unix_time_from_system(), t_now, dusk, sky.r, sky.g, sky.b,
			_sun.light_energy + _env.ambient_light_energy,
		])

	var y := water_y()
	_water.position.y = y
	if weather == null:
		return
	var deep := C_SEA_DEEP.lerp(C_SEA, dusk).lerp(veil, cloud * 0.4)
	var shallow := C_SHALLOW_NIGHT.lerp(C_SHALLOW_DUSK, dusk).lerp(C_SEA, cloud * 0.5)
	var m := _water_mat
	m.set_shader_parameter("water_y", y)
	m.set_shader_parameter("clock", weather.clock)
	m.set_shader_parameter("surf_clock", weather.surf_clock)
	m.set_shader_parameter("swell_clock", weather.swell_clock)
	m.set_shader_parameter("wind_dir", weather.wind_dir)
	m.set_shader_parameter("swell", weather.swell)
	m.set_shader_parameter("chop", clampf(weather.wind, 0.0, 1.0))
	m.set_shader_parameter("rain", weather.rain)
	m.set_shader_parameter("deep_color", deep)
	m.set_shader_parameter("shallow_color", shallow)
	m.set_shader_parameter("foam_color", C_FOAM.lerp(C_MOON, 1.0 - dusk))
	m.set_shader_parameter("sky_color", sky)
	m.set_shader_parameter("sky_energy", lerpf(0.3, 1.2, dusk) * lerpf(1.0, 0.75, cloud) + flash * 4.0)
	m.set_shader_parameter("caustics", dusk * (1.0 - cloud) * 0.8)

## The dusk ramp, read continuously. The 2D game stepped it because its dither
## law forbade gradients; v3 retired that law, and a real sunset does not step.
func _sky_color(dusk: float) -> Color:
	var ramp := DuskRamp.RAMP
	var f := clampf(dusk, 0.0, 1.0) * float(ramp.size() - 1)
	var i := int(floor(f))
	var j := mini(i + 1, ramp.size() - 1)
	return Color(ramp[i]).lerp(Color(ramp[j]), f - float(i))
