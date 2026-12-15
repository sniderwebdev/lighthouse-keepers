extends Node3D
class_name WeatherRig
## The weather, as you see and hear it (DESIGN.md §6a).
##
## WHICH weather it is belongs to the server (`WorldState.weather`), so two
## screens can never disagree about whether it is raining. This turns that one
## word into the air: how much cloud, how much mist, how hard the rain, how big
## the sea — eased from one to the next, because weather arrives, it does not
## switch — and then into the things that make it physical: rain that falls and
## lands, mist that lies on the island and is lit by the lights inside it, spray
## where a crest meets a rock, ground that goes dark and slick, lightning.
##
## Presentation only. Reads the world, writes nothing shared.

## What each kind of weather IS, 0..1 on each axis. Look values, set by eye from
## screenshots; none of them changes what a keeper can do.
const PRESETS := {
	"clear": { "cloud": 0.1, "fog": 0.0, "rain": 0.0, "wind": 0.25, "swell": 0.34 },
	"mist": { "cloud": 0.55, "fog": 1.0, "rain": 0.0, "wind": 0.08, "swell": 0.16 },
	"rain": { "cloud": 0.85, "fog": 0.1, "rain": 0.62, "wind": 0.45, "swell": 0.58 },
	"gale": { "cloud": 1.0, "fog": 0.16, "rain": 1.0, "wind": 1.0, "swell": 1.0 },
}
const AXES: PackedStringArray = ["cloud", "fog", "rain", "wind", "swell"]
## How long one weather takes to become another.
const BLEND_SECONDS := 9.0
const WET_SECONDS := 14.0
const DRY_SECONDS := 70.0

const RAIN_DROPS := 7000
const RAIN_HEIGHT := 15.0
const RAIN_SPEED := 19.0
const SPLASHES_PER_SECOND := 420.0
const SPRAY_MIN_SWELL := 0.3
## Every particle sent by hand is a call to the GPU; a frame gets this many.
const SPRAY_PER_FRAME := 110
## Mirrors sea.gdshader, so spray leaves a crest at the moment it arrives.
const BREAKER_K := 0.8
const FOG_HEIGHTS: PackedFloat32Array = [0.7, 1.7, 2.9, 4.3]
const FOG_WEIGHT: PackedFloat32Array = [0.46, 0.4, 0.34, 0.28]

var kind := "clear"
var cloud := 0.1
var fog := 0.0
var rain := 0.0
var wind := 0.25
var swell := 0.34
## 0 dry .. 1 soaked: the ground remembers rain after it stops.
var wet := 0.0
## Lightning, 0..1 and gone in a third of a second. TideSky puts it in the sky.
var flash := 0.0
## Blowing in off the sea, which lies to the west.
var wind_dir := Vector2(0.97, 0.24)

var clock := 0.0
var surf_clock := 0.0
var swell_clock := 0.0

var _world: PlayableWorld3D
var _sky: TideSky
var _bound := false
var _settled := false
var _rain: GPUParticles3D
var _splash: GPUParticles3D
var _spray: GPUParticles3D
var _fog: Array[MeshInstance3D] = []
var _wet_line: MeshInstance3D
var _splash_owed := 0.0
var _spray_left := 0
var _rocks: Array[Vector2] = []
var _rock_phase: PackedFloat32Array = []
var _wet_mats: Array = []          ## [material, base albedo, base roughness, base specular]
var _wet_applied := -1.0
var _next_strike := 0.0
var _strike_age := -1.0
var _rng := RandomNumberGenerator.new()
var _grass_mm: MultiMesh
var _grass_mat: StandardMaterial3D
var _grass_at: PackedVector3Array = []
var _grass_size: PackedVector3Array = []
var _grass_phase: PackedFloat32Array = []
var _grass_clock := 0.0

func _ready() -> void:
	# Things the wind moves (a keeper's scarf, the lamp's beam in the mist) find
	# the weather here. They only read it.
	add_to_group("weather_rig")
	_rng.seed = 20261211
	kind = String(WorldState.weather.get("kind", "clear"))
	_snap()
	EventBus.weather_changed.connect(_on_weather_changed)
	print("%.3f [weather] %s (on arrival)" % [Time.get_unix_time_from_system(), kind])

