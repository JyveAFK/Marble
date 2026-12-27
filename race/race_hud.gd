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
## The setup page's Mode choices.
const MODE_KNOCKOUT := 2
## Shown while the track is being built.
const LOADING_IMAGE := "res://LuvDGodot.png"

## Live standings panel looks, each on its own so they can be compared (all off = the
## original plain list). They apply at once, also from the remote inspector.
@export_group("Standings panel")
## Round colour dots instead of squares.
@export var standings_dots := false
## Your marble's row gets an accent bar and colour (instead of "> name *"); the watched
## marble's row is lightly highlighted.
@export var standings_player_bar := false
## Gaps right-aligned in a monospace font.
@export var standings_mono_gap := false
## Gaps as time behind the leader ("+1.2s") instead of distance ("-12m").
@export var standings_gap_seconds := false
## Rows slide to their new place when the order changes.
@export var standings_animate := false
## A rounded translucent card behind the list.
@export var standings_card := false
## Gold, silver and bronze tint for the top three.
@export var standings_medals := false
@export_group("")

const ROW_H := 26.0
## Touch flipper pads (pinball mode on touch screens), in pixels at the 1280x720 base size.
const PAD_SIZE := Vector2(190, 170)
## Big fields (more than COMPACT_ROWS + 1 marbles): the standings and the results list
## show the top COMPACT_ROWS plus your marble.
const COMPACT_ROWS := 7
const STANDINGS_W := 244.0
const MEDALS := [Color("ffd23f"), Color("d5dde6"), Color("e0955a")]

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
var _material_opt: OptionButton
## Setup rows that a knockout or the Daily Race sets itself.
var _length_cells: Array[Control] = []
var _setup_card: Control
## The Daily Race's own setup card, shown instead of _setup_card.
var _daily_card: Control
var _daily_title: Label
var _daily_info: Label
var _daily_note: Label
var _daily_copy: Button
var _start_button: Button
var _picked := 0
var _standings: Control
var _standings_panel: PanelContainer
## Standings rows by marble index: {"root", "bar", "place", "dot", "name", "gap", "tween"}.
var _rows := {}
## Leader progress over time (x = race time, y = metres), for time gaps.
var _leader_trail: Array[Vector2] = []
var _mono: SystemFont
var _bet_info: Label
var _stats_row: HBoxContainer
var _bet_cells: Array[Control] = []
var _bet_marble: OptionButton
var _bet_stake: OptionButton
var _bet_kind: OptionButton
var _coins_label: Label
var _bet_label: Label
var _mode_opt: OptionButton
## Setup "Marbles": 4, 8, 16 or 32 (Race.FIELD_SIZES).
var _field_opt: OptionButton
## Setup scoring for fields over 8: "Selected colour wins" / "Colours count".
var _score_opt: OptionButton
## End card: colours ranked by points ("Colours count").
var _colours_box: HFlowContainer
var _pick_title: Label
## Pinball mode: flipper icon that pulses as the watched marble nears a flipper bay.
var _flip_icon: Control
## Pinball mode on touch screens: left and right flipper pads in the bottom corners.
var _flip_pads: Array[FlipperPad] = []
var _flip_time := 0.0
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
## End card buttons and rows that only some kinds of race use.
var _next_button: Button
var _random_button: Button
var _marble_button: Button
var _skip_button: Button
var _copy_button: Button
var _stats_box: Control
var _hint: Label
var _watch_skip: Button
## Covers the screen while a knockout is skipped to its end.
var _skip_cover: Control
var _skip_list: Label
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
	_make_skip_cover()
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
	for pad in _flip_pads:
		pad.visible = false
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
	_setup_card = card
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
	var route_l := UiStyle.label("Route", 20, UiStyle.INK_DIM)
	grid.add_child(route_l)
	_length_opt = OptionButton.new()
	_length_opt.custom_minimum_size = Vector2(0, 44)
	_length_opt.add_theme_font_size_override("font_size", 20)
	for label in LENGTH_NAMES:
		_length_opt.add_item(label)
	grid.add_child(_length_opt)
	_length_cells = [route_l, _length_opt]
	grid.add_child(UiStyle.label("Time of day", 20, UiStyle.INK_DIM))
	_time_opt = OptionsMenu.time_picker()
	_time_opt.custom_minimum_size = Vector2(0, 44)
	_time_opt.add_theme_font_size_override("font_size", 20)
	_time_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var look_row := HBoxContainer.new()
	look_row.add_theme_constant_override("separation", 8)
	look_row.add_child(_time_opt)
	look_row.add_child(UiStyle.label("Marbles made of", 20, UiStyle.INK_DIM))
	_material_opt = _make_material_opt()
	look_row.add_child(_material_opt)
	grid.add_child(look_row)
	grid.add_child(UiStyle.label("Mode", 20, UiStyle.INK_DIM))
	_mode_opt = _small_option(["Race", "Pinball (A / D flippers)", "Knockout (last one out)"])
	_mode_opt.custom_minimum_size = Vector2(0, 44)
	_mode_opt.add_theme_font_size_override("font_size", 20)
	_mode_opt.item_selected.connect(func(_i: int) -> void: _update_mode())
	# Mode and the Marbles option share a row, so the setup page still fits 720p.
	var mode_row := HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 8)
	_mode_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mode_row.add_child(_mode_opt)
	_field_opt = _small_option(Race.FIELD_SIZES.map(func(n: int) -> String: return "%d marbles" % n))
	_field_opt.custom_minimum_size = Vector2(0, 44)
	_field_opt.add_theme_font_size_override("font_size", 20)
	_field_opt.tooltip_text = "Marbles in the race"
	_field_opt.item_selected.connect(func(_i: int) -> void: _update_field())
	mode_row.add_child(_field_opt)
	_score_opt = _small_option(["Selected colour wins", "Colours count"])
	_score_opt.custom_minimum_size = Vector2(0, 44)
	_score_opt.add_theme_font_size_override("font_size", 20)
	_score_opt.tooltip_text = "Selected colour wins: your colour's best marble scores.\n" + \
			"Colours count: every marble's place scores for its colour, most points wins."
	_score_opt.item_selected.connect(func(_i: int) -> void: _pick(_picked))
	mode_row.add_child(_score_opt)
	grid.add_child(mode_row)
	# M5 betting (only when the Race node's betting_enabled is on).
	var bet_l := UiStyle.label("Bet", 20, UiStyle.INK_DIM)
	grid.add_child(bet_l)
	var bet_row := HBoxContainer.new()
	bet_row.add_theme_constant_override("separation", 8)
	grid.add_child(bet_row)
	_bet_cells = [bet_l, bet_row]
	_bet_stake = _small_option(Betting.STAKE_NAMES)
	bet_row.add_child(_bet_stake)
	bet_row.add_child(UiStyle.label("on", 18, UiStyle.INK_DIM))
	_bet_marble = _small_option(Array(range(Marble.NAMES.size())).map(func(i: int) -> String: return Marble.name_of(i)))
	bet_row.add_child(_bet_marble)
	_bet_kind = _small_option(["to win (x%d)" % Betting.WIN_PAYOUT, "top 3 (x%d)" % Betting.TOP3_PAYOUT])
	bet_row.add_child(_bet_kind)
	_coins_label = UiStyle.label("", 18, UiStyle.ACCENT)
	_coins_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bet_row.add_child(_coins_label)

	card_row.add_child(_make_daily_card())

	var pl := UiStyle.label("Pick your marble", 22)
	_pick_title = pl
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
	_stats_row = stats_row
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
	_start_button = go
	buttons.add_child(go)
	buttons.add_child(UiStyle.icon_button(Glyph.Kind.HOME, "Title screen", "Title", func() -> void: race.go_to_title()))
	var dbg := UiStyle.text_button("Track overview", func() -> void: get_tree().change_scene_to_file("res://ui/track_debug.tscn"), false, 13, 30.0)
	dbg.size_flags_vertical = Control.SIZE_SHRINK_END
	buttons.add_child(dbg)
	_options = OptionsMenu.new()
	_options.visible = false
	_options.closed.connect(_hide_options)
	add_child(_options)


