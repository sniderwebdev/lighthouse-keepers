extends Interactable3D
class_name MilestonePost3D
## A board of steps: the one on the tower wall, and Elio's plans at the slip.
## Reading it is not an act the world is held to; funding a step from it is,
## and that goes through ADVANCE_STEP.

## Which list of steps this one shows (MilestoneDef.chain).
@export var chain: String = "tower"
@export var verb_text: String = "Read the board"

func verb() -> String:
	return verb_text

func interact(keeper: Keeper3D) -> void:
	EventBus.milestone_board_requested.emit(keeper.slot, keeper.input_prefix, chain)
