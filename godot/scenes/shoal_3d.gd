extends PlayableWorld3D
## The shoal (PLAN M19): the water between the island and the wreck.
##
## East is home, west is the wreck. Between them a sand bar that dries at low
## water, one winding channel through it, and rocks along its flanks. Nobody
## walks here: a keeper is in this place only while aboard the boat that
## brought them, and the boat's passages (match_handler.ts BOATS) are the only
## way in or out. A boat left empty here comes home on the tide (server).

@onready var _tide: TideClock = %TideClock
@onready var _sky: TideSky = %Sky

func _ready() -> void:
	super()
	_sky.tide_rise = tide_rise
	EventBus.ambient_changed.emit(DuskRamp.ambient_for(_tide.t))
	# At sea the frame is wide: the bar and its channel are read from a distance.
	var cam := %Camera as Camera3D
	cam.set("near_size", 22.0)
	cam.set("far_size", 26.0)
	if PaintedLook.on():
		_painted_look.call_deferred()
	print("%.3f [shoal] open · %d rocks · bar dries at low water" % [
		Time.get_unix_time_from_system(), rocks.size(),
	])

## DESIGN §6 v4: drawn in the same hand as the island.
func _painted_look() -> void:
	PaintedLook.paint_ground(find_child("ground", true, false) as MeshInstance3D)
	var boat := get_node_or_null("EliosBoat") as Node3D
	if boat != null:
		var hull := boat.find_child("skiff", true, false) as Node3D
		if hull == null:
			hull = boat.find_child("Model", true, false) as Node3D
		if hull != null:
			PaintedLook.stand_in(boat, [hull], "painted_skiff", 1.0)
	var wreck := get_node_or_null("Wreck") as Node3D
	if wreck != null:
		PaintedLook.stand_in(self, [wreck], "painted_wreck", 1.0)
	# the rocks she can strike: a painted rock at each, where the old ones stood
	var old := find_child("decor", true, false) as MeshInstance3D
	var rock_scene := PaintedLook.res("res://assets/models/painted_rock.glb") as PackedScene
	if old != null and rock_scene != null:
		old.layers = 0
		for r: Array in rocks:
			var made := rock_scene.instantiate() as Node3D
			add_child(made)
			made.scale = Vector3(1.0, 0.7, 1.0) * float(r[2]) * 2.5
			made.position = Vector3(float(r[0]), maxf(rock_top, seabed_y(float(r[0]), float(r[1])) + 0.3) - float(r[2]) * 0.95, float(r[1]))
			made.rotation.y = float(r[0]) * 1.3
			made.set_meta("painted", true)
	PaintedLook.paint_leftovers(self)
	PaintedLook.paint_sea(self)
	PaintedLook.dress(self, get_viewport().get_camera_3d())
