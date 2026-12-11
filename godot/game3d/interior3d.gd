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

func _ready() -> void:
	super()
	_camera.near_size = frame_size
	_camera.far_size = frame_size
	_build_light()
	EventBus.flag_changed.connect(func(_f: String, _v: bool) -> void: _budget_lights.call_deferred())
	EventBus.ambient_changed.emit(DuskRamp.ambient_for(_clock.t))
	_budget_lights.call_deferred()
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
