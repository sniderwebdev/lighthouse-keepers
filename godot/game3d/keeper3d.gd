extends CharacterBody3D
class_name Keeper3D
## Keeper — one of the world's two identities, in the 3D world.
##
## The same rules as Keeper, which this replaces room by room: a LOCAL keeper
## reads a pad and publishes its pose at 10Hz, a REMOTE one replays poses from the
## other connection, and nothing here touches shared state. Anything the world is
## held to goes through Net.send_command().
##
## A pose is still two numbers. The keeper walks on the ground plane (x east,
## z south); height is looked up from the world's ground profile, never sent and
## never simulated — there is no jumping and nothing to fall off.

## Tuning.walk_speed is in the 2D game's pixels per second and is a FEEL value
## (CLAUDE.md Testing law), so it is converted here rather than re-chosen: a
## keeper was 24 px tall and is now about one metre.
const PX_PER_M := 24.0
const ACCEL := 25.0        ## m/s², the old 600 px/s² in metres
const DECEL := 37.5
const SOAKED_SPEED_SCALE := 0.5
const CATCH_DIP := 0.45
## How much slower two keepers walk with something heavy between them. A FEEL
## value and a first guess (M14); a playtest owns it.
const CARRY_SPEED_SCALE := 0.6

const POSE_HZ := 10.0
const POSE_INTERVAL := 1.0 / POSE_HZ
const INTERP_DELAY := 0.15
const RESYNC_RATE := 2.0
const POSE_BUFFER_MAX := 16

## Metres per full stride. A property of the model, so the feet never skate
## whatever a playtest does to walk speed.
const STRIDE := 0.9
const LEG_SWING := 0.65
const ARM_SWING := 0.4
const BOB := 0.035
## How the walk is drawn (not how fast anyone moves): lead's values, by eye.
const GAIT_EASE := 6.0
const FOOT_LIFT := 0.07
const WADDLE := 0.085
const TWIST := 0.12
const BREATH := 0.018
const TURN_RATE := 14.0
const GATHER_HOLD := 0.32
const GATHER_LEAN := 0.5
const HOLD_SECONDS := 0.2

## The light a keeper carries. It grows as the sky darkens, so high water is when
## the two of you read most clearly as the only warm things on the shore
## (DESIGN §6: you find the human thing by finding the warmth).
const LANTERN_COLOR := Color("#ffd97a")
const LANTERN_DAY := 0.25
const LANTERN_NIGHT := 2.6
const LANTERN_RANGE := 6.5

const MODELS := {
	Command.SLOT_A: "res://assets/models/keeper_a.glb",
	Command.SLOT_B: "res://assets/models/keeper_b.glb",
}

@export var slot: String = Command.SLOT_A
@export var input_prefix: String = ""
@export var is_local: bool = false
@export var room: String = ""

## Set by the world: where to stand when the water sets you down, and how high
## the ground is under a point.
var safe_return := Vector3.ZERO
var ground_y: Callable = func(_x: float, _z: float) -> float: return 0.0

var facing: int = 6          ## 8-dir index, counter-clockwise from east
var is_soaked := false

## A generated keeper (DESIGN 6b) arrives rigged, with its clips; what it is
## doing picks the clip. FEEL VALUES below are the lead's first guesses.
const CLIP_IDLE := "Idle"
const CLIP_WALK := "Casual_Walk_inplace"
const CLIP_CARRY := "Carry_Heavy_Object_Walk_inplace"
const CLIP_SIT := "Chair_Sit_Idle_M"
const CLIP_GATHER := "Collect_Object"
const CLIP_BLEND := 0.18
const WALK_CLIP_SPEED := 1.25    ## m/s at which the walk clip's feet match the ground
const GATHER_CLIP_SECONDS := 0.8
const GATHER_CLIP_RATE := 2.2
const INK_GROW := 0.035
const LANTERN_MODEL := "res://assets/models/lantern.glb"
const HAND_BONES := {Command.SLOT_A: "RightHand", Command.SLOT_B: "LeftHand"}

