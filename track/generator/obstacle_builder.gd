class_name ObstacleBuilder
extends RefCounted
## Builds obstacle pieces (and the start and finish gates) in local space: entry at the
## origin, heading +X, right = +Z, floor at y = 0. The generator then places them.

const KINDS := ["peg_board", "diverter_board", "pinball", "chokepoint", "funnel", "dish",
	"fork_post", "staggered_gates", "stairs", "split_chamber", "wavy_channel", "s_channel", "wavy_s",
	"toggle_alternating", "toggle_one_off", "crossover", "crossover_3way",
	"crossover_4way", "crossover_5way", "crossover_6way"]
## How often each kind turns up relative to the others (1 when not listed). The seed still
## scales every kind, so some tracks have none of a kind and some have several.
const KIND_BIAS := {"peg_board": 1.4, "diverter_board": 1.8, "pinball": 0.9, "chokepoint": 0.5,
	"dish": 0.6, "fork_post": 0.8, "staggered_gates": 0.7, "stairs": 0.7, "split_chamber": 1.0, "wavy_channel": 1.6, "s_channel": 0.55, "wavy_s": 0.55,
	"crossover_4way": 0.5, "crossover_5way": 0.4, "crossover_6way": 0.35}
## Chance that a toggle or crossover gets low bumps along one of its routes.
const ROUTE_BUMP_CHANCE := 0.5
## Chance that a track has none of a kind (TrackGenerator.ZERO_WEIGHT_CHANCE when not listed).
const KIND_ZERO_CHANCE := {"diverter_board": 0.1, "wavy_channel": 0.1, "peg_board": 0.2, "chokepoint": 0.6}

const HW := TrackConst.CHANNEL_HALF_WIDTH
## Distance from a board wall to the nearest peg centre: wide enough for a marble to roll
## through past the wall's rounded corner.
const PEG_WALL_GAP := 0.95
## Peg boards: a round bumper on each side wall (radius), and peg centres kept this far
## clear of it: over two marbles wide, or two side by side wedge between peg and bumper.
const PEG_RADIUS := 0.09
const PEG_BUMPER_RADIUS := 0.32
const PEG_BUMPER_CLEAR := PEG_RADIUS + TrackConst.MARBLE_RADIUS * 4.0 + 0.05
## Diverter boards: the side wall is raised by this much, over this length, where each
## diverter meets it.
const DIVERTER_WALL_RAISE := 0.35
const DIVERTER_WALL_LEN := 1.6


static func build(kind: String, rng: RandomNumberGenerator) -> PieceSpec:
	var spec: PieceSpec
	if is_multi_route(kind):
		spec = _multi_route(kind, rng)
	else:
		match kind:
			"peg_board", "diverter_board":
				spec = _board(kind, rng)
			"funnel":
				spec = _funnel(rng)
			"dish":
				spec = _funnel(rng, true)
			"fork_post":
				spec = _fork_post(rng)
			"staggered_gates":
				spec = _staggered_gates(rng)
			"stairs":
				spec = _stairs(rng)
			"split_chamber":
				spec = _split_chamber(rng)
			"wavy_channel":
				spec = _wavy(rng)
			"s_channel", "wavy_s":
				spec = _s_shape(kind, rng)
			"pinball":
				spec = _pinball(rng)
			"chokepoint":
				spec = _chokepoint(rng)
			"flipper_bay":
				spec = _flipper_bay(rng)
			_:
				push_error("Unknown obstacle %s" % kind)
				return null
	spec.kind = kind
	spec.family = "obstacle"
	return spec


static func is_multi_route(kind: String) -> bool:
	return kind.begins_with("toggle_") or kind.begins_with("crossover")


## Number of routes through a toggle or crossover.
static func route_count(kind: String) -> int:
	match kind:
		"crossover_3way":
			return 3
		"crossover_4way":
			return 4
		"crossover_5way":
			return 5
		"crossover_6way":
			return 6
	return 2


## Callable that holds each segment's value, blending across boundaries over `blend` metres.
## segs: [[length, value], ...]
static func piecewise(segs: Array, blend: float) -> Callable:
	var cuts := []
	var vals := []
	var acc := 0.0
	for i in segs.size():
		vals.append(float(segs[i][1]))
		if i > 0:
			cuts.append(acc)
		acc += float(segs[i][0])
	return func(s: float) -> float:
		var v: float = vals[0]
		for k in cuts.size():
			v += (vals[k + 1] - vals[k]) * TrackConst.sstep((s - cuts[k]) / blend + 0.5)
		return v


static func _const(v: float) -> Callable:
	return func(_s: float) -> float: return v


static func _straight(start: Vector3, heading: float, length: float, grade: Callable, hw: Callable) -> TrackPath:
	return CurveBuilder.integrate(start, heading, length, _const(0.0), grade, _const(0.0), hw)


# --- Peg board and diverter board -------------------------------------------------------

## Peg boards come in four sizes; diverter boards hold 1 to 5 diverters.
const PEG_VARIANTS := ["standard", "long", "wide", "long_wide"]
const PEG_VARIANT_WEIGHTS := [2.0, 1.0, 1.0, 1.0]


