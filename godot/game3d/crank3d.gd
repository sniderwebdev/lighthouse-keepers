extends Interactable3D
class_name Crank3D
## The lamp crank, in the 3D world. Neither of you can turn it alone.
##
## Reaching for it is an intent; the gate is the server's and fires only when
## BOTH slots have reached within the window (CLAUDE.md keeper-slot law).

@export var gate_id: String = "relight_lamp"
## Leave empty for "always armed" — the feel room does, so the gesture can be
## practised without playing the story that fuels the lamp.
@export var requires_flag: String = "lamp_ready"
@export var done_flag: String = "lamp_lit"

const SPIN_SECONDS := 0.6

var _wheel: Node3D

func _ready() -> void:
	super()
	_wheel = find_child("wheel", true, false) as Node3D
	EventBus.tandem_waiting.connect(_on_tandem_waiting)

func _armed() -> bool:
	return requires_flag == "" or WorldState.has_flag(requires_flag)

func _done() -> bool:
	return done_flag != "" and WorldState.has_flag(done_flag)

func can_interact() -> bool:
	return _armed() and not _done()

func verb() -> String:
	if _done():
		return "The lamp is lit"
	if not _armed():
		return "The lamp has no oil yet"
	return "Take the crank — together"

func interact(keeper: Keeper3D) -> void:
	Net.send_command(Command.tandem(gate_id, keeper.slot))
	_nudge()
	print("%.3f [crank] %s reached for %s" % [
		Time.get_unix_time_from_system(), keeper.slot, gate_id,
	])

## A hand on the wheel moves it a little. Presentation only: the world hears
## about the reach through the command, not through this.
func _on_tandem_waiting(p_gate: String, _waiting: PackedStringArray) -> void:
	if p_gate == gate_id:
		_nudge()

func _nudge() -> void:
	if _wheel == null:
		return
	var turn := create_tween()
	turn.tween_property(_wheel, "rotation:z", _wheel.rotation.z - TAU / 4.0, SPIN_SECONDS) \
		.set_trans(Tween.TRANS_SINE)