func _exit_tree() -> void:
	# Materials are shared with every later visit to this place: hand them back
	# dry, or the next evening would start already rained on.
	_apply_wet(0.0)

func bind(world: PlayableWorld3D, sky: TideSky) -> void:
	_world = world
	_sky = sky
	_build_rain()
	_build_splash()
	_build_spray()
	_build_fog()
	_build_wet_line()
	if _world != null:
		_find_rocks()
		_find_wettable()
		_find_grass()
	_bound = true

func _on_weather_changed(next: String) -> void:
	if not PRESETS.has(next):
		return
	kind = next
	_settled = false
	print("%.3f [weather] -> %s" % [Time.get_unix_time_from_system(), kind])

func _snap() -> void:
	var p: Dictionary = PRESETS[kind]
	for axis in AXES:
		set(axis, float(p[axis]))
	wet = 1.0 if rain > 0.1 else 0.0

func _process(delta: float) -> void:
	var p: Dictionary = PRESETS[kind]
	var done := true
	for axis in AXES:
		var now := float(get(axis))
		var want := float(p[axis])
		now = move_toward(now, want, delta / BLEND_SECONDS)
		set(axis, now)
		done = done and is_equal_approx(now, want)
	if done and not _settled:
		_settled = true
		print("%.3f [weather] settled %s cloud=%.2f fog=%.2f rain=%.2f wind=%.2f swell=%.2f" % [
			Time.get_unix_time_from_system(), kind, cloud, fog, rain, wind, swell,
		])
	wet = move_toward(wet, 1.0 if rain > 0.1 else 0.0, delta / (WET_SECONDS if rain > 0.1 else DRY_SECONDS))

	clock += delta
	surf_clock += delta * lerpf(0.8, 1.45, swell)
	swell_clock += delta * lerpf(0.75, 1.3, swell)

	_lightning(delta)
	if not _bound:
		return
	var focus := _focus()
	_drive_rain(focus)
	_drive_splash(focus, delta)
	_drive_spray()
	_drive_fog(focus)
	_drive_wet_line(focus)
	_drive_grass(delta)
	if absf(wet - _wet_applied) > 0.02:
		_apply_wet(wet)

## Where on the ground the camera is looking.
func _focus() -> Vector3:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return Vector3.ZERO
	var dir := -cam.global_transform.basis.z
	if dir.y > -0.01:
		return cam.global_position
	return cam.global_position + dir * (cam.global_position.y / -dir.y)

func _water_y() -> float:
	return _sky.water_y() if _sky != null else 0.0

# --- rain --------------------------------------------------------------------

func _build_rain() -> void:
	_rain = GPUParticles3D.new()
	_rain.amount = RAIN_DROPS
	_rain.lifetime = RAIN_HEIGHT / RAIN_SPEED
	_rain.preprocess = _rain.lifetime
	_rain.local_coords = false
	_rain.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	_rain.visibility_aabb = AABB(Vector3(-60, -30, -60), Vector3(120, 60, 120))
	_rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(36, 0.5, 30)
	pm.gravity = Vector3.ZERO
	pm.spread = 2.5
	pm.initial_velocity_min = RAIN_SPEED * 0.9
	pm.initial_velocity_max = RAIN_SPEED * 1.15
	pm.scale_min = 0.7
	pm.scale_max = 1.3
	_rain.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.028, 0.75)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.83, 0.88, 0.94, 0.34)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.4
	# Lit, so rain is seen where there is light to see it by: silver under the
	# moon, gold inside a lantern's reach, and nearly nothing in the dark.
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	mat.disable_receive_shadows = true
	mat.render_priority = 12
	quad.material = mat
	_rain.draw_pass_1 = quad
	_rain.emitting = false
	add_child(_rain)

func _drive_rain(focus: Vector3) -> void:
	var on := rain > 0.01
	if _rain.emitting != on:
		_rain.emitting = on
	if not on:
		return
	_rain.amount_ratio = clampf(rain, 0.05, 1.0)
	var pm := _rain.process_material as ParticleProcessMaterial
	var lean := wind * 0.42
	pm.direction = Vector3(wind_dir.x * lean, -1.0, wind_dir.y * lean).normalized()
	# Upwind of where it will land, so the slant still covers the view.
	_rain.global_position = focus + Vector3(-wind_dir.x * lean, 1.0, -wind_dir.y * lean) * RAIN_HEIGHT * 0.8

