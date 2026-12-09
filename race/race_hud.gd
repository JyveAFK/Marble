class_name RaceHud
extends CanvasLayer
## Race screen UI, built in code: pre-race setup (seed, length, pick a marble, Options,
## back to the title screen), live standings, clock and finish window, camera buttons, and the results table.

## Race lengths in minutes (about), shown by route name.
const LENGTHS := [1.0, 3.0, 5.0, 10.0]
const LENGTH_NAMES := ["Very short route", "Short route", "Medium route", "Long route"]
## End card stats for your marble: [key, icon, name].
const END_STATS := [
	["place", Glyph.Kind.TROPHY, "Place"], ["time", Glyph.Kind.CLOCK, "Time"],
	["top_speed", Glyph.Kind.SPEED, "Top speed"], ["overtakes", Glyph.Kind.OVERTAKE, "Marbles passed"],
	["overtaken", Glyph.Kind.OVERTAKEN, "Times passed"], ["spins", Glyph.Kind.SPIN, "Spins"],
]
## Shown while the track is being built.
const LOADING_IMAGE := "res://LuvDGodot.png"

var race: Race
var _setup: Control
var _picker: MarblePicker
var _picked_label: Label
var _time_opt: OptionButton
## Per stat, its five pip panels.
var _stat_pips: Array = []
var _options: OptionsMenu
var _seed_edit: LineEdit
var _length_opt: OptionButton
var _picked := 0
var _standings: VBoxContainer
var _standings_panel: PanelContainer
var _clock: Label
var _toast: Label
var _toast_time := 0.0
var _watch_bar: HBoxContainer
var _watch_label: Label
var _results: CenterContainer
var _card: PanelContainer
var _end_title: Label
var _end_sub: Label
var _score_label: Label
var _total_label: Label
var _stat_values := {}
var _again_button: Button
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
	# Full screen, in the title screen's style: the name, a card with the track settings,
	# the eight 3D marbles to click on, and the start button.
	var shade := ColorRect.new()
	shade.color = Color(0.0, 0.0, 0.0, 0.88)
	_setup = shade
	_setup.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_setup)
	var page := VBoxContainer.new()
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	page.offset_left = 40
	page.offset_right = -40
	page.offset_top = 16
	page.offset_bottom = -16
	page.add_theme_constant_override("separation", 8)
	_setup.add_child(page)
	page.add_child(UiStyle.title(46))

	var card_row := CenterContainer.new()
	page.add_child(card_row)
	var card := UiStyle.card()
	card_row.add_child(card)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 10)
	card.add_child(grid)
	grid.add_child(UiStyle.label("Track seed", 20, UiStyle.INK_DIM))
	var seed_row := HBoxContainer.new()
	seed_row.add_theme_constant_override("separation", 8)
	grid.add_child(seed_row)
	_seed_edit = LineEdit.new()
	_seed_edit.custom_minimum_size = Vector2(200, 44)
	_seed_edit.add_theme_font_size_override("font_size", 20)
	seed_row.add_child(_seed_edit)
	seed_row.add_child(UiStyle.icon_button(Glyph.Kind.DICE, "Random seed", "", _random_seed))
	grid.add_child(UiStyle.label("Route", 20, UiStyle.INK_DIM))
	_length_opt = OptionButton.new()
	_length_opt.custom_minimum_size = Vector2(0, 44)
	_length_opt.add_theme_font_size_override("font_size", 20)
	for label in LENGTH_NAMES:
		_length_opt.add_item(label)
	grid.add_child(_length_opt)
	grid.add_child(UiStyle.label("Time of day", 20, UiStyle.INK_DIM))
	_time_opt = OptionsMenu.time_picker()
	_time_opt.custom_minimum_size = Vector2(0, 44)
	_time_opt.add_theme_font_size_override("font_size", 20)
	grid.add_child(_time_opt)

	var pl := UiStyle.label("Pick your marble", 22)
	pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page.add_child(pl)
	_picker = MarblePicker.new()
	_picker.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_picker.custom_minimum_size = Vector2(640, 150)
	_picker.picked.connect(_pick)
	page.add_child(_picker)
	_picked_label = UiStyle.label("", 22)
	_picked_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page.add_child(_picked_label)
	# The picked marble's stats (M6): a row of five pips per stat.
	var stats_row := HBoxContainer.new()
	stats_row.alignment = BoxContainer.ALIGNMENT_CENTER
	stats_row.add_theme_constant_override("separation", 26)
	page.add_child(stats_row)
	for stat_name: String in Marble.STAT_NAMES:
		var group := HBoxContainer.new()
		group.add_theme_constant_override("separation", 4)
		stats_row.add_child(group)
		var l := UiStyle.label(stat_name, 15, UiStyle.INK_DIM)
		l.custom_minimum_size = Vector2(0, 0)
		group.add_child(l)
		var pips: Array[Panel] = []
		for k in 5:
			var pip := Panel.new()
			pip.custom_minimum_size = Vector2(12, 12)
			pip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			group.add_child(pip)
			pips.append(pip)
		_stat_pips.append(pips)

	# Options, Start race and Title in one row along the bottom.
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 14)
	page.add_child(buttons)
	buttons.add_child(UiStyle.icon_button(Glyph.Kind.GEAR, "Options", "Options", _show_options))
	var go := UiStyle.text_button("Start race", _on_start, true, 26, 84.0)
	go.custom_minimum_size.x = 340
	buttons.add_child(go)
	buttons.add_child(UiStyle.icon_button(Glyph.Kind.HOME, "Title screen", "Title", func() -> void: race.go_to_title()))
	var dbg := UiStyle.text_button("Track overview", func() -> void: get_tree().change_scene_to_file("res://ui/track_debug.tscn"), false, 13, 30.0)
	dbg.size_flags_vertical = Control.SIZE_SHRINK_END
	buttons.add_child(dbg)
	_options = OptionsMenu.new()
	_options.visible = false
	_options.closed.connect(_hide_options)
	add_child(_options)


