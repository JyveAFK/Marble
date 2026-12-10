class_name Race
extends Node3D
## M2 race screen: generate the track from a seed, drop eight identical marbles behind the
## start gate, count down, open the gate and race. The camera follows your marble (or any
## other). When the first marble crosses the line a 10 second window opens; marbles over
## the line inside it score points, later ones score nothing.
##
## Marbles start in random lanes. When the window closes the results show, and the next
## race (seed + 1) starts after a 10 second countdown unless the player picks another marble.
##
## Keys: 1-8 watch a marble, Tab / Shift+Tab, Left / Right or A / D next / previous, Space your marble,
## O overview, R race again, N random new track and H hide/show the end card (after a
## race), Esc back to the race setup (Esc again: title screen).
##
## Command line (after --): --seed=N --length=M --marble=1..8 --autostart
## --report (print results and measured speeds, wait for every marble, then quit;
## exit code 1 if a marble didn't finish or there were more than --max_resets=4 resets)
## --shot=path.png --shot_at=seconds (screenshot during the race, then quit; with
## --shot_results the shot is of the end card instead; without --autostart, of the setup)
## --marbles=N race N marbles (Race.marble_count), --half (4 marbles),
## --colours_count (fields over 8: every marble's place scores for its colour),
## --fixed_lanes (marble i in start slot i)
## --names=A,B,... custom marble names (as Race.marble_names; blank keeps the colour)
## --pinball (Pinball mode), --pads (show the touch flipper pads on any screen),
## --race_speed=N (Race.race_speed)
## --timescale=N (run N times faster, for checking long races)
## --time=N time of day for this run (Daylight.NAMES: 0 clock, 1 morning, 2 midday,
## 3 golden hour, 4 night, 5 black)

signal race_done(report: Dictionary)

enum State { SETUP, BUILDING, COUNTDOWN, RACING, FINISHED }

## Seconds after the first marble crosses the line in which marbles still score.
@export var finish_window := 10.0
## Start countdown, seconds.
@export var countdown_time := 3.0
## Placeholder points for places 1-8 inside the finish window.
const POINTS := [10, 8, 6, 5, 4, 3, 2, 1]
## Field sizes on the setup page's "Marbles" option.
const FIELD_SIZES := [4, 8, 16, 32]
## With --report, how long to keep going after the window for stragglers.
const REPORT_TAIL := 120.0
## After the results show, the next race (seed + 1) starts after this many seconds.
@export var next_race_delay := 10.0
## How often (seconds) the race-place rules (TrackFlow.PLACE_*: who runs faster, slower
## or drifts) re-check each marble's place, so two marbles side by side don't swap rules
## every tick. The standings on screen stay live.
@export var place_rules_interval := 1.0
## Keeps the pack together and the winner near the route's target time: marbles are
## pushed up to each piece's set speed and braked above it. Off (default): they roll at
## whatever speed gravity gives them (place rules still nudge them; see TrackFlow.pacing).
## The player switches it on the Options screen (GameSettings.pack_pacing); ticking it here
## forces it on whatever the Options say.
@export var pack_pacing := false
## With pack_pacing off: marbles are braked above this many times a piece's set speed.
@export_range(1.0, 4.0, 0.05) var free_speed_cap := 1.8
## Marble stats (Marble.STATS: speed, acceleration, weight, bounce). Off: all eight marbles
## are exactly the same and the setup page hides the stat pips.
@export var use_marble_stats := false
## Your own names for marbles 1-8, in order (inspector only for now; the player can't
## change them). A blank or missing entry keeps the colour name (Red, Orange...).
@export var marble_names := PackedStringArray(["", "", "", "", "", "", "", ""])
## Random start slots every race. Off: marble 1 in slot 1, marble 2 in slot 2 and so on.
@export var random_start_lanes := true
## Marbles in a race until the player picks on the setup page ("Marbles": 4, 8, 16 or
## 32; their pick is saved). Above 8 the start gate gets extra rows, marbles 9+ get
## generated looks and the player backs a colour. 4 = always marbles 1-4.
@export_range(2, 32) var marble_count := 8
## Default scoring for fields over 8 until the player picks on the setup page: off =
## "Selected colour wins" (your colour's best finisher scores), on = "Colours count"
## (place p of N scores N - p + 1 for its colour; colours ranked by total).
@export var colours_count := false
## Whole-race speed: 2.0 runs the race twice as fast (the physics steps stay the same
## size, so marbles take exactly the same paths, just sooner). From the gate opening to
## the end of the race; menus and the countdown run at normal speed. Clock and times are
## in race seconds.
@export_range(0.25, 4.0, 0.05) var race_speed := 1.0

