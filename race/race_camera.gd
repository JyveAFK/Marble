class_name RaceCamera
extends Camera3D
## Chase camera for the race: sits behind and above the watched marble, lined up with the
## track direction there, and eases between marbles when you switch. Overview frames the
## whole track.
##
## Drag with any mouse button (or a finger) to orbit around the marble or the track, the
## mouse wheel zooms, and a double click puts the camera back behind the marble.
## Follow distance, drag speed and invert are set on the Options screen.

enum Mode { FOLLOW, OVERVIEW }

const BACK := 3.6
const HEIGHT := 1.7
const LOOK_AHEAD := 1.5
## Higher = snappier follow.
const POS_SMOOTH := 4.0
const DIR_SMOOTH := 3.0
## Radians of orbit per pixel dragged.
const ORBIT_SPEED := 0.008
const PITCH_MIN := -0.35
const PITCH_MAX := 1.0
const ZOOM_MIN := 0.5
const ZOOM_MAX := 3.0

var mode := Mode.FOLLOW
var flow: TrackFlow
var target: Marble
var _dir := Vector3.RIGHT
var _pos := Vector3.ZERO
var _bounds := AABB()
var _snap := true
## Orbit set by dragging: yaw around the vertical, pitch up or down, and zoom.
var _yaw := 0.0
var _pitch := 0.0
var _zoom := 1.0
## Seconds the view takes to glide from the old marble to the new one on a switch
## (Race.camera_switch_time).
var switch_time := 0.8
## The point the camera looks at, minus the watched marble: jumps to (old focus - new
## marble) on a switch and fades to zero, so the view glides over instead of jumping.
var _focus_offset := Vector3.ZERO
var _focus := Vector3.ZERO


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
		if target != null and not _snap and m != null:
			# Carry on from wherever the view is now (even mid-glide).
			_focus_offset = _focus - m.get_global_transform_interpolated().origin
		target = m
		mode = Mode.FOLLOW


func toggle_overview() -> void:
	mode = Mode.OVERVIEW if mode == Mode.FOLLOW else Mode.FOLLOW
	_snap = mode == Mode.FOLLOW


func reset_orbit() -> void:
	_yaw = 0.0
	_pitch = 0.0
	_zoom = 1.0


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if mm.button_mask != 0:
			_orbit(mm.relative)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if not mb.pressed:
			return
		if mb.double_click:
			reset_orbit()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom = clampf(_zoom / 1.1, ZOOM_MIN, ZOOM_MAX)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom = clampf(_zoom * 1.1, ZOOM_MIN, ZOOM_MAX)


func _orbit(rel: Vector2) -> void:
	# Drag speed and invert come from the Options screen (GameSettings).
	var k := ORBIT_SPEED * GameSettings.orbit_speed
	var dy := -rel.y if GameSettings.invert_drag else rel.y
	_yaw -= rel.x * k
	_pitch = clampf(_pitch + dy * k, PITCH_MIN, PITCH_MAX)


## Turns a camera offset (camera minus the point it looks at) by the drag orbit.
func _orbited(offset: Vector3) -> Vector3:
	var v := offset.rotated(Vector3.UP, _yaw)
	var flat := Vector3(v.x, 0.0, v.z)
	if flat.length() > 0.001:
		var el := clampf(atan2(v.y, flat.length()) + _pitch, -0.2, 1.45)
		v = (flat.normalized() * cos(el) + Vector3.UP * sin(el)) * v.length()
	return v * _zoom


func _process(delta: float) -> void:
	if mode == Mode.OVERVIEW:
		_overview()
		return
	if target == null or flow == null:
		return
	var t := flow.tracker_of(target)
	if _snap:
		_focus_offset = Vector3.ZERO
	elif switch_time > 0.0:
		_focus_offset *= exp(-4.0 * delta / switch_time)
	else:
		_focus_offset = Vector3.ZERO
	var mpos := target.get_global_transform_interpolated().origin + _focus_offset
	_focus = mpos
	var dir := t.tangent
	dir.y = clampf(dir.y, -0.35, 0.35)
	dir = dir.normalized()
	if _snap:
		_dir = dir
	else:
		_dir = _dir.slerp(dir, 1.0 - exp(-DIR_SMOOTH * delta)).normalized()
	var d := GameSettings.camera_distance
	var want := mpos - _dir * BACK * d + Vector3.UP * HEIGHT * d
	if _snap:
		_pos = want
		_snap = false
	else:
		_pos = _pos.lerp(want, 1.0 - exp(-POS_SMOOTH * delta))
	var look := mpos + _dir * LOOK_AHEAD * maxf(cos(_yaw), 0.0)
	var cam_pos := mpos + _orbited(_pos - mpos)
	if cam_pos.distance_to(look) > 0.01:
		look_at_from_position(cam_pos, look, Vector3.UP)


func _overview() -> void:
	if _bounds.size == Vector3.ZERO:
		return
	var box := _bounds.grow(2.0)
	var c := box.get_center()
	var r := box.size.length() * 0.5
	var dist := r / tan(deg_to_rad(fov) * 0.5) * 0.95
	look_at_from_position(c + _orbited(Vector3(0.55, 0.75, 1.0).normalized() * dist), c, Vector3.UP)
	far = maxf(far, dist * 3.0 * _zoom)