func _build_splash() -> void:
	_splash = GPUParticles3D.new()
	_splash.amount = 600
	_splash.lifetime = 0.42
	_splash.local_coords = false
	_splash.emitting = false
	_splash.one_shot = false
	_splash.visibility_aabb = AABB(Vector3(-200, -30, -200), Vector3(400, 60, 400))
	_splash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.gravity = Vector3.ZERO
	pm.spread = 0.0
	pm.initial_velocity_min = 0.0
	pm.initial_velocity_max = 0.0
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.15))
	grow.add_point(Vector2(1.0, 1.0))
	var grow_tex := CurveTexture.new()
	grow_tex.curve = grow
	pm.scale_curve = grow_tex
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.75))
	fade.set_color(1, Color(1, 1, 1, 0.0))
	var fade_tex := GradientTexture1D.new()
	fade_tex.gradient = fade
	pm.color_ramp = fade_tex
	_splash.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.42, 0.42)
	quad.orientation = PlaneMesh.FACE_Y
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.86, 0.9, 0.95, 0.55)
	mat.albedo_texture = _ring_texture()
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.disable_receive_shadows = true
	mat.render_priority = 1
	quad.material = mat
	_splash.draw_pass_1 = quad
	add_child(_splash)

static func _ring_texture() -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.62, 0.8, 0.96])
	g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 64
	t.height = 64
	return t

static func _dot_texture() -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 64
	t.height = 64
	return t

## Each drop lands on whatever is actually there: sand, deck, or the sea.
func _drive_splash(focus: Vector3, delta: float) -> void:
	if rain <= 0.01 or _world == null:
		return
	_splash_owed += SPLASHES_PER_SECOND * rain * delta
	var y_sea := _water_y()
	while _splash_owed >= 1.0:
		_splash_owed -= 1.0
		var x := focus.x + _rng.randf_range(-22.0, 22.0)
		var z := focus.z + _rng.randf_range(-15.0, 15.0)
		var ground := _world.ground_y(x, z) if _world.room.has_point(Vector2(x, z)) else -10.0
		if ground < y_sea:
			continue      # on the water the sea draws its own rings
		_splash.emit_particle(
			Transform3D(Basis.IDENTITY, Vector3(x, ground + 0.04, z)), Vector3.ZERO, Color.WHITE, Color.WHITE,
			GPUParticles3D.EMIT_FLAG_POSITION)

# --- spray -------------------------------------------------------------------

func _build_spray() -> void:
	_spray = GPUParticles3D.new()
	_spray.amount = 2400
	_spray.lifetime = 1.15
	_spray.local_coords = false
	_spray.emitting = false
	_spray.visibility_aabb = AABB(Vector3(-200, -30, -200), Vector3(400, 60, 400))
	_spray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.gravity = Vector3(0, -9.0, 0)
	pm.spread = 0.0
	pm.damping_min = 0.6
	pm.damping_max = 1.4
	pm.scale_min = 0.6
	pm.scale_max = 1.7
	var size := Curve.new()
	size.add_point(Vector2(0.0, 0.35))
	size.add_point(Vector2(0.25, 1.0))
	size.add_point(Vector2(1.0, 0.5))
	var size_tex := CurveTexture.new()
	size_tex.curve = size
	pm.scale_curve = size_tex
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.3, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0.85), Color(1, 1, 1, 0.6), Color(1, 1, 1, 0.0)])
	var fade_tex := GradientTexture1D.new()
	fade_tex.gradient = fade
	pm.color_ramp = fade_tex
	_spray.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.15, 0.15)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color("#ece2d0")
	mat.albedo_texture = _dot_texture()
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true
	mat.disable_receive_shadows = true
	mat.render_priority = 1
	quad.material = mat
	_spray.draw_pass_1 = quad
	add_child(_spray)

