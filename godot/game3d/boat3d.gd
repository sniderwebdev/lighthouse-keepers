extends Interactable3D
class_name Boat3D
## The boat (DESIGN §7 Act 2, PLAN M17): one rows, one sits in the bow with the
## light.
##
## WHO is aboard, in which seat, and where she lies when nobody is rowing are
## the server's (match_handler.ts, BOATS). This node sends "take a seat" /
## "step ashore" and draws what WorldState.boats says. While somebody rows she
## is wherever the rower is: the rower's client moves her — as it moves a
## walking keeper — and everyone else sees her under the rower they are shown.
## Controller-first: the stick says where you want to go and she comes round
## to it; there is nothing to aim and no second button.
##
## Every number below is feel, and a lead's first guess: tuned only by logged
## playtests (CLAUDE.md Testing law).

@export var boat_id: String = "skiff"

const ROW_SPEED := 3.2        ## m/s, two aboard
const SOLO_SCALE := 0.6       ## alone: nobody to hold the light out, so slower
const ACCEL := 2.2            ## m/s² — she gathers way, she does not start
const DRAG := 1.4             ## m/s² when nobody pulls
const TURN_RATE := 1.9        ## rad/s
const DRAFT := 0.3            ## water she needs under her
const ROCK_COVER := 0.9       ## a rock with less water than this over it is struck
const HALF_BEAM := 0.8        ## how far fore and aft she needs water
const HULL_R := 0.65          ## her half-beam, for what she strikes
const SEAT_OARS := Vector3(0.0, -0.1, 0.45)
const SEAT_BOW := Vector3(0.0, -0.1, -0.9)
const LIGHT_AT := Vector3(0.0, 1.0, -1.95)
const SLOTS: Array[String] = [Command.SLOT_A, Command.SLOT_B]

var _world: PlayableWorld3D
var _sky: TideSky
var _model: Node3D
var _oars: Array[Node3D] = []
var _dir := Vector2(-1.0, 0.0)     ## which way her bow points, on the ground plane
var _speed := 0.0
var _stroke := 0.0
var _aboard: Dictionary = {}       ## slot -> seat, as last applied
var _touched := false
var _settled := false
var _log_clock := 0.0
var _light_holder := ""
var _asked_passage := 0.0
var _refused := ""

func _ready() -> void:
	super()
	reach = 3.6
	prompt_height = 1.6
	process_physics_priority = 10   # after the keepers: she seats them where they sit
	var shape := find_children("*", "CollisionShape3D", false, false)[0] as CollisionShape3D
	(shape.shape as SphereShape3D).radius = 3.2
	var up: Node = get_parent()
	while up != null and not (up is PlayableWorld3D):
		up = up.get_parent()
	_world = up as PlayableWorld3D
	if _world != null:
		for child in _world.get_children():
			if child is TideSky:
				_sky = child
	_model = add_model("skiff")
	if _model != null:
		for part in ["oar_l", "oar_r"]:
			var oar := _model.find_child(part, true, false) as Node3D
			if oar != null:
				_oars.append(oar)
	EventBus.boat_changed.connect(_on_boat_changed)
	if not _state().is_empty():
		_on_boat_changed(boat_id)

func _state() -> Dictionary:
	return WorldState.boats.get(boat_id, {})

func seat_of(slot: String) -> String:
	var s := _state()
	if String(s.get("oars", "")) == slot:
		return "oars"
	if String(s.get("bow", "")) == slot:
		return "bow"
	return ""

## A boat that is not in the water yet is not there to be boarded — nor is one
## that lies in some other place (M19: she can be rowed out of this one).
func can_interact() -> bool:
	return is_visible_in_tree() and _here()

func _here() -> bool:
	if _world == null:
		return false
	return String(_state().get("r", _world.room_id)) == _world.room_id

func plane_position() -> Vector2:
	return Vector2(global_position.x, global_position.z)

func speed() -> float:
	return _speed

# --- one button ---

## What the button would do for this keeper right now; "" is nothing.
func _offer(keeper: Keeper3D) -> String:
	var s := _state()
	if s.is_empty():
		return ""
	var mine := seat_of(keeper.slot)
	if mine == "":
		if String(s.get("oars", "")) == "":
			return "oars"
		if String(s.get("bow", "")) == "":
			return "bow"
		return ""
	if _landing() != null and _speed < 0.6:
		return "ashore"
	if mine == "bow" and String(s.get("oars", "")) == "":
		return "oars"
	return ""