var _model: Node3D
var _anim: AnimationPlayer
var _clip := ""
var _gather_clip := 0.0
var _hand: BoneAttachment3D
var _hand_lantern: Node3D
var _body: Node3D
var _leg_l: Node3D
var _leg_r: Node3D
var _arm_l: Node3D
var _arm_r: Node3D
var _body_rest := Vector3.ZERO
var _leg_rest_l := Vector3.ZERO
var _leg_rest_r := Vector3.ZERO
var _gait := 0.0
var _breath := 0.0
## The scarf's tail, hinged at the neck. The wind takes it; nothing else does.
var _scarf: MeshInstance3D
var _scarf_rest := Basis.IDENTITY
var _scarf_dir := Vector3.DOWN
var _gust := 0.0
var _lantern: OmniLight3D
var _second_lantern: Node3D
var _darkness := 0.0
const SECOND_LANTERN_FLAG := "second_lantern"
var _interactor: Interactor3D
## World metres per font pixel at the closest outdoor framing.
const PROMPT_PIXEL := 0.0065
var _prompt: Label3D

var _ui_blocked := false
var _hold_timer := 0.0
var _hold_fired := false
var _interact_latched := false
var _pose_timer := 0.0
var _last_sent := Vector2.INF
var _buffer: Array[Dictionary] = []
var _play_head := 0.0
var _has_pose := false
var _elsewhere := false
var _walked := 0.0
var _gather_hold := 0.0
var _yaw := 0.0
var _dip: Tween
var _carrying: Dictionary = {}
## The boat this keeper is sitting in, if any (told by Boat3D, from the world).
var aboard: Boat3D = null
## Where a mirror was last shown to be, before anything seated it elsewhere.
var mirror_at := Vector2.ZERO
var _lantern_rest := Vector3.ZERO   ## object_id -> true while this keeper is mid-carry

func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	_build()
	if not is_local:
		EventBus.keeper_pose_received.connect(_on_pose_received)
		EventBus.keeper_presence_changed.connect(_on_presence_changed)
	EventBus.keeper_caught.connect(_on_caught)
	EventBus.keeper_released.connect(_on_released)
	EventBus.ui_modal_changed.connect(_on_ui_modal_changed)
	EventBus.ambient_changed.connect(_on_ambient_changed)
	EventBus.flag_changed.connect(_on_flag_changed)
	EventBus.sfx_requested.connect(_on_sfx_requested)
	EventBus.node_changed.connect(_on_node_taken)
	_interactor.target_changed.connect(_on_target_changed)
	_settle()
	_update_visibility()

