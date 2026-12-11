extends Interactable3D
class_name MilestonePost3D
## The board on the tower wall. Reading it is not an act the world is held to;
## funding a step from it is, and that goes through ADVANCE_STEP.

func verb() -> String:
	return "Read the board"

func interact(keeper: Keeper3D) -> void:
	EventBus.milestone_board_requested.emit(keeper.slot, keeper.input_prefix)