func prompt_for(keeper: Keeper3D) -> String:
	var way := _passage_hint(keeper)
	match _offer(keeper):
		"oars": return ButtonGlyphs.prompt("interact", "Take the oars")
		"bow": return ButtonGlyphs.prompt("interact", "Sit in the bow")
		"ashore": return ButtonGlyphs.prompt("interact", "Step ashore") + ("\n" + way if way != "" else "")
	return way

# --- the way out of here by water (PLAN M19) ---

## The passage she lies at, if any.
func _passage() -> Marker3D:
	if _world == null:
		return null
	for node in get_tree().get_nodes_in_group("passage"):
		var m := node as Marker3D
		if m != null and _world.is_ancestor_of(m) \
				and Vector2(m.global_position.x, m.global_position.z).distance_to(plane_position()) <= float(m.get_meta("radius", 4.0)):
			return m
	return null

## Why this crew may not put out now; "" if they may. The same rule the server
## applies (match_handler.ts passageRefusal) — said here so the keepers are
## told why, and one more of the screen's own: on one screen, nobody is left
## standing on the pier.
func _passage_refusal() -> String:
	var s := _state()
	var two := String(s.get("oars", "")) != "" and String(s.get("bow", "")) != ""
	var weather := String(WorldState.weather.get("kind", "clear"))
	if weather == "gale":
		return "A gale. The sea is closed."
	if weather == "mist" and not two:
		return "Mist. It takes two to cross."
	if String(WorldState.tide.get("phase", "LOW")) == "HIGH" and not two:
		return "Night. It takes two to cross."
	if not two:
		for slot in SLOTS:
			var other := _world.keeper_for(slot)
			if other != null and other.is_local and seat_of(slot) == "":
				return "Both aboard to put out."
	return ""

func _passage_hint(keeper: Keeper3D) -> String:
	if seat_of(keeper.slot) == "":
		return ""
	var gate := _passage()
	if gate == null:
		return ""
	var no := _passage_refusal()
	return no if no != "" else String(gate.get_meta("label", "Row on for the open sea"))

## Rowing out through a passage: no button — she is rowed the way it leads.
func _try_passage() -> void:
	var gate := _passage()
	if gate == null:
		_refused = ""
		return
	var outward: Vector2 = gate.get_meta("outward", Vector2.ZERO)
	if _speed < 0.5 or _dir.dot(outward.normalized()) < 0.5:
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - _asked_passage < 1.0:
		return
	_asked_passage = now
	var no := _passage_refusal()
	if no != "":
		if no != _refused:
			_refused = no
			print("%.3f [boat] %s passage refused: %s" % [Time.get_unix_time_from_system(), boat_id, no])
		# LK_ASK_ANYWAY: the verifier's way to prove the SERVER refuses too.
		if OS.get_environment("LK_ASK_ANYWAY") == "":
			return
	var rower := _keeper_in("oars")
	if rower == null:
		return
	var zone := String(gate.get_meta("zone", ""))
	Net.send_command(Command.enter_zone(boat_id, rower.slot, zone))
	print("%.3f [boat] %s asks passage to %s" % [Time.get_unix_time_from_system(), boat_id, zone])

func interact(keeper: Keeper3D) -> void:
	var seat := _offer(keeper)
	if seat == "":
		return
	Net.send_command(Command.boat(boat_id, keeper.slot, seat))
	print("%.3f [boat] %s asks: %s" % [Time.get_unix_time_from_system(), keeper.slot, seat])

## The nearest place to step off to, if she lies close enough to one.
func _landing() -> Marker3D:
	if _world == null:
		return null
	var best: Marker3D = null
	var best_d := INF
	for node in get_tree().get_nodes_in_group("landing"):
		var m := node as Marker3D
		if m == null or not _world.is_ancestor_of(m):
			continue
		var d := Vector2(m.global_position.x, m.global_position.z).distance_to(plane_position())
		if d <= float(m.get_meta("radius", 3.6)) and d < best_d:
			best = m
			best_d = d
	return best

# --- what the world said ---