## Things a wave can hit: every rock, and the legs of anything built out over
## the water.
func _find_rocks() -> void:
	for node in _world.find_children("Rock*", "Node3D", true, false):
		if node is PhysicsBody3D or node is CollisionShape3D:
			continue
		var at := (node as Node3D).global_position
		_rocks.append(Vector2(at.x, at.z))
	for deck: Array in _world._decks:
		var x0 := float(deck[0])
		var x1 := float(deck[2])
		var z := float(deck[1]) + 1.5
		while z < float(deck[3]):
			_rocks.append(Vector2(x0, z))
			_rocks.append(Vector2(x1, z))
			z += 3.5
	_rock_phase.resize(_rocks.size())
	_rock_phase.fill(0.0)

func _wobble(p: Vector2) -> float:
	return (1.3 * sin(p.x * 0.11 + p.y * 0.07) + 0.9 * sin(p.y * 0.19 - p.x * 0.05 + 1.7)
		+ 0.45 * sin(p.x * 0.43 + p.y * 0.37 + 0.6))

## How far through a set this point is: 0 the instant a crest arrives, rising
## to 1 just before the next.
func _since_crest(p: Vector2) -> float:
	var u := _world.inland(p.x, p.y)
	if is_inf(u):
		u = p.x
	var phase := u * BREAKER_K - surf_clock + _wobble(p)
	return 1.0 - fposmod((phase - PI * 0.5) / TAU, 1.0)

func _burst(at: Vector3, count: int, power: float) -> void:
	count = mini(count, _spray_left)
	_spray_left -= count
	for i in count:
		var out := Vector3(
			wind_dir.x * _rng.randf_range(0.2, 1.6) + _rng.randf_range(-1.0, 1.0),
			_rng.randf_range(2.2, 4.6),
			wind_dir.y * _rng.randf_range(0.2, 1.6) + _rng.randf_range(-1.0, 1.0)) * power
		var from := at + Vector3(_rng.randf_range(-0.5, 0.5), 0.0, _rng.randf_range(-0.5, 0.5))
		_spray.emit_particle(
			Transform3D(Basis.IDENTITY, from), out, Color.WHITE, Color.WHITE,
			GPUParticles3D.EMIT_FLAG_POSITION | GPUParticles3D.EMIT_FLAG_VELOCITY)

func _drive_spray() -> void:
	if _world == null or swell < SPRAY_MIN_SWELL:
		return
	var strength := inverse_lerp(SPRAY_MIN_SWELL, 1.0, swell)
	var y_sea := _water_y()
	_spray_left = SPRAY_PER_FRAME
	# A crest reaching a rock goes up it.
	for i in _rocks.size():
		var p := _rocks[i]
		var since := _since_crest(p)
		var arrived := since < _rock_phase[i]
		_rock_phase[i] = since
		if not arrived:
			continue
		var depth := y_sea - _world.seabed_y(p.x, p.y)
		if depth < 0.02 or depth > 2.2:
			continue
		_burst(Vector3(p.x, y_sea + 0.15, p.y), int(lerpf(6.0, 34.0, strength)), lerpf(0.55, 1.5, strength))
	# And along the sand, wherever a set is landing right now.
	var tries := int(lerpf(2.0, 14.0, strength))
	for i in tries:
		var x := _rng.randf_range(_world.room.position.x, _world.room.end.x)
		var z := _rng.randf_range(_world.room.position.y, _world.room.end.y)
		var depth := y_sea - _world.seabed_y(x, z)
		if depth < 0.0 or depth > 0.5:
			continue
		if _since_crest(Vector2(x, z)) > 0.07:
			continue
		_burst(Vector3(x, y_sea + 0.05, z), 2 + int(strength * 6.0), lerpf(0.3, 0.95, strength))

# --- mist --------------------------------------------------------------------

func _build_fog() -> void:
	var noise := TideSky._noise(FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 0.01, 4, false, 71)
	for i in FOG_HEIGHTS.size():
		var sheet := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2(260, 260)
		sheet.mesh = plane
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://game3d/fog_sheet.gdshader")
		mat.set_shader_parameter("noise", noise)
		mat.set_shader_parameter("seed", float(i) * 0.37)
		# Over the sea, under the rain: the sea is drawn first, then each sheet
		# from the lowest up.
		mat.render_priority = 2 + i
		sheet.material_override = mat
		sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sheet.visible = false
		add_child(sheet)
		_fog.append(sheet)

