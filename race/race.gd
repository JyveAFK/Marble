class_name Race
extends Node3D
## M2 race screen: generate the track from a seed, drop eight identical marbles behind the
## start gate, count down, open the gate and race. The camera follows your marble (or any
## other). When the first marble crosses the line a 10 second window opens; marbles over
## the line inside it score points, later ones score nothing.
##
## Two more ways to race share this flow: the Daily Race (DailyRace: the day sets everything
## but your marble) and Knockout (the last marble of each round goes out; skip_to_end plays
## the rest out fast once yours has gone).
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
## --tweaked (odd inspector settings, for the checks: the Daily Race must ignore them),
## --race_speed=N (Race.race_speed)
## --daily or --daily=YYYY-MM-DD (that day's Daily Race; with --report it isn't counted),
## --knockout (with --report, every round is played out fast and printed)
## --after=N race seed N for 20 seconds first (checks that a race doesn't depend on the last one)
## --material=N what the marbles are made of for this run (Marble.MATERIALS)
## --timescale=N (run N times faster, for checking long races)
## --time=N time of day for this run (Daylight.NAMES: 0 clock, 1 morning, 2 midday,
## 3 golden hour, 4 night, 5 black)

signal race_done(report: Dictionary)

enum State { SETUP, BUILDING, COUNTDOWN, RACING, FINISHED }

## The game's own values for the settings below that decide how a race runs or scores. The
## Daily Race always uses these, whatever the inspector says, so it is the same for everyone
## (see _setting). Changing one changes every day's race.
const STANDARD := {
	"finish_window": 10.0, "countdown_time": 3.0, "place_rules_interval": 1.0,
	"pack_pacing": false, "free_speed_cap": 4.0,
}

## Seconds after the first marble crosses the line in which marbles still score.
@export var finish_window: float = STANDARD.finish_window
## Start countdown, seconds.
@export var countdown_time: float = STANDARD.countdown_time
## Placeholder points for places 1-8 inside the finish window.
const POINTS := [10, 8, 6, 5, 4, 3, 2, 1]
## Field sizes on the setup page's "Marbles" option.
const FIELD_SIZES := [4, 8, 16, 32]
## Knockout: a round ends once only one marble is still rolling, or this many seconds
## after the first is home (then the one furthest back goes out).
const KNOCKOUT_WINDOW := 30.0
## Knockout: how many times faster skip_to_end runs, as far as the device keeps up.
const SKIP_SPEED := 20.0
## With --report, how long to keep going after the window for stragglers.
const REPORT_TAIL := 120.0
## After the results show, the next race (seed + 1) starts after this many seconds.
@export var next_race_delay := 10.0
## How often (seconds) the race-place rules (TrackFlow.PLACE_*: who runs faster, slower
## or drifts) re-check each marble's place, so two marbles side by side don't swap rules
## every tick. The standings on screen stay live.
@export var place_rules_interval: float = STANDARD.place_rules_interval
## Keeps the pack together and the winner near the route's target time: marbles are
## pushed up to each piece's set speed and braked above it. Off (default): they roll at
## whatever speed gravity gives them (place rules still nudge them; see TrackFlow.pacing).
## The player switches it on the Options screen (GameSettings.pack_pacing); ticking it here
## forces it on whatever the Options say.
@export var pack_pacing: bool = STANDARD.pack_pacing
## With pack_pacing off: marbles are braked above this many times a piece's set speed.
@export_range(1.0, 4.0, 0.05) var free_speed_cap: float = STANDARD.free_speed_cap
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
## The setup page's choices, kept aside while a knockout runs on its own config.
var _menu_config: RaceConfig
## The knockout being played, or null.
var knockout: Knockout
## True while the rest of a knockout plays out fast behind a cover (skip_to_end).
var skipping := false
## True when this race is the day's one counted Daily Race try.
var daily_counts := false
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
## The project's physics steps per second, at normal speed.
var _base_ticks: int = ProjectSettings.get_setting("physics/common/physics_ticks_per_second")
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
## Worlds the renderer still refers to after start_race moves on to a new one: the one this
## scene opened in (the dropdowns' popup windows hold on to it) and the last race's. Freeing
## them early prints errors, so they're static, to outlive the scene.
static var _entry_world: World3D
static var _last_world: World3D
## Marbles over the line since the last tick, waiting to be placed (_place_finishers).
var _crossed: Array[Marble] = []
var _build_id := 0
var audio: RaceAudio


