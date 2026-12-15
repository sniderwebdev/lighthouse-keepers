extends PlayableWorld3D
class_name Interior3D
## A room you walk into: the tower, the cottage.
##
## An interior is a cutaway — the wall nearest the camera is a kerb — standing
## in the dark, lit by what is alight inside it and by a little cool night from
## above. Every warm light in here is something: a hearth, a lamp, a stove, the
## lanterns the keepers carried in. CLAUDE.md allows three; when the room's own
## fires would make it four, a keeper's lantern is the one that goes out,
## because nobody holds a lantern up beside a lit hearth.

@onready var _clock: TideClock = %TideClock

const C_NIGHT := Color("#61437e")
const C_FILL := Color("#82558a")

## How much of the room the camera shows, top to bottom, in metres.
@export var frame_size := 10.5

var _rain_panes: Array[ShaderMaterial] = []
var _pane_rain := 0.0

func _ready() -> void:
	super()
	_camera.near_size = frame_size
	_camera.far_size = frame_size
	_build_light()
	_build_surround()
	_build_rain_panes()
	EventBus.flag_changed.connect(func(_f: String, _v: bool) -> void: _budget_lights.call_deferred())
	EventBus.ambient_changed.emit(DuskRamp.ambient_for(_clock.t))
	_budget_lights.call_deferred()
	if PaintedLook.on():
		_painted_look.call_deferred()
	print("%.3f [%s] entered; %d/%d sealed" % [
		Time.get_unix_time_from_system(), room_id,
		MilestoneRegistry.sealed_count(), MilestoneRegistry.chain().size(),
	])

func _build_light() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#191536")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = C_NIGHT
	env.ambient_light_energy = 0.95
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 4.0
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.1
	env.ssao_enabled = true
	env.ssao_intensity = 1.4
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	# The sky, coming in over the cut-away wall. Cool, so it is not one of the three.
	var fill := DirectionalLight3D.new()
	fill.light_color = C_FILL
	fill.light_energy = 1.0
	# From behind the camera and a little west, so it falls on the back wall.
	fill.rotation_degrees = Vector3(-52.0, -22.0, 0.0)
	fill.shadow_enabled = true
	fill.shadow_blur = 1.6
	add_child(fill)

## The night the room stands in. A cutaway on a flat card looks like a model on
## a table; one whose light spills a little way onto dark ground and is then
## swallowed looks like a room at night. Unlit and drawn first: it is the dark,
## not a thing in it, and it is not a light.
func _build_surround() -> void:
	if room_size == Vector2.ZERO:
		return
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.17, 0.36, 1.0])
	fade.colors = PackedColorArray([Color("#33265a"), Color("#241d47"), Color("#191536"), Color("#191536")])
	var tex := GradientTexture2D.new()
	tex.gradient = fade
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 256
	tex.height = 256
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture = tex
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * (maxf(room_size.x, room_size.y) * 3.4)
	var ground := MeshInstance3D.new()
	ground.name = "Surround"
	ground.mesh = plane
	ground.material_override = mat
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ground.position = Vector3(room_size.x * 0.5, -0.08, room_size.y * 0.5)
	add_child(ground)

## Rain on the glass. A `RainPane*` marker in the room's scene says where a
## window is and (by its scale) how big; the weather is the server's and this
## only draws it. Not a light.
func _build_rain_panes() -> void:
	for node in find_children("RainPane*", "Marker3D", true, false):
		var quad := MeshInstance3D.new()
		quad.name = "Rain"
		quad.mesh = QuadMesh.new()
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://game3d/rain_pane.gdshader")
		quad.material_override = mat
		quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(quad)
		_rain_panes.append(mat)
		# A window that is boarded until a milestone glazes it has no glass to
		# rain on until then: the marker names the flag (read-only).
		if node.has_meta("needs_flag"):
			var flag := String(node.get_meta("needs_flag"))
			quad.visible = WorldState.has_flag(flag)
			EventBus.flag_changed.connect(func(f: String, v: bool) -> void:
				if f == flag:
					quad.visible = v)
	if _rain_panes.is_empty():
		return
	EventBus.weather_changed.connect(_on_weather_for_panes)
	_set_pane_rain(_pane_rain_for(String(WorldState.weather.get("kind", "clear"))))

func _pane_rain_for(kind: String) -> float:
	return float({"rain": 0.75, "gale": 1.0}.get(kind, 0.0))

func _on_weather_for_panes(kind: String) -> void:
	var tween := create_tween()
	tween.tween_method(_set_pane_rain, _pane_rain, _pane_rain_for(kind), 6.0)

