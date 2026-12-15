extends PlayableWorld3D
## The room the two of you tune in — the 3D one.
##
## Story-free on purpose, exactly like the 2D room it replaces: no bottles, no
## milestones, no crab. What it has is what feel is made of in the new world —
## room to walk, a shore the water really climbs, crates to weave between, and a
## crank to find out how a tandem gate reads when you both reach for it.

@onready var _tide: TideClock = %TideClock
@onready var _sky: TideSky = %Sky
@onready var _zones: Node3D = %Zones

func _ready() -> void:
	super()
	_sky.tide_rise = tide_rise
	_tide.phase_changed.connect(_on_phase_changed)
	_on_phase_changed(_tide.phase)
	# TideClock states its ambient in its own _ready, before anything here could
	# connect, so the keepers' lanterns are told the opening value explicitly.
	EventBus.ambient_changed.emit(DuskRamp.ambient_for(_tide.t))
	if PaintedLook.on():
		_painted_look.call_deferred()
	print("%.3f [feeltest] room open · 3d · %s" % [
		Time.get_unix_time_from_system(), Tuning.summary(),
	])

func _on_phase_changed(phase: String) -> void:
	var closed: PackedStringArray = []
	for child in _zones.get_children():
		var zone := child as ShoreZone3D
		if zone != null:
			zone.set_phase(phase)
			if not zone.is_open:
				closed.append(zone.zone_id)
	print("%.3f [beach] phase=%s t=%.4f under_water=[%s] water_y=%.2f" % [
		Time.get_unix_time_from_system(), phase, _tide.t, ", ".join(closed),
		_tide.water_level * tide_rise,
	])

## DESIGN §6 v4: the feel room is drawn in the same hand as the island.
func _painted_look() -> void:
	PaintedLook.paint_ground(find_child("ground", true, false) as MeshInstance3D)
	PaintedLook.paint_leftovers(self)
	PaintedLook.paint_sea(self)
	PaintedLook.dress(self, get_viewport().get_camera_3d())
