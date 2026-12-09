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

	# Route switch sequences.
	var sw := RouteSwitch.new()
	var seq := []
	sw.mode = "sweep"
	sw.route_count = 3
	sw.open_route = 0
	for i in 8:
		seq.append(sw.open_route + 1)
		sw.marble_passed(sw.open_route)
	check(seq == [1, 2, 3, 2, 1, 2, 3, 2], "three-way switch sweeps 1,2,3,2,1,2,3,2 (got %s)" % [seq])
	sw.mode = "one_off"
	sw.route_count = 2
	sw.open_route = 1
	seq = []
	for i in 4:
		seq.append(sw.open_route)
		sw.marble_passed(sw.open_route)
	check(seq == [1, 0, 0, 0], "one-off toggle flips once (got %s)" % [seq])
	sw.mode = "alternate"
	sw.open_route = 0
	seq = []
	for i in 4:
		seq.append(sw.open_route)
		sw.marble_passed(sw.open_route)
	check(seq == [0, 1, 0, 1], "alternating toggle flips every marble (got %s)" % [seq])
	sw.free()

	print("RESULT: %s" % ("PASS" if failures == 0 else "FAIL (%d)" % failures))
	quit(0 if failures == 0 else 1)


func _has(errors: Array[String], word: String) -> bool:
	for e in errors:
		if word in e:
			return true
	return false