@export_group("Pinball mode")
## Metres along the track between flipper bays (each gap picked by the seed in this range).
@export var pinball_min_spacing := 60.0
@export var pinball_max_spacing := 120.0
## Speed (m/s) a flip gives a marble back up the board (x0.8 near the hinge, x1.1 at the tip).
@export var flipper_kick := 5.0
## How many seconds before the watched marble reaches a flipper bay the flipper icon flashes.
@export var flipper_warning := 3.0
## On-screen flipper pads (bottom corners) show on touch screens only; tick this to show
## them everywhere, e.g. to try them on a desktop (--pads).
@export var flipper_pads_always := false
## Seconds the camera takes to glide from the old leader to the new one.
@export var camera_switch_time := 0.8
## A new leader must hold the lead this long before the camera follows it, so a pack
## swapping places back and forth doesn't shake the view.
@export var leader_hold := 0.5
@export_group("")

@export_group("Betting and seasons (M5)")
## Lets the player bet coins on a marble before each race (Betting). Off by default.
@export var betting_enabled := false
## Adds "top 3" bets (pay TOP3_PAYOUT x) next to "win" bets.
@export var top3_bets_enabled := false
## Seasons: every season_length races the season points decide a champion marble.
@export var seasons_enabled := false
@export_range(2, 50) var season_length := 10
@export_group("")

const TITLE_SCENE := "res://ui/title.tscn"

@onready var builder: TrackBuilder = $Track
@onready var marbles_root: Node3D = $Marbles
@onready var cam: RaceCamera = $RaceCamera
@onready var hud: RaceHud = $HUD