static func _board(kind: String, rng: RandomNumberGenerator) -> PieceSpec:
	var base := TrackConst.base_grade()
	var bh := rng.randf_range(2.1, 2.5)
	var lb := rng.randf_range(8.0, 14.0)
	var variant := "standard"
	var count := 0
	var spacing := 0.0
	var alpha := 0.0
	var ls := 0.0
	if kind == "peg_board":
		variant = PEG_VARIANTS[rng.rand_weighted(PackedFloat32Array(PEG_VARIANT_WEIGHTS))]
		if variant.ends_with("wide"):
			bh = rng.randf_range(2.9, 3.5)
		if variant.begins_with("long"):
			lb = rng.randf_range(17.0, 25.0)
	else:
		# The board is sized to fit exactly the number of diverters picked.
		count = rng.randi_range(1, 5)
		spacing = rng.randf_range(2.6, 3.4)
		alpha = deg_to_rad(rng.randf_range(25.0, 35.0))
		ls = (2.0 * bh - 1.5) / TrackMath.cos(alpha)
		lb = maxf(4.0, 0.8 + float(count - 1) * spacing + ls * TrackMath.sin(alpha) + 0.8)
	var g_board := deg_to_rad(rng.randf_range(12.0, 18.0) if kind == "peg_board" else rng.randf_range(10.0, 14.0))
	var segs_hw := [[4.5, HW], [lb + 3.0, bh], [4.5, HW]]
	var segs_g := [[4.5, base], [lb + 3.0, g_board], [4.5, base]]
	var total := 12.0 + lb
	var spec := PieceSpec.new()
	spec.path = _straight(Vector3.ZERO, 0.0, total, piecewise(segs_g, 3.0), piecewise(segs_hw, 3.0))
	spec.add_channel(spec.path, kind)
	var b0 := 6.0
	var b1 := 6.0 + lb
	if kind == "peg_board":
		var dx := rng.randf_range(1.45, 1.8)
		var dy := rng.randf_range(1.2, 1.5)
		# One round bumper against each side wall, staggered, kicking marbles back in
		# towards the middle. Pegs too close to a bumper are left out so nothing wedges.
		var bumpers := []
		var first_side := -1.0 if rng.randf() < 0.5 else 1.0
		for k in 2:
			var bs := b0 + lb * (rng.randf_range(0.3, 0.45) if k == 0 else rng.randf_range(0.55, 0.7))
			var side := first_side if k == 0 else -first_side
			bumpers.append(spec.path.xform_at(bs).translated_local(Vector3(0, 0, side * (bh - 0.02))))
		var items := []
		var row := 0
		var s := b0 + 0.6
		while s < b1 - 0.6:
			var f := spec.path.sample(s)
			# Pegs keep PEG_WALL_GAP from the walls so a marble can't wedge between a peg and a wall.
			var lat := -bh + PEG_WALL_GAP + (dx * 0.5 if row % 2 == 1 else 0.0)
			while lat <= bh - PEG_WALL_GAP:
				var p: Vector3 = f.pos + f.right * lat
				var clear := true
				for bx: Transform3D in bumpers:
					if bx.origin.distance_to(p) < PEG_BUMPER_RADIUS + PEG_BUMPER_CLEAR:
						clear = false
				if clear:
					items.append([p, f.up])
				lat += dx
			row += 1
			s += dy
		spec.parts.append({"type": "pegs", "items": items, "radius": PEG_RADIUS, "height": 0.5, "color": "peg"})
		spec.parts.append({"type": "pinball", "style": "bumpers", "items": bumpers, "yaws": [0.0, 0.0],
			"radius": PEG_BUMPER_RADIUS, "height": 0.45, "bar": Vector3.ONE, "color": "bumper"})
		spec.params = {"variant": variant, "half_width": bh, "board_len": lb, "pegs": items.size(), "spacing": dx}
		spec.camera_hint = "side"
	else:
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		var s := b0 + 0.8
		for i in count:
			var sc := s + ls * 0.5 * TrackMath.sin(alpha)
			var f := spec.path.sample(sc)
			var inward: Vector3 = -f.right * side
			var d: Vector3 = (inward * TrackMath.cos(alpha) + f.tangent * TrackMath.sin(alpha)).normalized()
			var u: Vector3 = f.up
			var center: Vector3 = f.pos + f.right * side * bh + d * ls * 0.5 + u * 0.2
			spec.add_box(Transform3D(Basis(d, u, d.cross(u)), center), Vector3(ls, 0.4, 0.1), "diverter", "diverter")
			# Raise the wall where the diverter meets it, so a marble riding up the
			# diverter into the corner can't hop over the wall.
			var wt: Vector3 = f.tangent
			var wall_c: Vector3 = f.pos + f.right * side * (bh + TrackConst.WALL_THICKNESS * 0.5) \
					+ u * (TrackConst.WALL_HEIGHT + DIVERTER_WALL_RAISE * 0.5)
			spec.add_box(Transform3D(Basis(wt, u, wt.cross(u)), wall_c),
					Vector3(DIVERTER_WALL_LEN, DIVERTER_WALL_RAISE, TrackConst.WALL_THICKNESS), "diverter_board", "wall_raise")
			side = -side
			s += spacing
		spec.params = {"half_width": bh, "board_len": lb, "diverters": count}
		spec.camera_hint = "overhead"
	spec.finish_local(0.0)
	spec.est_time = spec.length / TrackConst.SPEED_BOARD
	return spec


# --- Pinball section ----------------------------------------------------------------------

## A wide, steeper board with pinball-style kickers. Two variants:
##   bumpers: round posts that kick a marble away from their centre;
##   kickers: short angled bars (slingshots) that kick a marble across the board.
## A kick never sends a marble back up the board: its backward part is dropped, so it
## deflects sideways rather than bouncing back and forth (see PinballKicker).
const PINBALL_WALL_GAP := 1.0


static func _pinball(rng: RandomNumberGenerator) -> PieceSpec:
	var base := TrackConst.base_grade()
	var bh := rng.randf_range(2.4, 3.0)
	var lb := rng.randf_range(10.0, 16.0)
	var g_board := deg_to_rad(rng.randf_range(9.0, 12.0))
	var style := "bumpers" if rng.randf() < 0.5 else "kickers"
	var total := 12.0 + lb
	var spec := PieceSpec.new()
	spec.path = _straight(Vector3.ZERO, 0.0, total, piecewise([[4.5, base], [lb + 3.0, g_board], [4.5, base]], 3.0),
		piecewise([[4.5, HW], [lb + 3.0, bh], [4.5, HW]], 3.0))
	spec.add_channel(spec.path, "pinball")
	var b0 := 6.0
	var b1 := 6.0 + lb
	var items := []
	var yaws := []
	var radius := rng.randf_range(0.32, 0.42)
	var bar := Vector3(rng.randf_range(1.0, 1.4), 0.4, 0.14)
	var s := b0 + 1.0
	var row := 0
	var side := -1.0 if rng.randf() < 0.5 else 1.0
	while s < b1 - 1.0:
		var lats := []
		if style == "bumpers":
			var room := bh - PINBALL_WALL_GAP - radius
			if row % 2 == 0:
				lats.append(rng.randf_range(-room * 0.4, room * 0.4))
			else:
				lats.append(-room * rng.randf_range(0.6, 1.0))
				lats.append(room * rng.randf_range(0.6, 1.0))
			for lat in lats:
				items.append(spec.path.xform_at(s).translated_local(Vector3(0, 0, lat)))
				yaws.append(0.0)
			s += rng.randf_range(2.2, 3.0)
		else:
			# A slingshot near one wall, its far end leaning in toward the centre, so a
			# marble that hits it is kicked across to the other side, where the next waits.
			var lat: float = side * (bh - PINBALL_WALL_GAP - 0.2)
			items.append(spec.path.xform_at(s).translated_local(Vector3(0, 0, lat)))
			yaws.append(side * deg_to_rad(rng.randf_range(20.0, 32.0)))
			side = -side
			s += rng.randf_range(1.8, 2.5)
		row += 1
	spec.parts.append({"type": "pinball", "style": style, "items": items, "yaws": yaws,
		"radius": radius, "height": 0.45, "bar": bar, "color": "bumper" if style == "bumpers" else "kicker"})
	spec.finish_local(0.0)
	spec.est_time = spec.length / TrackConst.SPEED_BOARD
	spec.camera_hint = "overhead"
	spec.params = {"style": style, "half_width": bh, "board_len": lb, "kickers": items.size()}
	return spec