func _on_boat_changed(p_id: String) -> void:
	if p_id != boat_id or _world == null:
		return
	var s := _state()
	print("%.3f [boat] %s at %.2f,%.2f oars=%s bow=%s" % [
		Time.get_unix_time_from_system(), boat_id, float(s.get("x", 0.0)), float(s.get("z", 0.0)),
		String(s.get("oars", "")), String(s.get("bow", "")),
	])
	# The same, with the place she is in (M19). A second line, so what M17 and
	# M18 read is exactly what they have always read.
	print("%.3f [boat] %s lies at %.2f,%.2f in %s oars=%s bow=%s" % [
		Time.get_unix_time_from_system(), boat_id, float(s.get("x", 0.0)), float(s.get("z", 0.0)),
		String(s.get("r", _world.room_id)), String(s.get("oars", "")), String(s.get("bow", "")),
	])
	# She has gone to another place. If one of ours is aboard, this screen goes
	# with her; if not, she is simply not here any more.
	if not _here():
		for slot in SLOTS:
			var k := _world.keeper_for(slot)
			if k != null and k.is_local and seat_of(slot) != "":
				print("%.3f [boat] %s carries %s to %s" % [
					Time.get_unix_time_from_system(), boat_id, slot, String(s.get("r", "")),
				])
				EventBus.room_change_requested.emit.call_deferred(String(s.get("r", "")))
				break
		return
	_sync_crew()
	if not _settled:
		_settled = true
		global_position = Vector3(float(s.get("x", 0.0)), _water_y(), float(s.get("z", 0.0)))

## Who sits where, applied to the keepers we have. Run on every change and on
## every tick: a keeper who arrives in this place already aboard (she was
## rowed in) is not there yet when the first change is heard.
func _sync_crew() -> void:
	for slot in SLOTS:
		var keeper := _world.keeper_for(slot)
		if keeper == null:
			continue
		var seat := seat_of(slot)
		var was := String(_aboard.get(slot, ""))
		if seat == was:
			continue
		_aboard[slot] = seat
		if seat != "":
			keeper.set_aboard(self)
		else:
			keeper.set_aboard(null)
			keeper.lantern_at(null)
			if keeper.is_local:
				_put_ashore(keeper)

func _put_ashore(keeper: Keeper3D) -> void:
	var landing := _landing()
	var at := landing.global_position if landing != null else keeper.safe_return
	if landing != null and keeper.slot == Command.SLOT_B:
		at += landing.global_transform.basis.x * 0.9
	keeper.step_to(Vector2(at.x, at.z))

# --- under way ---

func _water_y() -> float:
	return _sky.water_y() if _sky != null else 0.0

func _keeper_in(seat: String) -> Keeper3D:
	var slot := String(_state().get(seat, ""))
	return _world.keeper_for(slot) if slot != "" and _world != null else null

func _physics_process(delta: float) -> void:
	var s := _state()
	if s.is_empty() or _world == null or not is_visible_in_tree():
		return
	if _model != null:
		_model.visible = _here()
	if not _here():
		return
	_sync_crew()
	var rower := _keeper_in("oars")
	var bow := _keeper_in("bow")
	var centre := plane_position()
	if rower != null and rower.is_local:
		centre = _row(rower, bow, centre, delta)
		_try_passage()
	elif rower != null:
		# Somebody else's hands: she is under the rower we are shown.
		var to := rower.mirror_at if rower.mirror_at != Vector2.ZERO else centre
		var step := to - centre
		_speed = step.length() / maxf(delta, 0.0001)
		if _speed > 0.3 and _speed < 12.0:
			_dir = _dir.slerp(step.normalized(), clampf(delta * 5.0, 0.0, 1.0)).normalized()
		centre = to
	else:
		_speed = move_toward(_speed, 0.0, DRAG * delta)
		centre = centre.lerp(Vector2(float(s.get("x", centre.x)), float(s.get("z", centre.y))), clampf(delta * 6.0, 0.0, 1.0))

	_stroke += delta * (1.2 + _speed * 1.1) if rower != null else 0.0
	var bob := 0.04 * sin(Time.get_ticks_msec() / 520.0) + 0.02 * sin(Time.get_ticks_msec() / 310.0)
	global_position = Vector3(centre.x, _water_y() + bob, centre.y)
	rotation = Vector3(0.03 * sin(Time.get_ticks_msec() / 700.0), atan2(-_dir.x, -_dir.y), 0.04 * sin(Time.get_ticks_msec() / 430.0))
	_pull_oars(rower != null)
	_seat(rower, SEAT_OARS)
	_seat(bow, SEAT_BOW)
	# The light goes forward: the bow keeper's if they carry one, else the
	# rower's, hung on the bracket. No light is added (rendering law).
	var holder: Keeper3D = bow if bow != null and bow.has_lantern() else rower
	var lit := ""
	for k: Keeper3D in [rower, bow]:
		if k != null:
			var forward := k == holder and k.has_lantern()
			k.lantern_at(to_global(LIGHT_AT) if forward else null)
			if forward:
				lit = k.slot
	if lit != _light_holder:
		_light_holder = lit
		print("%.3f [boat] %s bow light: %s" % [
			Time.get_unix_time_from_system(), boat_id, lit if lit != "" else "none",
		])
	# Once a second while she has way on: what the verifiers read (Testing law:
	# systems are proven from what the game says, not from how it looks).
	_log_clock += delta
	if _log_clock >= 1.0 and _speed > 0.2 and rower != null:
		_log_clock = 0.0
		print("%.3f [boat] %s under way at %.2f,%.2f speed=%.2f crew=%d %s" % [
			Time.get_unix_time_from_system(), boat_id, centre.x, centre.y, _speed,
			2 if bow != null else 1, "rowed" if rower.is_local else "shown",
		])

