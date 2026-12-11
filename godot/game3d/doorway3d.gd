extends Interactable3D
class_name Doorway3D
## A way between rooms, in the 3D world.
##
## Walking through a door changes nothing the world is held to — where a keeper
## stands is presentation — so this sends no Command. It asks the session to
## host a different scene; the pose channel carries the new room, so the other
## keeper's screen stops drawing you where you no longer are.

## Scene key, as registered in boot.gd's SCENES.
@export var to_scene: String = "tower3d"
## What the prompt calls the place on the other side.
@export var to_name: String = "the tower"

func verb() -> String:
	return "Enter %s" % to_name

func interact(_keeper: Keeper3D) -> void:
	EventBus.room_change_requested.emit(to_scene)