# --- Flipper bay (Pinball mode) -----------------------------------------------------------

## Pinball mode only (never picked for classic races): a short, wide, gentle board with a
## pair of flippers at the bottom, angled down toward a centre gap like a pinball table.
## A and D fire every bay's left and right flippers (Flipper), knocking marbles back up.
## A marble nobody flips rolls off a flipper and out through the gap.
## Half the opening between the flipper tips (centre to tip). Wide enough for two marbles
## side by side to drop through between the solid arms, so they can't jam there.
const FLIPPER_GAP := 0.7
const FLIPPER_REST_DEG := 28.0


static func _flipper_bay(rng: RandomNumberGenerator) -> PieceSpec:
	var base := TrackConst.base_grade()
	var bh := rng.randf_range(1.9, 2.2)
	var lb := rng.randf_range(11.0, 14.0)
	var g_board := deg_to_rad(rng.randf_range(8.0, 10.0))
	var total := 12.0 + lb
	var spec := PieceSpec.new()
	spec.path = _straight(Vector3.ZERO, 0.0, total, piecewise([[4.5, base], [lb + 3.0, g_board], [4.5, base]], 3.0),
		piecewise([[4.5, HW], [lb + 3.0, bh], [4.5, HW]], 3.0))
	spec.add_channel(spec.path, "flipper_bay")
	# Pivots near each wall at the bottom of the board; each arm reaches in and down so the
	# tips leave FLIPPER_GAP either side of the centre.
	var s_pivot := 6.0 + lb - 0.4
	var rest := deg_to_rad(FLIPPER_REST_DEG)
	var reach := bh - 0.2 - FLIPPER_GAP
	var arm := reach / TrackMath.cos(rest)
	var items := []
	var sides := []
	for side: float in [-1.0, 1.0]:
		var frame := spec.path.xform_at(s_pivot - arm * TrackMath.sin(rest))
		items.append(frame.translated_local(Vector3(0, 0, side * (bh - 0.2))))
		sides.append(side)
	spec.parts.append({"type": "flippers", "items": items, "sides": sides, "length": arm,
		"rest": rest, "color": "flipper"})
	spec.finish_local(0.0)
	spec.est_time = spec.length / TrackConst.SPEED_BOARD
	spec.camera_hint = "overhead"
	spec.params = {"half_width": bh, "board_len": lb, "flipper_len": arm}
	return spec


# --- Chokepoint -----------------------------------------------------------------------------

## The channel narrows to about one marble wide, so the pack has to file through in a line,
## then widens again. A steeper floor through the neck keeps the queue moving.
static func _chokepoint(rng: RandomNumberGenerator) -> PieceSpec:
	var base := TrackConst.base_grade()
	var neck := rng.randf_range(0.42, 0.47)
	var taper := rng.randf_range(5.0, 7.0)
	var ln := rng.randf_range(3.0, 5.0)
	var g_neck := deg_to_rad(rng.randf_range(6.0, 8.0))
	# Segment lengths: run-in to the middle of the taper, neck, then widening and run-out.
	var lens := [2.0 + taper * 0.5, taper * 0.5 + ln + 1.5, 4.5]
	var segs_hw := [[lens[0], HW], [lens[1], neck], [lens[2], HW]]
	var segs_g := [[lens[0], base], [lens[1], g_neck], [lens[2], base]]
	var total := 2.0 + taper + ln + 6.0
	var spec := PieceSpec.new()
	spec.path = _straight(Vector3.ZERO, 0.0, total, piecewise(segs_g, 3.0), piecewise(segs_hw, taper))
	spec.add_channel(spec.path, "chokepoint")
	spec.finish_local(0.0)
	spec.est_time = spec.length / TrackConst.SPEED_CURVE + 2.0
	spec.params = {"neck_half_width": neck, "neck_len": ln}
	return spec


# --- Centre-post fork --------------------------------------------------------------------------

## The channel widens and a bouncy round post at the mouth splits it into two lanes with a
## low divider. Marbles that hit the post square on bounce back a little while the rest
## rush past either side. Steady grade along the divider, so it sits flat on the floor.
static func _fork_post(rng: RandomNumberGenerator) -> PieceSpec:
	var g := deg_to_rad(rng.randf_range(5.0, 6.5))
	var bh := rng.randf_range(1.6, 1.9)
	var ld := rng.randf_range(4.0, 7.0)
	var radius := rng.randf_range(0.3, 0.38)
	var total := 4.0 + 1.0 + ld + 4.0
	var spec := PieceSpec.new()
	var base := TrackConst.base_grade()
	# Base grade at both connectors, steady grade g from before the post to past the divider.
	var grade := piecewise([[2.5, base], [total - 5.0, g], [2.5, base]], 2.5)
	spec.path = _straight(Vector3.ZERO, 0.0, total, grade, piecewise([[3.0, HW], [ld + 2.0, bh], [total - ld - 5.0, HW]], 2.5))
	spec.add_channel(spec.path, "fork_post")
	var s_post := 4.2
	spec.parts.append({"type": "pinball", "style": "bumpers", "kick": false, "items": [spec.path.xform_at(s_post)],
		"yaws": [0.0], "radius": radius, "height": 0.45, "bar": Vector3.ONE, "color": "bumper"})
	var d0 := s_post + radius
	var d1 := d0 + ld
	spec.add_box(spec.path.xform_at((d0 + d1) * 0.5, 0.2), Vector3(ld, 0.4, 0.12), "fork_post", "divider")
	spec.finish_local(0.0)
	spec.est_time = spec.length / TrackConst.SPEED_CURVE + 0.5
	spec.params = {"half_width": bh, "divider_len": ld, "post_radius": radius}
	return spec


# --- Staggered gates -----------------------------------------------------------------------------

## Walls across a wide channel, each with one opening, the openings offset left and right.
## Each wall is a V that leans forward to its opening, so marbles always slide toward the
## gap and never sit pinned against a flat wall. After a gate (40% chance each) two angled
## guide walls pinch the lane into a short one-marble chokepoint before the next gate.
const GATE_GAP_HALF := 0.5


