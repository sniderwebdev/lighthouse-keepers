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
	if PaintedLook.on():
		_painted_look.call_deferred()

## The hand-painted look (DESIGN §6) — one painted ground, generated
## buildings and props, painted textures on what is left, an ink line on
## everything, a closer camera.
const PAINT_SWAPS := {
	"tower": ["painted_tower", 0.0, 1.32, -1.1], "cottage": ["painted_cottage", 0.0, 1.45, -0.8],
	"driftwood": ["painted_driftwood", 0.55], "kelp": ["painted_kelp", 1.2],
	"rock_a": ["painted_rock", 1.25], "rock_b": ["painted_rock", 1.25], "rock_c": ["painted_rock", 1.25],
	"crate": ["painted_crate", 0.82], "heavy_crate": ["painted_crate", 0.9], "oil_store": ["painted_store", 1.1],
	"sea_chest": ["painted_chest", 1.05], "skiff": ["painted_skiff", 1.0],
	"wreck": ["painted_wreck", 1.0], "tide_pool": ["painted_tidepool", 1.15],
}
var _paint_mats := {}

const PAINT_KEEP := ["fish", "hull_old", "hull_keel", "hull_planked", "hull_pitched", "hull_oared"]

func _local_box(root: Node3D, swapping := false) -> AABB:
	var box := AABB()
	var first := true
	var inv := root.global_transform.affine_inverse()
	for m: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if m.mesh == null or (swapping and PAINT_KEEP.has(String(m.name))):
			continue
		var b: AABB = (inv * m.global_transform) * m.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box

func _paint_mat(tex: String, tint: Color, world: bool) -> StandardMaterial3D:
	var key := "%s %s %s" % [tex, tint, world]
	if not _paint_mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_texture = PaintedLook.res("res://assets/textures/%s.jpg" % tex)
		m.albedo_color = tint
		m.roughness = 1.0
		m.uv1_triplanar = true
		m.uv1_world_triplanar = world
		m.uv1_scale = Vector3(0.45, 0.45, 0.45)
		_paint_mats[key] = m
	return _paint_mats[key]

