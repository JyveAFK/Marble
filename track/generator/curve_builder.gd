class_name CurveBuilder
extends RefCounted
## Builds curve pieces from parameters by integrating curvature, grade and bank along
## the centerline. Every curve starts and ends straight, unbanked and at the base grade,
## so any two pieces join without a kink.

const KINDS := ["straight", "drop", "s_bend", "banked_turn", "corkscrew", "spiral"]
const WEIGHTS := [2.0, 1.0, 2.0, 4.0, 1.5, 1.5]
## Chance that a turning curve gets ridges or bumps on its inner side, which knock
## corner-cutting marbles wide and slow them a little.
const RIDGE_CHANCE := 0.3
const RIDGE_KINDS := ["s_bend", "banked_turn", "corkscrew", "spiral"]
## A turning curve without ridges still gets a few bumps (1 to FEW_BUMPS_MAX) this often,
## so long empty curves mix the pack up.
const FEW_BUMPS_CHANCE := 0.9
const FEW_BUMPS_MAX := 3
## In a long row, every LONG_RIDGE_EVERY-th ridge reaches most of the way across the
## floor (leaving LONG_RIDGE_GAP to the outer wall), pushing some marbles right out wide.
const LONG_RIDGE_EVERY := 20
const LONG_RIDGE_GAP := 0.45


## Integrates a centerline from start. Each Callable takes the distance s along the piece.
static func integrate(start: Vector3, heading: float, length: float, curv: Callable, grade: Callable,
		bank: Callable, hw: Callable) -> TrackPath:
	var path := TrackPath.new()
	var n := maxi(1, ceili(length / TrackConst.SAMPLE_STEP - 1e-6))
	var ds := length / float(n)
	var p := start
	var h := heading
	path.add(p, TrackConst.tangent(h, grade.call(0.0)), bank.call(0.0), hw.call(0.0))
	for i in n:
		var sm := (float(i) + 0.5) * ds
		var s1 := float(i + 1) * ds
		var k: float = curv.call(sm)
		p += TrackConst.tangent(h + k * ds * 0.5, grade.call(sm)) * ds
		h += k * ds
		path.add(p, TrackConst.tangent(h, grade.call(s1)), bank.call(s1), hw.call(s1))
	return path


static func const_hw() -> Callable:
	return func(_s: float) -> float: return TrackConst.CHANNEL_HALF_WIDTH


static func zero() -> Callable:
	return func(_s: float) -> float: return 0.0


## Grade that ramps from the base grade up to peak in the middle of the piece.
static func grade_bump(length: float, peak_deg: float, q: float) -> Callable:
	var g0 := TrackConst.base_grade()
	var g1 := deg_to_rad(peak_deg)
	return func(s: float) -> float: return g0 + (g1 - g0) * TrackConst.plateau(s / length, q)


static func pick_kind(rng: RandomNumberGenerator) -> String:
	return KINDS[rng.rand_weighted(PackedFloat32Array(WEIGHTS))]