static func _staggered_gates(rng: RandomNumberGenerator) -> PieceSpec:
	var g := deg_to_rad(rng.randf_range(5.5, 7.0))
	var bh := rng.randf_range(1.5, 1.8)
	var gates := rng.randi_range(2, 3)
	var spacing := rng.randf_range(3.5, 4.5)
	var side := -1.0 if rng.randf() < 0.5 else 1.0
	# Angle of each V wall from straight across: steep, so walls guide rather than block.
	var slant := deg_to_rad(rng.randf_range(55.0, 62.0))
	# Where each gate's opening is (lateral) and whether a chokepoint follows it.
	var gaps := []
	var chokes := []
	for i in gates:
		gaps.append(side * bh * rng.randf_range(0.3, 0.45))
		chokes.append(rng.randf() < 0.4 and i < gates - 1)
		side = -side
	# The deepest a V can reach back from its opening, so gates and chokepoints never overlap.
	var max_depth := (2.0 * bh) * TrackMath.tan(slant)
	var first := 4.5 + max_depth
	var at := [first]
	for i in range(1, gates):
		at.append(float(at[i - 1]) + max_depth + spacing * 0.3 + (3.0 if bool(chokes[i - 1]) else 0.0))
	var total: float = float(at[gates - 1]) + 7.0
	var segs := [[3.0, HW], [total - 8.5, bh], [5.5, HW]]
	var hw_fn := piecewise(segs, 2.5)
	var spec := PieceSpec.new()
	var base := TrackConst.base_grade()
	var grade := piecewise([[2.5, base], [total - 5.0, g], [2.5, base]], 2.5)
	spec.path = _straight(Vector3.ZERO, 0.0, total, grade, hw_fn)
	spec.add_channel(spec.path, "staggered_gates")
	var neck_count := 0
	for i in gates:
		var sg: float = at[i]
		var gap: float = gaps[i]
		# Two slanted walls from each side wall forward to the edges of the opening.
		for wall_side: float in [-1.0, 1.0]:
			var edge := gap + wall_side * GATE_GAP_HALF
			var span := absf(wall_side * bh - edge)
			if span < 0.15:
				continue
			var depth := span * TrackMath.tan(slant)
			var a := spec.path.xform_at(sg - depth).origin + spec.path.xform_at(sg - depth).basis.z * (wall_side * bh)
			var b := spec.path.xform_at(sg).origin + spec.path.xform_at(sg).basis.z * edge
			var f := spec.path.xform_at((sg - depth * 0.5))
			var d := (b - a).normalized()
			var u := f.basis.y
			spec.add_box(Transform3D(Basis(d, u, d.cross(u)), (a + b) * 0.5 + u * 0.2), Vector3(a.distance_to(b), 0.4, 0.1),
				"gate_wall", "gate_wall")
		if bool(chokes[i]):
			# Short chokepoint: two angled guide walls pinch the lane to one marble wide.
			var sc := sg + 1.6
			for wall_side: float in [-1.0, 1.0]:
				var a := spec.path.xform_at(sc - 1.2).origin + spec.path.xform_at(sc - 1.2).basis.z * (wall_side * bh)
				var b := spec.path.xform_at(sc).origin + spec.path.xform_at(sc).basis.z * (wall_side * 0.45)
				var c := spec.path.xform_at(sc + 1.2).origin + spec.path.xform_at(sc + 1.2).basis.z * (wall_side * bh)
				var u := spec.path.xform_at(sc).basis.y
				for pair in [[a, b], [b, c]]:
					var p0: Vector3 = pair[0]
					var p1: Vector3 = pair[1]
					var d := (p1 - p0).normalized()
					spec.add_box(Transform3D(Basis(d, u, d.cross(u)), (p0 + p1) * 0.5 + u * 0.2),
						Vector3(p0.distance_to(p1), 0.4, 0.1), "gate_wall", "gate_wall")
			neck_count += 1
	spec.finish_local(0.0)
	spec.est_time = spec.length / TrackConst.SPEED_BOARD + 1.0
	spec.camera_hint = "overhead"
	# Where each opening is, for TrackFlow to steer marbles toward the next one.
	spec.params = {"gates": gates, "chokepoints": neck_count, "half_width": bh, "gate_s": at, "gate_lat": gaps,
		"gate_choke": chokes}
	return spec


# --- Split chamber --------------------------------------------------------------------------------

## A narrow entry opens into a wide chamber. Five pegs in an arrow (one at the tip, then
## two, then two wider) split the pack left and right around a big rounded island in the
## middle, and the two side channels squeeze back together into one exit, where the two
## halves of the pack meet again.
static func _split_chamber(rng: RandomNumberGenerator) -> PieceSpec:
	var base := TrackConst.base_grade()
	var g := deg_to_rad(rng.randf_range(7.0, 9.0))
	var bh := rng.randf_range(2.0, 2.4)
	var r_isl := rng.randf_range(0.7, 0.9)
	var l_isl := rng.randf_range(4.5, 7.0)
	var s_peg := 6.0
	var row := rng.randf_range(0.9, 1.1)
	var s_isl := s_peg + 2.0 * row + 1.2
	var s_end := s_isl + l_isl
	var total := s_end + 1.5 + 1.5 + 3.5
	var spec := PieceSpec.new()
	spec.path = _straight(Vector3.ZERO, 0.0, total, piecewise([[3.0, base], [total - 6.0, g], [3.0, base]], 2.5),
		piecewise([[4.5, HW], [s_end + 1.5 - 4.5, bh], [total - s_end - 1.5, HW]], 3.0))
	spec.add_channel(spec.path, "split_chamber")
	# Arrow of pegs: wall gaps and peg gaps stay wider than a marble.
	var spread := minf(bh - 0.8, 1.45)
	var pegs := [[s_peg, 0.0], [s_peg + row, -spread * 0.5], [s_peg + row, spread * 0.5],
		[s_peg + 2.0 * row, -spread], [s_peg + 2.0 * row, spread]]
	var items := []
	for pg in pegs:
		var f := spec.path.sample(float(pg[0]))
		items.append([(f.pos as Vector3) + (f.right as Vector3) * float(pg[1]), f.up])
	spec.parts.append({"type": "pegs", "items": items, "radius": PEG_RADIUS, "height": 0.5, "color": "peg"})
	# Island: a box with a round post at each end.
	var a := s_isl + r_isl
	var b := s_end - r_isl
	spec.add_box(spec.path.xform_at((a + b) * 0.5, 0.25), Vector3(b - a, 0.5, 2.0 * r_isl), "island", "island")
	spec.parts.append({"type": "pinball", "style": "bumpers", "kick": false,
		"items": [spec.path.xform_at(a), spec.path.xform_at(b)], "yaws": [0.0, 0.0],
		"radius": r_isl, "height": 0.5, "bar": Vector3.ONE, "color": "island"})
	spec.finish_local(0.0)
	spec.est_time = spec.length / TrackConst.SPEED_BOARD
	spec.camera_hint = "overhead"
	spec.params = {"half_width": bh, "island_len": l_isl, "island_radius": r_isl}
	return spec


