extends Interactable3D
class_name Station3D
## A bench you make things at, in the 3D world. Holding interact opens the wheel.
##
## It names itself; the wheel sends that name with the recipe so the server can
## check you were standing at the right one.

@export var station_id: String = "workbench"
@export var display_name: String = "the bench"

func verb() -> String:
	return "Craft at %s" % display_name

func prompt_text() -> String:
	return "[%s] hold — %s" % [ButtonGlyphs.label_for("interact"), verb()]

func requires_hold() -> bool:
	return true

## Opening the wheel is not a Command: looking at what you could make changes
## nothing in the shared world.
func interact(keeper: Keeper3D) -> void:
	EventBus.station_wheel_requested.emit(self, keeper.slot, keeper.input_prefix)
