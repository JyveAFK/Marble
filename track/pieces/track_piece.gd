class_name TrackPiece
extends Node3D
## One placed curve or obstacle piece. Every piece exposes the same contract, whatever
## its shape, so the race systems never need to know which kind it is.

## Where marbles enter and leave: -Z is the direction of travel, +Y the track's up.
var entry: Marker3D
var exit: Marker3D
## Path a marble follows through the piece (world space; tilt = bank).
var centerline: Curve3D
## Every alternative route through the piece (toggle switches, crossovers).
var routes: Array[Curve3D] = []
## Height lost from entry to exit. Always positive.
var drop := 0.0
## Expected traversal time at nominal speed (seconds).
var est_time := 0.0
## Rough volumes used to reject overlapping placements.
var bounds: Array[AABB] = []
## Channel width at entry and exit.
var width := TrackConst.CHANNEL_HALF_WIDTH * 2.0
## Preferred camera framing for this piece ("", "overhead", "side", "high", "start").
var camera_hint := ""
var kind := ""
var family := ""
## Distance along the whole track where this piece starts.
var start_progress := 0.0
var length := 0.0
var params := {}
## The generator's data for this piece (sampled centerlines), used by the race systems.
var spec: PieceSpec
## The switch on toggle and three-way pieces, else null.
var route_switch: RouteSwitch


func setup(p_spec: PieceSpec) -> void:
	spec = p_spec
	kind = spec.kind
	family = spec.family
	drop = spec.drop
	est_time = spec.est_time
	camera_hint = spec.camera_hint
	start_progress = spec.start_progress
	length = spec.length
	params = spec.params
	entry = _marker("Entry", spec.path, 0)
	exit = _marker("Exit", spec.path, spec.path.size() - 1)
	centerline = to_curve(spec.path)
	for r in spec.all_paths():
		routes.append(to_curve(r))
	for part in spec.parts:
		if part.type == "channel":
			var box := AABB(part.path.first(), Vector3.ZERO)
			for pt in part.path.points:
				box = box.expand(pt)
			bounds.append(box.grow(TrackConst.OUTER_HALF_WIDTH))
	for b in spec.bounds:
		bounds.append(AABB(Vector3(b.pos.x - b.radius, b.ylo, b.pos.z - b.radius),
			Vector3(b.radius * 2.0, b.yhi - b.ylo, b.radius * 2.0)))


func _marker(marker_name: String, path: TrackPath, i: int) -> Marker3D:
	var m := Marker3D.new()
	m.name = marker_name
	var t := path.tangents[i]
	var u := path.up_at(i)
	var r := path.right_at(i)
	m.transform = Transform3D(Basis(r, u, -t), path.points[i])
	add_child(m)
	return m


static func to_curve(path: TrackPath) -> Curve3D:
	var c := Curve3D.new()
	c.bake_interval = TrackConst.SAMPLE_STEP
	var d := path.distances()
	var last := -INF
	for i in path.size():
		if d[i] - last >= 1.0 or i == path.size() - 1:
			c.add_point(path.points[i])
			c.set_point_tilt(c.point_count - 1, path.banks[i])
			last = d[i]
	return c


## Race progress of a world position on this piece (start_progress + closest offset).
func progress_of(world_pos: Vector3) -> float:
	return start_progress + centerline.get_closest_offset(world_pos)
