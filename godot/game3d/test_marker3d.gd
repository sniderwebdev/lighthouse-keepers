extends Marker3D
class_name TestMarker3D
## A named place the harness can walk to, in a 3D world.
##
## Same contract as TestMarker (CLAUDE.md Testing law): navigation targets these,
## never timed legs. `face` stays a 2D direction on the ground plane — x is east,
## y is south — so a route reads the same whichever kind of world it runs in.

@export var marker_id: String = ""
@export var face: Vector2 = Vector2.ZERO
## How close counts as arrived. A boat carries her way, so a mark at sea is
## wider than one on land.
@export var radius := 0.3

func _ready() -> void:
	visible = false

## Where this is on the ground plane. The harness steers in these two numbers.
func plane_position() -> Vector2:
	return Vector2(global_position.x, global_position.z)

## How close counts as arrived, in this world's units (metres here).
func arrive_radius() -> float:
	return radius