var config := RaceConfig.make(1, 3.0, 0)
var layout: TrackLayout
var flow: TrackFlow
var marbles: Array[Marble] = []
var state := State.SETUP
var race_time := 0.0
var countdown := 0.0
var first_finish := -1.0
var finish_order: Array[int] = []
var finish_times := {}
var points := {}
var watched := 0
## Race clock frozen when the finish window closes.
var end_time := -1.0
## Seconds until the next race starts on its own (seed + 1); < 0 when not counting.
var next_countdown := -1.0
var report_mode := false
## Your score this session: points your marble won, over races_run races.
var session_points := 0
var races_run := 0
## M5 betting: the bet the player set on the setup page (repeats every race until changed):
## marble index, stake choice (Betting.STAKES index), top-3 bet.
var bet_marble := 0
var bet_choice := 0
var bet_top3 := false
## The bet riding on the race now ({} = none), and after the race what it paid
## ({"bet", "place", "won", "refill"}) and, at a season's end, Betting.add_race's result.
var bet := {}
var bet_result := {}
var season_result := {}
## Pinball mode: the camera follows whoever is leading until the player picks a marble to
## watch (arrow keys, < >, 1-8); Space goes back to following the leader.
var follow_leader := true
## --report: average physics frame time while racing (for big-field checks).
## Engine.time_scale outside races (1, or --timescale for test runs).
var _base_time_scale := 1.0
var _phys_ms := 0.0
var _phys_ticks := 0
## --report: peak physics frame (ms) per track piece, keyed by the piece holding the most
## marbles that tick: {piece index: [peak ms, total ms, ticks]}.
var _phys_by_piece := {}
var _last_tick_us := 0
var _lead_candidate := -1
var _lead_time := 0.0
var _autoflip := 0.0
var _cli := {}
var _shot_done := false
var _build_id := 0
var audio: RaceAudio


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--"):
			var kv := arg.substr(2).split("=", true, 1)
			_cli[kv[0]] = kv[1] if kv.size() > 1 else "1"
	# A fresh launch starts on the time it was launched (HHMMSS); after that the seed
	# carries on from the last race (GameSettings.session_seed).
	config.track_seed = GameSettings.session_seed
	if _cli.has("seed"):
		config.track_seed = RaceConfig.seed_from_text(_cli.seed)
	if _cli.has("length"):
		config.length_minutes = float(_cli.length)
	config.player_marble = GameSettings.marble
	if _cli.has("time"):
		# Time of day for this run only (Daylight.NAMES index), e.g. for screenshots.
		GameSettings.time_of_day = clampi(int(_cli.time), 0, Daylight.NAMES.size() - 1)
	if _cli.has("marble"):
		config.player_marble = clampi(int(_cli.marble) - 1, 0, 7)
	report_mode = _cli.has("report")
	# Dev/CI switches for the inspector toggles (e.g. for screenshots).
	if _cli.has("stats"):
		use_marble_stats = true
	if _cli.has("betting"):
		betting_enabled = true
		top3_bets_enabled = true
	if _cli.has("seasons"):
		seasons_enabled = true
	if _cli.has("pacing"):
		pack_pacing = true
	if _cli.has("pinball"):
		config.pinball = true
	if _cli.has("pads"):
		flipper_pads_always = true
	Marble.use_stats = use_marble_stats
	if _cli.has("fixed_lanes"):
		random_start_lanes = false
	config.marble_count = GameSettings.marble_count if GameSettings.marble_count > 0 else marble_count
	config.colours_count = GameSettings.colours_count if GameSettings.marble_count > 0 else colours_count
	if _cli.has("marbles"):
		config.marble_count = int(_cli.marbles)
	if _cli.has("half"):
		config.marble_count = 4
	if _cli.has("colours_count"):
		config.colours_count = true
	if _cli.has("heavy_funnel"):
		# The funnel as it was before the 32-marble stutter fix, for comparing in CI.
		TrackFlow.coarse_funnel_scan = false
		ChannelMesh.light_funnel_collision = false
	if _cli.has("names"):
		marble_names = PackedStringArray(String(_cli.names).split(","))
	Marble.custom_names = marble_names
	if _cli.has("standings_all"):
		for k in ["standings_dots", "standings_player_bar", "standings_mono_gap", "standings_gap_seconds",
				"standings_animate", "standings_card", "standings_medals"]:
			hud.set(k, true)
	if _cli.has("race_speed"):
		race_speed = clampf(float(_cli.race_speed), 0.25, 4.0)
	if _cli.has("timescale"):
		# Dev aid for recording or checking long races: run the game N times faster.
		_base_time_scale = float(_cli.timescale)
		Engine.time_scale = _base_time_scale
		Engine.max_physics_steps_per_frame = 32
	audio = RaceAudio.new()
	audio.name = "Audio"
	add_child(audio)
	audio.music_ducked()
	bet_marble = config.player_marble
	if betting_enabled and _cli.has("betting"):
		bet_choice = 2
	if betting_enabled or seasons_enabled:
		Betting.ensure_loaded()
	hud.setup(self)
	_apply_graphics()
	GameSettings.changed.connect(_apply_graphics)
	if _cli.has("autostart"):
		start_race()
	else:
		hud.show_setup()
		if _cli.has("shot"):
			_shot_done = true
			_take_shot()


## Builds the track for the current config and lines the marbles up behind the gate.
func start_race() -> void:
	_set_race_speed(false)
	GameSettings.session_seed = config.track_seed
	_apply_graphics()
	_build_id += 1
	var my_id := _build_id
	state = State.BUILDING
	_clear_marbles()
	config.marble_count = clampi(config.marble_count, 2, Marble.MAX_MARBLES)
	config.player_marble = clampi(config.player_marble, 0, config.marble_count - 1)
	bet_marble = clampi(bet_marble, 0, config.marble_count - 1)
	cam.flow = null
	finish_order.clear()
	finish_times.clear()
	points.clear()
	first_finish = -1.0
	race_time = 0.0
	_phys_ms = 0.0
	_phys_ticks = 0
	_phys_by_piece.clear()
	_last_tick_us = 0
	end_time = -1.0
	next_countdown = -1.0
	bet_result = {}
	season_result = {}
	_take_bet()
	DebugOverlay.seed_text = str(config.track_seed)
	hud.show_building()
	await get_tree().process_frame
	config.flipper_min = pinball_min_spacing
	config.flipper_max = pinball_max_spacing
	Flipper.kick_speed = flipper_kick
	_add_flip_actions()
	Flipper.debug_spikes = _cli.has("report")
	follow_leader = true
	layout = TrackGenerator.generate(config)
	if not layout.ok:
		hud.show_message("Couldn't build a track for seed %d: %s" % [config.track_seed, layout.error])
		state = State.SETUP
		return
	await builder.build_async(layout)
	if my_id != _build_id:
		return
	_spawn_marbles()
	flow = TrackFlow.new(builder.pieces, marbles, config.track_seed)
	flow.rule_interval = place_rules_interval
	flow.pacing = pack_pacing or GameSettings.pack_pacing
	flow.free_speed_cap = free_speed_cap
	flow.marble_reset.connect(_on_marble_reset)
	audio.attach(marbles, builder.pieces)
	cam.setup(flow, layout.bounds())
	_watch(config.player_marble)
	var finish: TrackPiece = builder.pieces[builder.pieces.size() - 1]
	(finish.get_node("FinishLine") as Area3D).body_entered.connect(_on_finish_line)
	countdown = countdown_time
	state = State.COUNTDOWN
	audio.music_ducked()
	audio.countdown_tick()
	hud.show_race()