static func _small_option(items: Array) -> OptionButton:
	var o := OptionButton.new()
	o.custom_minimum_size = Vector2(0, 40)
	o.add_theme_font_size_override("font_size", 18)
	for it: String in items:
		o.add_item(it)
	return o


func _random_seed() -> void:
	_seed_edit.text = str(randi() % 1000000)


func _show_options() -> void:
	_setup.visible = false
	_options.visible = true


func _hide_options() -> void:
	_options.visible = false
	_setup.visible = true
	_time_opt.select(GameSettings.time_of_day)
	_material_opt.select(GameSettings.marble_material)


func _pick(i: int) -> void:
	_picked = i
	_picker.select(i)
	if _picker.colour_only:
		var team := _field_size() / Marble.NAMES.size()
		_picked_label.text = "Team %s  (%d marbles, %s)" % [Marble.NAMES[i], team,
				"every place scores" if _colours_count() else "best one scores"]
	else:
		var finish: String = Marble.LOOKS[i][1]
		if GameSettings.marble_material != Marble.CLASSIC:
			finish = (Marble.MATERIALS[GameSettings.marble_material] as String).to_lower()
		_picked_label.text = "%d %s  (%s %s)" % [i + 1, Marble.name_of(i), finish, Marble.LOOKS[i][0]]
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
	# Bets default to your own marble.
	_bet_marble.select(i)


func show_setup() -> void:
	_hide_all()
	_skip_cover.visible = false
	var c: RaceConfig = race.config
	var daily := race.is_daily()
	_setup_card.visible = not daily
	_daily_card.visible = daily
	_material_opt.select(GameSettings.marble_material)
	_picker.selectable = true
	_start_button.text = "Start race"
	_seed_edit.text = str(c.track_seed)
	_length_opt.select(maxi(0, LENGTHS.find(c.length_minutes)))
	_pick(c.player_marble)
	_stats_row.visible = race.use_marble_stats
	_mode_opt.select(1 if c.pinball else 0)
	var want := "%d marbles" % c.marble_count
	var k := -1
	for j in _field_opt.item_count:
		if _field_opt.get_item_text(j) == want:
			k = j
	if k < 0:
		# A test size from the Race node or --marbles: shown as its own entry.
		_field_opt.add_item(want)
		k = _field_opt.item_count - 1
	_field_opt.select(k)
	_score_opt.select(1 if c.colours_count else 0)
	_update_mode()
	if daily:
		_show_daily()
	_bet_kind.visible = race.top3_bets_enabled
	if race.betting_enabled:
		_bet_marble.select(race.bet_marble)
		_bet_stake.select(race.bet_choice)
		_bet_kind.select(1 if race.bet_top3 else 0)
		_coins_label.text = "Coins %d" % Betting.coins
	_setup.visible = true


## Fits the setup page to the mode: a knockout sets its own route and marbles.
func _update_mode() -> void:
	var knock := _mode_opt.selected == MODE_KNOCKOUT and not race.is_daily()
	for cell in _length_cells:
		cell.visible = not knock
	_field_opt.visible = not knock
	_update_field()
	_update_bet_row()


