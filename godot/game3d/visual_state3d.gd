extends Node
class_name VisualState3D
## A piece of the tower that only looks finished once the world says it is.
##
## Restoration is visible or it is nothing (DESIGN §4). Which part of the model
## is showing is read straight from the authoritative flags — never from "I
## just pressed the button" — so both keepers watch the hearth catch at once.

## The flag that decides. Set by the milestone that seals this step.
@export var flag: String = ""
## Names of the model parts to show before and after (either may be empty).
@export var before: String = ""
@export var after: String = ""
## A light that exists only afterwards. Warm, and it means something.
@export var light: NodePath

signal changed(done: bool)

func _ready() -> void:
	EventBus.flag_changed.connect(_on_flag_changed)
	_apply.call_deferred()

func is_done() -> bool:
	return WorldState.has_flag(flag)

func _on_flag_changed(changed_flag: String, _value: bool) -> void:
	if changed_flag == flag:
		_apply()

func _apply() -> void:
	var done := is_done()
	var root := owner if owner != null else get_parent()
	for pair in [[before, not done], [after, done]]:
		if String(pair[0]) == "":
			continue
		var part := root.find_child(String(pair[0]), true, false) as Node3D
		if part != null:
			part.visible = bool(pair[1])
	var lamp := get_node_or_null(light) as Light3D
	if lamp != null:
		lamp.visible = done
	print("%.3f [visual] %s -> %s" % [
		Time.get_unix_time_from_system(), flag, "after" if done else "before",
	])
	changed.emit(done)
