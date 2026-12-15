class_name PaintedLook
## The hand-painted look (DESIGN.md section 6, author 2026-12-15): what every
## room shares — painted wood and stone on what is still plain geometry, a
## generated model standing in for a plain one, the ink line, the paper.
## LK_LOOK=flat turns it off, for comparing against the look it replaced.

static var _mats := {}

static func on() -> bool:
	return OS.get_environment("LK_LOOK") != "flat"

static func mat(tex: String, tint: Color, world: bool, scale := 0.45) -> StandardMaterial3D:
	var key := "%s %s %s %s" % [tex, tint, world, scale]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_texture = res("res://assets/textures/%s.jpg" % tex)
		m.albedo_color = tint
		m.roughness = 1.0
		m.uv1_triplanar = true
		m.uv1_world_triplanar = world
		m.uv1_scale = Vector3.ONE * scale
		_mats[key] = m
	return _mats[key]

## The box, in `root`'s own space, of the meshes under the nodes given.
## Loading the painted models when the island opens stalled it for about three
## seconds (2026-12-15). So they are asked for on worker threads as the game
## starts — the title screen is on by then — and collected here when wanted.
const WARM: PackedStringArray = [
	"textures/ground_painted.jpg", "textures/wood_painted.jpg", "textures/rock_painted.jpg", "textures/grass_tuft.png", "textures/sand_painted.jpg", "textures/turf_painted.jpg",
	"models/painted_cottage.glb", "models/painted_tower.glb", "models/painted_jetty.glb", "models/painted_store.glb",
	"models/painted_crate.glb", "models/painted_driftwood.glb", "models/painted_kelp.glb", "models/painted_rock.glb",
	"models/painted_fence.glb", "models/painted_chest.glb", "models/painted_skiff.glb", "models/painted_wreck.glb",
	"models/painted_tidepool.glb", "models/painted_slipway.glb", "models/painted_hull_old.glb",
	"models/painted_hull_keel.glb", "models/painted_hull_planked.glb", "models/painted_hull_pitched.glb",
	"models/painted_hearth.glb", "models/painted_bed.glb", "models/painted_stove.glb", "models/painted_workbench.glb",
	"models/painted_board.glb", "models/painted_crank.glb", "models/painted_slipway_plain.glb", "models/painted_jetty_b.glb", "models/painted_stairs.glb", "models/painted_stairs_broken.glb",
]
static var _asked: Dictionary = {}
static var _got: Dictionary = {}

static func warm() -> void:
	if not on() or OS.get_environment("LK_NOWARM") != "":
		return
	for rel in WARM:
		var path := "res://assets/" + rel
		if not _asked.has(path) and ResourceLoader.load_threaded_request(path) == OK:
			_asked[path] = true

## A painted model or texture: the warmed one if it was asked for, else loaded now.
static func res(path: String) -> Resource:
	if _got.has(path):
		return _got[path]
	var r: Resource = ResourceLoader.load_threaded_get(path) if _asked.has(path) else load(path)
	_got[path] = r
	return r

static func box_of(root: Node3D, parts: Array) -> AABB:
	var box := AABB()
	var first := true
	var inv := root.global_transform.affine_inverse()
	for part: Node in parts:
		var meshes: Array = part.find_children("*", "MeshInstance3D", true, false)
		if part is MeshInstance3D:
			meshes.append(part)
		for m: MeshInstance3D in meshes:
			if m.mesh == null:
				continue
			var b: AABB = (inv * m.global_transform) * m.get_aabb()
			box = b if first else box.merge(b)
			first = false
	return box

## Put a painted model where some old parts stood, sized to their footprint,
## and take the old parts out of every camera (layers, not `visible`, so the
## game's own show/hide of those parts goes on meaning what it meant).
static func stand_in(root: Node3D, parts: Array, model: String, fit: float, turn := 0.0, lift := 0.0) -> Node3D:
	var scene := res("res://assets/models/%s.glb" % model) as PackedScene
	if scene == null or parts.is_empty():
		return null
	var box := box_of(root, parts)
	for part: Node in parts:
		var meshes: Array = part.find_children("*", "MeshInstance3D", true, false)
		if part is MeshInstance3D:
			meshes.append(part)
		for m: MeshInstance3D in meshes:
			var keep := false
			for i in (m.mesh.get_surface_count() if m.mesh != null else 0):
				var sm := m.get_active_material(i) as StandardMaterial3D
				keep = keep or (sm != null and sm.emission_enabled)
			if not keep:
				m.layers = 0
	var made := scene.instantiate() as Node3D
	root.add_child(made)
	made.scale = Vector3.ONE * maxf(box.size.x, box.size.z) * fit
	made.position = Vector3(box.get_center().x, box.position.y + lift, box.get_center().z)
	made.rotation.y = turn + (PI * 0.5 if box.size.z > box.size.x * 1.15 else 0.0)
	made.set_meta("painted", true)
	return made

