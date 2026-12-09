class_name TrackValidator
extends RefCounted
## Independent checks on a generated layout. Returns a list of human-readable errors;
## an empty list means the track passes.

const MAX_ERRORS := 20
const POS_TOL := 1e-3
const TIME_TOLERANCE := 0.10


static func validate(layout: TrackLayout) -> Array[String]:
	var errors: Array[String] = []
	if not layout.ok:
		errors.append("generation failed: %s" % layout.error)
		return errors
	var pieces := layout.pieces
	if pieces.size() < 3:
		errors.append("too few pieces (%d)" % pieces.size())
		return errors
	if pieces[0].kind != "start_gate" or pieces[pieces.size() - 1].kind != "finish_gate":
		errors.append("track must begin with the start gate and end with the finish gate")
	_check_connectors(pieces, errors)
	_check_grades(pieces, errors)
	_check_overlap(pieces, errors)
	_check_routes(pieces, errors)
	var est := layout.est_time()
	if absf(est - layout.target_time) > layout.target_time * TIME_TOLERANCE:
		errors.append("estimated time %.1fs is more than 10%% from target %.0fs" % [est, layout.target_time])
	if errors.size() > MAX_ERRORS:
		errors.resize(MAX_ERRORS)
	return errors


static func _name(pieces: Array, i: int) -> String:
	return "#%d %s" % [i, pieces[i].kind]


static func _check_connectors(pieces: Array, errors: Array[String]) -> void:
	var base := TrackConst.base_grade()
	for i in pieces.size():
		var p: PieceSpec = pieces[i]
		if i > 0:
			var prev: PieceSpec = pieces[i - 1]
			if p.entry_pos.distance_to(prev.exit_pos) > POS_TOL:
				errors.append("%s: entry is %.4f m from the previous exit" % [_name(pieces, i), p.entry_pos.distance_to(prev.exit_pos)])
			if absf(TrackConst.wrap_angle(p.entry_heading - prev.exit_heading)) > 1e-3:
				errors.append("%s: entry heading does not match the previous exit" % _name(pieces, i))
		for path in p.all_paths():
			if path.first().distance_to(p.entry_pos) > POS_TOL or path.last().distance_to(p.exit_pos) > POS_TOL:
				errors.append("%s: centerline does not start/end at its connectors" % _name(pieces, i))
			var t_in := TrackConst.tangent(p.entry_heading, base)
			var t_out := TrackConst.tangent(p.exit_heading, base)
			# The start gate's own entry is the top of the track, so only its exit must match.
			var in_ok: bool = i == 0 or path.tangents[0].dot(t_in) >= 0.9999
			if not in_ok or path.tangents[path.size() - 1].dot(t_out) < 0.9999:
				errors.append("%s: connector tangent is not at the base grade and heading" % _name(pieces, i))


static func _check_grades(pieces: Array, errors: Array[String]) -> void:
	var min_grade := TrackConst.MIN_GRADE_DEG - 1e-3
	for i in pieces.size():
		var r := 0
		for path in pieces[i].all_paths():
			for j in range(1, path.size()):
				var a: Vector3 = path.points[j - 1]
				var b: Vector3 = path.points[j]
				var step := a.distance_to(b)
				if step > TrackConst.SAMPLE_STEP + 0.01:
					errors.append("%s route %d: samples %.2f m apart at %d" % [_name(pieces, i), r, step, j])
					break
				var horiz := Vector2(b.x - a.x, b.z - a.z).length()
				var grade := rad_to_deg(atan2(a.y - b.y, horiz))
				if grade < min_grade:
					errors.append("%s route %d: grade %.2f deg at sample %d (min %.1f)" % [_name(pieces, i), r, grade, j, TrackConst.MIN_GRADE_DEG])
					break
			r += 1


static func _check_overlap(pieces: Array, errors: Array[String]) -> void:
	var hash := SampleHash.new()
	for i in pieces.size():
		hash.add_piece(pieces[i], i)
	var hit := hash.find_conflict(0)
	if not hit.is_empty():
		var a: int = hit[0]
		var b: int = hit[1]
		errors.append("overlap between %s and %s near (%.1f, %.1f, %.1f)" % [_name(pieces, hash.piece[a]),
			_name(pieces, hash.piece[b]), hash.px[a], hash.ylo[a], hash.pz[a]])


## Inside crossovers, routes may pass over each other but must keep vertical clearance.
static func _check_routes(pieces: Array, errors: Array[String]) -> void:
	var min_dist := 2.0 * (TrackConst.ROUTE_HALF_WIDTH + TrackConst.WALL_THICKNESS) - 1e-3
	for i in pieces.size():
		var routes := []
		for part in pieces[i].parts:
			if part.type == "channel" and part.role == "route":
				routes.append(part.path)
		for a in routes.size():
			for b in range(a + 1, routes.size()):
				var pa: TrackPath = routes[a]
				var pb: TrackPath = routes[b]
				var bad := false
				for ia in pa.size():
					var qa := pa.points[ia]
					for ib in pb.size():
						var qb := pb.points[ib]
						if Vector2(qa.x - qb.x, qa.z - qb.z).length() < min_dist and absf(qa.y - qb.y) < TrackConst.ROUTE_VERTICAL_CLEARANCE:
							errors.append("%s: routes %d and %d clash near sample %d" % [_name(pieces, i), a, b, ia])
							bad = true
							break
					if bad:
						break
