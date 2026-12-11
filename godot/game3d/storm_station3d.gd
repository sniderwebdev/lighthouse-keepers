extends Interactable3D
class_name StormStation3D
## One of the two places a storm night is fought from (DESIGN §5, source 3).
##
## The STORE is Elio's oil, kept by the cottage and well away from the lamp.
## The PUMP is at the tower's foot: it lifts oil to the lamp, and only while
## somebody works it AND there is oil in its filler. So one keeper stays and
## pumps, and the other carries cans across the yard in the weather.
##
## Read-only, like everything here: the flame, the oil and who has a can are
## the server's (`WorldState.storm`). This sends intents and draws what it is
## told.

@export_enum("store", "pump") var kind: String = "store"

const STROKE_SECONDS := 0.45

var _handle: Node3D

func _ready() -> void:
	super()
	var art := add_model("oil_store" if kind == "store" else "oil_pump")
	if art != null:
		_handle = art.find_child("handle", true, false) as Node3D
	add_body(0.5)
	EventBus.storm_changed.connect(_on_storm_changed)

func _active() -> bool:
	return bool(WorldState.storm.get("active", false))

func _has_can(slot: String) -> bool:
	return bool(WorldState.storm.get("cans", {}).get(slot, false))

## Only on a storm night. Any other evening these are scenery.
func can_interact() -> bool:
	return _active()

func prompt_for(keeper: Keeper3D) -> String:
	return ButtonGlyphs.prompt("interact", _verb_for(keeper.slot))

func verb() -> String:
	return _verb_for("")

func _verb_for(slot: String) -> String:
	if kind == "store":
		if not _active():
			return "Elio's oil store"
		return "Your hands are full" if _has_can(slot) else "Take a can of oil"
	if not _active():
		return "The lamp's oil pump"
	return "Pour the oil" if _has_can(slot) else "Work the pump"

func interact(keeper: Keeper3D) -> void:
	var act := "can"
	if kind == "pump":
		act = "pour" if _has_can(keeper.slot) else "pump"
	Net.send_command(Command.storm(keeper.slot, act))
	if act == "pump":
		_stroke()
	print("%.3f [storm] %s %s" % [Time.get_unix_time_from_system(), keeper.slot, act])

func _on_storm_changed(state: Dictionary) -> void:
	# The other keeper's strokes, seen from here.
	if kind == "pump" and String(state.get("pumping", "")) != "" and _handle != null \
			and absf(_handle.rotation.x) < 0.01:
		_stroke()

## Presentation only: the world hears about a stroke through the command.
func _stroke() -> void:
	if _handle == null:
		return
	var swing := create_tween()
	swing.tween_property(_handle, "rotation:x", -0.55, STROKE_SECONDS * 0.5).set_trans(Tween.TRANS_SINE)
	swing.tween_property(_handle, "rotation:x", 0.0, STROKE_SECONDS * 0.5).set_trans(Tween.TRANS_SINE)
