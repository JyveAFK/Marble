class_name TrackFlow
extends RefCounted
## "TrackFlow": small hidden forces that keep a race flowing while the marbles still roll
## on real physics (Jolt). Every physics tick, for every marble, it:
##   - finds where the marble is on the track (piece, route, distance along it),
##   - pushes it along the track when it's slower than the piece's nominal speed, brakes
##     it gently when it's well over (so a race lasts about the length that was picked),
##   - in the T-piece of switches and crossovers, steers it toward the route it's taking,
##   - spirals it down the funnel by easing the orbit speed as it gets near the hole,
##   - puts it back on a checkpoint (start of its piece) when it leaves the track or
##     hasn't moved forward for a while. A marble that keeps getting stuck on one piece
##     is moved on to the next piece, so a race always finishes.

signal marble_reset(marble: Marble, reason: String)

## Samples searched either side of the last known position (4 m).
const WINDOW := 16
## Funnels: the whole-path search looks at every COARSE_STEP-th sample first.
const COARSE_STEP := 4
## Off: the old full scan of a funnel's path every tick (--heavy_funnel, for comparing).
static var coarse_funnel_scan := true
const ASSIST_ACCEL := 4.0
const BRAKE_ACCEL := 4.0
## Speed band around each piece's nominal speed: pushed up to it, braked above HIGH.
const HIGH_FRACTION := 1.0
## Scales every nominal speed so the winner's time lands on the race length picked
## (marbles reach speed quickly and gain a little extra on drops).
const PACE := 0.95
const STEER_K := 14.0
const STEER_DAMP := 5.0
const STEER_MAX := 8.0
## Beyond the channel's half width plus this, the marble counts as off the track.
const OFF_TRACK_LATERAL := 0.9
const OFF_TRACK_GRACE := 0.75
const STUCK_TIME := 5.0
## Staggered gates: sideways pull toward the next opening (m/s^2 per metre, damping, cap).
const GAP_STEER_K := 4.0
const GAP_STEER_DAMP := 2.0
const GAP_STEER_MAX := 3.0
## Jam breaker: a marble nearly stopped for this long gets a small random sideways nudge,
## which breaks up two marbles wedged together in a gate or chokepoint.
const JAM_SPEED := 0.3
const JAM_TIME := 0.8
const JAM_NUDGE := 0.9
const STUCK_PROGRESS := 0.3
## Top speed in the run-out after the finish line.
const RUNOUT_SPEED := 1.2
const MAX_RESETS_PER_PIECE := 2
const FUNNEL_ORBIT := 0.85
const FUNNEL_LOW_FRACTION := 0.55
const FUNNEL_RING_PULL := 1.5
## Drain zone round a funnel's hole (metres beyond the hole's edge): no catch-up rules,
## just a gentle pull in (m/s^2) and orbit speed eased to DRAIN_ORBIT x the natural orbit.
const DRAIN_ZONE := 1.0
const DRAIN_PULL := 1.2
const DRAIN_ORBIT := 0.8

## Race-place rules, to shake the order up (index 0 = the leader, 7 = last):
## SPEED scales the speed the marble is pushed up to and braked above; DRIFT is a gentle
## sideways push (+1 right, -1 left, 0 none), only on straight stretches where
## DRIFT_STRAIGHT_ONLY says so. The place these rules use is refreshed every
## rule_interval seconds (Race.place_rules_interval, 1 s by default).
const PLACE_SPEED := [0.94, 1.0, 1.0, 1.06, 1.0, 1.02, 1.04, 1.06]
const PLACE_DRIFT := [0, 1, -1, 0, 1, -1, 0, 1]
const PLACE_DRIFT_STRAIGHT_ONLY := [false, true, false, false, true, false, false, false]
## Sideways push for a drifting marble, m/s^2.
const DRIFT_ACCEL := 1.4
## Drift near a wall: drift pushing INTO the nearer wall fades out from DRIFT_WALL_FADE
## metres (gap between marble and wall) down to nothing at DRIFT_WALL_MIN, so a drifting
## marble can't climb a wall or a diverter end. Drift away from a wall is never changed.
const DRIFT_WALL_FADE := 0.45
const DRIFT_WALL_MIN := 0.1
## Wall guard (safety net): a marble within WALL_GUARD_GAP of a side wall and riding more
## than WALL_GUARD_HEIGHT above the floor (centre height; resting is one radius) is pulled
## back in and down before it can go over the top.
const WALL_GUARD_GAP := 0.3
const WALL_GUARD_HEIGHT := 0.5
const WALL_GUARD_IN := 6.0
const WALL_GUARD_DOWN := 5.0
## Slipstream: a marble tucked in close behind another (within SLIPSTREAM_GAP metres along
## the track and SLIPSTREAM_LATERAL sideways) runs this much faster, so it can pull out and
## pass, like a racing driver.
const SLIPSTREAM_BOOST := 1.04
const SLIPSTREAM_GAP := 1.3
const SLIPSTREAM_LATERAL := 0.5
## Marbles ahead checked for a slipstream.
const SLIPSTREAM_LOOK := 6
## After the laps, a marble still circling in the bowl isn't counted as stuck for this long
## (it spirals in slowly on a shallow cone, so its progress along the centreline creeps).
const FUNNEL_SPIRAL_GRACE := 20.0
## Funnel: for the first circle_time seconds in the bowl (set per funnel by the seed) a
## marble is held at orbit speed near the rim, so the pack laps round together and
## bumps each other about before the spiral in to the hole.
const FUNNEL_CIRCLE_ORBIT := 1.0
const FUNNEL_CIRCLE_ACCEL := 3.0
## A stretch counts as straight when the track turns less than this (radians, about 4 deg) over STRAIGHT_SPAN
## samples either side of the marble.
const STRAIGHT_MAX_TURN := 0.07
const STRAIGHT_SPAN := 6