func _make_material_opt() -> OptionButton:
	var o := _small_option(Marble.MATERIALS)
	o.custom_minimum_size = Vector2(0, 44)
	o.add_theme_font_size_override("font_size", 20)
	o.tooltip_text = "What every marble is made of. Looks only: they all roll the same."
	o.select(GameSettings.marble_material)
	o.item_selected.connect(func(i: int) -> void:
		GameSettings.set_option("marble_material", i)
		_pick(_picked))
	return o


## The Daily Race's card: today's setup, the result once it's been raced, and the time left.
func _make_daily_card() -> Control:
	var card := UiStyle.card()
	card.custom_minimum_size = Vector2(620, 0)
	_daily_card = card
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	card.add_child(v)
	_daily_title = UiStyle.label("", 28, UiStyle.ACCENT)
	_daily_info = UiStyle.label("", 20)
	_daily_note = UiStyle.label("", 17, UiStyle.INK_DIM)
	for l: Label in [_daily_title, _daily_info, _daily_note]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)
	_daily_copy = UiStyle.text_button("Copy result", _copy_daily.bind(null), false, 18, 44.0)
	_daily_copy.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(_daily_copy)
	return card


## Fills in the Daily Race card. A try that was started but not finished keeps its marble.
func _show_daily() -> void:
	var c: RaceConfig = race.config
	var tried := DailyRace.record(c.daily_day)
	var done := DailyRace.is_done(c.daily_day)
	_daily_title.text = "Daily Race, " + DailyRace.day_name(c.daily_day)
	_daily_copy.visible = done
	_daily_copy.text = "Copy result"
	if done:
		# The shared text without its first line, which is this card's title.
		_daily_info.text = str(tried.text).substr(str(tried.text).find("\n") + 1)
		_start_button.text = "Race it again"
	else:
		_daily_info.text = describe(c)
		if c.marble_count > Marble.NAMES.size():
			_daily_info.text += "\n" + ("Every marble of your colour scores" if c.colours_count else "Your colour's best marble counts")
		_picker.selectable = tried.is_empty()
	_refresh_daily_note()


func _refresh_daily_note() -> void:
	var day: String = race.config.daily_day
	var left := DailyRace.seconds_left()
	var next := "Next one in %dh %02dm." % [floori(left / 3600.0), floori(left / 60.0) % 60]
	if DailyRace.is_done(day):
		_daily_note.text = "Racing it again is just for fun and won't count. " + next
	elif not DailyRace.record(day).is_empty():
		_daily_note.text = "You've started today's race, so your pick is locked in. " + next
	else:
		_daily_note.text = "Same race for everyone, one counted try a day. " + next


## Puts the day's counted result on the clipboard. button shows that it worked.
func _copy_daily(button: Button) -> void:
	DisplayServer.clipboard_set(str(DailyRace.record(race.config.daily_day).get("text", "")))
	if button == null:
		button = _daily_copy
	button.text = "Copied"


## A race's setup in a few words: "Short route, 8 marbles, Golden hour".
static func describe(c: RaceConfig) -> String:
	var out := "%s, %d marbles" % [LENGTH_NAMES[maxi(0, LENGTHS.find(c.length_minutes))], c.marble_count]
	return out if c.time_of_day < 0 else "%s, %s" % [out, (Daylight.NAMES[c.time_of_day] as String).to_lower()]


## Marbles picked on the setup page.
func _field_size() -> int:
	if race.is_daily():
		return race.config.marble_count
	if _mode_opt.selected == MODE_KNOCKOUT:
		return Knockout.FIELD
	var text := _field_opt.get_item_text(maxi(0, _field_opt.selected))
	return clampi(int(text.get_slice(" ", 0)), 2, Marble.MAX_MARBLES)


## Marbles option: fades the marbles not racing in the picker and the bet list, and shows
## the scoring option for big fields.
func _update_field() -> void:
	var n := _field_size()
	_score_opt.visible = n > Marble.NAMES.size()
	# Big fields: you back a colour, not a numbered marble.
	_picker.set_colour_only(n > Marble.NAMES.size())
	_pick_title.text = "Pick your colour" if _picker.colour_only else "Pick your marble"
	_picker.set_available(n)
	_pick(_picker.selected)
	if _picked >= _picker.available:
		_pick(_picker.selected)
	for k in _bet_marble.item_count:
		_bet_marble.set_item_disabled(k, k >= n)
	if _bet_marble.selected >= n:
		_bet_marble.select(_picked)


func _colours_count() -> bool:
	return race.config.colours_count if race.is_daily() else _score_opt.selected == 1


## The bet row shows only when betting is on, and only for ordinary races.
func _update_bet_row() -> void:
	for cell in _bet_cells:
		cell.visible = race.betting_enabled and _mode_opt.selected == 0


