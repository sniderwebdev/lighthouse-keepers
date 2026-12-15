extends Camera3D
class_name KeeperCamera3D
## The camera both play modes share, in the 3D world.
##
## Fixed top-down 3/4, orthographic, looking north (CLAUDE.md rendering law).
## There is no camera stick and there never will be: online it follows the keeper
## you drive, on the couch it holds both of you and backs off as you separate.

## Degrees below the horizon the camera looks. The look-dev renders used this.
const PITCH := 45.0
## How far back along its own axis the camera sits. Orthographic, so this only
## has to clear the tallest thing in the world.
const DISTANCE := 60.0
## Vertical extent of the view in metres: closest and widest.
const NEAR_SIZE := 14.0
const FAR_SIZE := 27.0
## A room may ask to be framed closer: an interior is a few metres across.
var near_size := NEAR_SIZE
var far_size := FAR_SIZE
## A room may lean the frame (metres on the ground) — the island does, to keep
## the lamp room in the picture when a keeper stands under the tower.
var focus_lean := Vector3.ZERO
var _lean := Vector3.ZERO
## Keep keepers off the very edge of the frame when fitting them (metres).
const FIT_MARGIN := Vector2(9.0, 6.0)
const ZOOM_SMOOTH := 3.0

var targets: Array[Node3D] = []
var _size := NEAR_SIZE
var _focus := Vector3.ZERO
var _initialised := false
var _bounds := Rect2()
## A place may have something out to sea worth looking at (the island: the old
## wreck, west). Near that shore the camera leads the keepers toward it by up
## to `lookout_reach` metres, easing in over the last `LOOKOUT_EASE` metres
## before `lookout_from`. Still no camera stick: where you stand decides.
var lookout_reach := 0.0
var lookout_from := 0.0
const LOOKOUT_EASE := 8.0

func _ready() -> void:
	projection = Camera3D.PROJECTION_ORTHOGONAL
	rotation_degrees = Vector3(-PITCH, 0.0, 0.0)
	near = 0.5
	far = DISTANCE * 3.0
	current = true

func set_targets(p_targets: Array[Node3D]) -> void:
	targets = p_targets
	_initialised = false
	_track(0.0)

## The walkable room on the ground plane (x, z). The camera never centres so
## close to an edge that it shows more outside than it has to.
func apply_room_bounds(room: Rect2) -> void:
	_bounds = room.grow_side(SIDE_LEFT, lookout_reach + 1.0) if lookout_reach > 0.0 else room

func _process(delta: float) -> void:
	_track(delta)

func _track(delta: float) -> void:
	var live: Array[Node3D] = []
	for t in targets:
		if is_instance_valid(t):
			live.append(t)
	if live.is_empty():
		return
	var desired_focus := _midpoint(live)
	if lookout_reach > 0.0:
		desired_focus.x -= lookout_reach * (1.0 - smoothstep(lookout_from - LOOKOUT_EASE, lookout_from, desired_focus.x))
	var desired_size := _fit_size(live)
	if not _initialised:
		_focus = desired_focus
		_size = desired_size
		_initialised = true
	else:
		var follow: float = Tuning.get_value("camera_smoothing")
		_focus = _focus.lerp(desired_focus, clampf(delta * follow, 0.0, 1.0))
		_size = lerpf(_size, desired_size, clampf(delta * ZOOM_SMOOTH, 0.0, 1.0))
	size = _size
	_lean = _lean.lerp(focus_lean, clampf(delta * ZOOM_SMOOTH, 0.0, 1.0))
	var shown := _clamp_to_room(_focus) + _lean   # the lean may look past the room's edge: a tower is taller than its floor
	global_position = shown + global_transform.basis.z * DISTANCE

func _midpoint(live: Array[Node3D]) -> Vector3:
	var sum := Vector3.ZERO
	for t in live:
		sum += t.global_position
	return sum / float(live.size())

## One keeper: the closest framing. Two: back off only as far as needed.
func _fit_size(live: Array[Node3D]) -> float:
	if live.size() < 2:
		return near_size
	var lo := live[0].global_position
	var hi := lo
	for i in range(1, live.size()):
		lo = lo.min(live[i].global_position)
		hi = hi.max(live[i].global_position)
	var aspect := _aspect()
	# Depth on the ground is foreshortened by the tilt.
	var tall := (hi.z - lo.z) * sin(deg_to_rad(PITCH)) + FIT_MARGIN.y
	var wide := ((hi.x - lo.x) + FIT_MARGIN.x) / aspect
	return clampf(maxf(tall, wide), near_size, far_size)

func _aspect() -> float:
	var view := get_viewport().get_visible_rect().size
	return view.x / maxf(view.y, 1.0)

func _clamp_to_room(focus: Vector3) -> Vector3:
	if _bounds.size == Vector2.ZERO:
		return focus
	var half_w := _size * _aspect() * 0.5
	var half_d := _size / sin(deg_to_rad(PITCH)) * 0.5
	var out := focus
	out.x = _clamp_axis(focus.x, _bounds.position.x, _bounds.end.x, half_w)
	out.z = _clamp_axis(focus.z, _bounds.position.y, _bounds.end.y, half_d)
	return out

func _clamp_axis(v: float, lo: float, hi: float, half: float) -> float:
	if hi - lo <= half * 2.0:
		return (lo + hi) * 0.5
	return clampf(v, lo + half, hi - half)

## Where the view is actually centred, on the ground plane, and how much it
## shows — for the harness trace.
func view_rect() -> Rect2:
	var c := global_position - global_transform.basis.z * DISTANCE
	var half := Vector2(_size * _aspect() * 0.5, _size / sin(deg_to_rad(PITCH)) * 0.5)
	return Rect2(Vector2(c.x, c.z) - half, half * 2.0)
