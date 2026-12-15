extends PlayableWorld3D
## The test sea (PLAN M17): where the boat is tuned.
##
## Story-free, like the feel room: a beach, a pier, a skiff lying off the pier
## head, open water and rocks just under it. No bottles, no wreck, no channel.
## What it has is what rowing is made of — way, turning, the bow light, and
## water that is deep or is not.

@onready var _tide: TideClock = %TideClock
@onready var _sky: TideSky = %Sky

func _ready() -> void:
	super()
	_sky.tide_rise = tide_rise
	EventBus.ambient_changed.emit(DuskRamp.ambient_for(_tide.t))
	if PaintedLook.on():
		_painted_look.call_deferred()
	print("%.3f [seatest] room open · %d rocks · %s" % [
		Time.get_unix_time_from_system(), rocks.size(), Tuning.summary(),
	])

## DESIGN §6 v4: the test sea is drawn in the same hand as the island.
func _painted_look() -> void:
	PaintedLook.paint_ground(find_child("ground", true, false) as MeshInstance3D)
	var skiff := get_node_or_null("Skiff") as Node3D
	if skiff != null:
		var hull := skiff.find_child("skiff", true, false) as Node3D
		if hull == null:
			hull = skiff.find_child("Model", true, false) as Node3D
		if hull != null:
			PaintedLook.stand_in(skiff, [hull], "painted_skiff", 1.0, deg_to_rad(float(OS.get_environment("TURN_SKIFF"))))
	PaintedLook.paint_leftovers(self)
	PaintedLook.paint_sea(self)
	PaintedLook.dress(self, get_viewport().get_camera_3d())
