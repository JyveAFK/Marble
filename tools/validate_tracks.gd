extends SceneTree
## Headless track validation (the M1 "done when" checks).
##
## godot --headless --path . -s res://tools/validate_tracks.gd -- --seeds=1000 --lengths=1,3,5,10
##
## Options: --seeds=N (default 200), --start=S (first seed, default 1),
## --lengths=1,3,5,10, --determinism=N (seeds generated twice, default 20), --verbose

func _init() -> void:
	var opts := {"seeds": "200", "start": "1", "lengths": "1,3,5,10", "determinism": "20"}
	var verbose := false
	for arg in OS.get_cmdline_user_args():
		if arg == "--verbose":
			verbose = true
		elif arg.begins_with("--") and "=" in arg:
			var kv := arg.substr(2).split("=", true, 1)
			opts[kv[0]] = kv[1]
	var n := int(opts.seeds)
	var start := int(opts.start)
	var lengths := []
	for s in String(opts.lengths).split(","):
		lengths.append(float(s))

	var failed := 0
	var total := 0
	print("Marble Roller track validation: %d seeds from %d, lengths %s min" % [n, start, opts.lengths])
	for minutes in lengths:
		var zero := {}
		var several := {}
		var appear := {}
		for k in ObstacleBuilder.KINDS:
			zero[k] = 0
			several[k] = 0
			appear[k] = 0
		var worst_time_err := 0.0
		var gen_total := 0.0
		var gen_max := 0.0
		var len_total := 0.0
		var back_total := 0
		var rej_total := 0
		var fails := 0
		for i in n:
			var seed := start + i
			var layout := TrackGenerator.generate_seed(seed, minutes)
			var errors := TrackValidator.validate(layout)
			total += 1
			gen_total += layout.gen_ms
			gen_max = maxf(gen_max, layout.gen_ms)
			back_total += layout.backtracks
			rej_total += layout.rejections
			if not errors.is_empty():
				fails += 1
				failed += 1
				if fails <= 10:
					print("  FAIL seed %d (%s min): %s" % [seed, minutes, "; ".join(errors.slice(0, 3))])
				continue
			len_total += layout.total_length()
			worst_time_err = maxf(worst_time_err, absf(layout.est_time() - layout.target_time) / layout.target_time)
			var counts := layout.obstacle_counts()
			for k in counts:
				if counts[k] == 0:
					zero[k] += 1
				else:
					appear[k] += 1
				if counts[k] >= 2:
					several[k] += 1
			if verbose:
				print("  seed %d: %d pieces, %.0f m, est %.0fs, %d backtracks, %.0f ms" % [seed,
					layout.pieces.size(), layout.total_length(), layout.est_time(), layout.backtracks, layout.gen_ms])
		print("%s min: %d/%d passed, avg %.0f m, worst time error %.1f%%, gen avg %.0f ms max %.0f ms, avg backtracks %.2f, avg rejected candidates %.1f" % [
			minutes, n - fails, n, len_total / maxf(1, n - fails), worst_time_err * 100.0, gen_total / n, gen_max,
			float(back_total) / n, float(rej_total) / n])
		var line := "   obstacle tracks (with / with none / with 2+):"
		for k in ObstacleBuilder.KINDS:
			line += " %s %d/%d/%d" % [k, appear[k], zero[k], several[k]]
		print(line)

	var det := int(opts.determinism)
	var det_fail := 0
	for i in det:
		for minutes in lengths:
			var a := TrackGenerator.generate_seed(start + i, minutes)
			var b := TrackGenerator.generate_seed(start + i, minutes)
			if a.checksum() != b.checksum():
				det_fail += 1
				print("  NON-DETERMINISTIC seed %d (%s min)" % [start + i, minutes])
	print("Determinism: %d seeds x %d lengths generated twice, %d mismatches" % [det, lengths.size(), det_fail])
	print("RESULT: %s (%d of %d tracks failed)" % ["PASS" if failed == 0 and det_fail == 0 else "FAIL", failed, total])
	quit(0 if failed == 0 and det_fail == 0 else 1)