class Tracker:
	var marble: Marble
	var piece := 0
	var route := 0
	var idx := 0
	## Distance along the current route.
	var s := 0.0
	## Distance along the whole track (routes scaled to the main path).
	var progress := 0.0
	var best_progress := 0.0
	var best_time := 0.0
	var off_time := 0.0
	var resets := 0
	var piece_resets := {}
	var steer_route := -1
	## Seconds spent nearly stopped (see JAM_TIME).
	var slow_time := 0.0
	## Race place, 0 = leading (finished marbles rank ahead of everyone still racing).
	var place := 0
	## The place the race-place rules use: place, refreshed only every rule_interval.
	var rule_place := 0
	## True while close behind another marble (see SLIPSTREAM_BOOST).
	var slipstream := false
	var steer_piece := -1
	var finished := false
	var tangent := Vector3.RIGHT
	var up := Vector3.UP
	var right := Vector3.BACK
	## Time this marble entered each piece (for measured speeds).
	var piece_enter := {}
	## Where it was when it was last reset (for reports).
	var debug := ""
	## Race stats (from the gate opening until it finishes): top speed in m/s, marbles it
	## passed, times it was passed, and distance rolled (for the spin count).
	var max_speed := 0.0
	var overtakes := 0
	var overtaken := 0
	var distance := 0.0

	## Whole turns the marble has made, worked out from the distance it rolled.
	func spins() -> int:
		return floori(distance / (TAU * TrackConst.MARBLE_RADIUS))


var pieces: Array[TrackPiece] = []
## Per piece: Array of TrackPath (every route; one for single-route pieces).
var paths: Array = []
var trackers: Array[Tracker] = []
var time := 0.0
var lowest_y := 0.0
var rng := RandomNumberGenerator.new()
## Per piece: {"center": Vector3, "slope": float} for funnels.
var _funnels := {}
## Settled order of each pair of marbles, "a:b" (a < b) -> true while a is ahead. A pass
## only counts once the marble behind gets OVERTAKE_MARGIN metres clear in front, so two
## marbles jostling side by side don't rack up passes.
var _pair_ahead := {}
## Seconds between refreshes of the place the race-place rules use (Race.place_rules_interval).
var rule_interval := 1.0
## Pack pacing (Race.pack_pacing): marbles are pushed up to each piece's nominal speed and
## braked above it, which keeps the pack together and the race on its target time. Off:
## gravity sets the speed; only stalling marbles get a push, speeds are capped at
## free_speed_cap x nominal (so they don't fly off), and the race-place speed rules and
## slipstream become a small push or drag along the track (FREE_PLACE_ACCEL).
var pacing := true
var free_speed_cap := 1.8
var _next_rule_time := -1.0
const OVERTAKE_MARGIN := 0.5
## Without pack pacing: below this fraction of the nominal speed a marble is pushed (so it
## never stalls on a near-flat stretch)...
const FREE_RESCUE_FRACTION := 0.4
## ...and the place/slipstream factor (e.g. 1.06 = +6%) pushes (factor - 1) x this, m/s^2.
const FREE_PLACE_ACCEL := 6.0


func _init(p_pieces: Array[TrackPiece], marbles: Array[Marble], p_seed: int) -> void:
	pieces = p_pieces
	rng.seed = p_seed
	lowest_y = INF
	for i in pieces.size():
		var spec := pieces[i].spec
		paths.append(spec.all_paths())
		for part in spec.parts:
			if part.type == "funnel":
				_funnels[i] = {"center": part.center, "slope": part.slope, "path_radius": part.path_radius,
					"rim_radius": part.rim_radius, "circle_time": float(part.get("circle_time", 0.0)),
					"hole_radius": float(part.get("hole_radius", 0.6)), "rim_y": float(part.get("rim_y", part.center.y)),
					"ring_slope": float(part.get("ring_slope", 0.0))}
		for p in spec.all_paths():
			for pt in p.points:
				lowest_y = minf(lowest_y, pt.y)
	for m in marbles:
		var t := Tracker.new()
		t.marble = m
		t.piece_enter[0] = 0.0
		trackers.append(t)
		_locate(t)
		t.best_progress = t.progress