func _on_start() -> void:
	var c: RaceConfig = race.config
	c.player_marble = _picked
	if race.is_daily():
		if c.daily_day != DailyRace.today():
			# Midnight passed while the page was up.
			race.open_daily(DailyRace.today())
		race.start_race()
		return
	c.track_seed = RaceConfig.seed_from_text(_seed_edit.text if _seed_edit.text != "" else "1")
	c.length_minutes = LENGTHS[_length_opt.selected]
	if _mode_opt.selected == MODE_KNOCKOUT:
		race.start_knockout()
		return
	c.pinball = _mode_opt.selected == 1
	c.marble_count = _field_size()
	c.colours_count = _score_opt.selected == 1
	GameSettings.set_option("colours_count", c.colours_count)
	GameSettings.set_option("marble_count", c.marble_count)
	race.bet_marble = _bet_marble.selected
	race.bet_choice = _bet_stake.selected
	race.bet_top3 = _bet_kind.selected == 1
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
	var col := VBoxContainer.new()
	_standings_panel.add_child(col)
	_standings = Control.new()
	_standings.custom_minimum_size = Vector2(STANDINGS_W, ROW_H * 8.0)
	col.add_child(_standings)
	_bet_info = _label(15)
	_bet_info.add_theme_color_override("font_color", UiStyle.ACCENT)
	col.add_child(_bet_info)
	_mono = SystemFont.new()
	_mono.font_names = PackedStringArray(["DejaVu Sans Mono", "Consolas", "Menlo", "Courier New", "monospace"])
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
	_watch_bar.add_child(_button("<", func() -> void: race.watch_step(-1)))
	_watch_label = _label(20)
	_watch_label.custom_minimum_size = Vector2(220, 0)
	_watch_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_watch_bar.add_child(_watch_label)
	_watch_bar.add_child(_button(">", func() -> void: race.watch_step(1)))
	_watch_bar.add_child(_button("Mine", func() -> void: race.watch_mine()))
	_watch_bar.add_child(_button("Leader", func() -> void: race.watch_leader()))
	_flip_icon = FlipperIcon.new()
	_flip_icon.custom_minimum_size = Vector2(120, 56)
	_flip_icon.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_flip_icon.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_flip_icon.offset_left = -60
	_flip_icon.offset_right = 60
	_flip_icon.offset_top = 96
	_flip_icon.offset_bottom = 152
	_flip_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flip_icon.visible = false
	add_child(_flip_icon)
	_watch_bar.add_child(_button("Overview", func() -> void: race.cam.toggle_overview()))
	_watch_skip = _button("Skip to end", func() -> void: race.skip_to_end())
	_watch_bar.add_child(_watch_skip)
	for side: float in [-1.0, 1.0]:
		var pad := FlipperPad.new()
		pad.side = side
		var corner: Control.LayoutPreset = Control.PRESET_BOTTOM_LEFT if side < 0.0 else Control.PRESET_BOTTOM_RIGHT
		pad.set_anchors_and_offsets_preset(corner)
		pad.grow_horizontal = Control.GROW_DIRECTION_END if side < 0.0 else Control.GROW_DIRECTION_BEGIN
		pad.grow_vertical = Control.GROW_DIRECTION_BEGIN
		if side < 0.0:
			pad.offset_left = 16
			pad.offset_right = 16 + PAD_SIZE.x
		else:
			pad.offset_left = -16 - PAD_SIZE.x
			pad.offset_right = -16
		pad.offset_top = -16 - PAD_SIZE.y
		pad.offset_bottom = -16
		pad.fired.connect(func(s: float) -> void: race.flip(s))
		pad.visible = false
		add_child(pad)
		_flip_pads.append(pad)


## One standings row (built once per marble; placed and styled in _refresh_standings).
func _make_row(i: int) -> Dictionary:
	var root := PanelContainer.new()
	root.custom_minimum_size = Vector2(STANDINGS_W, ROW_H - 2.0)
	root.size = root.custom_minimum_size
	_standings.add_child(root)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 5)
	root.add_child(h)
	var bar := ColorRect.new()
	bar.custom_minimum_size = Vector2(4, 0)
	bar.color = Color(0, 0, 0, 0)
	h.add_child(bar)
	var pl := _label(16)
	pl.custom_minimum_size = Vector2(20, 0)
	h.add_child(pl)
	var dot := Panel.new()
	dot.custom_minimum_size = Vector2(15, 15)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var sb := StyleBoxFlat.new()
	sb.bg_color = Marble.color_of(i)
	dot.add_theme_stylebox_override("panel", sb)
	h.add_child(dot)
	var nl := _label(16)
	nl.custom_minimum_size = Vector2(108, 0)
	h.add_child(nl)
	var gap := _label(16)
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(gap)
	return {"root": root, "bar": bar, "place": pl, "dot": dot, "dot_box": sb, "name": nl, "gap": gap, "tween": null, "y": -1.0}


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
	for pad in _flip_pads:
		pad.visible = race.show_flipper_pads()
	for b in _watch_bar.get_children():
		if b is Button and (b as Button).text == "Leader":
			b.visible = race.can_follow_leader()
		elif b is Button and (b as Button).text == "Mine":
			b.visible = not race.is_knocked_out()
	_watch_skip.visible = race.is_knocked_out()
	_leader_trail.clear()
	# One row per marble in this race (made on first use), the rest hidden.
	var racing := {}
	for m: Marble in race.marbles:
		racing[m.index] = true
		if not _rows.has(m.index):
			_rows[m.index] = _make_row(m.index)
	for i: int in _rows:
		_rows[i].y = -1.0
		(_rows[i].root as Control).visible = racing.has(i)
	_standings.custom_minimum_size = Vector2(STANDINGS_W, ROW_H * float(mini(race.marbles.size(), COMPACT_ROWS + 1)))
	_refresh_standings()


func on_watch(m: Marble) -> void:
	var mine: bool = race.is_mine(m.index)
	var what := "Leader" if race.following_leader() else "Watching"
	_watch_label.text = "%s %s%s" % [what, m.marble_name, " (yours)" if mine else ""]
	_watch_label.add_theme_color_override("font_color", m.color.lightened(0.3))


func on_finished(m: Marble, place: int, time: float, pts: int, first_mine := false) -> void:
	if race.knockout != null:
		if place == race.marbles.size():
			return
		if first_mine:
			_show_toast("%s is home %s and safe" % [m.marble_name, ordinal(place)])
		elif place == 1:
			_show_toast("%s is home first. The last one goes out!" % m.marble_name)
	elif place == 1:
		_show_toast("%s wins in %.1fs! 10 second finish window open" % [m.marble_name, time])
	elif first_mine:
		_show_toast("Your marble finished %s%s" % [ordinal(place), "" if pts > 0 else " (too late for points)"])


