extends SceneTree
## Times generation and node building for a track (the M1 load-time target).
## godot --headless --path . -s res://tools/build_benchmark.gd -- --seed=1 --length=10

func _init() -> void:
	var opts := {"seed": "1", "length": "10"}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--") and "=" in arg:
			var kv := arg.substr(2).split("=", true, 1)
			opts[kv[0]] = kv[1]
	var layout := TrackGenerator.generate_seed(int(opts.seed), float(opts.length))
	var builder := TrackBuilder.new()
	root.add_child(builder)
	builder.build_now(layout)
	var tris := 0
	var shapes := 0
	for piece in builder.pieces:
		for c in piece.find_children("*", "MeshInstance3D", true, false):
			var m: Mesh = c.mesh
			if m is ArrayMesh:
				for s in m.get_surface_count():
					var idx = m.surface_get_arrays(s)[Mesh.ARRAY_INDEX]
					tris += floori(idx.size() / 3.0) if idx else 0
		shapes += piece.find_children("*", "CollisionShape3D", true, false).size()
	print("seed %s, %s min: %d pieces, %.0f m | generate %.0f ms | build %.0f ms | total %.0f ms | ~%d track triangles, %d collision shapes" % [
		opts.seed, opts.length, layout.pieces.size(), layout.total_length(), layout.gen_ms, builder.build_ms,
		layout.gen_ms + builder.build_ms, tris, shapes])
	quit()
