class_name TrackGenerator
extends RefCounted
## Turns a race config into an ordered list of placed pieces. Pure logic: no nodes, so it
## runs headless in tests. The same seed always gives the same track.

const MAX_TRIES := 10
const MAX_BACKTRACKS := 400
const FINAL_MIN_LEN := 4.0
const FINAL_MAX_LEN := 40.0
## Beyond this distance from the origin, turns lean back toward it, so the track coils
## downward in a loose helix instead of wandering off.
const STEER_RADIUS := 28.0
const STEER_BIAS := 0.8
## Chance that a track has none of a given obstacle type.
const ZERO_WEIGHT_CHANCE := 0.3
## Curve kinds that loop round; each is followed by an obstacle, never another curve.
const LOOPING_KINDS := ["spiral", "corkscrew"]

var rng := RandomNumberGenerator.new()
var samples := SampleHash.new()
var pieces: Array = []
var weights := PackedFloat32Array()
var total_time := 0.0
var progress := 0.0
var curves_left := 0
## Pinball mode: metres between flipper bays (min, max); x = 0 means no bays.
var flipper_spacing := Vector2.ZERO
## Rows of 8 start slots in the start gate (more than 1 only for big test fields).
var start_rows := 1


static func generate(config: RaceConfig) -> TrackLayout:
	var gen := TrackGenerator.new()
	gen.start_rows = config.start_rows()
	if config.pinball:
		gen.flipper_spacing = _spacing(config.flipper_min, config.flipper_max)
	return gen._run(config.track_seed, config.length_minutes)


static func _spacing(spacing_min: float, spacing_max: float) -> Vector2:
	return Vector2(maxf(10.0, spacing_min), maxf(maxf(10.0, spacing_min), spacing_max))


## A Pinball mode track: the classic generator plus a flipper bay every min..max metres.
static func generate_pinball(p_seed: int, minutes: float, spacing_min: float, spacing_max: float) -> TrackLayout:
	var gen := TrackGenerator.new()
	gen.flipper_spacing = _spacing(spacing_min, spacing_max)
	return gen._run(p_seed, minutes)


static func generate_seed(p_seed: int, minutes: float) -> TrackLayout:
	var gen := TrackGenerator.new()
	return gen._run(p_seed, minutes)


func _run(p_seed: int, minutes: float) -> TrackLayout:
	var t0 := Time.get_ticks_usec()
	var layout := TrackLayout.new()
	layout.track_seed = p_seed
	layout.length_minutes = minutes
	layout.target_time = minutes * 60.0
	rng.seed = p_seed
	_pick_weights()
	for i in ObstacleBuilder.KINDS.size():
		layout.obstacle_weights[ObstacleBuilder.KINDS[i]] = weights[i]

	var start := ObstacleBuilder.start_gate(start_rows)
	start.place(Vector3.ZERO, 0.0)
	_try_push(start)
	curves_left = rng.randi_range(1, 2)
	var finish_time := ObstacleBuilder.finish_gate().est_time
	var tries := 0
	var done := false
	while not done:
		var remaining := layout.target_time - total_time - finish_time
		if remaining <= FINAL_MAX_LEN / TrackConst.SPEED_CURVE:
			if _try_finish(remaining):
				done = true
				break
			tries = MAX_TRIES
		else:
			var spec := _next_piece(remaining)
			if spec != null and _try_push(spec):
				if spec.family == "obstacle":
					curves_left = rng.randi_range(1, 3)
				elif spec.kind in LOOPING_KINDS:
					# A spiral or corkscrew opens straight into an obstacle piece, so loops
					# never stack up; more looping can follow after the obstacle.
					curves_left = 0
				elif curves_left > 0:
					curves_left -= 1
				tries = 0
				continue
			tries += 1
			layout.rejections += 1
		if tries >= MAX_TRIES:
			if pieces.size() <= 1 or layout.backtracks >= MAX_BACKTRACKS:
				layout.ok = false
				layout.error = "gave up after %d backtracks" % layout.backtracks
				break
			_pop()
			layout.backtracks += 1
			tries = 0

	layout.pieces = pieces
	if layout.ok:
		_recentre(layout)
	layout.gen_ms = (Time.get_ticks_usec() - t0) / 1000.0
	return layout


