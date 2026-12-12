extends Interactable3D
class_name ResourceNode3D
## Something the sea left on the shore — in the 3D world.
##
## ResourceNode's contract, unchanged: the scene says a pile is HERE; the server
## says what it gives and when it comes back (NODES in match_handler.ts). This
## never decides it has been emptied. It waits to be told.

## Must match a key in the server's NODES table.
@export var node_id: String = ""
## Which item this is. Presentation only: the yield is the server's.
@export var item_id: String = "driftwood"
## Which model to wear, when it is not the item's usual one (a crate of driftwood).
@export var look: String = ""

const LOOKS := {
	"driftwood": "driftwood", "kelp": "kelp", "brass_scrap": "brass_scrap",
	"glass_shard": "glass_shard", "fish_stub": "tide_pool", "smooth_stone": "smooth_stone",
	"bell_rope": "bell_rope",
}
## Part of the model that stays when the thing has been taken (the pool the
## fish were in). Everything else goes.
const STAYS := "pool"

const PICKUP_SCALE := 1.4

var _art: Node3D

func _ready() -> void:
	super()
	_art = add_model(look if look != "" else String(LOOKS.get(item_id, "crate")))
	# Things to pick up are drawn a little over life size: at the camera's
	# distance a true-scale shard of glass is three pixels of nothing.
	if _art != null and look == "":
		_art.scale = Vector3.ONE * PICKUP_SCALE
		# ...and the words stand clear of it, not across it.
		prompt_height *= PICKUP_SCALE
	EventBus.node_changed.connect(_on_node_changed)
	_refresh()

func can_interact() -> bool:
	return WorldState.node_ready(node_id)

func verb() -> String:
	return "Gather %s" % ItemRegistry.display_name(item_id)

func interact(_keeper: Keeper3D) -> void:
	# An intent, not a change: it stays as it looks until the world says it is gone.
	Net.send_command(Command.gather(node_id))

func _on_node_changed(p_node_id: String, _ready_now: bool) -> void:
	if p_node_id == node_id:
		_refresh()

func _refresh() -> void:
	var here := WorldState.node_ready(node_id)
	if _art != null:
		var stays := _art.find_child(STAYS, true, false) as Node3D
		if stays == null:
			_art.visible = here
		else:
			for child in stays.get_parent().get_children():
				if child != stays and child is Node3D:
					(child as Node3D).visible = here
	print("%.3f [node] %s visible=%s" % [Time.get_unix_time_from_system(), node_id, here])