func _drive_fog(focus: Vector3) -> void:
	var on := fog > 0.01
	var y_sea := _water_y()
	var a := Vector3(-999, 0, -999)
	var b := Vector3(-999, 0, -999)
	if on and _world != null:
		var ka := _world.keeper_for(Command.SLOT_A)
		var kb := _world.keeper_for(Command.SLOT_B)
		if ka != null and ka.visible:
			a = ka.global_position
		if kb != null and kb.visible:
			b = kb.global_position
	for i in _fog.size():
		var sheet := _fog[i]
		sheet.visible = on
		if not on:
			continue
		sheet.global_position = Vector3(focus.x, y_sea + FOG_HEIGHTS[i], focus.z)
		var mat := sheet.material_override as ShaderMaterial
		mat.set_shader_parameter("density", fog * FOG_WEIGHT[i])
		mat.set_shader_parameter("clock", clock)
		mat.set_shader_parameter("drift", wind_dir * lerpf(0.006, 0.03, wind) * (1.0 + float(i) * 0.25))
		mat.set_shader_parameter("keeper_a", a)
		mat.set_shader_parameter("keeper_b", b)

# --- the wet line ----------------------------------------------------------

func _build_wet_line() -> void:
	_wet_line = MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(260, 260)
	_wet_line.mesh = plane
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://game3d/shore_wet.gdshader")
	mat.set_shader_parameter("noise", TideSky._noise(FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 0.02, 3, false, 91))
	mat.render_priority = -1          # under the sea, which is drawn over it
	_wet_line.material_override = mat
	_wet_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_wet_line)

func _drive_wet_line(focus: Vector3) -> void:
	var reach := lerpf(0.2, 0.5, swell)
	var y_sea := _water_y()
	_wet_line.global_position = Vector3(focus.x, y_sea + reach * 1.3 + 0.05, focus.z)
	var mat := _wet_line.material_override as ShaderMaterial
	mat.set_shader_parameter("water_y", y_sea)
	mat.set_shader_parameter("reach", reach)

# --- wet ground --------------------------------------------------------------

## Scenery only: the keepers and the crab are people, and stay as drawn.
func _find_wettable() -> void:
	var actors := _world.get_node_or_null("%Actors")
	for node in _world.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if is_ancestor_of(mi) or (_sky != null and _sky.is_ancestor_of(mi)):
			continue
		if actors != null and actors.is_ancestor_of(mi):
			continue
		if mi.mesh == null or mi.material_override != null:
			continue
		for s in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(s) as StandardMaterial3D
			if mat == null or mat.emission_enabled or mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				continue
			var known := false
			for entry: Array in _wet_mats:
				if entry[0] == mat:
					known = true
					break
			if not known:
				_wet_mats.append([mat, mat.albedo_color, mat.roughness, mat.metallic_specular])