func on_reset(m: Marble, reason: String) -> void:
	if m.index == race.watched or race.is_mine(m.index):
		_show_toast("%s %s: back to the checkpoint" % [m.marble_name, "fell off" if reason != "stuck" else "got stuck"])


func _show_toast(text: String) -> void:
	_toast.text = text
	_toast.visible = true
	_toast_time = 4.0


static func ordinal(n: int) -> String:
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
			var next := "Next race (seed %d)" % (race.config.track_seed + 1)
			if race.knockout != null:
				next = "Round %d" % race.knockout.round_number()
			_next_label.text = "%s in %d..." % [next, ceili(race.next_countdown)]
		else:
			_next_label.text = ""
		_stop_button.visible = race.next_countdown > 0.0
	if _setup.visible and race.is_daily():
		if race.config.daily_day == DailyRace.today():
			_refresh_daily_note()
		else:
			race.back_to_setup()
	_update_flip_icon(delta)
	if not _clock.visible:
		return
	match race.state:
		Race.State.COUNTDOWN:
			_clock.text = str(ceili(race.countdown))
			if race.knockout != null:
				_clock.text = "Round %d of %d   %s" % [race.knockout.round_number(), race.knockout.rounds(), _clock.text]
		Race.State.RACING:
			if race.knockout != null:
				_clock.text = "%.1f   Round %d of %d" % [race.race_time, race.knockout.round_number(), race.knockout.rounds()]
			elif race.first_finish >= 0.0:
				_clock.text = "%.1f   Finish window %.1fs" % [race.race_time, maxf(0.0, race.first_finish + race.score_window() - race.race_time)]
			else:
				_clock.text = "%.1f" % race.race_time
		_:
			_clock.text = "%.1f" % race.display_time()
			if race.next_countdown > 0.0 and not _results.visible:
				_clock.text += "   Next %s in %d" % ["round" if race.knockout != null else "race", ceili(race.next_countdown)]
	_refresh -= delta
	if _refresh <= 0.0:
		_refresh = 0.25
		_refresh_standings()


## Pinball mode: pulse the flipper icon while the watched marble is within
## race.flipper_warning seconds of a flipper bay, or in one.
func _update_flip_icon(delta: float) -> void:
	var near := false
	var m := race.marble_of(race.watched)
	if race.config.pinball and race.flow != null and _clock.visible and race.state >= Race.State.COUNTDOWN and m != null:
		var t := race.flow.tracker_of(m)
		var speed := maxf(m.linear_velocity.length(), 0.5)
		for p: TrackPiece in race.builder.pieces:
			if p.kind != "flipper_bay":
				continue
			var ahead := p.start_progress - t.progress
			var inside := t.progress >= p.start_progress and t.progress <= p.start_progress + p.length
			if inside or (ahead > 0.0 and ahead / speed < race.flipper_warning):
				near = true
				break
	_flip_icon.visible = near
	if near:
		_flip_time += delta
		_flip_icon.modulate.a = 0.55 + 0.45 * absf(sin(_flip_time * 6.0))
	else:
		_flip_time = 0.0


func _refresh_standings() -> void:
	if race.flow == null:
		return
	if standings_card:
		var card := StyleBoxFlat.new()
		card.bg_color = Color(UiStyle.CARD_BG, 0.62)
		card.set_corner_radius_all(12)
		card.set_content_margin_all(8)
		_standings_panel.add_theme_stylebox_override("panel", card)
	else:
		_standings_panel.remove_theme_stylebox_override("panel")
	var order: Array = race.flow.standings(race.finish_order)
	var leader: float = order[0].progress
	if _leader_trail.is_empty() or leader > _leader_trail[_leader_trail.size() - 1].y:
		_leader_trail.append(Vector2(race.race_time, leader))
	var first_time: float = race.finish_times.get(race.finish_order[0], 0.0) if not race.finish_order.is_empty() else 0.0
	var place := 0
	var compact := order.size() > COMPACT_ROWS + 1
	# Your place, so the list can show the top 8 when you're in it.
	var my_place := 0
	for k in order.size():
		if race.is_mine((order[k].marble as Marble).index):
			my_place = k + 1
			break
	var top := COMPACT_ROWS + 1 if my_place <= COMPACT_ROWS + 1 else COMPACT_ROWS
	for t in order:
		place += 1
		var m: Marble = t.marble
		if not _rows.has(m.index):
			continue
		var r: Dictionary = _rows[m.index]
		var mine: bool = race.is_mine(m.index)
		# Compact list: top COMPACT_ROWS, then your marble in the last row.
		var slot := place - 1
		if compact and place > top:
			# Only your best placed marble gets the last row.
			var shown_mine := mine and place == my_place
			(r.root as Control).visible = shown_mine
			if not shown_mine:
				continue
			slot = COMPACT_ROWS
		else:
			(r.root as Control).visible = true
		var watched: bool = m.index == race.watched
		var nl: Label = r.name
		var pl: Label = r.place
		var gap: Label = r.gap
		pl.text = "%d" % place
		if standings_player_bar:
			nl.text = m.marble_name
		else:
			nl.text = ("> " if watched else "  ") + m.marble_name + (" *" if mine else "")
		var ink := UiStyle.INK
		if standings_player_bar and mine:
			ink = UiStyle.ACCENT
		nl.add_theme_color_override("font_color", ink)
		(r.bar as ColorRect).color = UiStyle.ACCENT if standings_player_bar and mine else Color(0, 0, 0, 0)
		var medal := standings_medals and place <= 3
		var mc: Color = MEDALS[mini(place, 3) - 1]
		pl.add_theme_color_override("font_color", mc if medal else ink)
		var bg := StyleBoxFlat.new()
		bg.set_corner_radius_all(6)
		bg.bg_color = Color(0, 0, 0, 0)
		if medal:
			bg.bg_color = Color(mc, 0.16)
		if standings_player_bar and watched:
			bg.bg_color = bg.bg_color.blend(Color(1, 1, 1, 0.12))
		(r.root as PanelContainer).add_theme_stylebox_override("panel", bg)
		(r.dot_box as StyleBoxFlat).set_corner_radius_all(8 if standings_dots else 0)
		gap.text = _gap_text(t, place, first_time)
		gap.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if standings_mono_gap else HORIZONTAL_ALIGNMENT_LEFT
		if standings_mono_gap:
			gap.add_theme_font_override("font", _mono)
			gap.add_theme_font_size_override("font_size", 15)
		else:
			gap.remove_theme_font_override("font")
			gap.add_theme_font_size_override("font_size", 16)
		_place_row(r, slot * ROW_H)
	_bet_info.visible = race.betting_enabled
	if race.betting_enabled:
		var b: Dictionary = race.bet
		if b.is_empty():
			_bet_info.text = "No bet   Coins %d" % Betting.coins
		else:
			_bet_info.text = "Bet %d on %s %s\nCoins %d" % [b.stake, Marble.name_of(b.marble), "top 3" if b.top3 else "to win", Betting.coins]


