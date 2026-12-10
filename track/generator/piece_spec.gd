class_name PieceSpec
extends RefCounted
## Pure data for one placed piece: what the generator decided, before any nodes exist.
## Obstacle builders fill a spec in local space (entry at the origin, heading +X),
## then apply_transform() moves it into the world.

var kind := ""
## "gate" (start/finish), "curve" or "obstacle".
var family := ""
var params := {}

var entry_pos := Vector3.ZERO
var entry_heading := 0.0
var exit_pos := Vector3.ZERO
var exit_heading := 0.0

## Main centerline, entry to exit. For multi-route pieces this is routes[0].
var path: TrackPath
## Every alternative full route, entry to exit (empty for single-route pieces).
var routes: Array = []
## Geometry descriptions, consumed by PieceBuilder. Each is a Dictionary with a "type".
var parts: Array = []
## Extra overlap volumes: {"pos": Vector3, "radius": float, "ylo": float, "yhi": float}
var bounds: Array = []

var length := 0.0
var drop := 0.0
var est_time := 0.0
var camera_hint := ""
## Distance along the whole track where this piece starts.
var start_progress := 0.0
## Generator bookkeeping, restored when backtracking.
var gen_state := {}


func all_paths() -> Array:
	return routes if routes.size() > 0 else [path]


func add_channel(p: TrackPath, color: String, left_wall := true, right_wall := true, role := "channel") -> void:
	parts.append({"type": "channel", "path": p, "color": color, "left_wall": left_wall, "right_wall": right_wall, "role": role})


func add_box(xf: Transform3D, size: Vector3, color: String, role := "box") -> void:
	parts.append({"type": "box", "xform": xf, "size": size, "color": color, "role": role})


## Fills length/drop/exit from the main path. Call before apply_transform.
func finish_local(exit_local_heading: float) -> void:
	length = path.length()
	drop = path.first().y - path.last().y
	exit_pos = path.last()
	exit_heading = exit_local_heading


func apply_transform(xf: Transform3D, heading_delta: float) -> void:
	path = path.transformed(xf)
	var new_routes := []
	for r in routes:
		new_routes.append(r.transformed(xf))
	routes = new_routes
	if routes.size() > 0:
		path = routes[0]
	for part in parts:
		match part.type:
			"channel":
				part.path = part.path.transformed(xf)
			"box", "area", "marker":
				part.xform = xf * part.xform
			"pegs":
				var items := []
				for it in part.items:
					items.append([xf * it[0], (xf.basis * it[1]).normalized()])
				part.items = items
			"funnel":
				part.center = xf * part.center
				# Rotation is only ever about Y, so heights just shift by the origin.
				part.rim_y += xf.origin.y
				if part.has("mouth_y"):
					part.mouth_y += xf.origin.y
				part.gap_from += heading_delta
				part.gap_to += heading_delta
			"switch":
				var arr := []
				for g in part.triggers:
					arr.append(xf * g)
				part.triggers = arr
			"ridges", "pinball", "flippers":
				var moved := []
				for it in part.items:
					moved.append(xf * it)
				part.items = moved
	for b in bounds:
		b.pos = xf * b.pos
		b.ylo += xf.origin.y
		b.yhi += xf.origin.y
	entry_pos = xf * entry_pos
	exit_pos = xf * exit_pos
	entry_heading = TrackConst.wrap_angle(entry_heading + heading_delta)
	exit_heading = TrackConst.wrap_angle(exit_heading + heading_delta)


## Places a locally built spec at a world connector.
func place(at: Vector3, heading: float) -> void:
	apply_transform(Transform3D(Basis(Vector3.UP, -heading), at), heading)


func translate(offset: Vector3) -> void:
	apply_transform(Transform3D(Basis.IDENTITY, offset), 0.0)
