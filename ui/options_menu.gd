class_name OptionsMenu
extends PanelContainer
## Options screen (M4), built in code: audio volumes per bus with mute, time of day (sky),
## graphics quality,
## fullscreen and FPS readout, and chase-camera distance, drag speed and invert.
## Everything saves as soon as it changes. Used from the title screen and the race setup.

signal closed

var _time_opt: OptionButton

## GameSettings is an autoload (an instance); its static helpers are called on the script.
const _SETTINGS_SCRIPT := preload("res://settings/game_settings.gd")
const AUDIO_ROWS := [[&"Master", "Master volume"], [&"Music", "Music"], [&"SFX", "Sound effects"], [&"UI", "Menu sounds"]]


func _init() -> void:
	name = "Options"
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH
	custom_minimum_size = Vector2(460, 0)
	add_theme_stylebox_override("panel", UiStyle.card_box())


func _ready() -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	add_child(box)
	var title := Label.new()
	title.text = "Options"
	title.add_theme_font_size_override("font_size", 28)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)

	_heading(box, "Audio")
	var grid := _grid(box, 3)
	for row: Array in AUDIO_ROWS:
		var bus: StringName = row[0]
		_row_label(grid, row[1])
		var slider := _slider(0.0, 1.0, 0.05, AudioSettings.get_volume(bus))
		slider.value_changed.connect(func(v: float) -> void: AudioSettings.set_volume(bus, v))
		grid.add_child(slider)
		var mute := CheckBox.new()
		mute.text = "Mute"
		mute.button_pressed = AudioSettings.is_muted(bus)
		UiStyle.style_check(mute)
		mute.toggled.connect(func(on: bool) -> void: AudioSettings.set_muted(bus, on))
		grid.add_child(mute)

	_heading(box, "Graphics")
	grid = _grid(box, 2)
	_row_label(grid, "Quality")
	var q := OptionButton.new()
	for n: String in GameSettings.QUALITY_NAMES:
		q.add_item(n)
	q.select(GameSettings.quality)
	q.item_selected.connect(func(i: int) -> void: GameSettings.set_option("quality", i))
	grid.add_child(q)
	_row_label(grid, "Time of day")
	_time_opt = time_picker()
	grid.add_child(_time_opt)
	if _SETTINGS_SCRIPT.can_fullscreen():
		_row_label(grid, "Fullscreen")
		grid.add_child(_check(GameSettings.fullscreen, "fullscreen"))
	_row_label(grid, "Show FPS")
	grid.add_child(_check(GameSettings.show_fps, "show_fps"))

	_heading(box, "Camera")
	grid = _grid(box, 2)
	_row_label(grid, "Follow distance")
	var dist := _slider(GameSettings.CAMERA_DISTANCE_MIN, GameSettings.CAMERA_DISTANCE_MAX, 0.05, GameSettings.camera_distance)
	dist.value_changed.connect(func(v: float) -> void: GameSettings.set_option("camera_distance", v))
	grid.add_child(dist)
	_row_label(grid, "Drag speed")
	var orbit := _slider(GameSettings.ORBIT_SPEED_MIN, GameSettings.ORBIT_SPEED_MAX, 0.05, GameSettings.orbit_speed)
	orbit.value_changed.connect(func(v: float) -> void: GameSettings.set_option("orbit_speed", v))
	grid.add_child(orbit)
	_row_label(grid, "Invert drag")
	grid.add_child(_check(GameSettings.invert_drag, "invert_drag"))

	_heading(box, "Race")
	grid = _grid(box, 2)
	_row_label(grid, "Pack pacing (keep marbles bunched)")
	grid.add_child(_check(GameSettings.pack_pacing, "pack_pacing"))

	box.add_child(UiStyle.text_button("Back", func() -> void: closed.emit(), true, 22, 48.0))


func _heading(box: VBoxContainer, text: String) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 20)
	l.add_theme_color_override("font_color", UiStyle.ACCENT)
	box.add_child(l)


func _grid(box: VBoxContainer, columns: int) -> GridContainer:
	var g := GridContainer.new()
	g.columns = columns
	g.add_theme_constant_override("h_separation", 12)
	box.add_child(g)
	return g


func _row_label(grid: GridContainer, text: String) -> void:
	var l := Label.new()
	l.text = text
	l.custom_minimum_size = Vector2(150, 0)
	grid.add_child(l)


func _slider(lo: float, hi: float, step: float, value: float) -> HSlider:
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = value
	s.custom_minimum_size = Vector2(200, 32)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return s


func _check(on: bool, key: String) -> CheckBox:
	var c := CheckBox.new()
	c.button_pressed = on
	UiStyle.style_check(c)
	c.toggled.connect(func(v: bool) -> void: GameSettings.set_option(key, v))
	return c



## Dropdown for the sky's time of day (also used on the race setup page).
static func time_picker() -> OptionButton:
	var t := OptionButton.new()
	for n: String in Daylight.NAMES:
		t.add_item(n)
	t.select(GameSettings.time_of_day)
	t.item_selected.connect(func(i: int) -> void: GameSettings.set_option("time_of_day", i))
	return t


func _notification(what: int) -> void:
	# The setup page has its own time-of-day dropdown: show the current choice here too.
	if what == NOTIFICATION_VISIBILITY_CHANGED and visible and _time_opt != null:
		_time_opt.select(GameSettings.time_of_day)