func _ready() -> void:
	_entry_world = get_viewport().find_world_3d()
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
	# Dev switches for the inspector toggles (e.g. for screenshots).
	if _cli.has("stats"):
		use_marble_stats = true
	if _cli.has("betting"):
		betting_enabled = true
		top3_bets_enabled = true
	if _cli.has("seasons"):
		seasons_enabled = true
	if _cli.has("pacing"):
		pack_pacing = true
	if _cli.has("tweaked"):
		# As if someone had changed these in the inspector; the Daily Race must not notice.
		finish_window = 4.0
		countdown_time = 1.0
		place_rules_interval = 0.3
		pack_pacing = true
		free_speed_cap = 1.5
	if _cli.has("pinball"):
		config.pinball = true
	if _cli.has("pads"):
		flipper_pads_always = true
	if _cli.has("material"):
		Marble.material_kind = clampi(int(_cli.material), 0, Marble.MATERIALS.size() - 1)
	if _cli.has("fixed_lanes"):
		random_start_lanes = false
	# --report runs ignore the player's saved race options, so they give the same results
	# on every machine.
	var use_saved := GameSettings.marble_count > 0 and not report_mode
	config.marble_count = GameSettings.marble_count if use_saved else marble_count
	config.colours_count = GameSettings.colours_count if use_saved else colours_count
	if _cli.has("marbles"):
		config.marble_count = int(_cli.marbles)
	if _cli.has("half"):
		config.marble_count = 4
	if _cli.has("colours_count"):
		config.colours_count = true
	if _cli.has("heavy_funnel"):
		# The funnel as it was before the 32-marble stutter fix, for comparing.
		TrackFlow.coarse_funnel_scan = false
		ChannelMesh.light_funnel_collision = false
	if _cli.has("names"):
		marble_names = PackedStringArray(String(_cli.names).split(","))
	Marble.custom_names = marble_names
	if _cli.has("standings_all"):
		for k in ["standings_dots", "standings_player_bar", "standings_mono_gap", "standings_gap_seconds",
				"standings_animate", "standings_card", "standings_medals"]:
			hud.set(k, true)
	if report_mode:
		DailyRace.save_enabled = false
	if GameSettings.open_daily or _cli.has("daily"):
		GameSettings.open_daily = false
		var day: String = _cli.get("daily", "1")
		open_daily(day if DailyRace.is_day(day) else DailyRace.today())
	if _cli.has("race_speed"):
		race_speed = clampf(float(_cli.race_speed), 0.25, 4.0)
	if _cli.has("timescale"):
		# Dev aid for recording or checking long races: run the game N times faster.
		_base_time_scale = float(_cli.timescale)
		_set_race_speed(false)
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
	GameSettings.changed.connect(_refresh_materials)
	if _cli.has("knockout"):
		skipping = report_mode
		start_knockout()
	elif _cli.has("autostart"):
		if _cli.has("after"):
			var then := config
			config = RaceConfig.make(int(_cli.after), 1.0)
			await start_race()
			await get_tree().create_timer(20.0).timeout
			config = then
		start_race()
	else:
		hud.show_setup()
		if _cli.has("shot"):
			_shot_done = true
			_take_shot()