func _painted_look() -> void:
	var began := Time.get_ticks_msec()
	var ground := find_child("ground", true, false) as MeshInstance3D
	if ground != null:
		var m := StandardMaterial3D.new()
		m.albedo_texture = PaintedLook.res("res://assets/textures/ground_painted.jpg")
		m.roughness = 1.0
		ground.material_override = m
	var done: Array[Node] = []
	# 1. models that have a painted twin
	for node: Node3D in find_children("*", "Node3D", true, false):
		var key := node.scene_file_path.get_file().get_basename()
		if not node.scene_file_path.begins_with("res://assets/models/") or not PAINT_SWAPS.has(key):
			continue
		var scene := PaintedLook.res("res://assets/models/%s.glb" % PAINT_SWAPS[key][0]) as PackedScene
		if scene == null:
			continue
		var box := _local_box(node, true)
		for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
			mi.visible = mi.owner == null or PAINT_KEEP.has(String(mi.name))   # what the model brought goes; what the game built (the beam) stays
		var made := scene.instantiate() as Node3D
		node.add_child(made)
		var fit := float(PAINT_SWAPS[key][1])
		if fit > 0.0:
			made.scale = Vector3.ONE * maxf(box.size.x, box.size.z) * fit
			made.position = Vector3(box.get_center().x, box.position.y, box.get_center().z)
			if key in ["rock_a", "rock_b", "rock_c", "kelp", "driftwood"]:
				made.rotation.y = fmod(absf(node.global_position.x * 7.3 + node.global_position.z * 3.1), TAU)
			elif box.size.z > box.size.x:
				made.rotation.y = PI * 0.5 + float(OS.get_environment("LK_FLIP")) * PI     # long things lie the way the old one lay
		else:
			made.scale = Vector3.ONE * float(PAINT_SWAPS[key][2])      # buildings sized to the keepers: a door a keeper fits
			made.position.z = float(PAINT_SWAPS[key][3])
		done.append(made)
		done.append(node)
	# 2. the pier, in sections
	var pier := get_node_or_null("Pier") as Node3D
	var section := PaintedLook.res("res://assets/models/painted_jetty.glb") as PackedScene
	if pier != null and section != null:
		var box := _local_box(pier)
		for mi: MeshInstance3D in pier.find_children("*", "MeshInstance3D", true, false):
			mi.visible = false
		var probe := section.instantiate() as Node3D
		pier.add_child(probe)
		var sb := _local_box(probe)
		probe.queue_free()
		var wide := 2.1 / sb.size.x
		var n := int(round(box.size.z / (sb.size.z * wide)))
		var each := box.size.z / float(n)
		var section_b := PaintedLook.res("res://assets/models/painted_jetty_b.glb") as PackedScene
		for i in n:
			var s := ((section_b if i % 2 == 1 and section_b != null else section) as PackedScene).instantiate() as Node3D
			pier.add_child(s)
			s.scale = Vector3(wide, wide * 1.7, each / sb.size.z * 1.03)
			s.rotation.y = PI if i % 2 == 1 else 0.0
			s.position = Vector3(box.get_center().x, box.end.y + 0.5 - sb.size.y * wide * 1.7, box.position.z + (float(i) + 0.5) * each)
			done.append(s)
		done.append(pier)
	# 2b. Elio's slip, in sections laid on the ground; the hull on it stays the game's
	var slip := get_node_or_null("Slip") as Node3D
	var cradle := PaintedLook.res("res://assets/models/painted_slipway.glb") as PackedScene
	if slip != null and cradle != null:
		var box := _local_box(slip, true)
		for mi: MeshInstance3D in slip.find_children("*", "MeshInstance3D", true, false):
			if not PAINT_KEEP.has(String(mi.name)):
				mi.visible = false
		var probe := cradle.instantiate() as Node3D
		slip.add_child(probe)
		var sb := _local_box(probe)
		probe.queue_free()
		var along_z := box.size.z >= box.size.x
		var length := maxf(box.size.x, box.size.z)
		var k := 2.7 / sb.size.x            # a cradle a little wider than the boat, not the old slab's full width
		var n := maxi(1, int(round(length / (sb.size.z * k))))
		var each := length / float(n)
		print("[painted] slip box %s, %d sections of %.2f m, k %.2f" % [box, n, each, k])
		var plain := PaintedLook.res("res://assets/models/painted_slipway_plain.glb") as PackedScene
		for i in n:   # the rope and mallet lie on the top section only
			var s := ((plain if i > 0 and plain != null else cradle) as PackedScene).instantiate() as Node3D
			slip.add_child(s)
			s.scale = Vector3(k, k * 0.7, each / sb.size.z)
			if i > 0 and plain != null:      # its own proportions, and weathered down to the top section's wood
				var pb := _local_box(s)
				s.scale = Vector3(2.7 / pb.size.x, k * 0.7, each / pb.size.z)
				for mi: MeshInstance3D in s.find_children("*", "MeshInstance3D", true, false):
					for si in (mi.mesh.get_surface_count() if mi.mesh != null else 0):
						var bm := mi.get_active_material(si) as BaseMaterial3D
						if bm != null:
							var worn := bm.duplicate() as BaseMaterial3D
							worn.albedo_color = Color(0.74, 0.7, 0.7)
							mi.set_surface_override_material(si, worn)
			var d := -length * 0.5 + (float(i) + 0.5) * each
			var c := box.get_center()
			s.position = Vector3(c.x, 0.0, c.z + d) if along_z else Vector3(c.x + d, 0.0, c.z)
			s.rotation.y = (0.0 if along_z else PI * 0.5) + (PI if i % 2 == 1 else 0.0)
			var g := s.global_position
			s.global_position.y = ground_y(g.x, g.z) - 0.05
			done.append(s)
		done.append(slip)
	# 2d. the beach's own tide pools: a painted pool at each place the island names
	var pool_scene := PaintedLook.res("res://assets/models/painted_tidepool.glb") as PackedScene
	if pool_scene != null:
		for p: Array in pools:
			var made := pool_scene.instantiate() as Node3D
			add_child(made)
			made.scale = Vector3.ONE * float(p[2]) * 2.3
			made.position = Vector3(float(p[0]), ground_y(float(p[0]), float(p[1])) - 0.05, float(p[1]))
			made.rotation.y = float(p[0]) * 1.7
			made.set_meta("painted", true)
	# 2c. the hull on the slip, one painted model per stage, each under its own part
	if slip != null:
		for stage: Array in [["hull_old", "painted_hull_old"], ["hull_keel", "painted_hull_keel"], ["hull_planked", "painted_hull_planked"], ["hull_pitched", "painted_hull_pitched"], ["hull_oared", "painted_skiff"]]:
			var hull := slip.find_child(String(stage[0]), true, false) as Node3D
			if hull != null:
				PaintedLook.stand_in_child(hull, String(stage[1]), 1.0, deg_to_rad(float(OS.get_environment("TURN_HULL"))))
	# 3. the fence by the bank
	var rail := PaintedLook.res("res://assets/models/painted_fence.glb") as PackedScene
	if rail != null:
		for k in 4:
			var a := Vector2(33.0 + 2 * k * 1.1, 12.2 + 0.5 * sin(2 * k * 0.8))
			var b := Vector2(33.0 + (2 * k + 2) * 1.1, 12.2 + 0.5 * sin((2 * k + 2) * 0.8))
			var f := rail.instantiate() as Node3D
			add_child(f)
			var mid := (a + b) * 0.5
			f.position = Vector3(mid.x, ground_y(mid.x, mid.y), mid.y)
			f.rotation.y = -atan2(b.y - a.y, b.x - a.x)
			f.scale = Vector3(2.3, 1.55, 1.7)
			done.append(f)
	# 4. everything still made of flat colour gets painted wood or painted stone
	for mi: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		if mi == ground or mi.mesh == null or not mi.is_visible_in_tree() or mi.material_override != null:
			continue
		var skip := false
		for d in done:
			if d == mi or d.is_ancestor_of(mi):
				skip = d.scene_file_path.contains("painted_")
				if skip:
					break
		if skip:
			continue
		for i in mi.mesh.get_surface_count():
			var mat := mi.get_active_material(i) as StandardMaterial3D
			if mat == null or mat.albedo_texture != null or mat.emission_enabled or mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				continue
			var c := mat.albedo_color
			var world := mi.name == "decor"
			if c.s > 0.42 and not (c.v < 0.45 and c.h > 0.62 and c.h < 0.85):
				continue                                   # a real colour: red, brass, sea, leaf
			if c.v > 0.7:
				mi.set_surface_override_material(i, _paint_mat("wood_painted", Color(1.75, 1.65, 1.5), world))
			elif world or (c.v > 0.36 and c.v <= 0.7):
				mi.set_surface_override_material(i, _paint_mat("rock_painted", Color(1.0, 1.0, 1.0).lerp(c, 0.25) * (0.75 + c.v), world))
			else:
				mi.set_surface_override_material(i, _paint_mat("wood_painted", Color(0.95, 0.9, 0.88), world))
	for mi: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		for mat in [mi.material_override, mi.get_active_material(0) if mi.mesh != null and mi.mesh.get_surface_count() > 0 else null]:
			var shaded := mat as ShaderMaterial
			if shaded != null and shaded.shader != null and shaded.shader.resource_path.ends_with("sea.gdshader"):
				shaded.set_shader_parameter("painted", 1.0)
	var crab := get_node_or_null("Crab") as Node3D
	if crab != null:
		crab.scale = Vector3.ONE * 0.75
	_window_light.position = Vector3(36.5, ground_y(36.5, 8.8) + 1.5, 8.8)
	_window_light.omni_range = 5.5
	_window_light.light_energy = 4.0
	var pane := MeshInstance3D.new()                     # the lit glass itself
	var pq := QuadMesh.new()
	pq.size = Vector2(0.62, 0.56)
	pane.mesh = pq
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	glow.albedo_color = Color(1.0, 0.72, 0.3) * 1.1
	pane.material_override = glow
	add_child(pane)
	pane.position = Vector3(37.5 - 0.94, ground_y(36.5, 7.0) + 2.3, 8.02)
	# the buildings grew: so do the walls you bump into, and the lamp climbs with its tower
	var wt := get_node_or_null("Walls/Tower") as CollisionShape3D
	if wt != null:
		(wt.shape as CylinderShape3D).radius = 3.0
		wt.position.z -= 1.1
	var wc := get_node_or_null("Walls/Cottage") as CollisionShape3D
	if wc != null:
		(wc.shape as BoxShape3D).size = Vector3(5.0, 8, 4.5)
		wc.position.z -= 0.8
	for l: Node3D in _tower.find_children("*", "Light3D", true, false):
		l.position += Vector3(0, 0.75, -1.1)
	var lamp := _tower.find_child("lamp", true, false) as MeshInstance3D
	if lamp != null:
		lamp.visible = true
		lamp.material_override = null
		lamp.position += Vector3(0, 0.55, -1.1)
		lamp.scale = Vector3.ONE * 0.82
	var page := CanvasLayer.new()
	page.layer = 0
	var sheet := ColorRect.new()
	sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pm := ShaderMaterial.new()
	pm.shader = load("res://game3d/paper.gdshader")
	sheet.material = pm
	page.add_child(sheet)
	add_child(page)
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		cam.set("near_size", 10.5)
		cam.set("far_size", 27.0)  # both keepers stay framed when they split up (M1)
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
	print("[look] island painted in %d ms" % (Time.get_ticks_msec() - began))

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
## Under the tower the frame backs off and leans north, so the lamp room —
## the thing the whole game is about — is in the picture (v4; the closer
## camera had been cutting it off).
const TOWER_AT := Vector2(47.0, 5.0)

func _frame_the_tower() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or not PaintedLook.on() or not ("focus_lean" in cam):
		return
	var farthest := -1.0       # BOTH keepers must be under it, or the lean would lose the other one (M13)
	for slot in [Command.SLOT_A, Command.SLOT_B]:
		var keeper := keeper_for(slot)
		if keeper != null:
			farthest = maxf(farthest, keeper.plane_position().distance_to(TOWER_AT))
	var under := 0.0 if farthest < 0.0 else 1.0 - smoothstep(6.0, 13.0, farthest)
	cam.set("near_size", lerpf(10.5, 15.5, under))
	cam.set("focus_lean", Vector3(0.0, 0.0, -7.5 * under))

func _physics_process(delta: float) -> void:
	super(delta)
	_frame_the_tower()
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