func tracker_of(m: Marble) -> Tracker:
	for t in trackers:
		if t.marble == m:
			return t
	return null


## active: false before the start (positions only), true once racing.
func update(delta: float, active: bool) -> void:
	time += delta
	for t in trackers:
		_locate(t)
	if active:
		_rank()
		if time >= _next_rule_time:
			_next_rule_time = time + rule_interval
			for t in trackers:
				t.rule_place = rule_for_place(t.place)
		_track_stats(delta)
	for t in trackers:
		if not active:
			t.best_time = time
			continue
		_apply(t)
		_check(t, delta)


func _rank() -> void:
	var order := trackers.duplicate()
	order.sort_custom(_ahead)
	for i in order.size():
		var t := order[i] as Tracker
		t.place = i
		t.slipstream = false
		if i == 0 or t.finished:
			continue
		# Only the few marbles just ahead (a tight pack of 32 made this a full n² loop).
		for j in range(i - 1, maxi(-1, i - 1 - SLIPSTREAM_LOOK), -1):
			var ahead := order[j] as Tracker
			if ahead.progress - t.progress > SLIPSTREAM_GAP:
				break
			var rel := ahead.marble.global_position - t.marble.global_position
			if absf(rel.dot(t.right)) < SLIPSTREAM_LATERAL and rel.dot(t.tangent) > 0.2:
				t.slipstream = true
				break


## Top speed, distance rolled and passes for every marble still racing.
func _track_stats(delta: float) -> void:
	for t in trackers:
		if t.finished:
			continue
		var v := t.marble.linear_velocity.length()
		t.max_speed = maxf(t.max_speed, v)
		if t.marble.on_track:
			t.distance += v * delta
	var n := trackers.size()
	for i in n:
		var a := trackers[i]
		if a.finished:
			continue
		for j in range(i + 1, n):
			var b := trackers[j]
			if b.finished:
				continue
			# Integer key (a string per pair per tick was slow with 32 marbles).
			var key := i * 64 + j
			var gap := a.progress - b.progress
			if not _pair_ahead.has(key):
				_pair_ahead[key] = gap >= 0.0
				continue
			var a_ahead: bool = _pair_ahead[key]
			if a_ahead and gap < -OVERTAKE_MARGIN:
				_pair_ahead[key] = false
				b.overtakes += 1
				a.overtaken += 1
			elif not a_ahead and gap > OVERTAKE_MARGIN:
				_pair_ahead[key] = true
				a.overtakes += 1
				b.overtaken += 1


static func nominal_speed(kind: String) -> float:
	if ObstacleBuilder.is_multi_route(kind):
		return TrackConst.SPEED_ROUTES
	match kind:
		"drop":
			return TrackConst.SPEED_DROP
		"peg_board", "diverter_board", "pinball", "staggered_gates", "split_chamber", "flipper_bay":
			return TrackConst.SPEED_BOARD
		"funnel", "dish":
			return TrackConst.SPEED_FUNNEL
		"wavy_channel", "s_channel", "wavy_s":
			return TrackConst.SPEED_WAVY
		"start_gate":
			return 3.0
	return TrackConst.SPEED_CURVE


# --- Where is the marble? ----------------------------------------------------------------

## Nearest sample of path to pos within [from, to]. Returns Vector2(index, squared distance).
static func _scan(path: TrackPath, pos: Vector3, from: int, to: int) -> Vector2:
	from = maxi(from, 0)
	to = mini(to, path.size() - 1)
	var best := INF
	var best_i := from
	for i in range(from, to + 1):
		var d := path.points[i].distance_squared_to(pos)
		if d < best:
			best = d
			best_i = i
	return Vector2(best_i, best)


## Nearest sample over the whole path, cheaply: every COARSE_STEP-th sample, then the
## samples round the best of those and round the marble's last index. A full scan of a
## funnel's spiral for every marble every tick was the bulk of the script time when a
## big pack poured into the bowl.
static func _scan_coarse(path: TrackPath, pos: Vector3, last: int) -> Vector2:
	var n := path.size()
	var coarse := PackedFloat32Array()
	var best_c := INF
	var i := 0
	while i < n:
		var d := path.points[i].distance_squared_to(pos)
		coarse.append(d)
		best_c = minf(best_c, d)
		i += COARSE_STEP
	# The true nearest sample is at most COARSE_STEP / 2 samples from a coarse one, so that
	# coarse one is at most COARSE_STEP samples' length further away than the nearest coarse
	# sample. Refining round every coarse sample that close finds the exact nearest.
	var reach := sqrt(best_c) + float(COARSE_STEP) * TrackConst.SAMPLE_STEP
	reach *= reach
	var best := _scan(path, pos, last - WINDOW, last + WINDOW)
	for k in coarse.size():
		if coarse[k] <= reach:
			var c := k * COARSE_STEP
			var res := _scan(path, pos, c - COARSE_STEP, c + COARSE_STEP)
			if res.y < best.y:
				best = res
	return best