func _set_pane_rain(amount: float) -> void:
	_pane_rain = amount
	for mat in _rain_panes:
		mat.set_shader_parameter("amount", amount)
	if is_equal_approx(amount, _pane_rain_for(String(WorldState.weather.get("kind", "clear")))):
		print("%.3f [%s] rain on the glass: %.2f on %d panes" % [
			Time.get_unix_time_from_system(), room_id, amount, _rain_panes.size(),
		])

## The painted look indoors (DESIGN §6). Furniture that has a painted twin is
## stood in for; the shell and everything else gets painted wood and stone.
const PAINT_FURNITURE := {
	"bed": ["painted_bed", 1.0, 0.0], "workbench": ["painted_workbench", 1.0, 0.0],
	"stove": ["painted_stove", 1.25, 0.0],
}

func _painted_look() -> void:
	var model := get_node_or_null("Model") as Node3D
	if model == null:
		return
	for key: String in PAINT_FURNITURE:
		var part := model.find_child(key, true, false) as Node3D
		if part != null:
			var spec: Array = PAINT_FURNITURE[key]
			PaintedLook.stand_in(model, [part], spec[0], spec[1], deg_to_rad(float(OS.get_environment("TURN_" + key.to_upper())) + spec[2]))
	var cold := model.find_child("hearth_cold", true, false) as Node3D
	var lit := model.find_child("hearth_lit", true, false) as Node3D
	if cold != null and lit != null:
		var h := PaintedLook.stand_in(model, [cold, lit], "painted_hearth", 1.0, deg_to_rad(float(OS.get_environment("TURN_HEARTH"))))
		if h != null:
			PaintedLook.ember(lit, h.global_position + Vector3(0, 0.45, 0.25), Vector2(0.7, 0.5))
	for spec: Array in [["board", "painted_board", 1.0], ["stairs_broken", "painted_stairs_broken", 0.4], ["stairs_fixed", "painted_stairs", 0.4]]:
		var state_part := model.find_child(String(spec[0]), true, false) as Node3D
		if state_part != null:
			var made := PaintedLook.stand_in_child(state_part, String(spec[1]), float(spec[2]), deg_to_rad(float(OS.get_environment("TURN_" + String(spec[0]).to_upper()))))
			if made != null and String(spec[0]).begins_with("stairs"):
				made.position.z -= 2.1    # up against the north-east wall, clear of the bed
	var crank := get_node_or_null("Actors/crank/Model") as Node3D
	if crank != null:
		PaintedLook.stand_in_child(crank, "painted_crank", 2.0, deg_to_rad(float(OS.get_environment("TURN_CRANK"))))
	PaintedLook.paint_leftovers(self)
	PaintedLook.dress(self, _camera)
	_camera.near_size = 9.0
	_camera.far_size = 9.0
	var env := (find_children("*", "WorldEnvironment", true, false)[0] as WorldEnvironment).environment
	env.ambient_light_color = Color(0.66, 0.58, 0.62)
	env.ambient_light_energy = 1.7
	for l: DirectionalLight3D in find_children("*", "DirectionalLight3D", true, false):
		l.light_color = Color(0.86, 0.78, 0.8)
		l.light_energy = 1.3
		l.shadow_opacity = 0.7

## The room's own fires first; then keeper A's lantern, then keeper B's, while
## there is room among the three.
func _budget_lights() -> void:
	var fixed := 0
	for node in find_children("*", "OmniLight3D", true, false):
		var l := node as OmniLight3D
		if l.is_visible_in_tree() and not (l.get_parent() is Node3D and l.get_parent().get_parent() is Keeper3D):
			fixed += 1
	var room_left := 3 - fixed
	for slot in [Command.SLOT_A, Command.SLOT_B]:
		var keeper := keeper_for(slot)
		if keeper == null:
			continue
		keeper.indoors = true
		keeper.lantern_allowed = room_left > 0
		if keeper.has_lantern() and room_left > 0:
			room_left -= 1
	var lit: PackedStringArray = []
	for node in find_children("*", "OmniLight3D", true, false):
		var l := node as OmniLight3D
		if l.is_visible_in_tree():
			lit.append(String(l.get_parent().get_parent().name) if l.get_parent().get_parent() is Keeper3D else String(l.name))
	print("%.3f [%s] warm lights: %d (%s)" % [
		Time.get_unix_time_from_system(), room_id, lit.size(), ", ".join(lit),
	])