func _random_seed() -> void:
	_seed_edit.text = str(randi() % 1000000)


func _show_options() -> void:
	_setup.visible = false
	_options.visible = true


func _hide_options() -> void:
	_options.visible = false
	_setup.visible = true
	_time_opt.select(GameSettings.time_of_day)


func _pick(i: int) -> void:
	_picked = i
	_picker.select(i)
	_picked_label.text = "%d %s  (%s %s)" % [i + 1, Marble.NAMES[i], Marble.LOOKS[i][1], Marble.LOOKS[i][0]]
	_picked_label.add_theme_color_override("font_color", (Marble.COLORS[i] as Color).lightened(0.3))
	var c: Color = Marble.COLORS[i]
	for k in _stat_pips.size():
		var value := int(Marble.STATS[i][k])
		var pips: Array[Panel] = _stat_pips[k]
		for j in pips.size():
			var sb := StyleBoxFlat.new()
			sb.set_corner_radius_all(6)
			sb.bg_color = c.lightened(0.2) if j < value else Color(UiStyle.INK, 0.12)
			pips[j].add_theme_stylebox_override("panel", sb)
	GameSettings.set_option("marble", i)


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
	UiStyle.style_button(b)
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
		_stop_button.visible = race.next_countdown > 0.0
	if not _clock.visible:
		return
	match race.state:
		Race.State.COUNTDOWN:
			_clock.text = str(ceili(race.countdown))
		Race.State.RACING:
			if race.first_finish >= 0.0:
				_clock.text = "%.1f   Finish window %.1fs" % [race.race_time, maxf(0.0, race.first_finish + race.finish_window - race.race_time)]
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
	# The end card, in the style of the finish cards in Downhill Surf and Solar Punk Glider:
	# your result and score up top, your marble's stats, the standings, and round icon
	# buttons (race again, next seed, random seed, pick a marble, title).
	_results = CenterContainer.new()
	_results.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_results.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_results)
	_card = UiStyle.card()
	_card.custom_minimum_size = Vector2(640, 0)
	_results.add_child(_card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	_card.add_child(v)
	_end_title = UiStyle.label("", 30)
	_end_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_end_title)
	_end_sub = UiStyle.label("", 16, UiStyle.INK_DIM)
	_end_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_end_sub)
	_score_label = UiStyle.label("", 34, UiStyle.ACCENT)
	_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_score_label)
	_total_label = UiStyle.label("", 18, UiStyle.INK_DIM)
	_total_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_total_label)
	v.add_child(HSeparator.new())
	var stats_center := CenterContainer.new()
	v.add_child(stats_center)
	var stats := GridContainer.new()
	stats.columns = END_STATS.size()
	stats.add_theme_constant_override("h_separation", 10)
	stats.add_theme_constant_override("v_separation", 8)
	stats_center.add_child(stats)
	for st: Array in END_STATS:
		var tile := VBoxContainer.new()
		tile.custom_minimum_size = Vector2(100, 0)
		tile.add_theme_constant_override("separation", 0)
		var g := Glyph.make(st[1], 30.0)
		g.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		tile.add_child(g)
		var value := UiStyle.label("", 22)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tile.add_child(value)
		var name_l := UiStyle.label(st[2], 13, UiStyle.INK_DIM)
		name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tile.add_child(name_l)
		stats.add_child(tile)
		_stat_values[st[0]] = value
	v.add_child(HSeparator.new())
	var table_center := CenterContainer.new()
	v.add_child(table_center)
	_results_grid = GridContainer.new()
	_results_grid.columns = 6
	_results_grid.add_theme_constant_override("h_separation", 14)
	_results_grid.add_theme_constant_override("v_separation", 2)
	table_center.add_child(_results_grid)
	var next_row := HBoxContainer.new()
	next_row.alignment = BoxContainer.ALIGNMENT_CENTER
	next_row.add_theme_constant_override("separation", 12)
	v.add_child(next_row)
	_next_label = UiStyle.label("", 16, UiStyle.INK_DIM)
	next_row.add_child(_next_label)
	_stop_button = UiStyle.text_button("Stay here", _stay_here, false, 14, 30.0)
	next_row.add_child(_stop_button)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 10)
	v.add_child(buttons)
	_again_button = UiStyle.icon_button(Glyph.Kind.REPLAY, "Race this track again (R)", "Again", _race_again, true)
	buttons.add_child(_again_button)
	buttons.add_child(UiStyle.icon_button(Glyph.Kind.NEXT, "Next track (seed + 1)", "Next", func() -> void: race.next_race()))
	buttons.add_child(UiStyle.icon_button(Glyph.Kind.DICE, "A random new track (N)", "Random", _random_race))
	buttons.add_child(UiStyle.icon_button(Glyph.Kind.MARBLE, "Pick a different marble", "Marble", _change_marble))
	buttons.add_child(UiStyle.icon_button(Glyph.Kind.HOME, "Back to the title screen", "Title", func() -> void: race.go_to_title()))
	var hint := UiStyle.label("R again   N random track   H hide this card   Esc setup", 13, UiStyle.INK_DIM)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.visible = not (OS.has_feature("mobile") or DisplayServer.is_touchscreen_available())
	v.add_child(hint)


