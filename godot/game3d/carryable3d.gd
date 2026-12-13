extends Interactable3D
class_name Carryable3D
## Something too heavy for one keeper (DESIGN §5: two-person jobs).
##
## Each takes an end. While both hold, it rides between them; whoever lets go
## sets it down; pull too far apart and it is set down for you. It is never
## lost. All of that is the SERVER's (match_handler.ts, CARRYABLES): this node
## sends "take an end" / "let go" and draws what WorldState.carry says. While
## lifted it is drawn between the two keepers on this screen — presentation —
## and where it comes to rest is whatever the world answers.

@export var object_id: String = ""
## What the button says before anyone has hold of it.
@export var take_text: String = "Take an end"
## How near a keeper must stand. A long thing is taken from further off.
@export var take_reach := 2.0

const LIFT_HEIGHT := 0.55
## Moved by one keeper alone (the world says which things allow it): it goes
## ahead of them, and slowly. Feel values, the lead's first guess.
const SOLO_AHEAD := 1.4        ## mirrors CARRY_SOLO_AHEAD in match_handler.ts
const SOLO_SPEED_SCALE := 0.3
const SOLO_LIFT := 0.12
const FOLLOW := 14.0
const SLOTS: Array[String] = [Command.SLOT_A, Command.SLOT_B]

var _world: PlayableWorld3D
var _body_shape: CollisionShape3D
var _model: Node3D
var _was_lifted := false

func _ready() -> void:
	super()
	reach = take_reach
	prompt_height = 1.5
	var up: Node = get_parent()
	while up != null and not (up is PlayableWorld3D):
		up = up.get_parent()
	_world = up as PlayableWorld3D
	_body_shape = get_node_or_null("Body/Shape") as CollisionShape3D
	_model = get_node_or_null("Model") as Node3D
	EventBus.carry_changed.connect(_on_carry_changed)
	# A thing that is not there yet (a boat still being built) is not in the way.
	visibility_changed.connect(_refresh_body)
	_refresh_body.call_deferred()
	_snap_to_rest()
	# The join snapshot arrived before this node existed; say what it found, the
	# same way a later change would.
	if not _state().is_empty():
		_on_carry_changed(object_id)

func _state() -> Dictionary:
	return WorldState.carry.get(object_id, {})

func holders() -> Array:
	return _state().get("held", [])

func is_solo() -> bool:
	return bool(_state().get("solo", false))

func is_lifted() -> bool:
	return holders().size() == 2 or (is_solo() and holders().size() == 1)

func is_placed() -> bool:
	return bool(_state().get("placed", false))

func can_interact() -> bool:
	return not is_placed() and not _state().is_empty() and is_visible_in_tree()

func prompt_for(keeper: Keeper3D) -> String:
	var text := take_text
	if holders().has(keeper.slot):
		text = "Set it down" if is_lifted() else "Let go — it takes two"
	elif holders().size() == 1:
		text = "Take the other end"
	return ButtonGlyphs.prompt("interact", text)

func interact(keeper: Keeper3D) -> void:
	var hold := not holders().has(keeper.slot)
	Net.send_command(Command.carry_assist(object_id, keeper.slot, hold))
	print("%.3f [carry] %s %s %s" % [
		Time.get_unix_time_from_system(), keeper.slot, "takes an end of" if hold else "lets go of", object_id,
	])

func _on_carry_changed(p_id: String) -> void:
	if p_id != object_id:
		return
	var s := _state()
	print("%.3f [carry] %s at %.2f,%.2f held=[%s] placed=%s" % [
		Time.get_unix_time_from_system(), object_id, float(s.get("x", 0.0)), float(s.get("z", 0.0)),
		", ".join(PackedStringArray(holders())), str(is_placed()),
	])
	if _world != null:
		for slot in SLOTS:
			var keeper := _world.keeper_for(slot)
			if keeper != null:
				keeper.set_carrying(
					object_id, is_lifted() and holders().has(slot),
					SOLO_SPEED_SCALE if holders().size() == 1 else Keeper3D.CARRY_SPEED_SCALE,
				)
	_refresh_body()

func _refresh_body() -> void:
	if _body_shape != null:
		_body_shape.set_deferred("disabled", is_lifted() or not is_visible_in_tree())

func _rest_position() -> Vector3:
	var s := _state()
	var x := float(s.get("x", global_position.x))
	var z := float(s.get("z", global_position.z))
	var y := _world.ground_y(x, z) if _world != null else 0.0
	return Vector3(x, y, z)

func _snap_to_rest() -> void:
	if not _state().is_empty():
		global_position = _rest_position()

func _process(delta: float) -> void:
	if _state().is_empty():
		return
	var want := _rest_position()
	var yaw := rotation.y
	var tilt := 0.0
	var held := holders()
	if held.size() == 2 and _world != null:
		var a := _world.keeper_for(held[0])
		var b := _world.keeper_for(held[1])
		if a != null and b != null:
			want = (a.global_position + b.global_position) * 0.5 + Vector3(0, LIFT_HEIGHT, 0)
			var across := b.global_position - a.global_position
			if across.length() > 0.2:
				yaw = atan2(-across.z, across.x)   # long axis runs keeper to keeper
	elif held.size() == 1 and is_solo() and _world != null:
		var one := _world.keeper_for(held[0])
		if one != null:
			var ahead := one.facing_vector()
			want = one.global_position + Vector3(ahead.x, 0.0, ahead.y) * SOLO_AHEAD + Vector3(0, SOLO_LIFT, 0)
			yaw = atan2(-ahead.y, ahead.x)
	elif held.size() == 1:
		# One end up, going nowhere: it reads as "this needs somebody else".
		tilt = 0.16 + 0.03 * sin(Time.get_ticks_msec() / 160.0)
	var k := clampf(delta * FOLLOW, 0.0, 1.0)
	global_position = global_position.lerp(want, k)
	rotation.y = lerp_angle(rotation.y, yaw, k)
	if _model != null:
		_model.rotation.z = lerpf(_model.rotation.z, tilt, k)
