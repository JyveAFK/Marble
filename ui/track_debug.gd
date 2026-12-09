extends Node3D
## Track debug screen (M1): type a seed, pick a race length, regenerate, then fly
## through the track or ride its centerline.
##
## Command line (after --): --seed=N --length=M --view=overview|ride:<metres>|piece:<kind>
## --screenshot=path.png (saves one frame then quits).

const LENGTHS := [1.0, 3.0, 5.0, 10.0]

var config := RaceConfig.make(1, 3.0)
var builder: TrackBuilder
var cam: DebugCamera
var layout: TrackLayout
var errors: Array[String] = []

var _seed_edit: LineEdit
var _length_opt: OptionButton
var _show_opt: OptionButton
var _stats: Label
var _panel: PanelContainer
var _busy := false
var _cli := {}


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--") and "=" in arg:
			var kv := arg.substr(2).split("=", true, 1)
			_cli[kv[0]] = kv[1]
	if _cli.has("seed"):
		config.seed = RaceConfig.seed_from_text(_cli.seed)
	if _cli.has("length"):
		config.length_minutes = float(_cli.length)
	_make_world()
	_make_ui()
	regenerate()


func _make_world() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("6fa8dc")
	sky_mat.sky_horizon_color = Color("dfe9f3")
	sky_mat.ground_horizon_color = Color("dfe9f3")
	sky_mat.ground_bottom_color = Color("9aa5b1")
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.86, 0.88, 0.92)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 35, 0)
	sun.light_energy = 0.9
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 120.0
	add_child(sun)
	builder = TrackBuilder.new()
	builder.name = "Track"
	add_child(builder)
	cam = DebugCamera.new()
	cam.name = "DebugCamera"
	cam.fov = 70.0
	cam.near = 0.05
	add_child(cam)
	cam.make_current()


func _make_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_panel = PanelContainer.new()
	_panel.position = Vector2(10, 10)
	layer.add_child(_panel)
	var box := VBoxContainer.new()
	_panel.add_child(box)
	var title := Label.new()
	title.text = "Marble Roller - track debug"
	box.add_child(title)
	var row := HBoxContainer.new()
	box.add_child(row)
	_seed_edit = LineEdit.new()
	_seed_edit.custom_minimum_size = Vector2(140, 0)
	_seed_edit.placeholder_text = "seed"
	_seed_edit.text_submitted.connect(func(_t: String) -> void: regenerate())
	row.add_child(_seed_edit)
	var rnd := Button.new()
	rnd.text = "Random"
	rnd.pressed.connect(func() -> void:
		_seed_edit.text = str(randi() % 1000000)
		regenerate())
	row.add_child(rnd)
	_length_opt = OptionButton.new()
	for m in LENGTHS:
		_length_opt.add_item("%d min" % m)
	_length_opt.select(maxi(0, LENGTHS.find(config.length_minutes)))
	_length_opt.item_selected.connect(func(_i: int) -> void: regenerate())
	box.add_child(_length_opt)
	_show_opt = OptionButton.new()
	_show_opt.add_item("Whole track")
	for k in ObstacleBuilder.KINDS:
		_show_opt.add_item("Piece: " + k.replace("_", " "))
	_show_opt.add_item("Piece: start gate")
	_show_opt.add_item("Piece: finish gate")
	_show_opt.item_selected.connect(func(_i: int) -> void: regenerate())
	box.add_child(_show_opt)
	var gen := Button.new()
	gen.text = "Regenerate"
	gen.pressed.connect(regenerate)
	box.add_child(gen)
	var views := HBoxContainer.new()
	box.add_child(views)
	for v in [["Overview", DebugCamera.Mode.OVERVIEW], ["Ride", DebugCamera.Mode.RIDE], ["Fly", DebugCamera.Mode.FLY]]:
		var b := Button.new()
		b.text = v[0]
		var mode: DebugCamera.Mode = v[1]
		b.pressed.connect(func() -> void: cam.set_mode(mode))
		views.add_child(b)
	_stats = Label.new()
	_stats.add_theme_font_size_override("font_size", 13)
	box.add_child(_stats)
	var help := Label.new()
	help.add_theme_font_size_override("font_size", 12)
	help.text = "Fly: right mouse + WASD, Q/E, Shift. Ride: +/-. H hides this panel."
	box.add_child(help)
	_seed_edit.text = str(config.seed)
	if _cli.has("piece"):
		var kinds := ObstacleBuilder.KINDS + ["start_gate", "finish_gate"]
		_show_opt.select(kinds.find(_cli.piece) + 1)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_H:
				_panel.visible = not _panel.visible
			KEY_R:
				cam.set_mode(DebugCamera.Mode.RIDE)
			KEY_O:
				cam.set_mode(DebugCamera.Mode.OVERVIEW)


