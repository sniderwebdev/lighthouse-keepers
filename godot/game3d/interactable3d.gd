extends Area3D
class_name Interactable3D
## Something a keeper can walk up to and press one button at — in the 3D world.
##
## The contract is Interactable's, unchanged: no cursor, no click target
## (CLAUDE.md). The target is chosen by where you are and which way you face,
## and a prompt says what the button will do before you press it.

## How far away the keeper can still reach this, in metres.
@export var reach := 1.45
## How high above this node the prompt floats.
@export var prompt_height := 1.7

func _ready() -> void:
	collision_layer = 4
	collision_mask = 0
	monitoring = false
	monitorable = true
	# A scene may give this its own shape; one that does not still has to be
	# findable, so it gets a plain one.
	if find_children("*", "CollisionShape3D", false, false).is_empty():
		var shape := CollisionShape3D.new()
		var ball := SphereShape3D.new()
		ball.radius = 0.6
		shape.shape = ball
		shape.position.y = 0.6
		add_child(shape)

## Scenery this thing is made of, hung under it. Models come from scripts
## (CLAUDE.md), so a thing names its model and never builds one.
func add_model(model: String) -> Node3D:
	var packed := load("res://assets/models/%s.glb" % model) as PackedScene
	if packed == null:
		push_warning("no model %s" % model)
		return null
	var node := packed.instantiate() as Node3D
	add_child(node)
	return node

## Something solid to walk round rather than through.
func add_body(radius: float) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = radius
	cyl.height = 3.0
	shape.shape = cyl
	shape.position.y = 1.0
	body.add_child(shape)
	add_child(body)

func can_interact() -> bool:
	return true

func prompt_text() -> String:
	return ButtonGlyphs.prompt("interact", verb())

## The prompt as THIS keeper should read it. Most things say the same to both;
## a thing two people hold says something different to each.
func prompt_for(_keeper: Keeper3D) -> String:
	return prompt_text()

func verb() -> String:
	return "Use"

## An INTENT: it sends a Command and waits for the world to confirm.
func interact(_keeper: Keeper3D) -> void:
	pass

func requires_hold() -> bool:
	return false

func prompt_position() -> Vector3:
	return global_position + Vector3(0, prompt_height, 0)