func _clear_marbles() -> void:
	for m in marbles:
		m.queue_free()
	marbles.clear()
	Marble.update_shadows([], Vector3.ZERO)


func _spawn_marbles() -> void:
	var start := builder.pieces[0]
	var n := config.marble_count
	# Start slots, front row first. Random (repeatable per seed in --report runs) or, with
	# random_start_lanes off, marble i in slot i.
	var slots := []
	for k in maxi(n, ObstacleBuilder.START_LANES):
		slots.append(k)
	if random_start_lanes:
		var rng := RandomNumberGenerator.new()
		if report_mode:
			rng.seed = config.track_seed
		else:
			rng.randomize()
		for i in range(slots.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var tmp: int = slots[i]
			slots[i] = slots[j]
			slots[j] = tmp
	for i in n:
		var m := Marble.create(i)
		var marker := start.get_node("Spawn%d" % (int(slots[i]) + 1)) as Marker3D
		marbles_root.add_child(m)
		m.global_position = marker.global_position
		m.reset_physics_interpolation()
		marbles.append(m)


func _physics_process(delta: float) -> void:
	if report_mode and state == State.RACING:
		_phys_ms += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		_phys_ticks += 1
		# Peaks per piece use wall-clock time between ticks (in a --report run each frame
		# is one tick, so this is the whole tick: physics step plus scripts). The
		# Performance monitor is only refreshed now and then, too coarse for spikes.
		var now := Time.get_ticks_usec()
		if _last_tick_us > 0:
			_note_piece_physics(float(now - _last_tick_us) / 1000.0)
		_last_tick_us = now
	match state:
		State.COUNTDOWN:
			flow.update(delta, false)
			var whole := ceili(countdown)
			countdown -= delta
			if countdown <= 0.0:
				_open_gate()
				audio.go()
				state = State.RACING
			elif ceili(countdown) != whole:
				audio.countdown_tick()
		State.RACING, State.FINISHED:
			race_time += delta
			flow.update(delta, true)
			if state == State.RACING:
				var window_over := first_finish >= 0.0 and race_time >= first_finish + finish_window
				var timed_out := race_time > layout.target_time * 3.0 + 60.0
				if window_over or timed_out:
					_end_race()
			elif report_mode:
				var tail_over := race_time > maxf(first_finish, 0.0) + finish_window + REPORT_TAIL
				if finish_order.size() == marbles.size() or tail_over:
					_finish_report()
	if _cli.has("shot") and not _cli.has("shot_results") and not _shot_done and state >= State.RACING and race_time >= float(_cli.get("shot_at", "5")):
		_shot_done = true
		_take_shot()


func _process(delta: float) -> void:
	Marble.update_shadows(marbles, cam.global_position if cam != null else Vector3.ZERO)
	cam.switch_time = camera_switch_time
	if config.pinball and follow_leader and flow != null and state >= State.COUNTDOWN:
		var lead := leader()
		if lead != _lead_candidate:
			_lead_candidate = lead
			_lead_time = 0.0
		else:
			_lead_time += delta
		if lead >= 0 and lead != watched and (_lead_time >= leader_hold or finish_times.has(watched)):
			_watch(lead)
	if config.pinball and _cli.has("autoflip") and state == State.RACING:
		# Test aid: flip both sides now and then.
		_autoflip -= delta
		if _autoflip <= 0.0:
			_autoflip = 1.3
			Flipper.fire_side(get_tree(), -1.0, _player_piece())
			Flipper.fire_side(get_tree(), 1.0, _player_piece())
	if next_countdown > 0.0:
		next_countdown -= delta
		if next_countdown <= 0.0:
			next_race()


## The clock the player sees: stops when the race ends.
func display_time() -> float:
	return end_time if end_time >= 0.0 else race_time


## Next track: seed + 1, same length and marble.
func next_race() -> void:
	next_countdown = -1.0
	config.track_seed += 1
	start_race()


func stop_countdown() -> void:
	next_countdown = -1.0


## Race speed on (from the gate opening) or back to normal.
func _set_race_speed(on: bool) -> void:
	var k := race_speed if on else 1.0
	Engine.time_scale = _base_time_scale * k
	# Enough physics steps per rendered frame for the faster clock (down to ~20 fps).
	Engine.max_physics_steps_per_frame = maxi(8, ceili(Engine.time_scale * 3.0))


func _open_gate() -> void:
	_set_race_speed(true)
	var gate := builder.pieces[0].get_node_or_null("ReleaseGate") as AnimatableBody3D
	if gate == null:
		return
	var tw := create_tween()
	tw.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tw.tween_property(gate, "position", gate.position - gate.transform.basis.y * 0.75, 0.25)
	tw.tween_callback(func() -> void:
		gate.visible = false
		for c in gate.get_children():
			if c is CollisionShape3D:
				c.disabled = true)


func _on_finish_line(body: Node3D) -> void:
	var m := body as Marble
	if m == null or finish_times.has(m.index) or state < State.RACING:
		return
	var t := flow.tracker_of(m)
	t.finished = true
	finish_times[m.index] = race_time
	if first_finish < 0.0:
		first_finish = race_time
	var in_window := race_time <= first_finish + finish_window
	var place := finish_order.size()
	if colours_scoring():
		# Every place scores: place p of N gets N - p + 1. A marble that finishes after the
		# race ended keeps the points its place at the end gave it.
		if not points.has(m.index):
			points[m.index] = marbles.size() - place
	else:
		points[m.index] = int(POINTS[place]) if in_window and place < POINTS.size() else 0
	finish_order.append(m.index)
	# Your marble's (or your colour's first) finish gets the chime and the toast.
	var first_mine := is_mine(m.index) and _team_finished() == 1
	hud.on_finished(m, finish_order.size(), race_time, points[m.index], first_mine)
	audio.finished(finish_order.size(), first_mine)
	if state == State.FINISHED:
		hud.refresh_results(results())


func _end_race() -> void:
	_set_race_speed(false)
	state = State.FINISHED
	end_time = race_time
	races_run += 1
	if colours_scoring():
		# Marbles still rolling score for the place they hold now.
		var place := 0
		for t in flow.standings(finish_order):
			place += 1
			if not points.has(t.marble.index):
				points[t.marble.index] = marbles.size() - place + 1
		session_points += int(colour_points().get(config.player_marble, 0))
	else:
		session_points += int(points.get(my_marble(), 0))
	_settle_bet()
	if seasons_enabled and not report_mode:
		season_result = Betting.add_race(colour_points(), config.player_marble, season_length)
	if not report_mode:
		next_countdown = next_race_delay
	hud.show_results(results())
	audio.results()
	if _cli.has("shot_results") and not _shot_done:
		_shot_done = true
		_take_shot()
	if not report_mode and _cli.has("quit"):
		get_tree().quit()


## Puts the player's bet on this race (refunding one left on a race that was abandoned).
func _take_bet() -> void:
	refund_bet()
	if betting_enabled and not report_mode and not config.pinball:
		bet = Betting.place(bet_marble, bet_choice, bet_top3 and top3_bets_enabled)


## Gives back the stake of a bet whose race didn't finish (race restarted or left).
func refund_bet() -> void:
	if bet.is_empty():
		return
	Betting.coins += int(bet.stake)
	Betting.save()
	bet = {}


func _settle_bet() -> void:
	if bet.is_empty():
		return
	# A bet is on a marble, or with colour teams on its colour's best finisher (with
	# "Colours count", on its colour's rank by total).
	var place := 0
	if colours_scoring():
		place = colour_rank(int(bet.marble))
	else:
		for row: Dictionary in results():
			if row.index == int(bet.marble) or (colour_teams() and int(row.index) % Marble.NAMES.size() == int(bet.marble)):
				place = row.place
				break
	bet_result = Betting.settle(bet, place)
	bet_result.bet = bet
	bet_result.place = place
	bet = {}


## Big fields (more than 8 marbles): the player backs a colour (config.player_marble =
## its index 0-7) and every marble of that colour races for them; the best placed one
## scores.
func colour_teams() -> bool:
	return marbles.size() > Marble.NAMES.size() or config.marble_count > Marble.NAMES.size()


## "Colours count" scoring: a field over 8 with the setup page's scoring on "Colours count".
func colours_scoring() -> bool:
	return colour_teams() and config.colours_count


## True for the player's marble, or any marble of the player's colour with colour teams.
func is_mine(i: int) -> bool:
	if colour_teams():
		return i % Marble.NAMES.size() == config.player_marble
	return i == config.player_marble


## The player's marble that counts: theirs, or their colour's best placed one.
func my_marble() -> int:
	if not colour_teams() or flow == null:
		return config.player_marble
	for t in flow.standings(finish_order):
		if is_mine(t.marble.index):
			return t.marble.index
	return config.player_marble


## How many of the player's marbles have finished.
func _team_finished() -> int:
	var n := 0
	for i: int in finish_order:
		if is_mine(i):
			n += 1
	return n


## Points by colour (0-7) for seasons: each colour's best finisher with colour teams
## (summed over all its marbles with "Colours count"), else each marble's own points.
func colour_points() -> Dictionary:
	if not colour_teams():
		return points
	var out := {}
	for i: int in points:
		var c := i % Marble.NAMES.size()
		if config.colours_count:
			out[c] = int(out.get(c, 0)) + int(points[i])
		else:
			out[c] = maxi(int(out.get(c, 0)), int(points[i]))
	return out


## Colours ranked by points (colour_points), best first: [{"colour", "points"}]. Ties go
## to the colour whose best marble placed higher.
func colour_table() -> Array:
	var totals := colour_points()
	var best := {}
	var place := 0
	if flow != null:
		for t in flow.standings(finish_order):
			place += 1
			var c := t.marble.index % Marble.NAMES.size()
			if not best.has(c):
				best[c] = place
	var rows := []
	for c in Marble.NAMES.size():
		if best.has(c) or totals.has(c):
			rows.append({"colour": c, "points": int(totals.get(c, 0)), "best": int(best.get(c, 999))})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.points > b.points or (a.points == b.points and a.best < b.best))
	return rows