func regenerate() -> void:
	if _busy:
		return
	_busy = true
	config.seed = RaceConfig.seed_from_text(_seed_edit.text if _seed_edit.text != "" else "1")
	config.length_minutes = LENGTHS[_length_opt.selected]
	DebugOverlay.seed_text = str(config.seed)
	_stats.text = "Generating..."
	await get_tree().process_frame
	var show := _show_kind()
	if show == "":
		layout = TrackGenerator.generate(config)
		errors = TrackValidator.validate(layout)
	else:
		layout = _single_piece_layout(show)
		errors = []
	builder.progress_changed.connect(_on_build_progress)
	await builder.build_async(layout)
	builder.progress_changed.disconnect(_on_build_progress)
	cam.set_track(layout.main_path(), layout.bounds())
	_update_stats()
	_apply_cli_view()
	_busy = false


func _show_kind() -> String:
	var i := _show_opt.selected
	if i <= 0:
		return ""
	if i <= ObstacleBuilder.KINDS.size():
		return ObstacleBuilder.KINDS[i - 1]
	return "start_gate" if i == ObstacleBuilder.KINDS.size() + 1 else "finish_gate"


## Gallery view: one piece on its own, shaped by the current seed.
func _single_piece_layout(kind: String) -> TrackLayout:
	var rng := RandomNumberGenerator.new()
	rng.seed = config.seed
	var spec: PieceSpec
	match kind:
		"start_gate":
			spec = ObstacleBuilder.start_gate()
		"finish_gate":
			spec = ObstacleBuilder.finish_gate()
		_:
			spec = ObstacleBuilder.build(kind, rng)
	spec.place(Vector3.ZERO, 0.0)
	var l := TrackLayout.new()
	l.seed = config.seed
	l.pieces = [spec]
	l.target_time = spec.est_time
	return l


func _on_build_progress(done: int, total: int) -> void:
	_stats.text = "Building %d / %d pieces" % [done, total]


func _update_stats() -> void:
	var lines := PackedStringArray()
	lines.append("%d pieces, %.0f m, drop %.0f m" % [layout.pieces.size(), layout.total_length(), layout.total_drop()])
	lines.append("Estimated time %.0fs (target %.0fs)" % [layout.est_time(), layout.target_time])
	lines.append("Generated in %.0f ms, built in %.0f ms, %d backtracks" % [layout.gen_ms, builder.build_ms, layout.backtracks])
	lines.append("Validation: %s" % ("PASS" if errors.is_empty() else "FAIL - " + errors[0]))
	var counts := layout.obstacle_counts()
	var obs := PackedStringArray()
	for k in counts:
		if counts[k] > 0:
			obs.append("%s x%d" % [k.replace("_", " "), counts[k]])
	lines.append("Obstacles: " + (", ".join(obs) if obs.size() > 0 else "none"))
	_stats.text = "\n".join(lines)


func _apply_cli_view() -> void:
	var view: String = _cli.get("view", "overview")
	if view.begins_with("ride:"):
		cam.mode = DebugCamera.Mode.FLY
		cam.place_on_track(float(view.substr(5)))
	elif view.begins_with("piece:"):
		# Look down at the first piece of the given kind from above and to the side.
		var kind := view.substr(6)
		for p in builder.pieces:
			if p.kind == kind:
				var c := p.bounds[0].get_center()
				for b in p.bounds:
					c = c.lerp(b.get_center(), 0.5)
				var size := 0.0
				for b in p.bounds:
					size = maxf(size, b.size.length())
				cam.mode = DebugCamera.Mode.FLY
				cam.look_at_from_position(c + Vector3(0.4, 0.9, 0.6).normalized() * size * 0.55, c, Vector3.UP)
				break
	else:
		cam.set_mode(DebugCamera.Mode.OVERVIEW)
	if _cli.has("screenshot"):
		_panel.visible = _cli.get("panel", "1") == "1"
		for i in 8:
			await get_tree().process_frame
		var img := get_viewport().get_texture().get_image()
		img.save_png(_cli.screenshot)
		print("Saved ", _cli.screenshot)
		get_tree().quit()