## Built in code rather than in a scene so the model can be swapped by replacing
## a .glb and nothing else: this only asks the file for five parts by name.
func _build() -> void:
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.3
	capsule.height = 3.0      # tall on purpose: height never lets you past a wall
	shape.shape = capsule
	shape.position.y = 1.0
	add_child(shape)

	_model = (load(MODELS[slot]) as PackedScene).instantiate()
	add_child(_model)
	var players := _model.find_children("*", "AnimationPlayer", true, false)
	if not players.is_empty():
		_anim = players[0] as AnimationPlayer
		for clip in [CLIP_IDLE, CLIP_WALK, CLIP_CARRY, CLIP_SIT]:
			if _anim.has_animation(clip):
				_anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
		_outline()
		_hang_lantern()
	_body = _model.find_child("body", true, false)
	_leg_l = _model.find_child("leg_l", true, false)
	_leg_r = _model.find_child("leg_r", true, false)
	_arm_l = _model.find_child("arm_l", true, false)
	_arm_r = _model.find_child("arm_r", true, false)
	if _body != null:
		_body_rest = _body.position
	if _leg_l != null:
		_leg_rest_l = _leg_l.position
	if _leg_r != null:
		_leg_rest_r = _leg_r.position
	_scarf = _model.find_child("scarf", true, false) as MeshInstance3D
	if _scarf != null:
		_scarf_rest = _scarf.basis.orthonormalized()
		var hang := _scarf.get_aabb().get_center()
		_scarf_dir = hang.normalized() if hang.length() > 0.01 else Vector3.DOWN
	# The ink hull is a line, not a thing: it must not cast a second, fatter
	# shadow under the keeper.
	for node in _model.find_children("*_ink", "MeshInstance3D", true, false):
		(node as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	_lantern = OmniLight3D.new()
	_lantern.light_color = LANTERN_COLOR
	_lantern.omni_range = LANTERN_RANGE
	_lantern.omni_attenuation = 1.4
	_lantern.light_energy = LANTERN_DAY
	_lantern.shadow_enabled = slot == Command.SLOT_A
	_lantern.position = Vector3(0.31, 0.55, 0.5) if slot == Command.SLOT_A else Vector3(-0.33, 0.5, 0.3)
	_lantern_rest = _lantern.position
	_model.add_child(_lantern)
	# Keeper B has no light of her own until the two of them have carried
	# Elio's sea chest home; his second lantern is in it (CONTENT.md).
	_second_lantern = _model.find_child("second_lantern", true, false) as Node3D
	if _second_lantern == null and slot == Command.SLOT_B:
		_second_lantern = _hand_lantern
	_apply_lantern()

	_interactor = Interactor3D.new()
	var reach := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 1.9
	reach.shape = sphere
	_interactor.add_child(reach)
	_interactor.position.y = 0.6
	add_child(_interactor)

	_prompt = Label3D.new()
	_prompt.top_level = true
	_prompt.visible = false
	_prompt.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_prompt.no_depth_test = true
	_prompt.shaded = false
	_prompt.font_size = 40
	_prompt.outline_size = 10
	_prompt.pixel_size = PROMPT_PIXEL
	_prompt.modulate = Color("#ece2d0")
	_prompt.outline_modulate = Color("#1f1b29")
	add_child(_prompt)

func _physics_process(delta: float) -> void:
	if is_local:
		_drive(delta)
	else:
		_replay(delta)
	if aboard != null:
		velocity = Vector3.ZERO   # sitting: carried, not walking
	_walked += Vector2(velocity.x, velocity.z).length() * delta
	if _gather_hold > 0.0:
		_gather_hold = maxf(0.0, _gather_hold - delta)
	_animate(delta)

func plane_position() -> Vector2:
	return Vector2(global_position.x, global_position.z)

## Which way the keeper is looking, on the ground plane (x east, y south).
func facing_vector() -> Vector2:
	var angle := float(facing) * TAU / 8.0
	return Vector2(cos(angle), -sin(angle))

## Told by the thing being carried (Carryable3D), from what the world said.
func set_carrying(object_id: String, carrying: bool, speed_scale: float = CARRY_SPEED_SCALE) -> void:
	if carrying:
		_carrying[object_id] = speed_scale
	else:
		_carrying.erase(object_id)

func is_carrying() -> bool:
	return not _carrying.is_empty()

# --- in the boat ---

func set_aboard(boat: Boat3D) -> void:
	aboard = boat
	velocity = Vector3.ZERO
	_last_sent = Vector2.INF
	_on_target_changed(_interactor.target)

## What this keeper's stick is asking for (the boat reads it for the rower).
func steer() -> Vector2:
	if _ui_blocked or not is_local:
		return Vector2.ZERO
	var wish := Input.get_vector(
		input_prefix + "move_left", input_prefix + "move_right",
		input_prefix + "move_up", input_prefix + "move_down",
	)
	return wish.normalized() if wish.length() > 1.0 else wish

func face_along(dir: Vector2) -> void:
	if dir != Vector2.ZERO:
		facing = _facing_from(dir)

## Stepping off: the one time something other than the stick moves a keeper
## it drives. Presentation, like every position.
func step_to(at: Vector2) -> void:
	position = Vector3(at.x, 0.0, at.y)
	velocity = Vector3.ZERO
	_settle()
	_last_sent = Vector2.INF

## Hold the light somewhere other than the hand (the boat's bow bracket);
## null puts it back. The same light, moved: nothing is added.
func lantern_at(where: Variant) -> void:
	if _lantern == null:
		return
	if where == null:
		_lantern.position = _lantern_rest
	else:
		_lantern.global_position = where

## Couch drop-in: a mirror becomes somebody's keeper. One-way, as in Keeper.
func become_local(prefix: String) -> void:
	if is_local:
		return
	is_local = true
	input_prefix = prefix
	if EventBus.keeper_pose_received.is_connected(_on_pose_received):
		EventBus.keeper_pose_received.disconnect(_on_pose_received)
	if EventBus.keeper_presence_changed.is_connected(_on_presence_changed):
		EventBus.keeper_presence_changed.disconnect(_on_presence_changed)
	_buffer.clear()
	_has_pose = true
	_elsewhere = false
	_update_visibility()
	_on_target_changed(_interactor.target)

# --- local: read the pad, move, publish ---

func _drive(delta: float) -> void:
	if aboard != null:
		# Seated: the boat carries this keeper. The button still works, and the
		# world still hears where they are — the boat's place, for both seats.
		_pose_timer += delta
		if _pose_timer >= POSE_INTERVAL:
			_pose_timer = 0.0
			_publish_pose()
		_read_interact(delta)
		_place_prompt()
		return
	var wish := Vector2.ZERO
	if not _ui_blocked:
		wish = Input.get_vector(
			input_prefix + "move_left", input_prefix + "move_right",
			input_prefix + "move_up", input_prefix + "move_down",
		)
	if wish.length() > 1.0:
		wish = wish.normalized()

	var speed := Tuning.get_value("walk_speed") / PX_PER_M * (SOAKED_SPEED_SCALE if is_soaked else 1.0)
	for held: Variant in _carrying.values():
		speed *= float(held)
	var wanted := Vector3(wish.x, 0.0, wish.y) * speed
	var rate := ACCEL if wish != Vector2.ZERO else DECEL
	velocity = velocity.move_toward(wanted, rate * delta)
	velocity.y = 0.0
	move_and_slide()
	_settle()

	if wish != Vector2.ZERO:
		facing = _facing_from(wish)

	_pose_timer += delta
	if _pose_timer >= POSE_INTERVAL:
		_pose_timer = 0.0
		_publish_pose()

	_read_interact(delta)
	_place_prompt()

## Feet on the ground, wherever the ground is.
func _settle() -> void:
	position.y = float(ground_y.call(position.x, position.z))

func _read_interact(delta: float) -> void:
	var reachable: Interactable3D = aboard if aboard != null else _interactor.target
	if _ui_blocked or reachable == null or not reachable.can_interact():
		_hold_timer = 0.0
		_hold_fired = false
		return
	var action := input_prefix + "interact"
	if _interact_latched:
		# "Just pressed" as well as "pressed": a tap that closed a panel and was
		# let go before the next physics tick still reads as just-pressed on
		# that tick, and would reopen the thing it had just closed.
		if Input.is_action_pressed(action) or Input.is_action_just_pressed(action):
			return
		_interact_latched = false
	if not reachable.requires_hold():
		if Input.is_action_just_pressed(action):
			reachable.interact(self)
		return
	if Input.is_action_pressed(action):
		if not _hold_fired:
			_hold_timer += delta
			if _hold_timer >= HOLD_SECONDS:
				_hold_fired = true
				reachable.interact(self)
	else:
		_hold_timer = 0.0
		_hold_fired = false

func _publish_pose() -> void:
	var here := aboard.plane_position() if aboard != null else plane_position()
	if here.is_equal_approx(_last_sent):
		return
	_last_sent = here
	Net.send_pose(slot, here, facing, room)

# --- remote: replay what arrived ---

func _on_pose_received(
	p_slot: String, pos: Vector2, p_facing: int, sent_at: float, p_room: String,
) -> void:
	if p_slot != slot:
		return
	if p_room != room:
		if not _elsewhere:
			_elsewhere = true
			print("%.3f [presence] %s is elsewhere (%s)" % [Time.get_unix_time_from_system(), slot, p_room])
			_update_visibility()
		return
	if _elsewhere:
		_elsewhere = false
		print("%.3f [presence] %s is here again (%s)" % [Time.get_unix_time_from_system(), slot, p_room])
		_update_visibility()
	if not _buffer.is_empty() and sent_at <= float(_buffer[-1]["st"]):
		return
	_buffer.append({"st": sent_at, "pos": pos, "f": p_facing})
	if _buffer.size() > POSE_BUFFER_MAX:
		_buffer.pop_front()
	if not _has_pose:
		_has_pose = true
		_play_head = sent_at - INTERP_DELAY
		_set_pose(pos, p_facing)
		_update_visibility()

func _replay(delta: float) -> void:
	if not _has_pose or _buffer.is_empty():
		velocity = Vector3.ZERO
		return
	var newest := float(_buffer[-1]["st"])
	_play_head += delta
	var target := newest - INTERP_DELAY
	_play_head = lerpf(_play_head, target, clampf(delta * RESYNC_RATE, 0.0, 1.0))
	_play_head = minf(_play_head, newest)
	while _buffer.size() >= 2 and float(_buffer[1]["st"]) <= _play_head:
		_buffer.pop_front()
	var before := plane_position()
	var from: Dictionary = _buffer[0]
	if _buffer.size() == 1:
		_set_pose(from["pos"], int(from["f"]))
	else:
		var to: Dictionary = _buffer[1]
		var span := float(to["st"]) - float(from["st"])
		var alpha := 1.0 if span <= 0.0 else clampf((_play_head - float(from["st"])) / span, 0.0, 1.0)
		_set_pose((from["pos"] as Vector2).lerp(to["pos"] as Vector2, alpha), int(to["f"]))
	# A mirror has no velocity of its own; give it one so it walks rather than
	# glides. Derived from what it actually moved, so it cannot disagree.
	var moved := (plane_position() - before) / maxf(delta, 0.0001)
	velocity = Vector3(moved.x, 0.0, moved.y)

func _set_pose(pos: Vector2, p_facing: int) -> void:
	mirror_at = pos
	position.x = pos.x
	position.z = pos.y
	_settle()
	facing = p_facing

# --- how it moves ---

## The scarf swings from where it hangs toward where the wind is going, and
## flutters. Indoors there is no weather and it hangs still. Presentation only.
## The ink line on a generated keeper: a second pass on its own skinned mesh,
## grown a little and turned inside out. An ordinary material, not a shader.
func _outline() -> void:
	var ink := StandardMaterial3D.new()
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.albedo_color = Color("#1f1b29")
	ink.cull_mode = BaseMaterial3D.CULL_FRONT
	ink.grow = true
	ink.grow_amount = INK_GROW
	var count := 0
	for node in _model.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		for i in mesh.mesh.get_surface_count():
			var skin := mesh.get_active_material(i).duplicate() as BaseMaterial3D
			if skin == null:
				continue
			skin.cull_mode = BaseMaterial3D.CULL_BACK
			skin.roughness = 1.0
			skin.metallic = 0.0
			skin.next_pass = ink
			mesh.set_surface_override_material(i, skin)
			count += 1
	print("%.3f [ink] %s outlined (%d surfaces)" % [Time.get_unix_time_from_system(), slot, count])

## The lantern in the hand: a prop on the hand bone. It hangs plumb whatever
## the hand is doing (see _animate). The light itself is `_lantern`, as before.
func _hang_lantern() -> void:
	var skeletons := _model.find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty():
		return
	var skeleton := skeletons[0] as Skeleton3D
	var bone := -1
	for i in skeleton.get_bone_count():
		if skeleton.get_bone_name(i).ends_with(HAND_BONES[slot]):
			bone = i
			break
	if bone < 0:
		return
	_hand = BoneAttachment3D.new()
	skeleton.add_child(_hand)
	_hand.bone_idx = bone
	_hand_lantern = (load(LANTERN_MODEL) as PackedScene).instantiate()
	_hand_lantern.top_level = true
	_hand.add_child(_hand_lantern)

func _play(clip: String, rate: float) -> void:
	if not _anim.has_animation(clip):
		return
	if clip != _clip:
		_clip = clip
		_anim.play(clip, CLIP_BLEND)
	_anim.speed_scale = rate

func _animate_rig(speed: float) -> void:
	if aboard != null:
		_play(CLIP_SIT, 1.0)
	elif is_carrying():
		# Standing with the load, the carry clip holds its pose.
		_play(CLIP_CARRY, clampf(speed / (WALK_CLIP_SPEED * 0.6), 0.0, 1.6))
	elif speed > 0.08:
		_play(CLIP_WALK, clampf(speed / WALK_CLIP_SPEED, 0.35, 1.8))
	elif _gather_clip > 0.0:
		_play(CLIP_GATHER, GATHER_CLIP_RATE)
	else:
		_play(CLIP_IDLE, 1.0)
	if _hand_lantern != null:
		_hand_lantern.global_transform = Transform3D(Basis(Vector3.UP, _yaw), _hand.global_position)

func _blow(delta: float) -> void:
	if _scarf == null:
		return
	var rig := get_tree().get_first_node_in_group("weather_rig") as WeatherRig
	var want := _scarf_rest
	if rig != null:
		var w := rig.wind
		_gust += delta * lerpf(5.0, 14.0, w)
		var parent := _scarf.get_parent() as Node3D
		var to := (parent.global_transform.basis.orthonormalized().inverse() * Vector3(rig.wind_dir.x, 0.0, rig.wind_dir.y)).normalized()
		var axis := _scarf_dir.cross(to)
		var cross := axis.length()
		var swing := w * 0.95 * cross + w * 0.32 * sin(_gust) * sin(_gust * 0.37 + 1.3)
		if cross < 0.05:
			axis = Vector3.RIGHT
		want = Basis(axis.normalized(), swing) * _scarf_rest
	_scarf.basis = _scarf.basis.orthonormalized().slerp(want, clampf(delta * 8.0, 0.0, 1.0))

func _animate(delta: float) -> void:
	_blow(delta)
	# Turn toward the facing rather than snapping to it. Facing itself stays
	# eight-way — that is what the interactor and the wire use.
	var dir := facing_vector()
	var want := atan2(dir.x, dir.y)
	_yaw = lerp_angle(_yaw, want, clampf(delta * TURN_RATE, 0.0, 1.0))
	_model.rotation.y = _yaw

	var speed := Vector2(velocity.x, velocity.z).length()
	if _anim != null:
		_gather_clip = maxf(0.0, _gather_clip - delta)
		_animate_rig(speed)
		return
	# The gait eases in and out: a keeper settles to a stop, they do not freeze
	# mid-stride. Presentation only — where they are is `velocity`'s business.
	_gait = move_toward(_gait, clampf(speed / 1.2, 0.0, 1.0), delta * GAIT_EASE)
	var amp := _gait
	var phase := _walked / STRIDE * TAU
	var swing := sin(phase) * amp
	# A foot comes off the ground while its leg swings forward.
	var lift := cos(phase) * amp
	if _leg_l != null:
		_leg_l.rotation.x = swing * LEG_SWING
		_leg_l.position.y = _leg_rest_l.y + maxf(lift, 0.0) * FOOT_LIFT
	if _leg_r != null:
		_leg_r.rotation.x = -swing * LEG_SWING
		_leg_r.position.y = _leg_rest_r.y + maxf(-lift, 0.0) * FOOT_LIFT
	if is_carrying():
		# Both arms out to the load; the legs still walk.
		if _arm_l != null:
			_arm_l.rotation.x = lerpf(_arm_l.rotation.x, -1.1, clampf(delta * 12.0, 0.0, 1.0))
		if _arm_r != null and slot != Command.SLOT_A:
			_arm_r.rotation.x = lerpf(_arm_r.rotation.x, -1.1, clampf(delta * 12.0, 0.0, 1.0))
	elif _arm_l != null:
		_arm_l.rotation.x = -swing * ARM_SWING
	if _arm_r != null and not (is_carrying() and slot != Command.SLOT_A):
		# Keeper A's right arm is holding a lantern out; it sways, it does not swing.
		_arm_r.rotation.x = swing * (0.08 if slot == Command.SLOT_A else ARM_SWING)
	if _body != null:
		var lean := 0.0
		if _gather_hold > 0.0:
			lean = GATHER_LEAN * sin(PI * (1.0 - _gather_hold / GATHER_HOLD))
		# A load pulls the shoulders back; an empty-handed walk leans into it.
		var carry_lean := -0.1 if is_carrying() else amp * 0.06
		_body.rotation.x = lerpf(_body.rotation.x, lean + carry_lean, clampf(delta * 18.0, 0.0, 1.0))
		_body.position.y = _body_rest.y + absf(sin(phase)) * BOB * amp
		# The weight goes over the standing foot, and the shoulders turn against
		# the hips: a waddle, which is what a round keeper in a long coat has.
		_body.rotation.z = -swing * WADDLE
		_body.rotation.y = swing * TWIST
		# Standing still, they breathe.
		_breath += delta
		var breathe := 1.0 + sin(_breath * 1.9 + (0.0 if slot == Command.SLOT_A else 1.4)) * BREATH * (1.0 - amp)
		_body.scale = Vector3(1.0, breathe, 1.0)

func _on_ambient_changed(ambient: Color) -> void:
	var value := maxf(ambient.r, maxf(ambient.g, ambient.b))
	var darkness := clampf(inverse_lerp(DuskRamp.DAY_VALUE, DuskRamp.NIGHT_VALUE, value), 0.0, 1.0)
	_darkness = darkness
	_apply_lantern()
	print("%.3f [warmth] %s ambient_v=%.3f lantern=%.2f" % [
		Time.get_unix_time_from_system(), slot, value, _lantern.light_energy,
	])

func has_lantern() -> bool:
	return slot == Command.SLOT_A or WorldState.has_flag(SECOND_LANTERN_FLAG)

## A room with its own fires may ask a keeper to carry theirs unlit (the law is
## three warm lights). The lantern is still in their hand; it just is not lit.
## Indoors it is always night enough for a lantern to matter.
var indoors := false

var lantern_allowed := true:
	set(value):
		lantern_allowed = value
		if _lantern != null:
			_apply_lantern()

func _apply_lantern() -> void:
	var lit := has_lantern()
	_lantern.visible = lit and lantern_allowed
	_lantern.light_energy = lerpf(LANTERN_DAY, LANTERN_NIGHT, 1.0 if indoors else _darkness)
	if _second_lantern != null:
		_second_lantern.visible = lit

func _on_flag_changed(flag: String, _value: bool) -> void:
	if flag == SECOND_LANTERN_FLAG:
		_apply_lantern()
		if slot == Command.SLOT_B:
			print("%.3f [warmth] keeper_b lantern %s" % [
				Time.get_unix_time_from_system(), "LIT" if has_lantern() else "none",
			])

# --- reaching for things ---

func _on_ui_modal_changed(open: bool) -> void:
	_ui_blocked = open
	if not open and Input.is_action_pressed(input_prefix + "interact"):
		_interact_latched = true
	if open:
		_prompt.visible = false
	elif _interactor.target != null:
		_on_target_changed(_interactor.target)

func _on_target_changed(target: Interactable3D) -> void:
	if aboard != null:
		target = aboard
	# A prompt says what YOUR button will do; a mirror has no button here.
	if not is_local or target == null:
		_prompt.visible = false
		return
	_prompt.text = target.prompt_for(self)
	_prompt.visible = true
	_place_prompt()

func _place_prompt() -> void:
	var target: Interactable3D = aboard if aboard != null else _interactor.target
	if target == null or not _prompt.visible:
		return
	_prompt.text = target.prompt_for(self)
	_prompt.global_position = target.prompt_position()
	# The camera backs off as the keepers separate; the words must not shrink
	# with the world. Hold the prompt at the size it has at the closest framing.
	var cam := get_viewport().get_camera_3d()
	if cam != null and cam.projection == Camera3D.PROJECTION_ORTHOGONAL:
		_prompt.pixel_size = PROMPT_PIXEL * cam.size / KeeperCamera3D.NEAR_SIZE

func _on_node_taken(_node_id: String, ready_now: bool) -> void:
	if not ready_now:
		_gather_hold = GATHER_HOLD
		_gather_clip = GATHER_CLIP_SECONDS

func _on_sfx_requested(id: String) -> void:
	if id == "craft":
		_gather_hold = GATHER_HOLD
		_gather_clip = GATHER_CLIP_SECONDS

# --- caught by the water ---

## The server confirmed this keeper was caught. Both clients play the dip; only
## the client that drives the keeper moves it. Nothing is lost (DESIGN §1).
func _on_caught(p_slot: String, _slow_seconds: float) -> void:
	if p_slot != slot:
		return
	is_soaked = true
	if is_local:
		velocity = Vector3.ZERO
		_last_sent = Vector2.INF
	if _dip != null and _dip.is_valid():
		_dip.kill()
	_dip = create_tween()
	_dip.tween_property(_model, "scale", Vector3(1.0, 0.05, 1.0), CATCH_DIP)
	_dip.tween_callback(_return_to_safety)
	_dip.tween_property(_model, "scale", Vector3.ONE, CATCH_DIP)

func _on_released(p_slot: String) -> void:
	if p_slot == slot:
		is_soaked = false

func _return_to_safety() -> void:
	if not is_local:
		return
	position.x = safe_return.x
	position.z = safe_return.z
	_settle()
	_publish_pose()

# --- presence ---

func _on_presence_changed(p_slot: String, _present: bool) -> void:
	if p_slot == slot:
		_update_visibility()

func _update_visibility() -> void:
	visible = is_local or (
		WorldState.presence.get(slot, false) and _has_pose and not _elsewhere
	)

func _facing_from(dir: Vector2) -> int:
	var angle := atan2(-dir.y, dir.x)
	return int(round(angle / (TAU / 8.0))) & 7