func _seat(keeper: Keeper3D, at: Vector3) -> void:
	if keeper == null:
		return
	keeper.global_position = to_global(at)
	keeper.velocity = Vector3.ZERO
	keeper.face_along(_dir)

func _pull_oars(pulling: bool) -> void:
	for i in _oars.size():
		var side := -1.0 if i == 0 else 1.0
		var sweep := sin(_stroke * TAU * 0.5) * 0.55 if pulling else 0.0
		var lift := maxf(0.0, cos(_stroke * TAU * 0.5)) * 0.22 if pulling else 0.3
		_oars[i].rotation = Vector3(0.0, sweep * side, lift * side)

## The rower's stick says where to go; she comes round to it and gathers way.
func _row(rower: Keeper3D, bow: Keeper3D, centre: Vector2, delta: float) -> Vector2:
	var wish := rower.steer()
	var top := ROW_SPEED * (1.0 if bow != null else SOLO_SCALE)
	if wish.length() > 0.1:
		var want := wish.normalized()
		_dir = _dir.rotated(clampf(_dir.angle_to(want), -TURN_RATE * delta, TURN_RATE * delta)).normalized()
		var pull := maxf(0.0, _dir.dot(want)) * minf(1.0, wish.length())
		_speed = move_toward(_speed, top * pull, ACCEL * delta)
	else:
		_speed = move_toward(_speed, 0.0, DRAG * delta)
	var step := _dir * _speed * delta
	var next := centre + step
	if _clear(next):
		_touched = false
		return next
	# She will not go there. Slide along whichever way is open, losing way.
	for alt: Vector2 in [Vector2(next.x, centre.y), Vector2(centre.x, next.y)]:
		if alt != centre and _clear(alt):
			_speed *= 0.9
			return alt
	if not _touched:
		_touched = true
		print("%.3f [boat] %s touched at %.2f,%.2f (%s) speed=%.2f" % [
			Time.get_unix_time_from_system(), boat_id, next.x, next.y, _why(next), _speed,
		])
	_speed = 0.0
	return centre

func _clear(p: Vector2) -> bool:
	return _why(p) == ""

## Why she cannot lie at `p`; "" if she can.
func _why(p: Vector2) -> String:
	var room := _world.room.grow(-1.0)
	if not room.has_point(p):
		return "edge"
	var water := _water_y()
	for probe: Vector2 in [p, p + _dir * HALF_BEAM, p - _dir * HALF_BEAM]:
		if water - _world.seabed_y(probe.x, probe.y) < DRAFT:
			return "bottom"
	# Along her length, not as one circle: her bow is a long way from her middle.
	var hull: Array[Vector2] = [p, p + _dir * 1.35, p - _dir * 1.15]
	for q in hull:
		for deck: Array in _world.decks():
			if q.x > float(deck[0]) - HULL_R and q.x < float(deck[2]) + HULL_R \
					and q.y > float(deck[1]) - HULL_R and q.y < float(deck[3]) + HULL_R:
				return "pier"
	if water - _world.rock_top < ROCK_COVER:
		for q in hull:
			for rock: Array in _world.rocks:
				if q.distance_to(Vector2(float(rock[0]), float(rock[1]))) < float(rock[2]) + HULL_R:
					return "rock"
	return ""