## A row's gap column: finish time, or how far behind the leader (metres or seconds).
func _gap_text(t: TrackFlow.Tracker, place: int, first_time: float) -> String:
	var i := t.marble.index
	if race.finish_times.has(i):
		var ft: float = race.finish_times[i]
		if standings_gap_seconds and place > 1:
			return "+%.1fs" % (ft - first_time)
		return "%.1fs" % ft
	if place == 1:
		return ""
	if not standings_gap_seconds:
		return "-%.0fm" % (_leader_trail[_leader_trail.size() - 1].y - t.progress)
	# Time since the leader was where this marble is now.
	for p: Vector2 in _leader_trail:
		if p.y >= t.progress:
			return "+%.1fs" % maxf(0.0, race.race_time - p.x)
	return "+0.0s"


func _place_row(r: Dictionary, y: float) -> void:
	var root: Control = r.root
	if is_equal_approx(float(r.y), y):
		return
	var old_tw: Tween = r.tween
	if old_tw != null and old_tw.is_valid():
		old_tw.kill()
	if standings_animate and float(r.y) >= 0.0:
		var tw := create_tween()
		tw.tween_property(root, "position:y", y, 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		r.tween = tw
	else:
		root.position = Vector2(0, y)
	r.y = y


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
	_bet_label = UiStyle.label("", 16, UiStyle.ACCENT)
	_bet_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_bet_label)
	_colours_box = HFlowContainer.new()
	_colours_box.alignment = FlowContainer.ALIGNMENT_CENTER
	_colours_box.add_theme_constant_override("h_separation", 14)
	v.add_child(_colours_box)
	v.add_child(HSeparator.new())
	var stats_center := CenterContainer.new()
	_stats_box = stats_center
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
	_next_button = UiStyle.icon_button(Glyph.Kind.NEXT, "Next track (seed + 1), or the next knockout round", "Next", func() -> void: race.next_race())
	_random_button = UiStyle.icon_button(Glyph.Kind.DICE, "A random new track (N)", "Random", _random_race)
	_marble_button = UiStyle.icon_button(Glyph.Kind.MARBLE, "Pick a different marble", "Marble", _change_marble)
	for b: Button in [_next_button, _random_button, _marble_button]:
		buttons.add_child(b)
	_skip_button = UiStyle.text_button("Skip to end", func() -> void: race.skip_to_end(), false, 18, 84.0)
	_skip_button.tooltip_text = "Play the rest of the knockout out fast and see who wins"
	buttons.add_child(_skip_button)
	_copy_button = UiStyle.text_button("Copy result", func() -> void: _copy_daily(_copy_button), false, 18, 84.0)
	_copy_button.tooltip_text = "Copy your Daily Race result to share"
	buttons.add_child(_copy_button)
	buttons.add_child(UiStyle.icon_button(Glyph.Kind.HOME, "Back to the title screen", "Title", func() -> void: race.go_to_title()))
	var hint := UiStyle.label("R again   N random track   H hide this card   Esc setup", 13, UiStyle.INK_DIM)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint = hint
	hint.visible = not (OS.has_feature("mobile") or DisplayServer.is_touchscreen_available())
	v.add_child(hint)


func _stay_here() -> void:
	race.stop_countdown()
	_stop_button.visible = false


func _race_again() -> void:
	race.race_again()


func _random_race() -> void:
	race.random_race()


## Setup page with the next seed ready, so the player can switch marble and carry on.
func _change_marble() -> void:
	race.stop_countdown()
	if race.is_daily() or race.knockout != null:
		race.back_to_setup()
		return
	race.config.track_seed += 1
	show_setup()


## Which end card buttons suit this race.
func _update_end_buttons() -> void:
	var knock := race.knockout != null
	var mid := knock and not race.knockout.is_over()
	_again_button.visible = not mid
	_next_button.visible = mid or not (knock or race.is_daily())
	_random_button.visible = not mid and not race.is_daily()
	_marble_button.visible = not mid
	_skip_button.visible = mid and race.is_knocked_out()
	_watch_skip.visible = _skip_button.visible
	_copy_button.visible = race.is_daily()
	_copy_button.text = "Copy result"
	var keys := "R again   N random track   H hide this card   Esc setup"
	if mid:
		keys = "H hide this card   Esc setup"
	elif race.is_daily():
		keys = "R again   H hide this card   Esc back"
	_hint.text = keys