func _locate(t: Tracker) -> void:
	var pos := t.marble.global_position
	var routes: Array = paths[t.piece]
	var cur_size: int = routes[t.route].size()
	var best := Vector2(0, INF)
	var best_r := 0
	var best_piece := t.piece
	for r in routes.size():
		var p: TrackPath = routes[r]
		var c := t.idx if r == t.route else roundi(float(t.idx) * p.size() / cur_size)
		# In a bowl the whole path is searched (coarsely, see _scan_coarse): a marble
		# knocked inwards jumps laps, and a short window can latch it onto the hole's drop
		# section instead (see _apply).
		var res: Vector2
		if not _funnels.has(t.piece):
			res = _scan(p, pos, c - WINDOW, c + WINDOW)
		elif coarse_funnel_scan:
			res = _scan_coarse(p, pos, c)
		else:
			res = _scan(p, pos, 0, p.size() - 1)
		if res.y < best.y:
			best = res
			best_r = r
	var here: TrackPath = routes[best_r]
	if int(best.x) >= here.size() - 4 and t.piece + 1 < pieces.size():
		var next: Array = paths[t.piece + 1]
		for r in next.size():
			var res := _scan(next[r], pos, 0, WINDOW)
			if res.y < best.y:
				best = res
				best_r = r
				best_piece = t.piece + 1
	elif int(best.x) <= 3 and t.piece > 0:
		var prev: Array = paths[t.piece - 1]
		for r in prev.size():
			var p: TrackPath = prev[r]
			var res := _scan(p, pos, p.size() - 1 - WINDOW, p.size() - 1)
			if res.y < best.y:
				best = res
				best_r = r
				best_piece = t.piece - 1
	if best_piece != t.piece:
		t.piece = best_piece
		if not t.piece_enter.has(t.piece):
			t.piece_enter[t.piece] = time
	t.route = best_r
	t.idx = int(best.x)
	_update_frame(t)


func _update_frame(t: Tracker) -> void:
	var path: TrackPath = paths[t.piece][t.route]
	var i := t.idx
	t.tangent = path.tangents[i]
	t.up = path.up_at(i)
	t.right = path.right_at(i)
	var along := (t.marble.global_position - path.points[i]).dot(t.tangent)
	t.s = clampf(path.distances()[i] + along, 0.0, path.length())
	var piece := pieces[t.piece]
	t.progress = piece.start_progress + t.s / maxf(path.length(), 0.001) * piece.length


# --- Forces ------------------------------------------------------------------------------

func _apply(t: Tracker) -> void:
	var m := t.marble
	var piece := pieces[t.piece]
	var v := m.linear_velocity
	var tng := t.tangent
	var v_t := v.dot(tng)
	var after_line := piece.kind == "finish_gate" and t.s > float(piece.params.get("finish_line_s", 8.0))
	if t.finished or after_line:
		if v_t > RUNOUT_SPEED:
			m.apply_central_force(-tng * minf(BRAKE_ACCEL, (v_t - RUNOUT_SPEED) * 3.0) * m.mass)
		return
	if _in_drain(t):
		_drain(t)
		return
	if tng.y < -0.75 and v.y > -0.3 and not _on_bowl_floor(t):
		# Landed at the bottom of a hole: push along the chute that leads away.
		var path: TrackPath = paths[t.piece][t.route]
		var j := t.idx
		while j < path.size() - 1 and path.tangents[j].y < -0.3:
			j += 1
		tng = path.tangents[j]
		v_t = v.dot(tng)
	elif tng.y < -0.75:
		# Falling through the funnel hole: gravity does the work, we only keep the marble
		# over the catch chute below.
		var pt: Vector3 = (paths[t.piece][t.route] as TrackPath).points[t.idx]
		var e := Vector3(pt.x - m.global_position.x, 0.0, pt.z - m.global_position.z)
		var vh := Vector3(v.x, 0.0, v.z)
		m.apply_central_force((e * STEER_K - vh * STEER_DAMP).limit_length(STEER_MAX) * m.mass)
		return
	var hi := nominal_speed(piece.kind) * PACE * HIGH_FRACTION * _place_speed(t)
	if _funnel_circling(t):
		_circle(t)
		return
	if _funnels.has(t.piece):
		var f: Dictionary = _funnels[t.piece]
		var c: Vector3 = f.center
		var r := Vector2(m.global_position.x - c.x, m.global_position.z - c.z).length()
		hi = minf(hi, sqrt(float(f.slope) * 9.8 * maxf(r, 0.3)) * FUNNEL_ORBIT)
		# The bowl's outer ring is flat: lean marbles inward there so they don't circle
		# the rim wall for ever.
		if r > float(f.path_radius) * 0.9:
			var inward := Vector3(c.x - m.global_position.x, 0.0, c.z - m.global_position.z).normalized()
			m.apply_central_force(inward * FUNNEL_RING_PULL * m.mass)
	# Below the nominal speed the push grows the slower the marble is, so marbles pick
	# up speed briskly on gentle (near-flat) sections instead of creeping up to it.
	var nominal := hi / HIGH_FRACTION
	var a := 0.0
	if _funnels.has(t.piece):
		# In the bowl only rescue slow marbles: a steady push would hold them in orbit
		# instead of letting them spiral down to the hole.
		var lo := nominal * FUNNEL_LOW_FRACTION
		if v_t < lo:
			a = ASSIST_ACCEL * m.accel_factor() * clampf((lo - v_t) / lo + 0.25, 0.0, 1.0)
		else:
			# Brake on the marble's whole horizontal speed (it may not be moving along
			# the spiral), so it drops into a tighter orbit and on to the hole.
			var vh := Vector3(v.x, 0.0, v.z)
			if vh.length() > hi:
				m.apply_central_force(-vh.normalized() * minf(BRAKE_ACCEL, (vh.length() - hi) * 3.0) * m.mass)
	elif not pacing:
		var base := nominal / _place_speed(t)
		var lo := base * FREE_RESCUE_FRACTION
		if v_t < lo:
			a = ASSIST_ACCEL * m.accel_factor() * clampf((lo - v_t) / lo + 0.25, 0.0, 1.0)
		a += (_place_speed(t) - 1.0) * FREE_PLACE_ACCEL * m.accel_factor()
		var cap := base * free_speed_cap
		if v_t > cap:
			a = -minf(BRAKE_ACCEL, (v_t - cap) * 3.0)
	elif v_t < nominal:
		a = ASSIST_ACCEL * m.accel_factor() * clampf((nominal - v_t) / nominal * 1.5 + 0.15, 0.0, 1.0)
	elif v_t > hi:
		a = -minf(BRAKE_ACCEL, (v_t - hi) * 3.0)
	if a != 0.0:
		m.apply_central_force(tng * a * m.mass)
	if paths[t.piece].size() > 1:
		_steer(t, piece)
	if piece.kind == "staggered_gates":
		_steer_to_gap(t, piece)
	else:
		_drift(t, piece)
	_wall_guard(t)