func _stay_here() -> void:
	race.stop_countdown()
	_stop_button.visible = false


func _race_again() -> void:
	race.stop_countdown()
	race.start_race()


func _random_race() -> void:
	race.stop_countdown()
	race.config.track_seed = randi() % 1000000
	race.start_race()


## Setup page with the next seed ready, so the player can switch marble and carry on.
func _change_marble() -> void:
	race.stop_countdown()
	race.config.track_seed += 1
	show_setup()


func show_results(rows: Array) -> void:
	_stop_button.visible = race.next_countdown > 0.0
	var mine: Dictionary = {}
	for r: Dictionary in rows:
		if r.player:
			mine = r
	var c: Color = mine.get("color", UiStyle.ACCENT)
	_card.add_theme_stylebox_override("panel", UiStyle.card_box(c))
	var place: int = mine.get("place", 0)
	var finished: bool = float(mine.get("time", -1.0)) >= 0.0
	if place == 1 and finished:
		_end_title.text = "%s wins!" % mine.name
	elif finished:
		_end_title.text = "%s finished %s" % [mine.name, _ordinal(place)]
	else:
		_end_title.text = "%s is still rolling" % mine.get("name", "")
	_end_title.add_theme_color_override("font_color", c.lightened(0.35))
	var winner: Dictionary = rows[0] if not rows.is_empty() else {}
	_end_sub.text = "Seed %d   %s   Winner %s %.1fs" % [race.config.track_seed,
			LENGTH_NAMES[maxi(0, LENGTHS.find(race.config.length_minutes))],
			winner.get("name", "-"), float(winner.get("time", 0.0))]
	var pts: int = mine.get("points", 0)
	_score_label.text = "Score +%d" % pts
	_total_label.text = "Total %d after %d race%s" % [race.session_points, race.races_run, "" if race.races_run == 1 else "s"] + \
			("   (too late for points)" if finished and pts == 0 else "")
	var t: float = mine.get("time", -1.0)
	_stat_values.time.text = ("%.1fs" % t) if t >= 0.0 else "-"
	_stat_values.place.text = _ordinal(place) if place > 0 else "-"
	_stat_values.top_speed.text = "%d km/h" % roundi(float(mine.get("max_speed", 0.0)) * 3.6)
	_stat_values.overtakes.text = str(mine.get("overtakes", 0))
	_stat_values.overtaken.text = str(mine.get("overtaken", 0))
	_stat_values.spins.text = str(mine.get("spins", 0))
	for child in _results_grid.get_children():
		child.queue_free()
	for h: String in ["", "", "Marble", "Time", "Points", "Passed"]:
		_results_grid.add_child(UiStyle.label(h, 13, UiStyle.INK_DIM))
	for r: Dictionary in rows:
		var col := UiStyle.ACCENT if r.player else UiStyle.INK
		_results_grid.add_child(UiStyle.label(_ordinal(r.place), 16, col))
		var sw := _swatch(r.color, 14)
		sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_results_grid.add_child(sw)
		_results_grid.add_child(UiStyle.label(r.name + ("  (you)" if r.player else ""), 16, col))
		var rt: float = r.time
		_results_grid.add_child(UiStyle.label(("%.1fs" % rt) if rt >= 0.0 else "rolling", 16, col))
		_results_grid.add_child(UiStyle.label(str(r.points), 16, col))
		_results_grid.add_child(UiStyle.label(str(r.overtakes), 16, col))
	_results.visible = true
	_clock.visible = false
	_again_button.grab_focus.call_deferred()


func toggle_results() -> void:
	_results.visible = not _results.visible
	_clock.visible = not _results.visible


func refresh_results(rows: Array) -> void:
	if _results.visible:
		show_results(rows)
