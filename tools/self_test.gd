extends SceneTree
## Small unit checks that the validator really catches bad tracks.
## godot --headless --path . -s res://tools/self_test.gd

var failures := 0


func check(cond: bool, what: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + what)
	if not cond:
		failures += 1


func _init() -> void:
	print("Self test")
	var good := TrackGenerator.generate_seed(42, 3.0)
	check(TrackValidator.validate(good).is_empty(), "seed 42 (3 min) validates")

	# Same seed, same track; different seed, different track.
	check(good.checksum() == TrackGenerator.generate_seed(42, 3.0).checksum(), "same seed gives an identical track")
	check(good.checksum() != TrackGenerator.generate_seed(43, 3.0).checksum(), "different seeds give different tracks")

	# A flat piece must fail the downhill rule.
	var flat := TrackGenerator.generate_seed(42, 3.0)
	var p: PieceSpec = flat.pieces[3]
	var mid := floori(p.path.size() / 2.0)
	for i in range(mid, p.path.size()):
		p.path.points[i].y = p.path.points[mid].y
	check(_has(TrackValidator.validate(flat), "grade"), "a level section fails the grade check")

	# A copy of an early piece dropped onto a later one must fail the overlap check.
	var clash := TrackGenerator.generate_seed(42, 3.0)
	var a: PieceSpec = clash.pieces[2]
	var copy := CurveBuilder.straight(a.entry_pos, a.entry_heading, 10.0)
	var last: PieceSpec = clash.pieces[clash.pieces.size() - 1]
	copy.start_progress = last.start_progress + last.length + 50.0
	clash.pieces.append(copy)
	check(_has(TrackValidator.validate(clash), "overlap"), "two pieces in the same place fail the overlap check")

	# Moving a piece breaks the connector check.
	var gap := TrackGenerator.generate_seed(42, 3.0)
	gap.pieces[5].translate(Vector3(0, 0, 0.05))
	check(_has(TrackValidator.validate(gap), "entry"), "a 5 cm gap between pieces fails the connector check")

	# Funnel bowls must move with their piece (the rim sits at the entry chute's height).
	var bowl_ok := true
	for s in range(1, 40):
		for piece in TrackGenerator.generate_seed(s, 3.0).pieces:
			for part in piece.parts:
				if part.type == "funnel" and absf(part.rim_y - part.center.y) > 1e-3:
					bowl_ok = false
	check(bowl_ok, "funnel bowls sit at their entry chute's height after placement")
	var drop_ok := true
	for kind: String in ["funnel", "dish"]:
		for part in ObstacleBuilder.build(kind, RandomNumberGenerator.new()).parts:
			if part.type == "funnel":
				drop_ok = drop_ok and absf(float(part.mouth_y) - float(part.rim_y) - ObstacleBuilder.FUNNEL_DROP) < 1e-3 \
					and float(part.ring_slope) > 0.0
	check(drop_ok, "funnel bowls sit FUNNEL_DROP below the chute's end, with an inclined outer ring")

	# The hole's edge is closed: a band of triangles at the hole radius joins the bowl's
	# top to its underside.
	var edge_ok := true
	for kind: String in ["funnel", "dish"]:
		var bowl_spec := ObstacleBuilder.build(kind, RandomNumberGenerator.new())
		for part in bowl_spec.parts:
			if part.type != "funnel":
				continue
			var bowl_faces: PackedVector3Array = ChannelMesh.funnel(part).faces
			var c: Vector3 = part.center
			var rh: float = part.hole_radius
			var edge_found := false
			for i in range(0, bowl_faces.size(), 3):
				var on_edge := true
				var y_lo := INF
				var y_hi := -INF
				for j in 3:
					var q := bowl_faces[i + j]
					on_edge = on_edge and absf(Vector2(q.x - c.x, q.z - c.z).length() - rh) < 1e-3
					y_lo = minf(y_lo, q.y)
					y_hi = maxf(y_hi, q.y)
				if on_edge and y_hi - y_lo > TrackConst.FLOOR_THICKNESS * 0.9:
					edge_found = true
					break
			edge_ok = edge_ok and edge_found
	check(edge_ok, "funnel and dish holes have a closed edge between the bowl's top and underside")

	# Route switch sequences: each arriving marble is handed the next route.
	var sw := RouteSwitch.new()
	sw.mode = "sweep"
	sw.route_count = 3
	sw.open_route = 0
	check(_routes(sw, 8) == [0, 1, 2, 1, 0, 1, 2, 1], "three-way switch sweeps 1,2,3,2,1,2,3,2")
	sw.free()
	sw = RouteSwitch.new()
	sw.mode = "one_off"
	sw.open_route = 1
	check(_routes(sw, 4) == [1, 0, 0, 0], "one-off toggle flips once")
	sw.free()
	sw = RouteSwitch.new()
	sw.mode = "alternate"
	check(_routes(sw, 4) == [0, 1, 0, 1], "alternating toggle flips every marble")
	sw.free()
	sw = RouteSwitch.new()
	sw.mode = "cycle"
	sw.route_count = 5
	check(_routes(sw, 7) == [0, 1, 2, 3, 4, 0, 1], "five-lane crossover sends marbles down each lane in turn")

	# Every obstacle kind builds, and multi-lane crossovers have one route per lane and
	# no gate parts (the switch is invisible).
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var kinds_ok := true
	for k in ObstacleBuilder.KINDS:
		var spec := ObstacleBuilder.build(k, rng)
		if spec == null or spec.path.size() < 2:
			kinds_ok = false
			print("    %s did not build" % k)
			continue
		if ObstacleBuilder.is_multi_route(k):
			if spec.routes.size() != ObstacleBuilder.route_count(k):
				kinds_ok = false
				print("    %s has %d routes" % [k, spec.routes.size()])
			for part in spec.parts:
				if part.type == "switch" and part.has("gates"):
					kinds_ok = false
	check(kinds_ok, "every obstacle kind builds (crossovers up to 6 lanes, no gates)")
	var div := {}
	var raised_ok := true
	for i in 60:
		var spec := ObstacleBuilder.build("diverter_board", rng)
		div[spec.params.diverters] = true
		var raises := 0
		for part in spec.parts:
			if part.type == "box" and part.role == "wall_raise":
				raises += 1
		if raises != int(spec.params.diverters):
			raised_ok = false
	check(raised_ok, "diverter boards raise the wall where each diverter meets it")
	check(div.size() == 5 and div.has(1) and div.has(5), "diverter boards come with 1 to 5 diverters (got %s)" % [div.keys()])
	sw.free()

	# Some splitters get bumps along one route.
	var bumpy := 0
	for i in 40:
		var spec := ObstacleBuilder.build("crossover_3way", rng)
		if spec.params.has("bumpy_route"):
			bumpy += 1
	check(bumpy > 5 and bumpy < 35, "about half of splitters have a bumpy route (%d of 40)" % bumpy)

	# Inner-curve ridges are angled forward, so they push marbles outward.
	var angled := true
	var found := 0
	for sd in range(1, 30):
		for piece in TrackGenerator.generate_seed(sd, 3.0).pieces:
			if piece.family != "curve":
				continue
			for part in piece.parts:
				if part.type == "ridges":
					found += 1
					var path: TrackPath = piece.path
					for item in part.items:
						# The long axis must not be straight across: it leans along the track.
						var xf: Transform3D = item
						var tangent: Vector3 = path.sample(_nearest_s(path, xf.origin)).tangent
						if absf(xf.basis.y.dot(tangent)) < 0.3:
							angled = false
	check(found > 0 and angled, "inner-curve ridges are angled along the track (%d curves with ridges)" % found)

	# Most turning curves have something on the inner side, and long rows have long ridges.
	var turning := 0
	var with_bumps := 0
	var long_rows := 0
	for sd in range(1, 41):
		for pc: PieceSpec in TrackGenerator.generate_seed(sd, 5.0).pieces:
			if not (pc.kind in CurveBuilder.RIDGE_KINDS):
				continue
			turning += 1
			for part in pc.parts:
				if part.type == "ridges":
					with_bumps += 1
					break
			if pc.params.has("long_ridges"):
				long_rows += 1
	check(turning > 0 and float(with_bumps) / turning > 0.85 and long_rows > 0,
		"turning curves get ridges or bumps (%d of %d), long rows get long ridges (%d)" % [with_bumps, turning, long_rows])

	# Curves have no rows of short ridges any more: only long ridges, or a few bumps.
	var short_rows := 0
	for sd in range(1, 41):
		for pc: PieceSpec in TrackGenerator.generate_seed(sd, 5.0).pieces:
			if pc.params.has("inner_ridges") or int(pc.params.get("inner_bumps", 0)) > CurveBuilder.FEW_BUMPS_MAX:
				short_rows += 1
	check(short_rows == 0, "no rows of short inner-curve ridges or bumps (%d found)" % short_rows)

	# Funnel collision is a light mesh, and the coarse whole-path search finds the same
	# nearest sample as a full scan.
	var light := true
	var coarse_ok := true
	var scan_rng := RandomNumberGenerator.new()
	scan_rng.seed = 7
	for build_i in 16:
		var kind: String = "funnel" if build_i % 2 == 0 else "dish"
		var build_rng := RandomNumberGenerator.new()
		build_rng.seed = 100 + build_i
		var fspec := ObstacleBuilder.build(kind, build_rng)
		for part in fspec.parts:
			if part.type == "funnel":
				light = light and ChannelMesh.funnel(part).faces.size() / 3 < 1500
		var fpath: TrackPath = fspec.path
		for _k in 300:
			var at := fpath.points[scan_rng.randi_range(0, fpath.size() - 1)] + \
					Vector3(scan_rng.randf_range(-0.4, 0.4), 0.1, scan_rng.randf_range(-0.4, 0.4))
			var full := TrackFlow._scan(fpath, at, 0, fpath.size() - 1)
			var quick := TrackFlow._scan_coarse(fpath, at, scan_rng.randi_range(0, fpath.size() - 1))
			if quick.y > full.y + 1e-6:
				coarse_ok = false
	check(light, "funnel collision meshes stay under 1500 triangles")
	check(coarse_ok, "coarse funnel search finds the nearest path sample")

	# Flipper input actions: keys, gamepad shoulders and triggers on each side.
	FlipInput.ensure_actions()
	var pads_ok := true
	for pair: Array in [[&"flip_left", KEY_A, JOY_BUTTON_LEFT_SHOULDER], [&"flip_right", KEY_D, JOY_BUTTON_RIGHT_SHOULDER]]:
		var has_key := false
		var has_shoulder := false
		var has_trigger := false
		for ev in InputMap.action_get_events(pair[0]):
			if ev is InputEventKey and (ev as InputEventKey).keycode == pair[1]:
				has_key = true
			elif ev is InputEventJoypadButton and (ev as InputEventJoypadButton).button_index == pair[2]:
				has_shoulder = true
			elif ev is InputEventJoypadMotion:
				has_trigger = true
		pads_ok = pads_ok and has_key and has_shoulder and has_trigger
	check(pads_ok, "flip_left / flip_right fire from A / D, shoulder buttons and triggers")

	# Pinball kicks never send a marble back up the board.
	var kicks_ok := true
	for style in ["bumpers", "kickers"]:
		for ang in range(0, 360, 15):
			var ang_r := deg_to_rad(float(ang))
			var kpos := Vector3(cos(ang_r), 0.1, sin(ang_r)) * 0.5
			var kbar := Vector3(cos(0.4), 0.0, sin(0.4))
			var kd := PinballKicker.direction(style, Vector3.ZERO, kpos, Vector3.RIGHT, Vector3.UP, kbar)
			if kd.x < 0.1 or absf(kd.y) > 0.01:
				kicks_ok = false
	check(kicks_ok, "pinball bumpers and kickers kick sideways or forward, never back")

	# Their cooldown runs on race time (physics steps), per marble.
	var kicker := PinballKicker.new()
	var cool_ok := kicker.take_kick(1) and not kicker.take_kick(1) and kicker.take_kick(2)
	kicker._physics_process(PinballKicker.COOLDOWN * 0.9)
	cool_ok = cool_ok and not kicker.take_kick(1)
	kicker._physics_process(PinballKicker.COOLDOWN * 0.2)
	check(cool_ok and kicker.take_kick(1), "pinball bumper and kicker cooldowns run on race time")
	kicker.free()

	# Spirals loop at most twice, a spiral or corkscrew is never followed by another, and
	# (away from the last stretch, where curves fill the remaining time) opens into an obstacle.
	var loops_ok := true
	for sd in range(1, 40):
		var lay := TrackGenerator.generate_seed(sd, 5.0)
		for i in lay.pieces.size():
			var pc: PieceSpec = lay.pieces[i]
			if pc.kind == "spiral" and float(pc.params.angle_deg) > 720.5:
				loops_ok = false
			if pc.kind in TrackGenerator.LOOPING_KINDS and i + 1 < lay.pieces.size():
				var nx: PieceSpec = lay.pieces[i + 1]
				if nx.kind in TrackGenerator.LOOPING_KINDS:
					loops_ok = false
				elif nx.family == "curve" and nx.start_progress < lay.pieces[lay.pieces.size() - 1].start_progress - 200.0:
					# Away from the finish stretch a loop always opens into an obstacle.
					loops_ok = false
	check(loops_ok, "spirals loop at most twice, never stack, and open into an obstacle")

	# Peg boards get one round bumper against each side wall, at different heights.
	var peg_ok := true
	var min_gap := INF
	for i in 20:
		var spec := ObstacleBuilder.build("peg_board", rng)
		var bumps: Array = []
		for part in spec.parts:
			if part.type == "pinball":
				bumps = part.items
		if bumps.size() != 2:
			peg_ok = false
			continue
		var ba: Transform3D = bumps[0]
		var bb: Transform3D = bumps[1]
		var sa := _nearest_s(spec.path, ba.origin)
		var sb := _nearest_s(spec.path, bb.origin)
		var fa := spec.path.xform_at(sa)
		var la := (ba.origin - fa.origin).dot(fa.basis.z)
		var lb := (bb.origin - spec.path.xform_at(sb).origin).dot(spec.path.xform_at(sb).basis.z)
		if la * lb >= 0.0 or absf(sa - sb) < 1.0:
			peg_ok = false
		for part in spec.parts:
			if part.type != "pegs":
				continue
			for item: Array in part.items:
				for b: Transform3D in bumps:
					min_gap = minf(min_gap, b.origin.distance_to(item[0]) - ObstacleBuilder.PEG_BUMPER_RADIUS - float(part.radius))
	check(peg_ok, "peg boards have a staggered bumper on each side wall")
	check(is_finite(min_gap) and min_gap > TrackConst.MARBLE_RADIUS * 4.0, "two marbles fit between a peg and a side bumper (%.2f m)" % min_gap)

	# Merging leaves at most one plain mesh per material in a piece.
	var merged_ok := true
	for k in ["peg_board", "diverter_board", "funnel", "crossover_3way"]:
		var piece := PieceBuilder.build(ObstacleBuilder.build(k, rng), 0)
		var seen := {}
		for c in piece.get_children():
			var mi := c as MeshInstance3D
			if mi == null or mi.material_override == null:
				continue
			if seen.has(mi.material_override):
				merged_ok = false
			seen[mi.material_override] = true
		piece.free()
	check(merged_ok, "each piece has one merged mesh per material")

	# The track style defaults to today's plain plastic, and items never get the pattern.
	var ts := TrackStyle.new()
	ts.pattern = TrackStyle.Pattern.STRIPES
	var tm := ts.material_for("track", 3, 1)
	check(is_equal_approx(float(tm.get_shader_parameter("roughness")), TrackMaterials.ROUGHNESS)
		and int(ts.material_for("peg", 0, 1).get_shader_parameter("pattern")) == 0
		and int(tm.get_shader_parameter("pattern")) == 2, "track style: plastic default, patterns skip items")

	# Marble stats are off by default: every marble counts as 3 in every stat.
	var plain := Marble.new()
	plain.index = 7
	check(not Marble.use_stats and plain.stat(0) == 3 and is_equal_approx(plain.speed_factor(), 1.0),
		"marble stats are off by default (all marbles the same)")
	Marble.use_stats = true
	check(plain.stat(0) == int(Marble.STATS[7][0]), "marble stats apply when switched on")
	Marble.use_stats = false
	plain.free()

	# M5 betting: payouts, the top-up when broke, and a season's champion.
	Betting._loaded = true
	Betting.save_enabled = false
	Betting.coins = 100
	var win_bet := Betting.place(2, 2, false)
	check(Betting.coins == 75 and Betting.payout(win_bet, 1) == 25 * Betting.WIN_PAYOUT and Betting.payout(win_bet, 2) == 0,
		"win bets pay x%d only for 1st" % Betting.WIN_PAYOUT)
	var top_bet := {"marble": 2, "stake": 10, "top3": true}
	check(Betting.payout(top_bet, 3) == 10 * Betting.TOP3_PAYOUT and Betting.payout(top_bet, 4) == 0, "top-3 bets pay for 1st to 3rd")
	var all_in := Betting.place(0, Betting.STAKES.size() - 1, false)
	var settled := Betting.settle(all_in, 5)
	check(Betting.coins == Betting.REFILL and int(settled.refill) > 0, "a broke wallet is topped up to %d" % Betting.REFILL)
	Betting.season_race = 0
	Betting.season_points = [0, 0, 0, 0, 0, 0, 0, 0]
	var season_end := {}
	for _r in 10:
		season_end = Betting.add_race({4: 10, 1: 8}, 4, 10)
	check(not season_end.is_empty() and int(season_end.champion) == 4 and int(season_end.bonus) == Betting.SEASON_BONUS
		and Betting.season_race == 0, "a season ends after its races with the top-points marble as champion")

	# Pinball mode: flipper bays every 60-120 m, tracks still valid; classic tracks have none.
	var bays_ok := true
	for sd in range(1, 11):
		var pl := TrackGenerator.generate_pinball(sd, 3.0, 60.0, 120.0)
		var errs := TrackValidator.validate(pl)
		var last_end := 0.0
		var nbays := 0
		for pc: PieceSpec in pl.pieces:
			if pc.kind == "flipper_bay":
				var bay_gap := pc.start_progress - last_end
				if bay_gap < 60.0 - 0.01 or bay_gap > 120.0 + 80.0:
					bays_ok = false
					print("    seed %d bay gap %.0f m" % [sd, bay_gap])
				last_end = pc.start_progress + pc.length
				nbays += 1
		if not pl.ok or not errs.is_empty() or nbays < 2:
			bays_ok = false
			print("    seed %d: ok %s, %d bays, %s" % [sd, pl.ok, nbays, errs])
		for pc: PieceSpec in TrackGenerator.generate_seed(sd, 3.0).pieces:
			if pc.kind == "flipper_bay":
				bays_ok = false
	check(bays_ok, "pinball tracks get flipper bays 60-120 m apart and validate; race tracks get none")
	var bay := ObstacleBuilder.build("flipper_bay", rng)
	var bay_piece := PieceBuilder.build(bay, 0)
	var flips: Array[Flipper] = []
	for c in bay_piece.get_children():
		if c is Flipper:
			flips.append(c)
	var flip_ok := flips.size() == 2
	for fl in flips:
		var kd := fl.kick_direction()
		var down_board := fl.transform.basis.x.normalized()
		var across := fl.transform.basis.z.normalized() * -fl.side
		flip_ok = flip_ok and kd.dot(down_board) < -0.8 and kd.dot(across) > 0.1
	check(flip_ok, "a flipper bay has a left and a right flipper that kick back up the board and across")
	bay_piece.free()

	# Big test fields: the start gate gets a row of 8 slots per 8 marbles and still
	# validates, and all 32 marbles look different.
	var gate32 := ObstacleBuilder.start_gate(4)
	var spawns := 0
	for part in gate32.parts:
		if part.type == "marker" and String(part.name).begins_with("Spawn"):
			spawns += 1
	var cfg32 := RaceConfig.make(7, 1.0)
	cfg32.marble_count = 32
	var lay32 := TrackGenerator.generate(cfg32)
	var looks := {}
	for i in Marble.MAX_MARBLES:
		looks["%s/%s/%s" % [Marble.color_of(i).to_html(), Marble.look_of(i)[0], Marble.look_of(i)[1]]] = true
	check(spawns == 32 and cfg32.start_rows() == 4 and lay32.ok and TrackValidator.validate(lay32).is_empty()
		and looks.size() == Marble.MAX_MARBLES and Marble.name_of(8) == "Red 9",
		"32-marble fields: 4 start rows (32 slots), track validates, 32 different looks")

	# Big fields repeat the 2nd-8th place rules down the pack; only 1st gets 1st's rule.
	var rules_ok := TrackFlow.rule_for_place(0) == 0 and TrackFlow.rule_for_place(7) == 7 \
		and TrackFlow.rule_for_place(8) == 1 and TrackFlow.rule_for_place(14) == 7 \
		and TrackFlow.rule_for_place(15) == 1 and TrackFlow.rule_for_place(31) == 3
	check(rules_ok, "places 9+ repeat the rules of places 2-8")

	# Custom marble names: a blank entry keeps the colour name.
	Marble.custom_names = PackedStringArray(["Zippy", "", "  "])
	var names_ok := Marble.name_of(0) == "Zippy" and Marble.name_of(1) == "Orange" \
		and Marble.name_of(2) == "Yellow" and Marble.name_of(7) == "Pink"
	Marble.custom_names = PackedStringArray()
	check(names_ok, "custom marble names override the colour names; blank entries keep them")

	# Race-place rules cover all eight places.
	var stats_ok := Marble.STATS.size() == 8
	for row: Array in Marble.STATS:
		var sum := 0
		for v: int in row:
			sum += v
			stats_ok = stats_ok and v >= 1 and v <= 5
		stats_ok = stats_ok and sum == 12 and row.size() == Marble.STAT_NAMES.size()
	check(stats_ok, "marble stats are 1-5 and add up to 12 for every marble")
	check(TrackFlow.DRIFT_WALL_FADE > TrackFlow.DRIFT_WALL_MIN and TrackFlow.WALL_GUARD_HEIGHT > TrackConst.MARBLE_RADIUS + 0.1,
			"drift fades out near walls and the wall guard leaves resting marbles alone")
	check(TrackFlow.PLACE_SPEED.size() == 8 and TrackFlow.PLACE_DRIFT.size() == 8 and TrackFlow.PLACE_DRIFT_STRAIGHT_ONLY.size() == 8,
		"race-place speed and drift rules cover 8 places")

	# TrackMath must agree with the built-in functions (closely; it is the exact bits that
	# differ from system to system).
	var math_err := 0.0
	for i in range(-4000, 4001):
		var x := float(i) * 0.0173
		math_err = maxf(math_err, absf(TrackMath.sin(x) - sin(x)))
		math_err = maxf(math_err, absf(TrackMath.cos(x) - cos(x)))
		math_err = maxf(math_err, absf(TrackMath.atan(x) - atan(x)))
		math_err = maxf(math_err, absf(TrackMath.atan2(x, 3.0 - x) - atan2(x, 3.0 - x)))
		math_err = maxf(math_err, absf(TrackMath.exp(x * 0.1) / exp(x * 0.1) - 1.0))
	check(math_err < 1e-11 and TrackMath.basis_y(0.7).is_equal_approx(Basis(Vector3.UP, 0.7)),
		"TrackMath agrees with the built-in maths")

	# Dead heats: whoever crossed first, then the lower number, whichever way round they're asked.
	check(TrackFlow.finished_before(0.010, 5, 0.004, 2) and not TrackFlow.finished_before(0.004, 2, 0.010, 5)
		and TrackFlow.finished_before(0.01, 2, 0.01, 5) and not TrackFlow.finished_before(0.01, 5, 0.01, 2),
		"dead heats go to the marble that crossed first, then the lower number")

	# Daily Race: a day always gives the same setup, days differ, and every track builds.
	DailyRace.save_enabled = false
	var daily_ok := true
	var setups := {}
	for i in 60:
		var day := Time.get_date_string_from_unix_time(1798156800 + i * 86400)
		var c := DailyRace.config_for(day)
		var again := DailyRace.config_for(day, 3)
		daily_ok = daily_ok and DailyRace.is_day(day) and c.track_seed == again.track_seed and c.length_minutes == again.length_minutes \
			and c.marble_count == again.marble_count and c.time_of_day == again.time_of_day and c.colours_count == again.colours_count
		setups["%d/%s/%d/%d" % [c.track_seed, c.length_minutes, c.marble_count, c.time_of_day]] = true
		if i < 10:
			var lay := TrackGenerator.generate(c)
			daily_ok = daily_ok and lay.ok and TrackValidator.validate(lay).is_empty()
	check(daily_ok and setups.size() == 60, "Daily Race: the same day gives the same setup, and 60 days all differ")
	# Pinned, so an accidental change to how a day is turned into a race shows up.
	var xmas := DailyRace.config_for("2026-12-25")
	check(xmas.track_seed == 548560 and xmas.length_minutes == 3.0 and xmas.marble_count == 8 and xmas.time_of_day == Daylight.GOLDEN,
		"Daily Race: 25 December 2026 is still the race it was")
	var day_a := "2026-12-25"
	var tries_ok := DailyRace.begin(day_a, 2) == 2 and DailyRace.begin(day_a, 5) == 2 and not DailyRace.is_done(day_a)
	DailyRace.finish(day_a, "first")
	DailyRace.finish(day_a, "second")
	tries_ok = tries_ok and DailyRace.is_done(day_a) and DailyRace.record(day_a).text == "first" \
		and DailyRace.begin(day_a, 5) == 5 and not DailyRace.is_done("2026-12-26") and DailyRace.begin("2026-12-26", 6) == 6
	check(tries_ok and not DailyRace.is_day("2026-1-2") and not DailyRace.is_day("today"),
		"Daily Race: the pick locks in, and only the first result counts")

	# Knockout: one out a round, eight down to one.
	var ko := Knockout.new()
	for i: int in [3, 0, 7, 1, 2, 6, 4]:
		ko.knock_out(i)
	ko.knock_out(5)
	check(ko.is_over() and ko.champion() == 5 and ko.place_of(5) == 1 and ko.place_of(4) == 2 and ko.place_of(3) == 8
		and ko.rounds() == 7 and Knockout.new().champion() == -1, "knockout: seven rounds leave one winner")

	print("RESULT: %s" % ("PASS" if failures == 0 else "FAIL (%d)" % failures))
	quit(0 if failures == 0 else 1)


func _nearest_s(path: TrackPath, pos: Vector3) -> float:
	var best := 0
	var best_d := INF
	for i in path.size():
		var d := path.points[i].distance_squared_to(pos)
		if d < best_d:
			best_d = d
			best = i
	return path.distances()[best]


func _routes(sw: RouteSwitch, n: int) -> Array:
	var seq := []
	for i in n:
		seq.append(sw.take_route())
	return seq


func _has(errors: Array[String], word: String) -> bool:
	for e in errors:
		if word in e:
			return true
	return false