## The same, for a part the game shows and hides by state (stairs broken or
## mended, the hull at each stage): the painted model goes UNDER the part, so
## the part's own `visible` still decides whether it is seen.
static func stand_in_child(part: Node3D, model: String, fit: float, turn := 0.0, lift := 0.0) -> Node3D:
	var scene := res("res://assets/models/%s.glb" % model) as PackedScene
	if scene == null or part == null:
		return null
	var box := box_of(part, [part])
	var meshes: Array = part.find_children("*", "MeshInstance3D", true, false)
	if part is MeshInstance3D:
		meshes.append(part)
	for m: MeshInstance3D in meshes:
		m.layers = 0
	var made := scene.instantiate() as Node3D
	part.add_child(made)
	made.scale = Vector3.ONE * maxf(box.size.x, box.size.z) * fit
	made.position = Vector3(box.get_center().x, box.position.y + lift, box.get_center().z)
	made.rotation.y = turn + (PI * 0.5 if box.size.z > box.size.x * 1.15 else 0.0)
	made.set_meta("painted", true)
	return made

## Everything still made of flat colour gets painted wood or painted stone.
static func paint_leftovers(root: Node, floor_names: PackedStringArray = []) -> void:
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or mi.layers == 0 or mi.material_override != null:
			continue
		var p: Node = mi
		var skip := false
		while p != null and p != root:
			skip = skip or p.has_meta("painted")
			p = p.get_parent()
		if skip:
			continue
		for i in mi.mesh.get_surface_count():
			var m := mi.get_active_material(i) as StandardMaterial3D
			if m == null or m.albedo_texture != null or m.emission_enabled or m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				continue
			var c := m.albedo_color
			if c.s > 0.42 and not (c.v < 0.45 and c.h > 0.62 and c.h < 0.85):
				continue
			if c.v > 0.7:
				mi.set_surface_override_material(i, mat("wood_painted", Color(1.75, 1.65, 1.5), true))
			elif c.v > 0.36:
				mi.set_surface_override_material(i, mat("rock_painted", Color(1, 1, 1).lerp(c, 0.25) * (0.75 + c.v), true))
			else:
				mi.set_surface_override_material(i, mat("wood_painted", Color(1.05, 0.98, 0.94), true))

## A ground that was not baked (the test sea): turf where it was green, sand
## everywhere else, painted, laid by the world's own metres.
static func paint_ground(ground: MeshInstance3D) -> void:
	if ground == null or ground.mesh == null:
		return
	for i in ground.mesh.get_surface_count():
		var m := ground.get_active_material(i) as StandardMaterial3D
		if m == null:
			continue
		var c := m.albedo_color
		if c.g > c.r * 1.08 and c.g > c.b:
			ground.set_surface_override_material(i, mat("turf_painted", Color(0.5, 0.6, 0.5), true, 1.0 / 14.0))
		else:
			ground.set_surface_override_material(i, mat("sand_painted", Color(0.62, 0.62, 0.64).lerp(Color(0.5, 0.47, 0.5), clampf((0.62 - c.v) * 3.0, 0.0, 1.0)), true, 1.0 / 18.0))

## The sea, told to draw itself in the painted hand.
static func paint_sea(root: Node) -> void:
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		for m in [mi.material_override, mi.get_active_material(0) if mi.mesh != null and mi.mesh.get_surface_count() > 0 else null]:
			var shaded := m as ShaderMaterial
			if shaded != null and shaded.shader != null and shaded.shader.resource_path.ends_with("sea.gdshader"):
				shaded.set_shader_parameter("painted", 1.0)

## The ink line on everything and the paper over the picture.
static func dress(world: Node, cam: Camera3D) -> void:
	var page := CanvasLayer.new()
	page.layer = 0
	var sheet := ColorRect.new()
	sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pm := ShaderMaterial.new()
	pm.shader = load("res://game3d/paper.gdshader")
	sheet.material = pm
	page.add_child(sheet)
	world.add_child(page)
	if cam == null:
		return
	var quad := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(2, 2)
	quad.mesh = qm
	var sm := ShaderMaterial.new()
	sm.shader = load("res://game3d/ink_pass.gdshader")
	quad.material_override = sm
	quad.extra_cull_margin = 16384.0
	quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cam.add_child(quad)

## A small warm glow that is a child of the thing that is alight, so it is
## shown exactly when the game shows that thing.
static func ember(parent: Node3D, at: Vector3, size: Vector2) -> void:
	var q := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = size
	q.mesh = qm
	var g := StandardMaterial3D.new()
	g.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	g.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	g.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	g.albedo_color = Color(1.0, 0.62, 0.25) * 0.9
	q.material_override = g
	parent.add_child(q)
	q.global_position = at
