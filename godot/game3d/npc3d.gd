extends Interactable3D
class_name Npc3D
## A neighbour you can walk up to and talk to. Whether there is anything new to
## say is the server's call: both keepers advance the same crab.

@export var npc_id: String = "hermit_crab"

func verb() -> String:
	var def := StoryRegistry.npc(npc_id)
	return "Talk to %s" % (def.display_name.to_lower() if def != null else npc_id)

func interact(keeper: Keeper3D) -> void:
	EventBus.dialogue_requested.emit(npc_id, keeper.slot, keeper.input_prefix)
