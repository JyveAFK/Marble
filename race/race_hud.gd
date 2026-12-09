class_name RaceHud
extends CanvasLayer
## Race screen UI, built in code: pre-race setup (seed, length, pick a marble, Options,
## back to the title screen), live standings, clock and finish window, camera buttons, and the results table.

## Race lengths in minutes (about), shown by route name.
const LENGTHS := [1.0, 3.0, 5.0, 10.0]
const LENGTH_NAMES := ["Very short route", "Short route", "Medium route", "Long route"]
## Shown while the track is being built.
const LOADING_IMAGE := "res://LuvDGodot.png"

var race: Race
var _setup: PanelContainer
var _options: OptionsMenu
var _seed_edit: LineEdit
var _length_opt: OptionButton
var _pick_buttons: Array[Button] = []
var _picked := 0
var _standings: VBoxContainer
var _standings_panel: PanelContainer
var _clock: Label
var _toast: Label
var _toast_time := 0.0
var _watch_bar: HBoxContainer
var _watch_label: Label
var _results: PanelContainer
var _results_grid: GridContainer
var _next_label: Label
var _stop_button: Button
var _message: Label
var _loading: ColorRect
var _refresh := 0.0


func setup(p_race: Race) -> void:
	race = p_race
	_make_setup()
	_make_race_ui()
	_make_results()
	_make_loading()
	_message = _label(22)
	_message.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_message.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_message.grow_vertical = Control.GROW_DIRECTION_BOTH
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_message)
	_hide_all()


func _hide_all() -> void:
	_setup.visible = false
	_options.visible = false
	_standings_panel.visible = false
	_clock.visible = false
	_watch_bar.visible = false
	_results.visible = false
	_message.visible = false
	_toast.visible = false
	_loading.visible = false


## Loading screen: the LuvDGodot logo on black while the track builds.
func _make_loading() -> void:
	_loading = ColorRect.new()
	_loading.color = Color.BLACK
	_loading.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_loading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_loading)
	var tex := load(LOADING_IMAGE) as Texture2D
	if tex == null:
		push_warning("Loading image missing: " + LOADING_IMAGE)
		return
	var img := TextureRect.new()
	img.texture = tex
	img.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	img.offset_left = 40
	img.offset_right = -40
	img.offset_top = 40
	img.offset_bottom = -90
	img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	img.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_loading.add_child(img)
	var note := _label(20)
	note.text = "Building the track..."
	note.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	note.grow_horizontal = Control.GROW_DIRECTION_BOTH
	note.grow_vertical = Control.GROW_DIRECTION_BEGIN
	note.offset_bottom = -40
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_loading.add_child(note)


static func _label(size: int) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", maxi(2, roundi(size / 6.0)))
	return l


static func _swatch(c: Color, size := 16) -> ColorRect:
	var r := ColorRect.new()
	r.color = c
	r.custom_minimum_size = Vector2(size, size)
	return r


# --- Setup ---------------------------------------------------------------------------------

func _make_setup() -> void:
	_setup = PanelContainer.new()
	_setup.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_setup.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_setup.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(_setup)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	_setup.add_child(box)
	var title := _label(26)
	title.text = "Marble Roller"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var row := HBoxContainer.new()
	box.add_child(row)
	var sl := Label.new()
	sl.text = "Track seed"
	row.add_child(sl)
	_seed_edit = LineEdit.new()
	_seed_edit.custom_minimum_size = Vector2(140, 0)
	row.add_child(_seed_edit)
	var rnd := Button.new()
	rnd.text = "Random"
	rnd.pressed.connect(func() -> void: _seed_edit.text = str(randi() % 1000000))
	row.add_child(rnd)
	_length_opt = OptionButton.new()
	for label in LENGTH_NAMES:
		_length_opt.add_item(label)
	box.add_child(_length_opt)
	var pl := Label.new()
	pl.text = "Pick your marble"
	box.add_child(pl)
	var grid := GridContainer.new()
	grid.columns = 4
	box.add_child(grid)
	for i in 8:
		var b := Button.new()
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(96, 44)
		b.text = "%d %s" % [i + 1, Marble.NAMES[i]]
		var sb := StyleBoxFlat.new()
		sb.bg_color = Marble.COLORS[i]
		sb.set_corner_radius_all(22)
		var sp := sb.duplicate() as StyleBoxFlat
		sp.border_color = Color.WHITE
		sp.set_border_width_all(4)
		b.add_theme_stylebox_override("normal", sb)
		b.add_theme_stylebox_override("hover", sb)
		b.add_theme_stylebox_override("pressed", sp)
		b.add_theme_stylebox_override("hover_pressed", sp)
		b.add_theme_color_override("font_color", Color.WHITE)
		b.add_theme_color_override("font_pressed_color", Color.WHITE)
		b.add_theme_color_override("font_outline_color", Color.BLACK)
		b.add_theme_constant_override("outline_size", 4)
		b.pressed.connect(_pick.bind(i))
		grid.add_child(b)
		_pick_buttons.append(b)
	var go := Button.new()
	go.text = "Start race"
	go.custom_minimum_size = Vector2(0, 48)
	go.pressed.connect(_on_start)
	box.add_child(go)
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 8)
	box.add_child(row2)
	var opts := Button.new()
	opts.text = "Options"
	opts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opts.pressed.connect(_show_options)
	row2.add_child(opts)
	var back := Button.new()
	back.text = "Title screen"
	back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	back.pressed.connect(func() -> void: race.go_to_title())
	row2.add_child(back)
	var dbg := Button.new()
	dbg.text = "Track debug screen"
	dbg.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://ui/track_debug.tscn"))
	box.add_child(dbg)
	_options = OptionsMenu.new()
	_options.visible = false
	_options.closed.connect(_hide_options)
	add_child(_options)