static func _ahead(a: Tracker, b: Tracker) -> bool:
	if a.finished != b.finished:
		return a.finished
	if a.progress != b.progress:
		return a.progress > b.progress
	return a.marble.index < b.marble.index


## True if marble a, over the line ago_a seconds ago, is placed ahead of marble b.
static func finished_before(ago_a: float, a: int, ago_b: float, b: int) -> bool:
	return ago_a > ago_b or (ago_a == ago_b and a < b)


## True while a marble is in its funnel's circling phase (still out near the rim).
func _funnel_circling(t: Tracker) -> bool:
	if not _funnels.has(t.piece):
		return false
	var f: Dictionary = _funnels[t.piece]
	if time - float(t.piece_enter.get(t.piece, time)) > float(f.circle_time):
		return false
	var c: Vector3 = f.center
	var p := t.marble.global_position
	var r := Vector2(p.x - c.x, p.z - c.z).length()
	# Knocked well in already, or still on the entry chute: normal rules.
	return r > float(f.path_radius) * 0.55 and r < float(f.rim_radius) - 0.2 and p.y < c.y + 0.5


## True while a marble is still moving round the bowl after its laps, within the grace time.
func _funnel_spiralling(t: Tracker) -> bool:
	if not _funnels.has(t.piece):
		return false
	var f: Dictionary = _funnels[t.piece]
	var in_piece := time - float(t.piece_enter.get(t.piece, time))
	if in_piece > float(f.circle_time) + FUNNEL_SPIRAL_GRACE:
		return false
	var v := t.marble.linear_velocity
	# The wide dish is shallow, so marbles orbit in slowly: anything still rolling counts.
	return Vector2(v.x, v.z).length() > JAM_SPEED


## Funnel floor height at distance r from the centre.
static func _bowl_floor_y(f: Dictionary, r: float) -> float:
	var rp := float(f.path_radius)
	return float(f.rim_y) - float(f.slope) * maxf(rp - r, 0.0) + float(f.ring_slope) * maxf(r - rp, 0.0)


## True while a marble is still up on the bowl's surface (not dropping through the hole).
func _on_bowl_floor(t: Tracker) -> bool:
	if not _funnels.has(t.piece):
		return false
	var f: Dictionary = _funnels[t.piece]
	var c: Vector3 = f.center
	var p := t.marble.global_position
	var r := Vector2(p.x - c.x, p.z - c.z).length()
	return r < float(f.rim_radius) and p.y > _bowl_floor_y(f, maxf(r, float(f.hole_radius))) - 0.3


