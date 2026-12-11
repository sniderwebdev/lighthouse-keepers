extends Area3D
class_name ShoreZone3D
## A stretch of shore the sea takes back on a schedule — in the 3D world.
##
## Same rules as ShoreZone: this copy raises a barrier and decides when to ASK;
## the server's ZONE_PHASES decides whether the answer is yes. What is new is
## that nothing here draws the water. The sea is one plane that really rises
## (TideSky), and the ground is sloped so it reaches each zone's edge as the
## phase that closes it begins.

@export var zone_id: String = "sandbar"
@export var open_phases: PackedStringArray = ["LOW"]
## Raised when the zone floods; the wall that stops you walking in.
@export var barrier: NodePath

var is_open := true
var _barrier: CollisionShape3D
var _occupants: Array[Keeper3D] = []

func _ready() -> void:
	collision_layer = 0
	collision_mask = 2
	_barrier = get_node_or_null(barrier) as CollisionShape3D
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)

func set_phase(phase: String) -> void:
	var open := open_phases.has(phase)
	if open == is_open:
		return
	is_open = open
	if _barrier != null:
		_barrier.set_deferred("disabled", is_open)
	if not is_open:
		_flood()

## Anyone still here reports it — for their own keeper only.
func _flood() -> void:
	for keeper in _occupants:
		if is_instance_valid(keeper) and keeper.is_local:
			Net.send_command(Command.caught(keeper.slot, zone_id))

func _on_body_entered(body: Node3D) -> void:
	var keeper := body as Keeper3D
	if keeper != null and not _occupants.has(keeper):
		_occupants.append(keeper)

func _on_body_exited(body: Node3D) -> void:
	var keeper := body as Keeper3D
	if keeper != null:
		_occupants.erase(keeper)
