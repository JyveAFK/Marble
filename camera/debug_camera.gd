class_name DebugCamera
extends Camera3D
## Track inspection camera.
##   Fly:  hold right mouse (or drag on touch) to look, WASD to move, Q/E down/up,
##         Shift for speed, mouse wheel changes fly speed.
##   Ride: follows the track centerline using the track's up vector, so it banks and
##         twists with the track. +/- change ride speed.
##   Overview: frames the whole track.

enum Mode { FLY, RIDE, OVERVIEW }

var mode := Mode.OVERVIEW
var fly_speed := 12.0
var ride_speed := 6.0
var ride_distance := 0.0
var _path: TrackPath
var _yaw := 0.0
var _pitch := -0.4
var _looking := false
var _bounds := AABB()


func _ready() -> void:
	# The camera is moved every rendered frame in _process (from the marbles' interpolated
	# transforms), so it must not be physics-interpolated itself.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func set_track(path: TrackPath, box: AABB) -> void:
	_path = path
	_bounds = box
	ride_distance = 0.0


func set_mode(m: Mode) -> void:
	mode = m
	if mode == Mode.OVERVIEW:
		frame_overview()
	elif mode == Mode.FLY:
		var e := global_transform.basis.get_euler()
		_pitch = e.x
		_yaw = e.y


func frame_overview() -> void:
	if _bounds.size == Vector3.ZERO:
		return
	var box := _bounds.grow(2.0)
	var c := box.get_center()
	var r := box.size.length() * 0.5
	var dist := r / tan(deg_to_rad(fov) * 0.5) * 0.95
	var dir := Vector3(0.55, 0.75, 1.0).normalized()
	look_at_from_position(c + dir * dist, c, Vector3.UP)
	far = maxf(1000.0, dist * 3.0)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			_looking = event.pressed
			if _looking and mode != Mode.FLY:
				set_mode(Mode.FLY)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			fly_speed = minf(fly_speed * 1.2, 200.0)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			fly_speed = maxf(fly_speed / 1.2, 1.0)
	elif event is InputEventMouseMotion and _looking:
		_look(event.relative)
	elif event is InputEventScreenDrag:
		if mode != Mode.FLY:
			set_mode(Mode.FLY)
		_look(event.relative)
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_EQUAL, KEY_KP_ADD:
				ride_speed = minf(ride_speed * 1.25, 60.0)
			KEY_MINUS, KEY_KP_SUBTRACT:
				ride_speed = maxf(ride_speed / 1.25, 1.0)


func _look(rel: Vector2) -> void:
	_yaw -= rel.x * 0.004
	_pitch = clampf(_pitch - rel.y * 0.004, -1.5, 1.5)
	basis = Basis.from_euler(Vector3(_pitch, _yaw, 0.0))


func _process(delta: float) -> void:
	match mode:
		Mode.FLY:
			var move := Vector3.ZERO
			if Input.is_key_pressed(KEY_W): move.z -= 1.0
			if Input.is_key_pressed(KEY_S): move.z += 1.0
			if Input.is_key_pressed(KEY_A): move.x -= 1.0
			if Input.is_key_pressed(KEY_D): move.x += 1.0
			if Input.is_key_pressed(KEY_E): move.y += 1.0
			if Input.is_key_pressed(KEY_Q): move.y -= 1.0
			var speed := fly_speed * (4.0 if Input.is_key_pressed(KEY_SHIFT) else 1.0)
			global_position += global_transform.basis * move.normalized() * speed * delta
		Mode.RIDE:
			if _path == null or _path.size() < 2:
				return
			ride_distance += ride_speed * delta
			if ride_distance > _path.length():
				ride_distance = 0.0
			place_on_track(ride_distance)


## Puts the camera behind and above the given distance along the track, looking ahead.
func place_on_track(d: float) -> void:
	var here := _path.sample(maxf(d - 2.5, 0.0))
	var ahead := _path.sample(d + 3.0)
	var up: Vector3 = here.up
	var pos: Vector3 = here.pos + up * 1.3
	look_at_from_position(pos, ahead.pos + ahead.up * 0.4, up)