func _show_options() -> void:
	_setup.visible = false
	_options.visible = true


func _hide_options() -> void:
	_options.visible = false
	_setup.visible = true


func _pick(i: int) -> void:
	_picked = i
	for k in _pick_buttons.size():
		_pick_buttons[k].set_pressed_no_signal(k == i)


func show_setup() -> void:
	_hide_all()
	var c: RaceConfig = race.config
	_seed_edit.text = str(c.track_seed)
	_length_opt.select(maxi(0, LENGTHS.find(c.length_minutes)))
	_pick(c.player_marble)
	_setup.visible = true


func _on_start() -> void:
	var c: RaceConfig = race.config
	c.track_seed = RaceConfig.seed_from_text(_seed_edit.text if _seed_edit.text != "" else "1")
	c.length_minutes = LENGTHS[_length_opt.selected]
	c.player_marble = _picked
	race.start_race()


func show_building() -> void:
	_hide_all()
	_loading.visible = true


func show_message(text: String) -> void:
	_message.text = text
	_message.visible = true


# --- During the race -----------------------------------------------------------------------

func _make_race_ui() -> void:
	_standings_panel = PanelContainer.new()
	_standings_panel.position = Vector2(10, 10)
	add_child(_standings_panel)
	_standings = VBoxContainer.new()
	_standings_panel.add_child(_standings)
	_clock = _label(34)
	_clock.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_clock.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_clock.offset_top = 10
	add_child(_clock)
	_toast = _label(20)
	_toast.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.offset_top = 60
	add_child(_toast)
	_watch_bar = HBoxContainer.new()
	_watch_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_watch_bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_watch_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_watch_bar.offset_bottom = -12
	_watch_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(_watch_bar)
	_watch_bar.add_child(_button("<", func() -> void: race.watch(race.watched - 1)))
	_watch_label = _label(20)
	_watch_label.custom_minimum_size = Vector2(220, 0)
	_watch_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_watch_bar.add_child(_watch_label)
	_watch_bar.add_child(_button(">", func() -> void: race.watch(race.watched + 1)))
	_watch_bar.add_child(_button("Mine", func() -> void: race.watch(race.config.player_marble)))
	_watch_bar.add_child(_button("Overview", func() -> void: race.cam.toggle_overview()))


func _button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(56, 44)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	return b


func show_race() -> void:
	_hide_all()
	_standings_panel.visible = true
	_clock.visible = true
	_watch_bar.visible = true
	_refresh_standings()


func on_watch(m: Marble) -> void:
	var mine: bool = m.index == race.config.player_marble
	_watch_label.text = "Watching %s%s" % [m.marble_name, " (yours)" if mine else ""]
	_watch_label.add_theme_color_override("font_color", m.color.lightened(0.3))


func on_finished(m: Marble, place: int, time: float, pts: int) -> void:
	if place == 1:
		_show_toast("%s wins in %.1fs! 10 second finish window open" % [m.marble_name, time])
	elif m.index == race.config.player_marble:
		_show_toast("Your marble finished %s%s" % [_ordinal(place), "" if pts > 0 else " (too late for points)"])


func on_reset(m: Marble, reason: String) -> void:
	if m.index == race.watched or m.index == race.config.player_marble:
		_show_toast("%s %s: back to the checkpoint" % [m.marble_name, "fell off" if reason != "stuck" else "got stuck"])


func _show_toast(text: String) -> void:
	_toast.text = text
	_toast.visible = true
	_toast_time = 4.0


