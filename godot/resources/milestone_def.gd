extends Resource
class_name MilestoneDef
## A restoration step that visibly improves the tower. Author under
## res://content/milestones/. on_complete_flags drive both story gating and the
## visual swap (set_visual_state) so the lighthouse transforms as you progress.
@export var id: String
## Which list this step belongs to: "tower" (Act 1) or "boat" (Act 2's slip).
@export var chain: String = "tower"
@export var display_name: String
## Board flavour, authored in CONTENT.md. One or two lines; shown on the card.
@export_multiline var description: String = ""
@export var required_flags: PackedStringArray   # must all be true to start
@export var cost: Dictionary                     # item_id -> count
@export var on_complete_flags: PackedStringArray # set true when finished
@export var visual_state: String                 # node state to apply ("stairs_fixed")
@export var is_lamp_relight: bool = false        # the co-op-gated climax milestone