# --- Step-down stairs ----------------------------------------------------------------------------

## A run of short treads and steep drops. Marbles hop off each lip and land in a different
## order. Risers are 45 degrees (steeper would read as a funnel hole to TrackFlow).
static func _stairs(rng: RandomNumberGenerator) -> PieceSpec:
	var base := TrackConst.base_grade()
	var steps := rng.randi_range(3, 6)
	var tread := rng.randf_range(1.6, 2.4)
	var riser := rng.randf_range(0.6, 0.9)
	var bh := rng.randf_range(1.2, 1.5)
	var g_tread := deg_to_rad(TrackConst.BASE_GRADE_DEG + 1.0)
	var g_riser := deg_to_rad(45.0)
	var gsegs := [[3.0, base]]
	for i in steps:
		gsegs.append([tread, g_tread])
		gsegs.append([riser, g_riser])
	gsegs.append([tread + 3.0, base])
	var lstairs := float(steps) * (tread + riser) + tread
	var total := 3.0 + lstairs + 3.0
	var spec := PieceSpec.new()
	spec.path = _straight(Vector3.ZERO, 0.0, total, piecewise(gsegs, 0.25),
		piecewise([[2.0, HW], [lstairs + 1.5, bh], [total - lstairs - 3.5, HW]], 2.0))
	spec.add_channel(spec.path, "stairs")
	spec.finish_local(0.0)
	spec.est_time = spec.length / TrackConst.SPEED_CURVE + 0.5
	spec.camera_hint = "side"
	spec.params = {"steps": steps, "drop_per_step": riser * TrackMath.sin(g_riser)}
	return spec


# --- Wavy channel ------------------------------------------------------------------------

static func _wavy(rng: RandomNumberGenerator) -> PieceSpec:
	var base := TrackConst.base_grade()
	var length := rng.randf_range(22.0, 36.0)
	var waves := rng.randi_range(3, 5)
	var dev := deg_to_rad(rng.randf_range(15.0, 30.0))
	var k0 := dev * PI * waves / length
	var bmax := deg_to_rad(rng.randf_range(15.0, 25.0))
	var bumps := rng.randi_range(3, 6)
	var amp := deg_to_rad(rng.randf_range(4.0, 10.0))
	var spec := PieceSpec.new()
	spec.path = CurveBuilder.integrate(Vector3.ZERO, 0.0, length,
		func(s: float) -> float: return k0 * TrackMath.sin(TAU * waves * s / length),
		func(s: float) -> float: return base + amp * 0.5 * (1.0 - TrackMath.cos(TAU * bumps * s / length)),
		func(s: float) -> float: return bmax * TrackMath.sin(TAU * waves * s / length),
		_const(HW))
	spec.add_channel(spec.path, "wavy_channel")
	spec.finish_local(TrackConst.heading_of(spec.path.tangents[spec.path.size() - 1]))
	spec.est_time = spec.length / TrackConst.SPEED_WAVY
	spec.params = {"waves": waves, "bumps": bumps, "deviation_deg": rad_to_deg(dev)}
	return spec


# --- S-shape and wavy S-shape -------------------------------------------------------------

## A big banked S (out one way, back the other, leaving on the entry heading). The wavy
## version adds a quick side-to-side wiggle and a bumpy floor on top of the S.
static func _s_shape(kind: String, rng: RandomNumberGenerator) -> PieceSpec:
	var base := TrackConst.base_grade()
	var wavy := kind == "wavy_s"
	var length := rng.randf_range(26.0, 38.0) if wavy else rng.randf_range(20.0, 30.0)
	var dir := -1.0 if rng.randf() < 0.5 else 1.0
	var dev := deg_to_rad(rng.randf_range(60.0, 85.0))
	var k0 := dev * PI / length
	var bmax := deg_to_rad(rng.randf_range(18.0, 26.0))
	var waves := 0
	var kw := 0.0
	var bw := 0.0
	var bumps := 0
	var amp := 0.0
	if wavy:
		waves = rng.randi_range(5, 8)
		kw = deg_to_rad(rng.randf_range(10.0, 18.0)) * PI * float(waves) / length
		bw = deg_to_rad(rng.randf_range(8.0, 14.0))
		bumps = rng.randi_range(4, 7)
		amp = deg_to_rad(rng.randf_range(4.0, 8.0))
	var peak := deg_to_rad(rng.randf_range(TrackConst.BASE_GRADE_DEG, TrackConst.BASE_GRADE_DEG + 2.0))
	var curv := func(s: float) -> float:
		return dir * k0 * TrackMath.sin(TAU * s / length) + kw * TrackMath.sin(TAU * waves * s / length)
	var grade := func(s: float) -> float:
		var g := base + (peak - base) * TrackConst.plateau(s / length, 0.25)
		return g + amp * 0.5 * (1.0 - TrackMath.cos(TAU * bumps * s / length))
	var bank := func(s: float) -> float:
		return dir * bmax * TrackMath.sin(TAU * s / length) + bw * TrackMath.sin(TAU * waves * s / length)
	var spec := PieceSpec.new()
	spec.path = CurveBuilder.integrate(Vector3.ZERO, 0.0, length, curv, grade, bank, _const(HW))
	spec.add_channel(spec.path, kind)
	spec.finish_local(TrackConst.heading_of(spec.path.tangents[spec.path.size() - 1]))
	spec.est_time = spec.length / TrackConst.SPEED_WAVY
	spec.params = {"deviation_deg": rad_to_deg(dev), "waves": waves, "bumps": bumps}
	return spec


# --- Funnel spiral -----------------------------------------------------------------------

## The bowl sits this far below the end of its entry chute, so marbles drop off the chute
## into the bowl and can lap underneath the chute's end instead of being steered inward by it.
const FUNNEL_DROP := 0.8
## The bowl's outer ring (path radius out to the rim wall) rises gently towards the wall,
## so lapping marbles slowly work their way in to the cone.
const FUNNEL_RING_SLOPE := 0.06

