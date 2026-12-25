extends Node3D
## Title screen (M4): the game's name, Play, Daily Race, Options and Quit, and the eight marbles
## turning along the bottom (click one to pick it). Play goes to the race setup.
##
## Command line (after --): race options (--seed, --length, --marble, --autostart,
## --report) go straight on to the race. --shot=path.png saves a screenshot of the title
## screen and quits (--options with it shows the Options screen first).

const RACE_SCENE := "res://race/race.tscn"
const RACE_ARGS := ["seed", "length", "marble", "autostart", "report", "timescale", "daily", "knockout"]

var _menu: VBoxContainer
var _picker: MarblePicker
var _options: OptionsMenu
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
	Marble.custom_names = Marble.names_in_scene(RACE_SCENE)
	if _cli.has("time"):
		GameSettings.time_of_day = clampi(int(_cli.time), 0, Daylight.NAMES.size() - 1)
	_apply_graphics()
	GameSettings.changed.connect(_apply_graphics)
	_make_ui()
	if _cli.has("shot"):
		if _cli.has("options"):
			_show_options()
		_take_shot()


func _apply_graphics() -> void:
	GameSettings.apply_scene(get_viewport(), ($WorldEnvironment as WorldEnvironment).environment, $Sun as DirectionalLight3D)


func _make_ui() -> void:
	var ui := CanvasLayer.new()
	add_child(ui)
	_menu = VBoxContainer.new()
	_menu.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_menu.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_menu.offset_top = 40
	_menu.custom_minimum_size = Vector2(340, 0)
	_menu.add_theme_constant_override("separation", 12)
	ui.add_child(_menu)
	_menu.add_child(UiStyle.title(72))
	var sub := UiStyle.label("Pick a marble. Watch it roll.", 20, UiStyle.INK_DIM)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_menu.add_child(sub)
	var play := _menu_button("Play", _play, true)
	var done := DailyRace.is_done(DailyRace.today())
	_menu_button("Daily Race (done today)" if done else "Daily Race", _play_daily)
	_menu_button("Options", _show_options)
	if not (OS.has_feature("web") or OS.has_feature("mobile")):
		_menu_button("Quit", func() -> void: get_tree().quit())
	play.grab_focus.call_deferred()
	# The marbles along the bottom of the screen, well clear of the buttons. Clicking one
	# picks it for the race.
	_picker = MarblePicker.new()
	_picker.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_picker.offset_top = -250
	_picker.offset_bottom = -20
	_picker.offset_left = 40
	_picker.offset_right = -40
	# Same marbles as the race's setup page: the field size picked there last (else the
	# Race node's marble_count); colours only for fields over 8.
	var field := GameSettings.marble_count
	if field <= 0:
		field = int(Marble.scene_value(RACE_SCENE, &"marble_count", 8))
	field = clampi(field, 2, Marble.MAX_MARBLES)
	_picker.colour_only = field > Marble.NAMES.size()
	_picker.available = clampi(field, 1, Marble.NAMES.size())
	_picker.select(GameSettings.marble)
	_picker.picked.connect(func(i: int) -> void: GameSettings.set_option("marble", i))
	ui.add_child(_picker)
	_options = OptionsMenu.new()
	_options.visible = false
	_options.closed.connect(_hide_options)
	ui.add_child(_options)


func _menu_button(text: String, cb: Callable, main := false) -> Button:
	var b := UiStyle.text_button(text, cb, main, 24, 54.0)
	_menu.add_child(b)
	return b


func _play() -> void:
	get_tree().change_scene_to_file(RACE_SCENE)


func _play_daily() -> void:
	GameSettings.open_daily = true
	_play()


func _show_options() -> void:
	_menu.visible = false
	_picker.visible = false
	_options.visible = true


func _hide_options() -> void:
	_options.visible = false
	_menu.visible = true
	_picker.visible = true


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