## Drain zone: within DRAIN_ZONE metres of a funnel's hole, on the bowl surface.
func _in_drain(t: Tracker) -> bool:
	if not _on_bowl_floor(t):
		return false
	var f: Dictionary = _funnels[t.piece]
	var c: Vector3 = f.center
	var p := t.marble.global_position
	return Vector2(p.x - c.x, p.z - c.z).length() < float(f.hole_radius) + DRAIN_ZONE


## In the drain zone every catch-up rule is off (place speed, slipstream, drift, speed
## push, jam nudges): the marble just spins round and drops, with a gentle pull towards
## the hole and its orbit speed eased so it can't circle the hole for ever.
func _drain(t: Tracker) -> void:
	var m := t.marble
	var f: Dictionary = _funnels[t.piece]
	var c: Vector3 = f.center
	var inward := Vector3(c.x - m.global_position.x, 0.0, c.z - m.global_position.z)
	if inward.length() > 0.01:
		m.apply_central_force(inward.normalized() * DRAIN_PULL * m.mass)
	var vh := Vector3(m.linear_velocity.x, 0.0, m.linear_velocity.z)
	var r := maxf(inward.length(), 0.3)
	var v_orbit := sqrt(float(f.slope) * 9.8 * r) * DRAIN_ORBIT
	if vh.length() > v_orbit:
		m.apply_central_force(-vh.normalized() * minf(BRAKE_ACCEL, (vh.length() - v_orbit) * 2.0) * m.mass)


## Circling phase: hold the marble at orbit speed for its radius, so it laps the bowl
## instead of spiralling in. Collisions with other marbles still knock it in and out.
func _circle(t: Tracker) -> void:
	var m := t.marble
	var f: Dictionary = _funnels[t.piece]
	var c: Vector3 = f.center
	var rel := Vector3(m.global_position.x - c.x, 0.0, m.global_position.z - c.z)
	var r := maxf(rel.length(), 0.3)
	var orbit_dir := rel.normalized().cross(Vector3.UP)
	var v_orb := sqrt(float(f.slope) * 9.8 * r) * FUNNEL_CIRCLE_ORBIT * _place_speed(t)
	var v_o := m.linear_velocity.dot(orbit_dir)
	var a := 0.0
	if v_o < v_orb * 0.95:
		a = FUNNEL_CIRCLE_ACCEL * clampf((v_orb - v_o) / v_orb + 0.2, 0.0, 1.0)
	elif v_o > v_orb * 1.05:
		a = -minf(BRAKE_ACCEL, (v_o - v_orb) * 3.0)
	if a != 0.0:
		m.apply_central_force(orbit_dir * a * m.mass)


## Staggered gates: ease the marble sideways toward the opening of the next gate, so the
## pack funnels through the gaps instead of piling up against the walls.
func _steer_to_gap(t: Tracker, piece: TrackPiece) -> void:
	var gate_s: Array = piece.params.get("gate_s", [])
	var gate_lat: Array = piece.params.get("gate_lat", [])
	var gate_choke: Array = piece.params.get("gate_choke", [])
	var target := 0.0
	var found := false
	for i in gate_s.size():
		var sg := float(gate_s[i])
		if i < gate_choke.size() and bool(gate_choke[i]) and t.s > sg - 0.2 and t.s < sg + 3.0:
			# Through the chokepoint after this gate: aim for its middle.
			found = true
			break
		if sg > t.s - 0.2:
			target = float(gate_lat[i])
			found = true
			break
	if not found:
		return
	var path: TrackPath = paths[t.piece][t.route]
	var f := path.sample(t.s)
	var r: Vector3 = f.right
	var lat := (t.marble.global_position - (f.pos as Vector3)).dot(r)
	var v_lat := t.marble.linear_velocity.dot(r)
	var a := clampf((target - lat) * GAP_STEER_K - v_lat * GAP_STEER_DAMP, -GAP_STEER_MAX, GAP_STEER_MAX)
	t.marble.apply_central_force(r * a * t.marble.mass)


## Which place's rule a marble in place p (0 = 1st) gets. Big fields (more than 8)
## repeat the rules of 2nd-8th down the pack; only the leader gets 1st's slowdown.
static func rule_for_place(p: int) -> int:
	var n := PLACE_SPEED.size()
	if p < n:
		return p
	return 1 + (p - 1) % (n - 1)


func _place_speed(t: Tracker) -> float:
	var k := float(PLACE_SPEED[t.rule_place]) if t.rule_place < PLACE_SPEED.size() else 1.0
	return k * t.marble.speed_factor() * (SLIPSTREAM_BOOST if t.slipstream else 1.0)


