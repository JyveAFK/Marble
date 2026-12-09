extends Node3D
## Title screen (M4): the eight marbles turning slowly under the lights, with Play,
## Options and Quit. Play goes to the race setup.
##
## Command line (after --): race options (--seed, --length, --marble, --autostart,
## --report) go straight on to the race. --shot=path.png saves a screenshot of the title
## screen and quits (--options with it shows the Options screen first).

const RACE_SCENE := "res://race/race.tscn"
const RACE_ARGS := ["seed", "length", "marble", "autostart", "report", "timescale"]
## Degrees per second each marble turns.
const SPIN := 40.0

var _marbles: Array[MeshInstance3D] = []
var _menu: VBoxContainer
var _options: OptionsMenu
var _time := 0.0
var _cli := {}


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--"):
			var kv := arg.substr(2).split("=", true, 1)
			_cli[kv[0]] = kv[1] if kv.size() > 1 else "1"
	for key: String in RACE_ARGS:
		if _cli.has(key):
			_play.call_deferred()
			return
	GameSettings.apply_scene(get_viewport(), ($WorldEnvironment as WorldEnvironment).environment, $Sun as DirectionalLight3D)
	_make_marbles()
	_make_ui()
	if _cli.has("shot"):
		if _cli.has("options"):
			_show_options()
		_take_shot()


func _make_marbles() -> void:
	var mesh := SphereMesh.new()
	mesh.radius = TrackConst.MARBLE_RADIUS
	mesh.height = TrackConst.MARBLE_RADIUS * 2.0
	mesh.radial_segments = 48
	mesh.rings = 24
	for i in Marble.NAMES.size():
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = Marble.make_material(Marble.COLORS[i], Marble.LOOKS[i][0], Marble.LOOKS[i][1], i + 1)
		# A gentle arc of eight, number side towards the camera.
		var x := (float(i) - 3.5) * 0.62
		mi.position = Vector3(x, -0.35 - x * x * 0.03, -absf(x) * 0.15)
		mi.rotation = Vector3(0.0, PI * 0.5 + float(i) * 0.4, 0.2)
		add_child(mi)
		_marbles.append(mi)
		var tag := Label3D.new()
		tag.text = "%d %s\n%s %s" % [i + 1, Marble.NAMES[i], Marble.LOOKS[i][1], Marble.LOOKS[i][0]]
		tag.font_size = 28
		tag.pixel_size = 0.0022
		tag.outline_size = 8
		tag.modulate = (Marble.COLORS[i] as Color).lightened(0.35)
		tag.position = mi.position + Vector3(0.0, -0.42, 0.0)
		add_child(tag)


func _make_ui() -> void:
	var ui := CanvasLayer.new()
	add_child(ui)
	_menu = VBoxContainer.new()
	_menu.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_menu.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_menu.offset_top = 50
	_menu.custom_minimum_size = Vector2(320, 0)
	_menu.add_theme_constant_override("separation", 12)
	ui.add_child(_menu)
	var title := Label.new()
	title.text = "Marble Roller"
	title.add_theme_font_size_override("font_size", 64)
	title.add_theme_color_override("font_outline_color", Color.BLACK)
	title.add_theme_constant_override("outline_size", 10)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_menu.add_child(title)
	var sub := Label.new()
	sub.text = "Pick a marble. Watch it roll."
	sub.add_theme_font_size_override("font_size", 20)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_menu.add_child(sub)
	var play := _menu_button("Play", _play)
	_menu_button("Options", _show_options)
	if not (OS.has_feature("web") or OS.has_feature("mobile")):
		_menu_button("Quit", func() -> void: get_tree().quit())
	play.grab_focus.call_deferred()
	_options = OptionsMenu.new()
	_options.visible = false
	_options.closed.connect(_hide_options)
	ui.add_child(_options)


func _menu_button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 52)
	b.add_theme_font_size_override("font_size", 24)
	b.pressed.connect(cb)
	_menu.add_child(b)
	return b


func _play() -> void:
	get_tree().change_scene_to_file(RACE_SCENE)


func _show_options() -> void:
	_menu.visible = false
	_options.visible = true


func _hide_options() -> void:
	_options.visible = false
	_menu.visible = true


func _process(delta: float) -> void:
	_time += delta
	for i in _marbles.size():
		var mi := _marbles[i]
		mi.rotate_y(deg_to_rad(SPIN) * delta * (1.0 if i % 2 == 0 else -1.0))
		mi.rotate_object_local(Vector3.RIGHT, deg_to_rad(SPIN * 0.3) * delta)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == KEY_ESCAPE:
		if _options != null and _options.visible:
			_hide_options()


func _take_shot() -> void:
	for i in 10:
		await get_tree().process_frame
	var path: String = _cli.shot
	get_viewport().get_texture().get_image().save_png(path)
	print("Saved ", path)
	get_tree().quit()
