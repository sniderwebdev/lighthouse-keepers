extends Area3D
class_name Interactor3D
## The keeper's reach, in the 3D world. Picks ONE thing and offers it.
##
## Proximity plus facing, exactly as Interactor does on the 2D plane — only the
## units changed. Everything is measured on the ground plane: height never makes
## something easier or harder to reach.

## How much being looked at counts for, against being near (metres).
const FACING_WEIGHT := 1.7
const FACING_CUTOFF := -0.35

signal target_changed(target: Interactable3D)

var target: Interactable3D = null
var _keeper: Keeper3D
var _candidates: Array[Interactable3D] = []

func _ready() -> void:
	_keeper = get_parent() as Keeper3D
	collision_layer = 0
	collision_mask = 4
	monitorable = false
	area_entered.connect(_on_area_entered)
	area_exited.connect(_on_area_exited)

func _physics_process(_delta: float) -> void:
	var best := _choose()
	if best != target:
		target = best
		target_changed.emit(target)

func _choose() -> Interactable3D:
	if _keeper == null or not _keeper.is_local:
		return null
	var facing_dir := _keeper.facing_vector()
	var here := _keeper.plane_position()
	var best: Interactable3D = null
	var best_score := -INF
	for candidate in _candidates:
		if not is_instance_valid(candidate) or not candidate.can_interact():
			continue
		# What you already have hold of is what your button is for, whichever
		# way you happen to be facing: you should never have to turn round to
		# put something down.
		var held := candidate as Carryable3D
		if held != null and held.holders().has(_keeper.slot):
			return candidate
		var there := Vector2(candidate.global_position.x, candidate.global_position.z)
		var offset := there - here
		var distance := offset.length()
		if distance > candidate.reach:
			continue
		var alignment: float = 1.0 if distance < 0.05 else facing_dir.dot(offset / distance)
		if alignment < FACING_CUTOFF:
			continue
		var score: float = alignment * FACING_WEIGHT - distance
		if score > best_score:
			best_score = score
			best = candidate
	return best

func _on_area_entered(area: Area3D) -> void:
	var it := area as Interactable3D
	if it != null and not _candidates.has(it):
		_candidates.append(it)

func _on_area_exited(area: Area3D) -> void:
	var it := area as Interactable3D
	if it != null:
		_candidates.erase(it)
