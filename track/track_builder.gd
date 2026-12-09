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