## Sideways drift by race place. Never in the funnel or a T-piece (where marbles are
## being steered to their route).
func _drift(t: Tracker, piece: TrackPiece) -> void:
	if t.rule_place >= PLACE_DRIFT.size():
		return
	var dir := float(PLACE_DRIFT[t.rule_place])
	if dir == 0.0 or _funnels.has(t.piece):
		return
	if paths[t.piece].size() > 1 and t.s <= float(piece.params.get("trough_len", 6.5)) + 0.4:
		return
	if PLACE_DRIFT_STRAIGHT_ONLY[t.rule_place] and not _on_straight(t):
		return
	var r := t.right
	r.y = 0.0
	if r.length() < 0.01:
		return
	# Only drift pushing into the nearer wall is faded out; drift away from it stays.
	var path: TrackPath = paths[t.piece][t.route]
	var lat := (t.marble.global_position - path.points[t.idx]).dot(t.right)
	var gap := path.half_widths[t.idx] - lat * dir - TrackConst.MARBLE_RADIUS
	var k := clampf((gap - DRIFT_WALL_MIN) / (DRIFT_WALL_FADE - DRIFT_WALL_MIN), 0.0, 1.0)
	if k <= 0.0:
		return
	t.marble.apply_central_force(r.normalized() * dir * DRIFT_ACCEL * k * t.marble.mass)


## Safety net: a marble riding high up a side wall (or a diverter where it meets the wall)
## is pulled back in toward the middle and down onto the floor.
func _wall_guard(t: Tracker) -> void:
	# Not in the bowl, not dropping through a hole, and only while it's touching the
	# track (a marble in the air off a step or a kicker is left to land).
	if _funnels.has(t.piece) or t.tangent.y < -0.5 or not t.marble.on_track:
		return
	var path: TrackPath = paths[t.piece][t.route]
	var rel := t.marble.global_position - path.points[t.idx]
	var lat := rel.dot(t.right)
	var gap := path.half_widths[t.idx] - absf(lat) - TrackConst.MARBLE_RADIUS
	if gap > WALL_GUARD_GAP or rel.dot(t.up) < WALL_GUARD_HEIGHT:
		return
	var m := t.marble
	var inward := -t.right * signf(lat)
	# Cancel any outward speed too, so it doesn't carry on over.
	var v_out := -m.linear_velocity.dot(inward)
	var a_in := WALL_GUARD_IN + maxf(v_out, 0.0) * 4.0
	m.apply_central_force((inward * a_in - t.up * WALL_GUARD_DOWN) * m.mass)


func _on_straight(t: Tracker) -> bool:
	var path: TrackPath = paths[t.piece][t.route]
	var a := path.tangents[maxi(0, t.idx - STRAIGHT_SPAN)]
	var b := path.tangents[mini(path.size() - 1, t.idx + STRAIGHT_SPAN)]
	var ha := Vector2(a.x, a.z)
	var hb := Vector2(b.x, b.z)
	if ha.length() < 0.1 or hb.length() < 0.1:
		return false
	return absf(ha.angle_to(hb)) < STRAIGHT_MAX_TURN

## In the T-piece, pull the marble toward the route it's taking. Each marble is given its
## route by the piece's switch when it arrives, in turn, so the pack splits up the same way
## a gate would split it (there is no visible gate).
func _steer(t: Tracker, piece: TrackPiece) -> void:
	var trough: float = piece.params.get("trough_len", 6.5)
	if t.s < 1.0 or t.s > trough + 0.4:
		return
	var routes: Array = paths[t.piece]
	if t.steer_piece != t.piece:
		t.steer_piece = t.piece
		if piece.route_switch != null:
			t.steer_route = piece.route_switch.take_route()
		else:
			t.steer_route = rng.randi_range(0, routes.size() - 1)
	var target := clampi(t.steer_route, 0, routes.size() - 1)
	var f := (routes[target] as TrackPath).sample(t.s)
	var m := t.marble
	var tng: Vector3 = f.tangent
	var e: Vector3 = f.pos - m.global_position
	e -= tng * e.dot(tng)
	e.y = 0.0
	var vp := m.linear_velocity - tng * m.linear_velocity.dot(tng)
	vp.y = 0.0
	var force := (e * STEER_K - vp * STEER_DAMP).limit_length(STEER_MAX)
	m.apply_central_force(force * m.mass)


# --- Off track and stuck -----------------------------------------------------------------

