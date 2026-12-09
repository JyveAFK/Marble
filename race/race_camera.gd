class_name RaceCamera
extends Camera3D
## Chase camera for the race: sits behind and above the watched marble, lined up with the
## track direction there, and eases between marbles when you switch. Overview frames the
## whole track.

enum Mode { FOLLOW, OVERVIEW }

const BACK := 3.6
const HEIGHT := 1.7
const LOOK_AHEAD := 1.5
## Higher = snappier follow.
const POS_SMOOTH := 4.0
const DIR_SMOOTH := 3.0

var mode := Mode.FOLLOW
var flow: TrackFlow
var target: Marble
var _dir := Vector3.RIGHT
var _pos := Vector3.ZERO
var _bounds := AABB()
var _snap := true


func _ready() -> void:
	# The camera is moved every rendered frame in _process (from the marbles' interpolated
	# transforms), so it must not be physics-interpolated itself.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func setup(p_flow: TrackFlow, box: AABB) -> void:
	flow = p_flow
	_bounds = box
	_snap = true


func watch(m: Marble) -> void:
	if m != target:
		target = m
		mode = Mode.FOLLOW


func toggle_overview() -> void:
	mode = Mode.OVERVIEW if mode == Mode.FOLLOW else Mode.FOLLOW
	_snap = mode == Mode.FOLLOW


func _process(delta: float) -> void:
	if mode == Mode.OVERVIEW:
		_overview()
		return
	if target == null or flow == null:
		return
	var t := flow.tracker_of(target)
	var mpos := target.get_global_transform_interpolated().origin
	var dir := t.tangent
	dir.y = clampf(dir.y, -0.35, 0.35)
	dir = dir.normalized()
	if _snap:
		_dir = dir
	else:
		_dir = _dir.slerp(dir, 1.0 - exp(-DIR_SMOOTH * delta)).normalized()
	var want := mpos - _dir * BACK + Vector3.UP * HEIGHT
	if _snap:
		_pos = want
		_snap = false
	else:
		_pos = _pos.lerp(want, 1.0 - exp(-POS_SMOOTH * delta))
	var look := mpos + _dir * LOOK_AHEAD
	if _pos.distance_to(look) > 0.01:
		look_at_from_position(_pos, look, Vector3.UP)


func _overview() -> void:
	if _bounds.size == Vector3.ZERO:
		return
	var box := _bounds.grow(2.0)
	var c := box.get_center()
	var r := box.size.length() * 0.5
	var dist := r / tan(deg_to_rad(fov) * 0.5) * 0.95
	look_at_from_position(c + Vector3(0.55, 0.75, 1.0).normalized() * dist, c, Vector3.UP)
	far = maxf(far, dist * 3.0)