## Builds the track for the current config and lines the marbles up behind the gate.
func start_race() -> void:
	_set_race_speed(false)
	if is_daily():
		daily_counts = not DailyRace.is_done(config.daily_day)
		config.player_marble = DailyRace.begin(config.daily_day, config.player_marble)
	else:
		GameSettings.session_seed = config.track_seed
	# Marble stats would change the race, so they never count in the Daily Race.
	Marble.use_stats = use_marble_stats and not is_daily()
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
	_crossed.clear()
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
	flow = null
	builder.clear()
	hud.show_building()
	await get_tree().process_frame
	if my_id != _build_id:
		return
	# A new physics world, now that the last race's nodes are gone. Jolt works through
	# bodies in the order of their ids, and a used world hands out old ids again, so the same
	# race would run differently after another one.
	_last_world = get_viewport().find_world_3d()
	get_viewport().world_3d = World3D.new()
	config.flipper_min = pinball_min_spacing
	config.flipper_max = pinball_max_spacing
	Flipper.kick_speed = flipper_kick
	FlipInput.ensure_actions()
	Flipper.debug_spikes = _cli.has("report")
	follow_leader = true
	layout = TrackGenerator.generate(config)
	if not layout.ok and knockout != null:
		# Rare: a knockout just moves on to the next seed.
		config.track_seed += 1
		start_race()
		return
	if not layout.ok:
		hud.show_message("Couldn't build a track for seed %d: %s" % [config.track_seed, layout.error])
		state = State.SETUP
		return
	await builder.build_async(layout)
	if my_id != _build_id:
		return
	_spawn_marbles()
	flow = TrackFlow.new(builder.pieces, marbles, config.track_seed)
	flow.rule_interval = _setting("place_rules_interval")
	flow.pacing = _setting("pack_pacing") or (GameSettings.pack_pacing and not report_mode and not is_daily())
	flow.free_speed_cap = _setting("free_speed_cap")
	flow.marble_reset.connect(_on_marble_reset)
	audio.attach(marbles, builder.pieces)
	cam.setup(flow, layout.bounds())
	_watch(my_marble())
	var finish: TrackPiece = builder.pieces[builder.pieces.size() - 1]
	(finish.get_node("FinishLine") as Area3D).body_entered.connect(_on_finish_line)
	countdown = _setting("countdown_time")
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
	var racers := config.field()
	var n := racers.size()
	# Start slots, front row first. Random (repeatable per seed in --report runs) or, with
	# random_start_lanes off, marble i in slot i. The Daily Race's lanes come from its seed.
	var slots := []
	for k in maxi(n, ObstacleBuilder.START_LANES):
		slots.append(k)
	if random_start_lanes or is_daily():
		var rng := RandomNumberGenerator.new()
		if report_mode or is_daily():
			rng.seed = config.track_seed
		else:
			rng.randomize()
		for i in range(slots.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var tmp: int = slots[i]
			slots[i] = slots[j]
			slots[j] = tmp
	for i in n:
		var m := Marble.create(racers[i])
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
			_place_finishers()
			race_time += delta
			flow.update(delta, true)
			if state == State.RACING:
				var window := KNOCKOUT_WINDOW if knockout != null else score_window()
				var window_over := first_finish >= 0.0 and race_time >= first_finish + window
				if knockout != null and finish_order.size() >= marbles.size() - 1:
					window_over = true
				var timed_out := race_time > layout.target_time * 3.0 + 60.0
				if window_over or timed_out:
					_end_race()
			elif report_mode and knockout == null:
				var tail_over := race_time > maxf(first_finish, 0.0) + score_window() + REPORT_TAIL
				if finish_order.size() == marbles.size() or tail_over:
					_finish_report()
	if _cli.has("shot") and not _cli.has("shot_results") and not _shot_done and state >= State.RACING and race_time >= float(_cli.get("shot_at", "5")):
		_shot_done = true
		_take_shot()


func _process(delta: float) -> void:
	Marble.update_shadows(marbles, cam.global_position if cam != null else Vector3.ZERO)
	cam.switch_time = camera_switch_time
	if following_leader() and flow != null and state >= State.COUNTDOWN:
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


## Next track: seed + 1, same length and marble. In a knockout, the next round.
func next_race() -> void:
	next_countdown = -1.0
	if knockout != null:
		if knockout.is_over():
			return
		config.racers = knockout.alive.duplicate()
	config.track_seed += 1
	start_race()


func stop_countdown() -> void:
	next_countdown = -1.0


## Race speed on (from the gate opening) or back to normal.
func _set_race_speed(on: bool) -> void:
	var k := SKIP_SPEED if skipping else (race_speed if on else 1.0)
	Engine.time_scale = _base_time_scale * k
	# time_scale alone stretches each physics step, which changes how marbles bounce. More
	# steps per second to match keeps every step the same length in race time.
	Engine.physics_ticks_per_second = roundi(_base_ticks * Engine.time_scale)
	# Enough physics steps per rendered frame for the faster clock (down to ~20 fps).
	# Skipping runs as fast as it can while the screen still redraws.
	Engine.max_physics_steps_per_frame = int(SKIP_SPEED) if skipping else maxi(8, ceili(Engine.time_scale * 3.0))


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
	if m != null and state >= State.RACING and not finish_times.has(m.index) and not _crossed.has(m):
		_crossed.append(m)


## Places the marbles that reached the line since the last tick. Two in the same tick are
## told apart by who got there first (how far past the line, over its speed), and a perfect
## tie goes to the lower number, so the same race always gives the same order.
func _place_finishers() -> void:
	if _crossed.is_empty():
		return
	if _crossed.size() > 1:
		var ago := {}
		for m in _crossed:
			ago[m] = _since_line(m)
		_crossed.sort_custom(func(a: Marble, b: Marble) -> bool: return TrackFlow.finished_before(ago[a], a.index, ago[b], b.index))
	for m in _crossed:
		_place_finisher(m)
	_crossed.clear()


## Seconds since a marble was level with the finish line (negative: just short of it).
func _since_line(m: Marble) -> float:
	var finish: TrackPiece = builder.pieces[builder.pieces.size() - 1]
	var line := finish.get_node("FinishLine") as Area3D
	var along := flow.tracker_of(m).tangent
	return (m.global_position - line.global_position).dot(along) / maxf(m.linear_velocity.dot(along), 0.01)


func _place_finisher(m: Marble) -> void:
	var t := flow.tracker_of(m)
	t.finished = true
	finish_times[m.index] = race_time
	if first_finish < 0.0:
		first_finish = race_time
	var in_window := race_time <= first_finish + score_window()
	var place := finish_order.size()
	if knockout != null:
		points[m.index] = 0
	elif colours_scoring():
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
	if knockout != null:
		_end_round()
		return
	# The Daily Race has its own result, so it stays out of the session and season totals.
	if not is_daily():
		races_run += 1
	if colours_scoring():
		# Marbles still rolling score for the place they hold now.
		var place := 0
		for t in flow.standings(finish_order):
			place += 1
			if not points.has(t.marble.index):
				points[t.marble.index] = marbles.size() - place + 1
		if not is_daily():
			session_points += int(colour_points().get(config.player_marble, 0))
	elif not is_daily():
		session_points += int(points.get(my_marble(), 0))
	_settle_bet()
	if seasons_enabled and not report_mode and not is_daily():
		season_result = Betting.add_race(colour_points(), config.player_marble, season_length)
	if is_daily():
		if daily_counts:
			DailyRace.finish(config.daily_day, daily_text())
	elif not report_mode:
		next_countdown = next_race_delay
	hud.show_results(results())
	audio.results()
	if _cli.has("shot_results") and not _shot_done:
		_shot_done = true
		_take_shot()
	if not report_mode and _cli.has("quit"):
		get_tree().quit()


# --- Daily Race ----------------------------------------------------------------------------

func is_daily() -> bool:
	return config.daily_day != ""


## One of the STANDARD settings: the inspector's value, or the game's own in the Daily Race.
func _setting(key: String) -> Variant:
	return STANDARD[key] if is_daily() else get(key)


## Seconds after the first finisher in which marbles still score, for this race.
func score_window() -> float:
	return _setting("finish_window")


## Sets up a day's Daily Race (the setup page then shows it).
func open_daily(day: String) -> void:
	config = DailyRace.config_for(day, clampi(config.player_marble, 0, 7))
	var tried := DailyRace.record(day)
	if not tried.is_empty() and not bool(tried.done):
		config.player_marble = int(tried.marble)


## The finished Daily Race as a few lines to share.
func daily_text() -> String:
	var mine := {}
	var rows := results()
	for row: Dictionary in rows:
		if row.player:
			mine = row
			break
	var what: String
	if colours_scoring():
		what = "Team %s came %s of %d colours with %d points" % [Marble.NAMES[config.player_marble],
			RaceHud.ordinal(colour_rank(config.player_marble)), colour_table().size(),
			int(colour_points().get(config.player_marble, 0))]
	else:
		var who: String = "Team %s's best marble" % Marble.NAMES[config.player_marble] if colour_teams() else Marble.NAMES[config.player_marble]
		what = "%s finished %s of %d" % [who, RaceHud.ordinal(int(mine.place)), rows.size()]
		if float(mine.time) >= 0.0:
			what += " in %.1fs" % float(mine.time)
	return "%s Daily Race, %s\n%s\n%s" % [UiStyle.GAME_NAME, DailyRace.day_name(config.daily_day), what, RaceHud.describe(config)]


# --- Knockout ------------------------------------------------------------------------------

## Starts a knockout from the setup page's seed and marble.
func start_knockout() -> void:
	if _menu_config == null:
		_menu_config = config
	config = _menu_config.duplicate() as RaceConfig
	config.length_minutes = Knockout.LENGTH_MINUTES
	config.marble_count = Knockout.FIELD
	config.pinball = false
	config.colours_count = false
	knockout = Knockout.new()
	config.racers = knockout.alive.duplicate()
	start_race()


## True once the player's marble is out of the knockout.
func is_knocked_out() -> bool:
	return knockout != null and knockout.out.has(config.player_marble)


func _end_round() -> void:
	var order := flow.standings(finish_order)
	var loser: int = order[order.size() - 1].marble.index
	var round_no := knockout.round_number()
	knockout.knock_out(loser)
	if report_mode:
		print("Round %d, seed %d: %s is out" % [round_no, config.track_seed, Marble.name_of(loser)])
		for t in order:
			print("    %-7s %6.1fs  %d resets" % [t.marble.marble_name, float(finish_times.get(t.marble.index, -1.0)), t.resets])
	if knockout.is_over():
		if report_mode:
			print("Knockout winner: %s" % Marble.name_of(knockout.champion()))
			print("RESULT: %s (%d rounds)" % ["PASS" if knockout.out.size() == Knockout.FIELD - 1 else "FAIL", knockout.out.size()])
			get_tree().quit()
			return
		_stop_skipping()
	elif skipping:
		hud.show_skipping()
		next_race()
		return
	else:
		next_countdown = next_race_delay
	hud.show_results(results())
	audio.results()
	if _cli.has("shot_results") and not _shot_done:
		_shot_done = true
		_take_shot()


## Plays the rest of the knockout out fast behind a cover, then shows who won. The races
## are really run, so the winner is the one you'd have seen by watching.
func skip_to_end() -> void:
	if skipping or not is_knocked_out() or knockout.is_over():
		return
	skipping = true
	audio.muted = true
	get_viewport().disable_3d = true
	hud.show_skipping()
	if state == State.FINISHED:
		next_race()
	else:
		_set_race_speed(true)


func _stop_skipping() -> void:
	skipping = false
	audio.muted = false
	get_viewport().disable_3d = false
	_set_race_speed(false)


## Leaves the knockout and puts the setup page's own choices back.
func _drop_knockout() -> void:
	_stop_skipping()
	knockout = null
	if _menu_config != null:
		_menu_config.player_marble = config.player_marble
		config = _menu_config
		_menu_config = null


## Puts the player's bet on this race (refunding one left on a race that was abandoned).
func _take_bet() -> void:
	refund_bet()
	if betting_enabled and not report_mode and not config.pinball and not is_daily() and knockout == null:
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


## The player's marble that counts: theirs, or their colour's best placed one. The leader
## once theirs is knocked out.
func my_marble() -> int:
	if is_knocked_out():
		var lead := leader()
		return lead if lead >= 0 else marbles[0].index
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
		# Pass/fail for tools/run_checks.gd: every marble must finish, with few checkpoint resets.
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
	var mine := marble_of(my_marble())
	var t := flow.tracker_of(mine) if mine != null else null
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


## Back to the player's marble, or the leader where the camera follows that instead.
func watch_mine() -> void:
	if can_follow_leader():
		watch_leader()
	else:
		watch(my_marble())


## Pinball mode, and a knockout the player is out of: the camera can follow the leader.
func can_follow_leader() -> bool:
	return config.pinball or is_knocked_out()


func following_leader() -> bool:
	return follow_leader and can_follow_leader()


## Back to following the leader.
func watch_leader() -> void:
	follow_leader = true
	var lead := leader()
	if lead >= 0:
		_watch(lead)


func _watch(i: int) -> void:
	if marbles.is_empty():
		return
	var m := marble_of(i)
	if m == null:
		return
	watched = i
	cam.watch(m)
	hud.on_watch(m)


## The racing marble with this index, or null if it isn't in this race.
func marble_of(i: int) -> Marble:
	for m in marbles:
		if m.index == i:
			return m
	return null


## Watches the marble step places on from the watched one, in number order.
func watch_step(step: int) -> void:
	if not marbles.is_empty():
		watch(marbles[posmod(marbles.find(marble_of(watched)) + step, marbles.size())].index)


## Fires the left (-1) or right (1) flippers in every bay the player's marble hasn't
## passed yet. Keys, gamepad shoulders/triggers and the touch pads all come here.
func flip(side: float) -> void:
	if not config.pinball or state < State.COUNTDOWN or state == State.FINISHED:
		return
	Flipper.fire_side(get_tree(), side, _player_piece())


## True when the on-screen flipper pads should show (pinball mode on a touch screen).
func show_flipper_pads() -> bool:
	return config.pinball and (flipper_pads_always or DisplayServer.is_touchscreen_available())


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
	if state == State.SETUP or skipping:
		return
	if k >= KEY_1 and k <= KEY_8:
		watch(k - KEY_1)
	elif k == KEY_TAB:
		watch_step(-1 if event.shift_pressed else 1)
	elif config.pinball and (k == KEY_A or k == KEY_D):
		pass
	elif k == KEY_LEFT or k == KEY_A:
		watch_step(-1)
	elif k == KEY_RIGHT or k == KEY_D:
		watch_step(1)
	elif k == KEY_SPACE:
		watch_mine()
	elif k == KEY_O:
		cam.toggle_overview()
	elif k == KEY_R and state >= State.COUNTDOWN:
		race_again()
	elif k == KEY_N and state == State.FINISHED:
		random_race()
	elif k == KEY_H and state == State.FINISHED:
		hud.toggle_results()


## Races the same track again. A knockout starts over, and only once it's finished: a round
## can't be run again.
func race_again() -> void:
	if knockout != null and not knockout.is_over():
		return
	next_countdown = -1.0
	if knockout != null:
		start_knockout()
	else:
		start_race()


## A race, or a whole new knockout, on a random track. The Daily Race has only its own.
func random_race() -> void:
	if is_daily() or (knockout != null and not knockout.is_over()):
		return
	next_countdown = -1.0
	if knockout != null:
		_menu_config.track_seed = randi() % 1000000
		start_knockout()
	else:
		config.track_seed = randi() % 1000000
		start_race()


## Leaves the race (if one is on) and shows the setup panel.
func back_to_setup() -> void:
	_drop_knockout()
	if is_daily():
		# Midnight may have passed: show the day it is now.
		open_daily(DailyRace.today())
	_apply_graphics()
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
	_drop_knockout()
	_set_race_speed(false)
	refund_bet()
	get_tree().change_scene_to_file(TITLE_SCENE)


## Graphics quality from the Options screen (GameSettings).
func _apply_graphics() -> void:
	GameSettings.apply_scene(get_viewport(), ($WorldEnvironment as WorldEnvironment).environment, $Sun as DirectionalLight3D,
			config.time_of_day)


func _refresh_materials() -> void:
	for m in marbles:
		m.refresh_material()


func _take_shot() -> void:
	for i in 3:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(_cli.shot)
	print("Saved ", _cli.shot)
	if not report_mode:
		get_tree().quit()