static func _ordinal(n: int) -> String:
	var suffix := "th"
	if n % 10 == 1 and n % 100 != 11:
		suffix = "st"
	elif n % 10 == 2 and n % 100 != 12:
		suffix = "nd"
	elif n % 10 == 3 and n % 100 != 13:
		suffix = "rd"
	return "%d%s" % [n, suffix]


func _process(delta: float) -> void:
	if _toast.visible:
		_toast_time -= delta
		if _toast_time <= 0.0:
			_toast.visible = false
	if _results.visible:
		if race.next_countdown > 0.0:
			_next_label.text = "Next race (seed %d) in %d..." % [race.config.track_seed + 1, ceili(race.next_countdown)]
		else:
			_next_label.text = ""
	if not _clock.visible:
		return
	match race.state:
		Race.State.COUNTDOWN:
			_clock.text = str(ceili(race.countdown))
		Race.State.RACING:
			if race.first_finish >= 0.0:
				_clock.text = "%.1f   Finish window %.1fs" % [race.race_time, maxf(0.0, race.first_finish + Race.FINISH_WINDOW - race.race_time)]
			else:
				_clock.text = "%.1f" % race.race_time
		_:
			_clock.text = "%.1f" % race.display_time()
			if race.next_countdown > 0.0 and not _results.visible:
				_clock.text += "   Next race in %d" % ceili(race.next_countdown)
	_refresh -= delta
	if _refresh <= 0.0:
		_refresh = 0.25
		_refresh_standings()


func _refresh_standings() -> void:
	if race.flow == null:
		return
	for c in _standings.get_children():
		c.queue_free()
	var order: Array = race.flow.standings(race.finish_order)
	var leader: float = order[0].progress
	var place := 0
	for t in order:
		place += 1
		var m: Marble = t.marble
		var row := HBoxContainer.new()
		var pl := _label(16)
		pl.text = "%d" % place
		pl.custom_minimum_size = Vector2(22, 0)
		row.add_child(pl)
		row.add_child(_swatch(m.color))
		var nl := _label(16)
		var mine: bool = m.index == race.config.player_marble
		nl.text = ("> " if m.index == race.watched else "  ") + m.marble_name + (" *" if mine else "")
		nl.custom_minimum_size = Vector2(110, 0)
		row.add_child(nl)
		var info := _label(16)
		if race.finish_times.has(m.index):
			info.text = "%.1fs" % race.finish_times[m.index]
		elif place > 1:
			info.text = "-%.0fm" % (leader - t.progress)
		row.add_child(info)
		_standings.add_child(row)


# --- Results -------------------------------------------------------------------------------

func _make_results() -> void:
	_results = PanelContainer.new()
	_results.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_results.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_results.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(_results)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	_results.add_child(box)
	var title := _label(26)
	title.text = "Results"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	_results_grid = GridContainer.new()
	_results_grid.columns = 5
	_results_grid.add_theme_constant_override("h_separation", 14)
	box.add_child(_results_grid)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(row)
	_next_label = _label(20)
	_next_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_next_label)
	row.add_child(_button("Next race now", func() -> void: race.next_race()))
	row.add_child(_button("Select different marble", _change_marble))
	_stop_button = _button("Stay here", func() -> void:
		race.stop_countdown()
		_stop_button.visible = false)
	row.add_child(_stop_button)
	row.add_child(_button("Hide", func() -> void: _results.visible = false))


## Setup panel with the next seed ready, so the player can switch marble and carry on.
func _change_marble() -> void:
	race.stop_countdown()
	race.config.track_seed += 1
	show_setup()


func show_results(rows: Array) -> void:
	_stop_button.visible = race.next_countdown > 0.0
	for c in _results_grid.get_children():
		c.queue_free()
	for h in ["", "", "Marble", "Time", "Points"]:
		var l := _label(16)
		l.text = h
		_results_grid.add_child(l)
	for r in rows:
		var pl := _label(18)
		pl.text = _ordinal(r.place)
		_results_grid.add_child(pl)
		_results_grid.add_child(_swatch(r.color, 18))
		var nl := _label(18)
		nl.text = r.name + ("  (you)" if r.player else "")
		_results_grid.add_child(nl)
		var tl := _label(18)
		var t: float = r.time
		tl.text = ("%.1fs" % t) if t >= 0.0 else "still rolling"
		_results_grid.add_child(tl)
		var ptl := _label(18)
		ptl.text = str(r.points)
		_results_grid.add_child(ptl)
	_results.visible = true


func refresh_results(rows: Array) -> void:
	if _results.visible:
		show_results(rows)