## A colour's place (1 = most points) in colour_table, or 0 if it isn't racing.
func colour_rank(c: int) -> int:
	var table := colour_table()
	for k in table.size():
		if int(table[k].colour) == c:
			return k + 1
	return 0


## One row per marble, in race order.
func results() -> Array:
	var rows := []
	var place := 0
	for t in flow.standings(finish_order):
		place += 1
		var i := t.marble.index
		rows.append({"place": place, "index": i, "name": t.marble.marble_name, "color": t.marble.color,
			"time": finish_times.get(i, -1.0), "points": points.get(i, 0), "resets": t.resets,
			"player": is_mine(i), "max_speed": t.max_speed, "overtakes": t.overtakes,
			"overtaken": t.overtaken, "spins": t.spins()})
	return rows


func _on_marble_reset(m: Marble, reason: String) -> void:
	hud.on_reset(m, reason)
	if report_mode:
		var t := flow.tracker_of(m)
		print("  reset %-7s %-9s at %6.1fs on piece %d %s  %s" % [m.marble_name, reason, race_time, t.piece, builder.pieces[t.piece].kind, t.debug])


func _finish_report() -> void:
	state = State.SETUP
	var report := {"seed": config.track_seed, "minutes": config.length_minutes, "target": layout.target_time,
		"estimate": layout.est_time(), "first": first_finish, "results": results(),
		"speeds": flow.measured_speeds(), "switches": _switch_report(),
		"marbles": marbles.size(), "physics_ms": _phys_ms / maxf(float(_phys_ticks), 1.0),
		"physics_pieces": _piece_physics_rows(), "colours": colour_table() if colours_scoring() else []}
	print_report(report)
	race_done.emit(report)
	if _cli.has("report"):
		# Pass/fail for CI: every marble must finish, with few checkpoint resets.
		var dnf := 0
		var resets := 0
		for row in report.results:
			dnf += 1 if row.time < 0.0 else 0
			resets += row.resets
		var max_resets := int(_cli.get("max_resets", "4"))
		var ok := dnf == 0 and resets <= max_resets
		print("RESULT: %s (%d did not finish, %d resets, max %d)" % ["PASS" if ok else "FAIL", dnf, resets, max_resets])
		get_tree().quit(0 if ok else 1)