## turn_pref: -1 left, +1 right, 0 either. Returns null when the piece can't fit in max_len.
static func build(kind: String, rng: RandomNumberGenerator, start: Vector3, heading: float,
		turn_pref: int, max_len: float) -> PieceSpec:
	var base_deg := TrackConst.BASE_GRADE_DEG
	var dir_sign := float(turn_pref)
	if turn_pref == 0:
		dir_sign = -1.0 if rng.randf() < 0.5 else 1.0
	var length := 0.0
	var curv: Callable = zero()
	var grade: Callable
	var bank: Callable = zero()
	var params := {}
	match kind:
		"straight":
			length = rng.randf_range(8.0, 20.0)
			grade = grade_bump(length, rng.randf_range(base_deg, base_deg + 5.0), 0.3)
		"drop":
			length = rng.randf_range(8.0, 12.0)
			grade = grade_bump(length, rng.randf_range(16.0, 26.0), 0.35)
		"s_bend":
			length = rng.randf_range(14.0, 26.0)
			var dev := deg_to_rad(rng.randf_range(25.0, 45.0))
			var k0 := dev * PI / length
			var bmax := deg_to_rad(rng.randf_range(10.0, 18.0))
			var l := length
			curv = func(s: float) -> float: return dir_sign * k0 * TrackMath.sin(TAU * s / l)
			bank = func(s: float) -> float: return dir_sign * bmax * TrackMath.sin(TAU * s / l)
			grade = grade_bump(length, rng.randf_range(base_deg, base_deg + 3.0), 0.3)
			params = {"deviation_deg": rad_to_deg(dev)}
		"banked_turn", "corkscrew", "spiral":
			var angle := 0.0
			var radius := 0.0
			var bank_deg := 0.0
			var peak_deg := 0.0
			var q := 0.2
			if kind == "banked_turn":
				angle = deg_to_rad(rng.randf_range(50.0, 180.0))
				radius = rng.randf_range(6.0, 14.0)
				bank_deg = rng.randf_range(12.0, 28.0)
				peak_deg = rng.randf_range(base_deg, base_deg + 3.0)
			elif kind == "corkscrew":
				angle = TAU * rng.randf_range(0.75, 1.5)
				radius = rng.randf_range(3.5, 5.0)
				bank_deg = rng.randf_range(30.0, 40.0)
				peak_deg = rng.randf_range(9.0, 12.0)
				q = 0.15
			else:
				# At most two turns, usually one or one and a half: long spirals get dull.
				angle = TAU * (rng.randf_range(0.75, 1.5) if rng.randf() < 0.75 else rng.randf_range(1.5, 2.0))
				radius = rng.randf_range(8.0, 14.0)
				bank_deg = rng.randf_range(12.0, 20.0)
				peak_deg = rng.randf_range(5.5, 7.5)
				q = 0.12
			length = angle * radius / (1.0 - q)
			var k0 := angle / (length * (1.0 - q))
			var bmax := deg_to_rad(bank_deg)
			var l := length
			var qq := q
			curv = func(s: float) -> float: return dir_sign * k0 * TrackConst.plateau(s / l, qq)
			bank = func(s: float) -> float: return dir_sign * bmax * TrackConst.plateau(s / l, qq)
			grade = grade_bump(length, peak_deg, q)
			params = {"angle_deg": rad_to_deg(angle), "radius": radius, "bank_deg": bank_deg}
		_:
			push_error("Unknown curve kind %s" % kind)
			return null
	if length > max_len:
		if kind == "straight" or kind == "drop":
			length = max_len
			if length < 4.0:
				return null
			grade = grade_bump(length, base_deg, 0.3)
		else:
			return null
	params["direction"] = "right" if dir_sign > 0 else "left"
	var spec := PieceSpec.new()
	spec.kind = kind
	spec.family = "curve"
	spec.params = params
	spec.path = integrate(start, heading, length, curv, grade, bank, const_hw())
	spec.entry_pos = start
	spec.entry_heading = heading
	spec.exit_pos = spec.path.last()
	spec.exit_heading = TrackConst.heading_of(spec.path.tangents[spec.path.size() - 1])
	spec.length = spec.path.length()
	spec.drop = start.y - spec.exit_pos.y
	var speed := TrackConst.SPEED_DROP if kind == "drop" else TrackConst.SPEED_CURVE
	spec.est_time = spec.length / speed
	spec.add_channel(spec.path, "track")
	if kind in RIDGE_KINDS:
		if rng.randf() < RIDGE_CHANCE:
			_add_ridges(spec, curv, rng)
		elif rng.randf() < FEW_BUMPS_CHANCE:
			_add_ridges(spec, curv, rng, rng.randi_range(1, FEW_BUMPS_MAX))
	return spec