## The island's grass: one blade mesh from the model, planted where the terrain
## script said, each blade leaned from here every frame. An ordinary material —
## a custom opaque shader on the grass lost the GPU on the author's Mac about
## one run in eight (bisected 2026-12-12; see STATUS).
func _find_grass() -> void:
	var blade := _world.find_child("blade", true, false) as MeshInstance3D
	if blade == null or blade.mesh == null or _world.blades.is_empty():
		return
	blade.visible = false
	var n := _world.blades.size()
	_grass_mm = MultiMesh.new()
	_grass_mm.transform_format = MultiMesh.TRANSFORM_3D
	_grass_mm.use_colors = true
	_grass_mm.mesh = blade.mesh
	_grass_mm.instance_count = n
	_grass_at.resize(n)
	_grass_size.resize(n)
	_grass_phase.resize(n)
	for i in n:
		var b: Array = _world.blades[i]
		_grass_at[i] = Vector3(float(b[0]), float(b[1]), float(b[2]))
		_grass_size[i] = Vector3(float(b[4]), float(b[3]), float(b[4]))
		_grass_phase[i] = _rng.randf() * TAU
		_grass_mm.set_instance_color(i, Color(String(_world.blade_colors[int(b[5])])))
	_grass_mat = StandardMaterial3D.new()
	_grass_mat.vertex_color_use_as_albedo = true
	_grass_mat.vertex_color_is_srgb = true
	_grass_mat.roughness = 0.9
	if PaintedLook.on():       # painted tuft cards
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-0.5, 0, 0), Vector3(0.5, 0, 0), Vector3(0.5, 1, 0), Vector3(-0.5, 1, 0)])
		arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])   # lit like the ground it grows from
		arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)])
		arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 2, 1, 0, 3, 2])
		var card := ArrayMesh.new()
		card.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		_grass_mm.mesh = card
		_grass_mat.albedo_texture = PaintedLook.res("res://assets/textures/grass_tuft.png")
		_grass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		_grass_mat.alpha_scissor_threshold = 0.5
		_grass_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_grass_mat.roughness = 1.0
		for i in n:
			var tall := (_grass_size[i].y * 0.9 + 0.3) if i % 3 != 0 else 0.001
			_grass_at[i].y += _grass_size[i].y * 0.5 - 0.12
			_grass_size[i] = Vector3(tall * _rng.randf_range(0.85, 1.25), tall, 1.0)
			var v := _rng.randf_range(1.0, 1.25)
			_grass_mm.set_instance_color(i, Color(v * 0.95, v, v * 0.85))
	var field := MultiMeshInstance3D.new()
	field.name = "Grass"
	field.multimesh = _grass_mm
	field.material_override = _grass_mat
	_world.add_child(field)
	field.global_transform = blade.get_parent_node_3d().global_transform if blade.get_parent_node_3d() != null else Transform3D.IDENTITY
	_drive_grass(0.0)
	print("%.3f [weather] grass: %d blades take the wind" % [Time.get_unix_time_from_system(), n])

func _drive_grass(delta: float) -> void:
	if _grass_mm == null:
		return
	# The clock runs faster in a wind, so a rising gale quickens the grass
	# without it jumping.
	_grass_clock += delta * lerpf(1.4, 5.0, wind)
	var axis := Vector3.UP.cross(Vector3(wind_dir.x, 0.0, wind_dir.y)).normalized()
	var lean := 0.42 * wind
	var gusting := 0.07 + 0.26 * wind
	for i in _grass_at.size():
		var p := _grass_at[i]
		# Gusts cross the island as bands, downwind; each blade a little late or early.
		var gust := sin(_grass_clock - (p.x * wind_dir.x + p.z * wind_dir.y) * 0.55 + _grass_phase[i])
		var basis := Basis(axis, lean + gusting * gust) * Basis.from_scale(_grass_size[i])
		_grass_mm.set_instance_transform(i, Transform3D(basis, p))

func _apply_wet(amount: float) -> void:
	_wet_applied = amount
	if _grass_mat != null:
		_grass_mat.albedo_color = Color.WHITE.darkened(0.3 * amount)
	for entry: Array in _wet_mats:
		var mat: StandardMaterial3D = entry[0]
		var base: Color = entry[1]
		mat.albedo_color = base.darkened(0.3 * amount)
		mat.roughness = lerpf(float(entry[2]), 0.72, amount)

# --- lightning ---------------------------------------------------------------

func _lightning(delta: float) -> void:
	if _strike_age >= 0.0:
		_strike_age += delta
		# Two strokes down the same channel, the second the brighter.
		var first := exp(-_strike_age * 26.0) * 0.6
		var second := exp(-maxf(_strike_age - 0.11, 0.0) * 13.0) if _strike_age >= 0.11 else 0.0
		flash = maxf(first, second)
		if _strike_age > 0.7:
			_strike_age = -1.0
			flash = 0.0
	if kind != "gale" or rain < 0.8:
		_next_strike = 0.0
		return
	if _next_strike <= 0.0:
		_next_strike = _rng.randf_range(5.0, 12.0)
		return
	_next_strike -= delta
	if _next_strike <= 0.0:
		_strike_age = 0.0
		_next_strike = _rng.randf_range(7.0, 19.0)
		print("%.3f [weather] lightning" % Time.get_unix_time_from_system())
		# Light first, then the sound: it was not overhead.
		get_tree().create_timer(_rng.randf_range(0.5, 1.8)).timeout.connect(
			func() -> void: EventBus.sfx_requested.emit("thunder"))