## dish: the wide, shallow version. A much bigger, flatter bowl where the pack laps round
## together for longer before draining through the middle.
static func _funnel(rng: RandomNumberGenerator, dish := false) -> PieceSpec:
	var g := TrackConst.base_grade()
	var rp := rng.randf_range(5.0, 6.0) if dish else rng.randf_range(3.2, 4.2)
	# The rim sits exactly at the entry chute's outer wall, so the two walls meet with no gap.
	var rim := rp + HW
	# A shallow cone and a gentle spiral grade, so marbles circle for longer before the hole.
	var k := rng.randf_range(0.16, 0.22) if dish else rng.randf_range(0.28, 0.36)
	# Seconds the pack laps the bowl near the rim before spiralling in (TrackFlow).
	var circle_time := rng.randf_range(14.0, 20.0) if dish else rng.randf_range(9.0, 14.0)
	var gf := deg_to_rad(rng.randf_range(TrackConst.BASE_GRADE_DEG - 0.4, TrackConst.BASE_GRADE_DEG + 0.6))
	var tg := TrackMath.tan(gf)
	var c := tg / sqrt(k * k - tg * tg)
	var rh := 0.6
	var re := 0.85
	var dd := 1.8
	var lc := 4.5
	var chute := _straight(Vector3.ZERO, 0.0, lc, _const(g), _const(HW))
	var e := chute.last()
	var psi0 := -TrackMath.atan(c)
	var e_dir := Vector3(TrackMath.sin(psi0), 0.0, -TrackMath.cos(psi0))
	var y0 := e.y - FUNNEL_DROP
	var center := Vector3(e.x - e_dir.x * rp, y0, e.z - e_dir.z * rp)

	var poly := chute.copy()
	var psi := psi0
	var r := rp
	var arc := 0.0
	while true:
		psi += TrackConst.SAMPLE_STEP / (r * sqrt(1.0 + c * c))
		arc += TrackConst.SAMPLE_STEP
		r = rp * TrackMath.exp(-c * (psi - psi0))
		if r <= re:
			break
		var p := center + Vector3(TrackMath.sin(psi), 0.0, -TrackMath.cos(psi)) * r
		# The centerline eases down the drop over the first couple of metres (the
		# marble itself falls; this only keeps the path's tangent from going vertical).
		p.y = y0 - k * (rp - r) + FUNNEL_DROP * maxf(0.0, 1.0 - arc / 2.0)
		poly.add(p, Vector3.FORWARD)
	var y_end := y0 - k * (rp - re)
	var h1 := Vector3(center.x, y_end - 0.45, center.z)
	var h2 := Vector3(center.x, h1.y - dd, center.z)
	poly.add(h1, Vector3.DOWN)
	poly.add(h2, Vector3.DOWN)

	var choices := [0.0, PI * 0.5, -PI * 0.5, PI]
	var phi: float = choices[rng.randi_range(0, 3)] + rng.randf_range(-0.3, 0.3)
	var out_len := 1.0 + rim + 2.5
	var t_out := TrackConst.tangent(phi, g)
	var s0 := h2 - t_out * 1.0
	var exit_chute := _straight(s0, phi, out_len, _const(g), _const(HW))
	var after := exit_chute.slice(1.0 - 1e-4, out_len + 1.0)
	for i in range(1, after.size()):
		poly.add(after.points[i], after.tangents[i])
	var main := poly.resampled()
	main.recompute_tangents(TrackConst.tangent(0.0, g), t_out)

	var spec := PieceSpec.new()
	spec.path = main
	# Entry chute: drop the right wall from where it reaches the rim. The rim wall's gap
	# runs from that point round to the chute's end, where the chute's left wall meets
	# the rim tangentially, so the joins are closed on both sides.
	var split_s := lc
	var gap_from := 0.0
	for i in chute.size():
		var wall_pt := chute.points[i] + Vector3(0, 0, HW)
		var rel_w := Vector2(wall_pt.x - center.x, wall_pt.z - center.z)
		if rel_w.length() < rim:
			split_s = chute.distances()[i]
			gap_from = TrackMath.atan2(rel_w.y, rel_w.x)
			break
	if split_s > 0.3:
		spec.add_channel(chute.slice(0.0, split_s), "track")
	if split_s < lc - 0.1:
		spec.add_channel(chute.slice(split_s, lc), "track", true, false)
	var gap_to := TrackMath.atan2(e.z - center.z, e.x - center.x)
	spec.parts.append({"type": "funnel", "center": center, "rim_radius": rim, "path_radius": rp,
		"hole_radius": rh, "slope": k, "rim_y": y0, "mouth_y": e.y, "ring_slope": FUNNEL_RING_SLOPE,
		"gap_from": gap_from, "gap_to": gap_to,
		"circle_time": circle_time,
		"color": "dish" if dish else "funnel"})
	spec.add_channel(exit_chute, "track")
	spec.add_box(exit_chute.xform_at(0.0, 0.3).translated_local(Vector3(-0.08, 0, 0)),
		Vector3(0.15, 0.6, 2.0 * HW + 0.3), "track", "back_wall")
	var y_hole := y0 - k * (rp - rh)
	spec.bounds.append({"pos": center, "radius": rim + TrackConst.WALL_THICKNESS,
		"ylo": y_hole - 0.3, "yhi": e.y + TrackConst.BODY_ABOVE, "progress": lc})
	spec.finish_local(phi)
	spec.est_time = spec.length / TrackConst.SPEED_FUNNEL + 4.0 + circle_time
	spec.camera_hint = "overhead"
	spec.params = {"radius": rim, "turns": (psi - psi0) / TAU, "cone_slope": k, "exit_turn_deg": rad_to_deg(phi), "circle_time": circle_time}
	return spec


# --- Toggle switches and crossovers ------------------------------------------------------

