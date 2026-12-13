extends Node3D
## The crab, standing about. Presentation only: a shuffle and a claw now and
## then, by code (CLAUDE.md: animation is by rig or by code, never swapped
## meshes). Who the crab is and what it says belongs to the Npc it will be
## attached to when Act 1 is ported.

var _t := 0.0
var _parts: Dictionary = {}
var _seed := 0.0
var _rest_y := 0.0

func _ready() -> void:
	_seed = global_position.x * 1.7
	for n in ["body", "claw_l", "claw_r", "legs_l", "legs_r"]:
		_parts[n] = find_child(n, true, false)
	# The generated crab (DESIGN 6b) is one piece: it shuffles and sways whole.
	# Claws and legs are animated only on a model that has them as parts.
	if _parts["body"] != null:
		_rest_y = (_parts["body"] as Node3D).position.y
	for node in find_children("*_ink", "MeshInstance3D", true, false):
		(node as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _process(delta: float) -> void:
	_t += delta
	var body: Node3D = _parts.get("body")
	if body != null:
		body.position.y = _rest_y + 0.012 * sin(_t * 2.1 + _seed)
		body.rotation.y = 0.12 * sin(_t * 0.6 + _seed)
	var wave := maxf(0.0, sin(_t * 0.45 + _seed)) ** 6.0
	var claw: Node3D = _parts.get("claw_r")
	if claw != null:
		claw.rotation.x = -0.9 * wave
	for side in ["legs_l", "legs_r"]:
		var legs: Node3D = _parts.get(side)
		if legs != null:
			legs.rotation.x = 0.1 * sin(_t * 6.0 + (0.0 if side == "legs_l" else PI)) * (0.3 + wave)