## Adds this tick's physics time to the piece holding the most marbles (the pack).
func _note_piece_physics(ms: float) -> void:
	if flow == null:
		return
	var counts := {}
	var pack := -1
	for t in flow.trackers:
		if t.finished:
			continue
		counts[t.piece] = int(counts.get(t.piece, 0)) + 1
		if pack < 0 or int(counts[t.piece]) > int(counts[pack]):
			pack = t.piece
	if pack < 0:
		return
	var e: Array = _phys_by_piece.get(pack, [0.0, 0.0, 0])
	e[0] = maxf(float(e[0]), ms)
	e[1] = float(e[1]) + ms
	e[2] = int(e[2]) + 1
	_phys_by_piece[pack] = e


## The 6 pieces with the highest peak tick time, plus funnels: [{"piece", "kind", "peak", "avg"}].
func _piece_physics_rows() -> Array:
	var rows := []
	for k: int in _phys_by_piece:
		var e: Array = _phys_by_piece[k]
		rows.append({"piece": k, "kind": builder.pieces[k].kind, "peak": float(e[0]),
			"avg": float(e[1]) / maxf(float(e[2]), 1.0)})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.peak > b.peak)
	# The top 6, plus any funnel or dish (the pieces this report is mostly for).
	var out := rows.slice(0, 6)
	for row: Dictionary in rows.slice(6):
		if row.kind == "funnel" or row.kind == "dish":
			out.append(row)
	return out