## Rows of low ridges (rounded strips) or bumps (short rounded pegs) along the inner side
## wherever the curve is turning hard. Each one is angled: it runs from the inner wall
## outward and forward, so a marble that hits it is pushed toward the outer side rather
## than just bounced back. They stand only a few centimetres proud of the floor, so they
## knock marbles about but never stop them.
## max_items > 0: only that many bumps, spread along the turn (for otherwise empty curves).
## max_items == 0: a "run" keeps only the long ridges (every LONG_RIDGE_EVERY-th row, at
## least one); rows of short ridges slowed the whole pack, so they are no longer built.
static func _add_ridges(spec: PieceSpec, curv: Callable, rng: RandomNumberGenerator, max_items := 0) -> void:
	var path := spec.path
	var length := path.length()
	var style := "ridges" if rng.randf() < 0.6 else "bumps"
	if max_items > 0:
		style = "bumps"
	var spacing := rng.randf_range(0.7, 1.3) if style == "ridges" else rng.randf_range(0.55, 0.9)
	var reach := rng.randf_range(0.5, 0.85)
	var radius := 0.11 if style == "ridges" else 0.13
	var proud := rng.randf_range(0.05, 0.08)
	# Angle from straight across the track toward the direction of travel.
	var sweep := deg_to_rad(rng.randf_range(25.0, 40.0))
	var hw := TrackConst.CHANNEL_HALF_WIDTH
	var kmax := 0.0
	var s := 0.0
	while s < length:
		kmax = maxf(kmax, absf(curv.call(s)))
		s += 0.5
	if kmax < 1e-4:
		return
	# Ridges span `reach` across the floor from the inner wall; bumps are short pegs set in
	# from the wall, staggered.
	var piece_len := reach / TrackMath.cos(sweep) if style == "ridges" else 0.5
	var items := []
	var long_items := []
	var long_spare := []
	var long_len := (2.0 * hw - LONG_RIDGE_GAP) / TrackMath.cos(sweep)
	var row := 0
	s = 1.5
	while s < length - 1.5:
		var k: float = curv.call(s)
		if absf(k) > kmax * 0.5:
			var f := path.sample(s)
			var side := signf(k)
			var up: Vector3 = f.up
			var outward: Vector3 = -f.right * side
			var d: Vector3 = (outward * TrackMath.cos(sweep) + f.tangent * TrackMath.sin(sweep)).normalized()
			var wall: Vector3 = f.pos + f.right * side * hw - up * (radius - proud)
			var center: Vector3
			if style == "ridges":
				center = wall + d * piece_len * 0.5
			else:
				var inset := 0.3 + (0.3 if row % 2 == 1 else 0.0)
				if inset + 0.25 > reach + 0.2:
					inset = 0.3
				center = wall + outward * inset + d * piece_len * 0.5
			# The shape's long axis is its local Y.
			var basis := Basis(up, d, up.cross(d))
			if max_items <= 0:
				var long_xf := Transform3D(basis, wall + d * long_len * 0.5)
				if row % LONG_RIDGE_EVERY == LONG_RIDGE_EVERY - 1:
					long_items.append(long_xf)
				else:
					long_spare.append(long_xf)
			else:
				items.append(Transform3D(basis, center))
			row += 1
		s += spacing
	if max_items > 0 and items.size() > max_items:
		# Spread the few bumps evenly along the turn.
		var few := []
		for i in max_items:
			few.append(items[int((float(i) + 0.5) * items.size() / max_items)])
		items = few
	if max_items <= 0 and long_items.is_empty() and not long_spare.is_empty():
		# A short run still gets one long ridge, in the middle of the turn.
		long_items.append(long_spare[int(long_spare.size() / 2.0)])
	if not items.is_empty():
		spec.parts.append({"type": "ridges", "style": style, "items": items, "radius": radius,
			"length": piece_len, "color": "ridge"})
		spec.params["inner_" + style] = items.size()
	if not long_items.is_empty():
		spec.parts.append({"type": "ridges", "style": "ridges", "items": long_items, "radius": 0.11,
			"length": long_len, "color": "ridge"})
		spec.params["long_ridges"] = long_items.size()


## A plain straight at the base grade, used for the final run-in.
static func straight(start: Vector3, heading: float, length: float) -> PieceSpec:
	var g := TrackConst.base_grade()
	var spec := PieceSpec.new()
	spec.kind = "straight"
	spec.family = "curve"
	spec.path = integrate(start, heading, length, zero(), func(_s: float) -> float: return g, zero(), const_hw())
	spec.entry_pos = start
	spec.entry_heading = heading
	spec.exit_pos = spec.path.last()
	spec.exit_heading = heading
	spec.length = spec.path.length()
	spec.drop = start.y - spec.exit_pos.y
	spec.est_time = spec.length / TrackConst.SPEED_CURVE
	spec.add_channel(spec.path, "track")
	return spec