func _check(t: Tracker, delta: float) -> void:
	if t.finished:
		return
	var m := t.marble
	var path: TrackPath = paths[t.piece][t.route]
	var rel := m.global_position - path.points[t.idx]
	var hw := path.half_widths[t.idx]
	var vertical := rel.dot(t.up)
	var below := -1.5 if _funnels.has(t.piece) else -0.8
	var off := absf(rel.dot(t.right)) > hw + OFF_TRACK_LATERAL or vertical < below or rel.length() > 5.0
	if off and _funnels.has(t.piece):
		# Anywhere inside the bowl counts as on the track.
		var f: Dictionary = _funnels[t.piece]
		var c: Vector3 = f.center
		var p := m.global_position
		var in_bowl := Vector2(p.x - c.x, p.z - c.z).length() < float(f.rim_radius) and p.y > c.y - 4.0 and p.y < c.y + 1.5
		off = not in_bowl
	if m.global_position.y < lowest_y - 4.0:
		reset_marble(t, "fell")
		return
	t.off_time = t.off_time + delta if off else 0.0
	if t.off_time > OFF_TRACK_GRACE:
		reset_marble(t, "off track")
		return
	if m.linear_velocity.length() < JAM_SPEED and not _in_drain(t):
		t.slow_time += delta
		if t.slow_time > JAM_TIME:
			t.slow_time = 0.0
			var side := 1.0 if rng.randf() < 0.5 else -1.0
			m.apply_central_impulse((t.right * side + t.tangent * 0.4).normalized() * JAM_NUDGE * m.mass)
	else:
		t.slow_time = 0.0
	var flipped: bool = pieces[t.piece].kind == "flipper_bay" and m.linear_velocity.length() > JAM_SPEED
	if flipped or _funnel_circling(t) or _funnel_spiralling(t) or (_in_drain(t) and m.linear_velocity.length() > JAM_SPEED):
		# Lapping the bowl on purpose, still orbiting in towards the hole, or being knocked
		# about by flippers: not stuck.
		t.best_progress = maxf(t.best_progress, t.progress)
		t.best_time = time
	elif t.progress > t.best_progress + STUCK_PROGRESS:
		t.best_progress = t.progress
		t.best_time = time
	elif time - t.best_time > STUCK_TIME:
		reset_marble(t, "stuck")


## Puts a marble back at the start of its current piece (or the next piece if it has
## already been reset there twice), clear of other marbles.
func reset_marble(t: Tracker, reason: String) -> void:
	var dp: TrackPath = paths[t.piece][t.route]
	var rel := t.marble.global_position - dp.points[t.idx]
	t.debug = "route %d s %.1f/%.1f lat %.2f up %.2f v %.2f" % [t.route, t.s, dp.length(), rel.dot(t.right), rel.dot(t.up), t.marble.linear_velocity.length()]
	var pi := t.piece
	if int(t.piece_resets.get(pi, 0)) >= MAX_RESETS_PER_PIECE and pi + 1 < pieces.size():
		pi += 1
	t.piece_resets[pi] = int(t.piece_resets.get(pi, 0)) + 1
	var path: TrackPath = paths[pi][0]
	var s := minf(1.0, path.length() * 0.3)
	var spot := _free_spot(path, s, t.marble)
	var f := path.sample(spot.x)
	var pos: Vector3 = f.pos + f.up * (TrackConst.MARBLE_RADIUS + 0.05) + f.right * spot.y
	t.marble.teleport(pos, f.tangent * 1.5)
	t.piece = pi
	t.route = 0
	t.idx = int(_scan(path, pos, 0, path.size() - 1).x)
	if not t.piece_enter.has(pi):
		t.piece_enter[pi] = time
	_update_frame(t)
	t.best_progress = t.progress
	t.best_time = time
	t.off_time = 0.0
	t.resets += 1
	marble_reset.emit(t.marble, reason)


## Finds a spot near distance s on path not taken by another marble: Vector2(s, lateral).
func _free_spot(path: TrackPath, s: float, me: Marble) -> Vector2:
	var hw := path.sample(s).half_width as float
	var lat_max := maxf(hw - TrackConst.MARBLE_RADIUS - 0.1, 0.0)
	for back in [0.0, 0.7, 1.4]:
		var ss := maxf(s - back, 0.1)
		for lat in [0.0, 0.55, -0.55]:
			var l := clampf(lat, -lat_max, lat_max)
			var f := path.sample(ss)
			var p: Vector3 = f.pos + f.right * l + f.up * TrackConst.MARBLE_RADIUS
			var clear := true
			for o in trackers:
				if o.marble != me and o.marble.global_position.distance_to(p) < TrackConst.MARBLE_RADIUS * 2.2:
					clear = false
					break
			if clear:
				return Vector2(ss, l)
	return Vector2(s, 0.0)


# --- Standings and measurements ------------------------------------------------------------

## Trackers ordered by race position (finished marbles first, in finishing order).
func standings(finish_order: Array) -> Array[Tracker]:
	var out: Array[Tracker] = []
	for i in finish_order:
		for t in trackers:
			if t.marble.index == i:
				out.append(t)
				break
	var rest: Array[Tracker] = []
	for t in trackers:
		if not out.has(t):
			rest.append(t)
	rest.sort_custom(func(a: Tracker, b: Tracker) -> bool:
		return a.progress > b.progress or (a.progress == b.progress and a.marble.index < b.marble.index))
	out.append_array(rest)
	return out


## Average measured speed per piece kind over every marble: {kind: [metres, seconds]}.
func measured_speeds() -> Dictionary:
	var out := {}
	for t in trackers:
		for i in range(1, pieces.size() - 1):
			if t.piece_enter.has(i) and t.piece_enter.has(i + 1) and not t.piece_resets.has(i):
				var k := pieces[i].kind
				if not out.has(k):
					out[k] = [0.0, 0.0]
				out[k][0] += pieces[i].length
				out[k][1] += float(t.piece_enter[i + 1]) - float(t.piece_enter[i])
	return out