func _switch_report() -> Array:
	var out := []
	for p in builder.pieces:
		if p.route_switch != null:
			out.append({"kind": p.kind, "passes": p.route_switch.passes.duplicate()})
	return out


static func print_report(r: Dictionary) -> void:
	print("Race seed %d, %.0f min: target %.0fs, generator estimate %.0fs, winner %.1fs" % [
		r.seed, r.minutes, r.target, r.estimate, r.first])
	print("  %d marbles, physics frame %.3f ms average while racing" % [int(r.get("marbles", 8)), float(r.get("physics_ms", 0.0))])
	for row in r.results:
		var t: float = row.time
		print("  %d. %-7s %s  %2d pts  %d resets  top %.1f m/s  passed %d  passed by %d  %d spins" % [row.place, row.name,
			("%6.1fs" % t) if t >= 0.0 else "   DNF ", row.points, row.resets, row.max_speed, row.overtakes,
			row.overtaken, row.spins])
	for row: Dictionary in r.get("colours", []):
		print("  colour %-7s %3d pts" % [Marble.NAMES[int(row.colour)], int(row.points)])
	for row: Dictionary in r.get("physics_pieces", []):
		print("  tick peak %6.2f ms  avg %5.2f ms  piece %3d %s" % [row.peak, row.avg, row.piece, row.kind])
	for k in r.speeds:
		var v: Array = r.speeds[k]
		print("  speed %-18s %.2f m/s (nominal %.2f)" % [k, v[0] / maxf(v[1], 0.001), TrackFlow.nominal_speed(k)])
	for s in r.switches:
		print("  switch %-18s route passes %s" % [s.kind, s.passes])


## Track piece the player's marble is on (-1 before the race is built).
func _player_piece() -> int:
	if flow == null or marbles.is_empty():
		return -1
	var t := flow.tracker_of(marbles[my_marble()])
	return t.piece if t != null else -1


## The marble leading the race that hasn't finished yet (-1 if none).
func leader() -> int:
	for t in flow.standings(finish_order):
		if not finish_times.has(t.marble.index):
			return t.marble.index
	return -1


## Watch a marble picked by the player (in Pinball mode this stops following the leader).
func watch(i: int) -> void:
	follow_leader = false
	_watch(i)


## Pinball mode: back to following the leader.
func watch_leader() -> void:
	follow_leader = true
	var lead := leader()
	if lead >= 0:
		_watch(lead)


