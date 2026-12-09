class_name MarblePicker
extends SubViewportContainer
## The eight marbles in 3D, in a row, turning slowly with their numbers upright. Click (or
## tap) one to pick it: it lifts, turns its number to face you and gets a ring under it.
## Left / right arrows move the pick when the picker has focus. Used on the title screen
## and the race setup page. Renders in its own little world, so it works over anything.

signal picked(index: int)

const SPACING := 0.66
## Degrees per second the marbles turn.
const SPIN := 35.0
const LIFT := 0.12
const PICK_SCALE := 1.18
## Horizontal field of view; the camera backs off so the whole row fits the width.
const FOV := 38.0

var selected := 0
var selectable := true
var _viewport: SubViewport
var _camera: Camera3D
var _marbles: Array[MeshInstance3D] = []
var _tags: Array[Label3D] = []
var _ring: MeshInstance3D
var _hover := -1
var _time := 0.0


func _init() -> void:
	stretch = true
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(640, 220)


func _ready() -> void:
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	_viewport.handle_input_locally = false
	add_child(_viewport)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.58, 0.65)
	env.ambient_light_energy = 0.6
	var we := WorldEnvironment.new()
	we.environment = env
	_viewport.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-40.0), deg_to_rad(-30.0), 0.0)
	sun.light_energy = 1.1
	_viewport.add_child(sun)
	var fill := OmniLight3D.new()
	fill.position = Vector3(-3.0, 1.5, 3.0)
	fill.light_energy = 1.4
	fill.omni_range = 10.0
	_viewport.add_child(fill)
	_camera = Camera3D.new()
	_camera.keep_aspect = Camera3D.KEEP_WIDTH
	_camera.fov = FOV
	var half := SPACING * 4.0 + 0.1
	var dist := half / tan(deg_to_rad(FOV) * 0.5)
	_camera.position = Vector3(0.0, 0.35, dist)
	_camera.rotation.x = -atan2(0.45, dist)
	_camera.current = true
	_viewport.add_child(_camera)
	var mesh := SphereMesh.new()
	mesh.radius = TrackConst.MARBLE_RADIUS
	mesh.height = TrackConst.MARBLE_RADIUS * 2.0
	mesh.radial_segments = 48
	mesh.rings = 24
	for i in Marble.NAMES.size():
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = Marble.make_material(Marble.COLORS[i], Marble.LOOKS[i][0], Marble.LOOKS[i][1], i + 1)
		mi.position = _home(i)
		mi.rotation.y = -PI * 0.5 + float(i) * 0.7
		_viewport.add_child(mi)
		_marbles.append(mi)
		var tag := Label3D.new()
		tag.text = "%d %s" % [i + 1, Marble.NAMES[i]]
		tag.font_size = 30
		tag.pixel_size = 0.0028
		tag.outline_size = 8
		tag.modulate = (Marble.COLORS[i] as Color).lightened(0.35)
		tag.position = _home(i) + Vector3(0.0, -0.45, 0.0)
		_viewport.add_child(tag)
		_tags.append(tag)
	var torus := TorusMesh.new()
	torus.inner_radius = 0.3
	torus.outer_radius = 0.36
	_ring = MeshInstance3D.new()
	_ring.mesh = torus
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.albedo_color = UiStyle.ACCENT
	_ring.material_override = rm
	_viewport.add_child(_ring)
	_ring.visible = selectable


func _home(i: int) -> Vector3:
	return Vector3((float(i) - 3.5) * SPACING, 0.0, 0.0)


func select(i: int) -> void:
	selected = clampi(i, 0, Marble.NAMES.size() - 1)


func _process(delta: float) -> void:
	_time += delta
	if _ring != null:
		_ring.visible = selectable
	for i in _marbles.size():
		var mi := _marbles[i]
		var is_picked := selectable and i == selected
		var lift := LIFT if is_picked else (LIFT * 0.5 if i == _hover and selectable else 0.0)
		var want := _home(i) + Vector3(0.0, lift + sin(_time * 2.0 + i) * 0.015, 0.0)
		var k := 1.0 - exp(-8.0 * delta)
		mi.position = mi.position.lerp(want, k)
		var sc := PICK_SCALE if is_picked else 1.0
		mi.scale = mi.scale.lerp(Vector3.ONE * sc, k)
		if is_picked:
			# Number side (+X) to the camera.
			mi.rotation.y = lerp_angle(mi.rotation.y, -PI * 0.5, k * 0.6)
		else:
			mi.rotation.y += deg_to_rad(SPIN) * delta * (1.0 if i % 2 == 0 else -1.0)
		_tags[i].modulate.a = 1.0 if (is_picked or not selectable) else 0.75
	if selectable and _ring != null:
		_ring.position = _ring.position.lerp(_home(selected) + Vector3(0.0, -0.24, 0.0), 1.0 - exp(-12.0 * delta))


func _gui_input(event: InputEvent) -> void:
	if not selectable:
		return
	var pos := Vector2(-1, -1)
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			pos = mb.position
	elif event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
		pos = (event as InputEventScreenTouch).position
	elif event is InputEventMouseMotion:
		_hover = _marble_at((event as InputEventMouseMotion).position)
		return
	elif event.is_action_pressed("ui_left"):
		_pick(posmod(selected - 1, _marbles.size()))
		accept_event()
		return
	elif event.is_action_pressed("ui_right"):
		_pick(posmod(selected + 1, _marbles.size()))
		accept_event()
		return
	if pos.x < 0.0:
		return
	var i := _marble_at(pos)
	if i >= 0:
		_pick(i)
		accept_event()


func _pick(i: int) -> void:
	select(i)
	picked.emit(selected)


## Index of the marble under a point in this control, or -1.
func _marble_at(p: Vector2) -> int:
	if _camera == null:
		return -1
	# stretch is on, so the viewport is the same size as this control.
	var vp := p
	var best := -1
	var best_d := INF
	var reach := (_camera.unproject_position(_home(1)) - _camera.unproject_position(_home(0))).length() * 0.55
	for i in _marbles.size():
		var d := _camera.unproject_position(_marbles[i].global_position).distance_to(vp)
		if d < best_d:
			best_d = d
			best = i
	return best if best_d < reach * 1.4 else -1


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT:
		_hover = -1
