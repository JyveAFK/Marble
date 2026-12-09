class_name TrackBuilder
extends Node3D
## Builds the nodes for a generated layout, a few pieces per frame so the screen stays
## responsive while a long track loads.

signal progress_changed(done: int, total: int)
signal built(layout: TrackLayout)

const PIECES_PER_FRAME := 6

var layout: TrackLayout
var pieces: Array[TrackPiece] = []
var build_ms := 0.0

## Track look (finish and pattern). Inspector only for now: empty = the plain plastic look.
## Edits apply at once, also while the game runs (remote inspector).
@export var style: TrackStyle:
	set(v):
		if style != null and style.changed.is_connected(_on_style_changed):
			style.changed.disconnect(_on_style_changed)
		style = v
		if style != null:
			style.changed.connect(_on_style_changed)
		restyle()


func clear() -> void:
	for c in get_children():
		c.queue_free()
	pieces.clear()


## Builds every piece; await this from a node in the tree.
func build_async(p_layout: TrackLayout) -> void:
	clear()
	layout = p_layout
	var t0 := Time.get_ticks_usec()
	var section := 0
	for i in layout.pieces.size():
		var spec: PieceSpec = layout.pieces[i]
		if spec.family == "obstacle":
			section += 1
		var piece := PieceBuilder.build(spec, i, section % 2 == 1)
		add_child(piece)
		pieces.append(piece)
		if i % PIECES_PER_FRAME == PIECES_PER_FRAME - 1:
			progress_changed.emit(i + 1, layout.pieces.size())
			await get_tree().process_frame
	build_ms = (Time.get_ticks_usec() - t0) / 1000.0
	restyle()
	progress_changed.emit(layout.pieces.size(), layout.pieces.size())
	built.emit(layout)


## Synchronous build, for tools and tests.
func build_now(p_layout: TrackLayout) -> void:
	clear()
	layout = p_layout
	var t0 := Time.get_ticks_usec()
	var section := 0
	for i in layout.pieces.size():
		var spec: PieceSpec = layout.pieces[i]
		if spec.family == "obstacle":
			section += 1
		var piece := PieceBuilder.build(spec, i, section % 2 == 1)
		add_child(piece)
		pieces.append(piece)
	build_ms = (Time.get_ticks_usec() - t0) / 1000.0
	restyle()


var _styled := false


func _on_style_changed() -> void:
	style.clear_cache()
	restyle()


## Applies the style to every built piece (or puts the plain materials back).
func restyle() -> void:
	if layout == null or pieces.is_empty():
		return
	if style == null and not _styled:
		return
	_styled = style != null
	var use: TrackStyle = null
	if style != null:
		use = style.resolved(layout.track_seed)
	var section := 0
	for i in pieces.size():
		var spec: PieceSpec = layout.pieces[i]
		if spec.family == "obstacle":
			section += 1
		_restyle_node(pieces[i], use, section)


func _restyle_node(node: Node, use: TrackStyle, section: int) -> void:
	for child in node.get_children():
		var gi := child as GeometryInstance3D
		if gi != null and gi.material_override != null:
			if not gi.has_meta("track_color"):
				var found := TrackMaterials.name_of(gi.material_override)
				if found != "":
					gi.set_meta("track_color", found)
			if gi.has_meta("track_color"):
				var key: String = gi.get_meta("track_color")
				if use == null or TrackMaterials.COLORS.get(key, Color.WHITE).a < 1.0:
					gi.material_override = TrackMaterials.get_material(key)
				else:
					gi.material_override = use.material_for(key, section, layout.track_seed)
		_restyle_node(child, use, section)