func show_results(rows: Array) -> void:
	_skip_cover.visible = false
	_stats_box.visible = true
	_update_end_buttons()
	_stop_button.visible = race.next_countdown > 0.0
	for pad in _flip_pads:
		pad.visible = false
	var mine: Dictionary = {}
	for r: Dictionary in rows:
		if r.player:
			mine = r
			break
	var c: Color = mine.get("color", UiStyle.ACCENT)
	_card.add_theme_stylebox_override("panel", UiStyle.card_box(c))
	var place: int = mine.get("place", 0)
	var finished: bool = float(mine.get("time", -1.0)) >= 0.0
	if place == 1 and finished:
		_end_title.text = "%s wins!" % mine.name
	elif finished:
		_end_title.text = "%s finished %s" % [mine.name, ordinal(place)]
	else:
		_end_title.text = "%s is still rolling" % mine.get("name", "")
	_end_title.add_theme_color_override("font_color", c.lightened(0.35))
	var winner: Dictionary = rows[0] if not rows.is_empty() else {}
	_end_sub.text = "Seed %d   %s   Winner %s %.1fs" % [race.config.track_seed,
			LENGTH_NAMES[maxi(0, LENGTHS.find(race.config.length_minutes))],
			winner.get("name", "-"), float(winner.get("time", 0.0))]
	var pts: int = mine.get("points", 0)
	var by_colour := race.colours_scoring()
	for child in _colours_box.get_children():
		child.queue_free()
	_colours_box.visible = by_colour
	if by_colour:
		# Colours count: your colour's total and rank, and every colour's total.
		var team := race.config.player_marble
		var rank := race.colour_rank(team)
		var table := race.colour_table()
		pts = int(race.colour_points().get(team, 0))
		_end_title.text = ("Team %s wins!" % Marble.NAMES[team]) if rank == 1 else \
				"Team %s %s of %d colours" % [Marble.NAMES[team], ordinal(rank), table.size()]
		for k in table.size():
			var col: int = table[k].colour
			var cell := HBoxContainer.new()
			cell.add_theme_constant_override("separation", 4)
			var sw := _swatch(Marble.COLORS[col], 12)
			sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			cell.add_child(sw)
			cell.add_child(UiStyle.label("%d. %s %d" % [k + 1, Marble.NAMES[col], int(table[k].points)], 15,
					UiStyle.ACCENT if col == team else UiStyle.INK))
			_colours_box.add_child(cell)
	if race.knockout != null:
		_show_knockout_results(rows, mine)
		return
	_score_label.text = "Score +%d" % pts
	_total_label.visible = true
	_total_label.text = "Total %d after %d race%s" % [race.session_points, race.races_run, "" if race.races_run == 1 else "s"] + \
			("   (too late for points)" if finished and pts == 0 and not by_colour else "")
	if race.is_daily():
		_end_sub.text = "Daily Race, %s   %s   Winner %s %.1fs" % [DailyRace.day_name(race.config.daily_day),
				describe(race.config), winner.get("name", "-"), float(winner.get("time", 0.0))]
		_total_label.text = "Today's counted result" if race.daily_counts else "Just for fun: today's result is already in"
	_bet_label.text = _bet_season_text()
	_bet_label.visible = _bet_label.text != ""
	_fill_stats(mine)
	_fill_table(rows, mine)
	_show_card()


## The player's marble's stats on the end card.
func _fill_stats(mine: Dictionary) -> void:
	var place: int = mine.get("place", 0)
	var t: float = mine.get("time", -1.0)
	_stat_values.time.text = ("%.1fs" % t) if t >= 0.0 else "-"
	_stat_values.place.text = ordinal(place) if place > 0 else "-"
	_stat_values.top_speed.text = "%d km/h" % roundi(float(mine.get("max_speed", 0.0)) * 3.6)
	_stat_values.overtakes.text = str(mine.get("overtakes", 0))
	_stat_values.overtaken.text = str(mine.get("overtaken", 0))
	_stat_values.spins.text = str(mine.get("spins", 0))


func _clear_table(headings: Array) -> void:
	for child in _results_grid.get_children():
		child.queue_free()
	_results_grid.columns = headings.size()
	for h: String in headings:
		_results_grid.add_child(UiStyle.label(h, 13, UiStyle.INK_DIM))


## A place, colour swatch and name: the start of every end card row.
func _table_name(place: int, colour: Color, text: String, ink: Color) -> void:
	_results_grid.add_child(UiStyle.label(ordinal(place), 16, ink))
	var sw := _swatch(colour, 14)
	sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_results_grid.add_child(sw)
	_results_grid.add_child(UiStyle.label(text, 16, ink))


func _fill_table(rows: Array, mine: Dictionary) -> void:
	_clear_table(["", "", "Marble", "Time", "Points", "Passed"])
	var shown: Array = rows
	if rows.size() > COMPACT_ROWS + 1:
		shown = rows.slice(0, COMPACT_ROWS)
		if not mine.is_empty() and int(mine.place) > COMPACT_ROWS:
			shown.append(mine)
		elif rows.size() > COMPACT_ROWS:
			shown.append(rows[COMPACT_ROWS])
	for r: Dictionary in shown:
		var col := UiStyle.ACCENT if r.player else UiStyle.INK
		_table_name(r.place, r.color, r.name + ("  (you)" if r.player else ""), col)
		var rt: float = r.time
		_results_grid.add_child(UiStyle.label(("%.1fs" % rt) if rt >= 0.0 else "rolling", 16, col))
		_results_grid.add_child(UiStyle.label(str(r.points), 16, col))
		_results_grid.add_child(UiStyle.label(str(r.overtakes), 16, col))