static func _multi_route(kind: String, rng: RandomNumberGenerator) -> PieceSpec:
	var base := TrackConst.base_grade()
	var n := route_count(kind)
	var hwr := TrackConst.ROUTE_HALF_WIDTH
	var lanes: Array = []
	for i in n:
		lanes.append((float(i) - float(n - 1) * 0.5) * TrackConst.ROUTE_SPACING)
	var big: float = lanes[n - 1] + hwr
	var l_in := 2.5
	# Wider troughs get a longer run-in, so marbles have room to drift across to their lane.
	var l_w := 3.0 if n == 2 else 3.5 + float(n - 3)
	var l_p := 1.0
	var g_trough := deg_to_rad(TrackConst.BASE_GRADE_DEG + 2.5)
	var hw_in := piecewise([[l_in + l_w * 0.5, HW], [l_w * 0.5 + l_p, big]], l_w)
	var g_in := piecewise([[l_in + l_w * 0.5, base], [l_w * 0.5 + l_p, g_trough]], l_w)
	var trough_len := l_in + l_w + l_p
	var trough_in := _straight(Vector3.ZERO, 0.0, trough_len, g_in, hw_in)
	var t_end := trough_in.last()

	var hc := 1.4
	var ls := 0.0
	var lx := 0.0
	var perm: Array = []
	var ns: Array = []
	var ne: Array = []
	var bulge: Array = []
	bulge.resize(n)
	bulge.fill(0.0)
	var mode := "none"
	var initial := 0
	var long_route := -1
	match kind:
		"toggle_alternating":
			lx = rng.randf_range(8.0, 12.0)
			perm = [0, 1]; ns = [0, 0]; ne = [0, 0]
			var b := rng.randf_range(0.0, 1.2)
			bulge = [b, b, 0.0]
			mode = "alternate"
			initial = rng.randi_range(0, 1)
		"toggle_one_off":
			lx = rng.randf_range(8.0, 12.0)
			perm = [0, 1]; ns = [0, 0]; ne = [0, 0]
			long_route = rng.randi_range(0, 1)
			bulge[long_route] = rng.randf_range(1.4, 2.4)
			mode = "one_off"
			initial = long_route
		_:
			# Every lane crosses to the mirror lane. Route i first drops i steps, then
			# n-1-i steps at the end, so crossing routes are always a step apart in height.
			var span: float = lanes[n - 1] - lanes[0]
			ls = 2.6 if n == 2 else 1.7 * float(n - 1)
			if n == 2:
				lx = 2.0 * ls + rng.randf_range(6.0, 9.0)
			elif n == 3:
				lx = 2.0 * ls + rng.randf_range(7.0, 10.0)
			else:
				lx = 2.0 * ls + rng.randf_range(5.0, 8.0) + span
			for r in n:
				perm.append(n - 1 - r)
				ns.append(r)
				ne.append(n - 1 - r)
			# Marbles are sent down the routes in turn (no visible gate): 2 lanes alternate,
			# 3 lanes sweep 1,2,3,2,1..., 4-6 lanes take each route in order.
			mode = "alternate" if n == 2 else ("sweep" if n == 3 else "cycle")
	var lm := lx - 2.0 * ls

	# Horizontal shape of each route, then its height profile.
	var xs_step := 0.05
	var steps := ceili(lx / xs_step)
	var shapes := []
	var lengths := []
	for i in n:
		var z0: float = lanes[i]
		var z1: float = lanes[perm[i]]
		var side := signf(z0)
		var pts := PackedVector2Array()
		var arc := PackedFloat32Array()
		var acc := 0.0
		for j in steps + 1:
			var x := lx * float(j) / float(steps)
			var z := z0
			if z1 != z0:
				z += (z1 - z0) * TrackConst.sstep((x - ls) / lm)
			var swell := TrackMath.sin(PI * x / lx)
			z += side * float(bulge[i]) * swell * swell
			var p2 := Vector2(x, z)
			if j > 0:
				acc += p2.distance_to(pts[j - 1])
			pts.append(p2)
			arc.append(acc)
		shapes.append([pts, arc])
		lengths.append(acc)
	var lmax: float = lengths.max()
	var d_lin := lmax * TrackMath.tan(base + deg_to_rad(0.8))
	var k_steps: int = ns[0] + ne[0]
	var total_drop := d_lin + hc * k_steps
	var route_sections := []
	for i in n:
		var pts: PackedVector2Array = shapes[i][0]
		var arc: PackedFloat32Array = shapes[i][1]
		var rp := TrackPath.new()
		for j in pts.size():
			var x := pts[j].x
			var y := t_end.y - d_lin * arc[j] / float(lengths[i])
			if ls > 0.0:
				y -= hc * (float(ns[i]) * TrackConst.sstep(x / ls) + float(ne[i]) * TrackConst.sstep((x - (lx - ls)) / ls))
			rp.add(Vector3(t_end.x + x, y, pts[j].y), Vector3.FORWARD, 0.0, hwr)
		rp = rp.resampled()
		rp.recompute_tangents()
		route_sections.append(rp)

	var m_start := Vector3(t_end.x + lx, t_end.y - total_drop, 0.0)
	var hw_out := piecewise([[l_p + l_w * 0.5, big], [l_w * 0.5 + l_in, HW]], l_w)
	var g_out := piecewise([[l_p + l_w * 0.5, g_trough], [l_w * 0.5 + l_in, base]], l_w)
	var trough_out := _straight(m_start, 0.0, trough_len, g_out, hw_out)

	# Full entry-to-exit centerline for each route, for progress and validation.
	var full_routes := []
	for i in n:
		var full := TrackPath.new()
		var d_in := trough_in.distances()
		for j in trough_in.size():
			var p := trough_in.points[j]
			p.z = float(lanes[i]) * TrackConst.sstep((d_in[j] - l_in) / l_w)
			full.add(p, Vector3.FORWARD)
		full.append_path(route_sections[i])
		var d_out := trough_out.distances()
		for j in trough_out.size():
			var p := trough_out.points[j]
			p.z = float(lanes[perm[i]]) * (1.0 - TrackConst.sstep((d_out[j] - l_p) / l_w))
			full.add(p, Vector3.FORWARD)
		full = full.resampled()
		full.recompute_tangents(TrackConst.tangent(0.0, base), TrackConst.tangent(0.0, base))
		full_routes.append(full)
	var spec := _finish_multi(kind, full_routes, trough_in, trough_out, route_sections, mode, initial, long_route, lx, n)
	if rng.randf() < ROUTE_BUMP_CHANCE:
		var bumpy := rng.randi_range(0, n - 1)
		_add_route_bumps(spec, route_sections[bumpy], rng)
		spec.params["bumpy_route"] = bumpy
	return spec


## Low half-buried balls along one route of a splitter, staggered side to side, so the
## marbles sent that way lose a little time. Only on the gentler parts of the route.
static func _add_route_bumps(spec: PieceSpec, route: TrackPath, rng: RandomNumberGenerator) -> void:
	var radius := 0.12
	var proud := rng.randf_range(0.05, 0.07)
	var spacing := rng.randf_range(0.6, 0.9)
	var items := []
	var row := 0
	var s := 2.6
	while s < route.length() - 1.5:
		var f := route.sample(s)
		var t: Vector3 = f.tangent
		if t.y > -0.35:
			var lat := 0.28 if row % 2 == 0 else -0.28
			var up: Vector3 = f.up
			items.append(Transform3D(Basis.IDENTITY, f.pos + f.right * lat - up * (radius - proud)))
			row += 1
		s += spacing
	if items.is_empty():
		return
	spec.parts.append({"type": "ridges", "style": "balls", "items": items, "radius": radius,
		"length": 0.0, "color": "ridge"})


