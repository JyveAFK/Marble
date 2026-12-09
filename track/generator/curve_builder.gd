class_name CurveBuilder
extends RefCounted
## Builds curve pieces from parameters by integrating curvature, grade and bank along
## the centerline. Every curve starts and ends straight, unbanked and at the base grade,
## so any two pieces join without a kink.

const KINDS := ["straight", "drop", "s_bend", "banked_turn", "corkscrew", "spiral"]
const WEIGHTS := [2.0, 1.0, 2.0, 4.0, 1.5, 1.5]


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
			curv = func(s: float) -> float: return dir_sign * k0 * sin(TAU * s / l)
			bank = func(s: float) -> float: return dir_sign * bmax * sin(TAU * s / l)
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
				angle = TAU * rng.randf_range(1.0, 2.5)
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
	return spec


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