func _pick_weights() -> void:
	weights = PackedFloat32Array()
	var any := false
	for k in ObstacleBuilder.KINDS:
		var zero_chance: float = ObstacleBuilder.KIND_ZERO_CHANCE.get(k, ZERO_WEIGHT_CHANCE)
		var w := 0.0 if rng.randf() < zero_chance else rng.randf_range(0.3, 1.0)
		weights.append(w * float(ObstacleBuilder.KIND_BIAS.get(k, 1.0)))
		any = any or w > 0.0
	if not any:
		weights[rng.randi_range(0, weights.size() - 1)] = 1.0


func _last() -> PieceSpec:
	return pieces[pieces.size() - 1]


func _steer(pos: Vector3, heading: float) -> int:
	var to := Vector2(-pos.x, -pos.z)
	if to.length() < STEER_RADIUS:
		return 0
	var r := TrackConst.right(heading)
	var want := 1 if r.x * to.x + r.z * to.y > 0.0 else -1
	return want if rng.randf() < STEER_BIAS else -want


func _next_piece(remaining: float) -> PieceSpec:
	var last := _last()
	var pos := last.exit_pos
	var heading := last.exit_heading
	var spec: PieceSpec = null
	if _bay_due():
		spec = ObstacleBuilder.build("flipper_bay", rng)
		if spec.est_time <= remaining:
			spec.place(pos, heading)
			return spec
		spec = null
	if curves_left > 0 or remaining < 25.0:
		var kind := CurveBuilder.pick_kind(rng)
		if last.kind in LOOPING_KINDS and kind in LOOPING_KINDS:
			# Near the finish a curve can follow a loop, but never another loop.
			kind = "banked_turn"
		spec = CurveBuilder.build(kind, rng, pos, heading, _steer(pos, heading),
			remaining * TrackConst.SPEED_CURVE)
	else:
		var kind: String = ObstacleBuilder.KINDS[rng.rand_weighted(weights)]
		spec = ObstacleBuilder.build(kind, rng)
		if spec.est_time > remaining:
			return null
		spec.place(pos, heading)
	return spec


## True when the track has run far enough since the last flipper bay (Pinball mode).
## The gap for each bay comes from the seed and the bay's number, so backtracking
## (which pops pieces) gives the same answer again.
func _bay_due() -> bool:
	if flipper_spacing.x <= 0.0:
		return false
	var count := 0
	var since := 0.0
	var found := false
	for i in range(pieces.size() - 1, -1, -1):
		var p: PieceSpec = pieces[i]
		if p.kind == "flipper_bay":
			count += 1
			if not found:
				since = progress - (p.start_progress + p.length)
				found = true
	if not found:
		since = progress
	var r := RandomNumberGenerator.new()
	r.seed = hash([rng.seed, count, "flipper_bay"])
	return since >= r.randf_range(flipper_spacing.x, flipper_spacing.y)


func _try_push(spec: PieceSpec) -> bool:
	spec.start_progress = progress
	var from := samples.count()
	samples.add_piece(spec, pieces.size())
	if not samples.find_conflict(from).is_empty():
		samples.truncate(from)
		return false
	spec.gen_state = {"curves_left": curves_left, "sample_from": from}
	pieces.append(spec)
	total_time += spec.est_time
	progress += spec.length
	return true


func _pop() -> void:
	var spec: PieceSpec = pieces.pop_back()
	samples.truncate(spec.gen_state.sample_from)
	total_time -= spec.est_time
	progress -= spec.length
	curves_left = spec.gen_state.curves_left


func _try_finish(remaining: float) -> bool:
	var last := _last()
	var count := pieces.size()
	var flen := clampf(remaining * TrackConst.SPEED_CURVE, FINAL_MIN_LEN, FINAL_MAX_LEN)
	var straight := CurveBuilder.straight(last.exit_pos, last.exit_heading, flen)
	straight.kind = "final_straight"
	if not _try_push(straight):
		return false
	var finish := ObstacleBuilder.finish_gate()
	finish.place(straight.exit_pos, straight.exit_heading)
	if not _try_push(finish):
		while pieces.size() > count:
			_pop()
		return false
	return true


## Moves the finished track so it is centred on the origin (keeps float precision even).
func _recentre(layout: TrackLayout) -> void:
	var c := layout.bounds().get_center()
	var offset := Vector3(-c.x, -c.y, -c.z)
	for p in layout.pieces:
		p.translate(offset)