static func _finish_multi(kind: String, full_routes: Array, trough_in: TrackPath, trough_out: TrackPath, sections: Array,
		mode: String, initial: int, long_route: int, lx: float, n: int) -> PieceSpec:
	var spec := PieceSpec.new()
	spec.routes = full_routes
	spec.path = spec.routes[0]
	spec.add_channel(trough_in, "track", true, true, "trough")
	for i in sections.size():
		spec.add_channel(sections[i], "route%d" % i, true, true, "route")
	spec.add_channel(trough_out, "track", true, true, "trough")
	if mode != "none":
		# No gate to see: the switch is an invisible router that hands each arriving marble
		# its route (TrackFlow steers it there). Sensors on each route count who went where.
		var triggers := []
		for sec in sections:
			triggers.append(sec.xform_at(1.8, 0.4))
		spec.parts.append({"type": "switch", "mode": mode, "initial": initial,
			"triggers": triggers, "trigger_size": Vector3(0.5, 0.8, TrackConst.ROUTE_HALF_WIDTH * 2.0)})
	spec.finish_local(0.0)
	var total := 0.0
	for r in spec.routes:
		total += r.length()
	spec.est_time = total / float(spec.routes.size()) / TrackConst.SPEED_ROUTES
	spec.camera_hint = "high" if kind.begins_with("crossover") else "side"
	spec.params = {"routes": n, "switch": mode, "route_len": lx, "trough_len": trough_in.length()}
	if long_route >= 0:
		spec.params["long_route"] = long_route
	return spec


# --- Start and finish --------------------------------------------------------------------

## Start slots per row (one per lane) and the spacing between rows of a big field.
const START_LANES := 8
const START_ROW_GAP := 0.6


## rows: rows of START_LANES slots ("Spawn1".."SpawnN", row by row from the gate back).
## Rows past the first lengthen the holding area behind the gate.
static func start_gate(rows := 1) -> PieceSpec:
	var base := TrackConst.base_grade()
	var lanes_hw := 2.4
	var g_ramp := deg_to_rad(10.0)
	var spec := PieceSpec.new()
	spec.kind = "start_gate"
	spec.family = "gate"
	var extra := START_ROW_GAP * float(maxi(rows, 1) - 1)
	var length := 11.0 + extra
	spec.path = _straight(Vector3.ZERO, 0.0, length,
		piecewise([[6.5 + extra, g_ramp], [4.5, base]], 5.0), piecewise([[6.5 + extra, lanes_hw], [4.5, HW]], 5.0))
	spec.add_channel(spec.path, "start")
	spec.add_box(spec.path.xform_at(0.0, 0.35).translated_local(Vector3(-0.08, 0, 0)),
		Vector3(0.15, 0.7, lanes_hw * 2.0 + 0.3), "start", "back_wall")
	for k in range(1, START_LANES):
		var lat := -lanes_hw + 0.6 * k
		var xf := spec.path.xform_at(1.9 + extra * 0.5, 0.2)
		xf.origin += xf.basis.z * lat
		spec.add_box(xf, Vector3(3.2 + extra, 0.4, 0.05), "start", "lane_divider")
	spec.add_box(spec.path.xform_at(3.7 + extra, 0.25), Vector3(0.1, 0.5, lanes_hw * 2.0), "gate", "release_gate")
	for row in maxi(rows, 1):
		for k in START_LANES:
			var xf := spec.path.xform_at(1.9 + extra - START_ROW_GAP * float(row), TrackConst.MARBLE_RADIUS + 0.02)
			xf.origin += xf.basis.z * (-lanes_hw + 0.3 + 0.6 * k)
			spec.parts.append({"type": "marker", "xform": xf, "name": "Spawn%d" % (row * START_LANES + k + 1)})
	spec.finish_local(0.0)
	spec.est_time = spec.length / 3.0
	spec.camera_hint = "start"
	return spec


## Finish gate: run-in, finish line under an arch, then a run-out that widens into a
## collection bay with an end wall. The run-out is part of the same swept channel, so it
## joins the track with no gaps or steps.
const FINISH_LINE_S := 8.0
const RUNOUT_HALF_WIDTH := 1.9


static func finish_gate() -> PieceSpec:
	var base := TrackConst.base_grade()
	var spec := PieceSpec.new()
	spec.kind = "finish_gate"
	spec.family = "gate"
	var line_s := FINISH_LINE_S
	var widen_at := 12.0
	var length := widen_at + 9.0
	var bay := RUNOUT_HALF_WIDTH
	spec.path = _straight(Vector3.ZERO, 0.0, length, _const(base),
		piecewise([[widen_at + 1.5, HW], [length - widen_at - 1.5, bay]], 3.0))
	spec.add_channel(spec.path, "finish")
	var line := spec.path.xform_at(line_s, 0.6)
	spec.parts.append({"type": "area", "xform": line, "size": Vector3(0.3, 1.2, HW * 2.0), "role": "finish_line"})
	for side in [-1.0, 1.0]:
		var post := spec.path.xform_at(line_s, 1.0)
		post.origin += post.basis.z * side * (TrackConst.OUTER_HALF_WIDTH + 0.15)
		spec.add_box(post, Vector3(0.2, 2.0, 0.2), "finish", "arch")
	spec.add_box(spec.path.xform_at(line_s, 2.05), Vector3(0.25, 0.2, TrackConst.OUTER_HALF_WIDTH * 2.0 + 0.5), "finish_bar", "arch")
	# End wall closing the bay: covers the channel's open end, floor slab included.
	var t := TrackConst.WALL_THICKNESS
	var ft := TrackConst.FLOOR_THICKNESS
	var h := TrackConst.WALL_HEIGHT
	var end_wall := spec.path.xform_at(length, (h - ft) * 0.5).translated_local(Vector3(t * 0.5, 0, 0))
	spec.add_box(end_wall, Vector3(t, h + ft, 2.0 * (bay + t)), "finish", "end_wall")
	spec.finish_local(0.0)
	spec.est_time = line_s / TrackConst.SPEED_CURVE
	spec.params = {"finish_line_s": line_s, "runout_half_width": bay}
	return spec