## End card for a knockout round, or for the whole knockout once it's over.
func _show_knockout_results(rows: Array, mine: Dictionary) -> void:
	var k := race.knockout
	var me := race.config.player_marble
	var my_name := Marble.name_of(me)
	var just_out: int = k.out[k.out.size() - 1]
	var over := k.is_over()
	var star := k.champion() if over else just_out
	_card.add_theme_stylebox_override("panel", UiStyle.card_box(Marble.color_of(star)))
	_end_title.add_theme_color_override("font_color", Marble.color_of(star).lightened(0.35))
	_end_title.text = "%s wins the knockout!" % Marble.name_of(star) if over else "%s is out!" % Marble.name_of(star)
	_end_sub.text = "Round %d of %d   Seed %d   First home %s %.1fs" % [k.out.size(), k.rounds(), race.config.track_seed,
			rows[0].name, float(rows[0].time)]
	if race.is_knocked_out():
		_score_label.text = "%s finished %s" % [my_name, ordinal(k.place_of(me))]
	else:
		_score_label.text = "%s wins it all!" % my_name if over else "%s is through" % my_name
	_total_label.text = "" if over else "%d marbles left" % k.alive.size()
	_total_label.visible = not over
	_bet_label.visible = false
	_stats_box.visible = not mine.is_empty() and not over
	_fill_stats(mine)
	if over:
		_clear_table(["", "", "Marble", "Went out"])
		var order: Array[int] = k.alive.duplicate()
		for j in range(k.out.size() - 1, -1, -1):
			order.append(k.out[j])
		for i in order:
			var ink := UiStyle.ACCENT if i == me else UiStyle.INK
			_table_name(k.place_of(i), Marble.color_of(i), Marble.name_of(i) + ("  (you)" if i == me else ""), ink)
			var gone := k.out.find(i)
			_results_grid.add_child(UiStyle.label("Round %d" % (gone + 1) if gone >= 0 else "Champion", 16, ink))
	else:
		_clear_table(["", "", "Marble", "Time", ""])
		for r: Dictionary in rows:
			var ink := UiStyle.ACCENT if r.player else UiStyle.INK
			_table_name(r.place, r.color, r.name + ("  (you)" if r.player else ""), ink)
			_results_grid.add_child(UiStyle.label("%.1fs" % r.time if float(r.time) >= 0.0 else "rolling", 16, ink))
			_results_grid.add_child(UiStyle.label("Out" if r.index == just_out else "Through", 16, ink))
	_show_card()


## Cover shown while the rest of a knockout plays out fast.
func _make_skip_cover() -> void:
	_skip_cover = ColorRect.new()
	(_skip_cover as ColorRect).color = Color(0.03, 0.035, 0.05)
	_skip_cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_skip_cover.visible = false
	add_child(_skip_cover)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_skip_cover.add_child(center)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 16)
	center.add_child(v)
	_skip_list = UiStyle.label("", 22)
	for l: Label in [UiStyle.label("Racing to the end...", 32, UiStyle.ACCENT), _skip_list]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)
	var leave := UiStyle.text_button("Leave the knockout", func() -> void: race.back_to_setup(), false, 18, 44.0)
	leave.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(leave)


## Shows the cover, with who is out so far and who is still in.
func show_skipping() -> void:
	var k := race.knockout
	var lines := PackedStringArray()
	for j in k.out.size():
		lines.append("Round %d: %s is out" % [j + 1, Marble.name_of(k.out[j])])
	lines.append("Still in: " + ", ".join(PackedStringArray(k.alive.map(func(i: int) -> String: return Marble.name_of(i)))))
	_skip_list.text = "\n".join(lines)
	_skip_cover.visible = true


func _show_card() -> void:
	_results.visible = true
	_clock.visible = false
	_again_button.grab_focus.call_deferred()


## End card line for M5: what the bet paid, coins, and the season so far (or its champion).
func _bet_season_text() -> String:
	var parts: Array[String] = []
	if race.betting_enabled:
		var br: Dictionary = race.bet_result
		if br.is_empty():
			parts.append("No bet")
		else:
			var b: Dictionary = br.bet
			var what := "Bet %d on %s %s: " % [b.stake, Marble.name_of(b.marble), "top 3" if b.top3 else "to win"]
			what += ("won %d" % br.won) if int(br.won) > 0 else "lost"
			parts.append(what)
			if int(br.refill) > 0:
				parts.append("topped up +%d" % br.refill)
		parts.append("Coins %d" % Betting.coins)
	if race.seasons_enabled:
		var sr: Dictionary = race.season_result
		if not sr.is_empty():
			var champ: int = sr.champion
			var line := "Season %d over! Champion %s, %d pts" % [sr.season, Marble.name_of(champ), sr.points[champ]]
			if int(sr.bonus) > 0:
				line += " (+%d coins)" % sr.bonus
			parts.append(line)
		else:
			var lead := Betting.leader()
			parts.append("Season %d, race %d of %d, leader %s %d pts" % [Betting.season, Betting.season_race,
					race.season_length, Marble.name_of(lead), Betting.season_points[lead]])
	return "   ".join(PackedStringArray(parts))


func toggle_results() -> void:
	_results.visible = not _results.visible
	_clock.visible = not _results.visible


func refresh_results(rows: Array) -> void:
	if _results.visible:
		show_results(rows)