func _watch(i: int) -> void:
	if marbles.is_empty():
		return
	watched = posmod(i, marbles.size())
	cam.watch(marbles[watched])
	hud.on_watch(marbles[watched])


## Fires the left (-1) or right (1) flippers in every bay the player's marble hasn't
## passed yet. Keys, gamepad shoulders/triggers and the touch pads all come here.
func flip(side: float) -> void:
	if not config.pinball or state < State.COUNTDOWN or state == State.FINISHED:
		return
	Flipper.fire_side(get_tree(), side, _player_piece())


## True when the on-screen flipper pads should show (pinball mode on a touch screen).
func show_flipper_pads() -> bool:
	return config.pinball and (flipper_pads_always or DisplayServer.is_touchscreen_available())


## Input actions "flip_left" / "flip_right": A / D, the gamepad shoulder buttons (L1 / R1,
## e.g. a Retroid Pocket's) and triggers (L2 / R2). Actions already set up in Project
## Settings > Input Map are left as they are, so they can be rebound there.
static func _add_flip_actions() -> void:
	for spec: Array in [["flip_left", KEY_A, JOY_BUTTON_LEFT_SHOULDER, JOY_AXIS_TRIGGER_LEFT],
			["flip_right", KEY_D, JOY_BUTTON_RIGHT_SHOULDER, JOY_AXIS_TRIGGER_RIGHT]]:
		var action: StringName = spec[0]
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action, 0.5)
		var key := InputEventKey.new()
		key.keycode = spec[1]
		InputMap.action_add_event(action, key)
		var button := InputEventJoypadButton.new()
		button.device = -1
		button.button_index = spec[2]
		InputMap.action_add_event(action, button)
		var trigger := InputEventJoypadMotion.new()
		trigger.device = -1
		trigger.axis = spec[3]
		trigger.axis_value = 1.0
		InputMap.action_add_event(action, trigger)


func _unhandled_input(event: InputEvent) -> void:
	if config.pinball and state != State.SETUP and not event.is_echo():
		# Pinball mode: flip_left / flip_right (A / D, shoulders, triggers) fire the flippers.
		# Bays the player's marble has already passed stay still.
		if event.is_action_pressed(&"flip_left"):
			flip(-1.0)
			return
		if event.is_action_pressed(&"flip_right"):
			flip(1.0)
			return
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var k: int = event.keycode
	if k == KEY_ESCAPE:
		if state == State.SETUP:
			go_to_title()
		else:
			back_to_setup()
		return
	if state == State.SETUP:
		return
	if k >= KEY_1 and k <= KEY_8:
		watch(k - KEY_1)
	elif k == KEY_TAB:
		watch(watched + (-1 if event.shift_pressed else 1))
	elif config.pinball and (k == KEY_A or k == KEY_D):
		pass
	elif k == KEY_LEFT or k == KEY_A:
		watch(watched - 1)
	elif k == KEY_RIGHT or k == KEY_D:
		watch(watched + 1)
	elif k == KEY_SPACE:
		if config.pinball:
			watch_leader()
		else:
			watch(my_marble())
	elif k == KEY_O:
		cam.toggle_overview()
	elif k == KEY_R and state >= State.COUNTDOWN:
		next_countdown = -1.0
		start_race()
	elif k == KEY_N and state == State.FINISHED:
		next_countdown = -1.0
		config.track_seed = randi() % 1000000
		start_race()
	elif k == KEY_H and state == State.FINISHED:
		hud.toggle_results()


## Leaves the race (if one is on) and shows the setup panel.
func back_to_setup() -> void:
	_set_race_speed(false)
	refund_bet()
	_build_id += 1
	state = State.SETUP
	next_countdown = -1.0
	cam.flow = null
	cam.target = null
	flow = null
	_clear_marbles()
	audio.music_ducked()
	hud.show_setup()


func go_to_title() -> void:
	_set_race_speed(false)
	refund_bet()
	get_tree().change_scene_to_file(TITLE_SCENE)


## Graphics quality from the Options screen (GameSettings).
func _apply_graphics() -> void:
	GameSettings.apply_scene(get_viewport(), ($WorldEnvironment as WorldEnvironment).environment, $Sun as DirectionalLight3D)


func _take_shot() -> void:
	for i in 3:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(_cli.shot)
	print("Saved ", _cli.shot)
	if not report_mode:
		get_tree().quit()
