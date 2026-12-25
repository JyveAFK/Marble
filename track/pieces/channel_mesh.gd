class_name ChannelMesh
extends RefCounted
## Sweeps the U-shaped channel cross-section along a TrackPath into a render mesh and a
## coarser set of collision faces.

const ARC_SEGMENTS := 5
const COLLISION_ARC_SEGMENTS := 2


## Closed cross-section loop in (right, up) coordinates: inner surface from the left wall
## top, across the floor, up to the right wall top, then the outside back round.
static func profile(hw: float, left_wall: bool, right_wall: bool, arc_segments: int) -> PackedVector2Array:
	var h := TrackConst.WALL_HEIGHT
	var t := TrackConst.WALL_THICKNESS
	var ft := TrackConst.FLOOR_THICKNESS
	var rc := minf(TrackConst.CORNER_RADIUS, hw * 0.5)
	var pts := PackedVector2Array()
	if left_wall:
		pts.append(Vector2(-hw, h))
		for i in arc_segments + 1:
			var a := PI + (PI * 0.5) * float(i) / float(arc_segments)
			pts.append(Vector2(-hw + rc + TrackMath.cos(a) * rc, rc + TrackMath.sin(a) * rc))
	else:
		pts.append(Vector2(-hw, 0.0))
	if right_wall:
		for i in arc_segments + 1:
			var a := PI * 1.5 + (PI * 0.5) * float(i) / float(arc_segments)
			pts.append(Vector2(hw - rc + TrackMath.cos(a) * rc, rc + TrackMath.sin(a) * rc))
		pts.append(Vector2(hw, h))
		pts.append(Vector2(hw + t, h))
		pts.append(Vector2(hw + t, -ft))
	else:
		pts.append(Vector2(hw, 0.0))
		pts.append(Vector2(hw, -ft))
	if left_wall:
		pts.append(Vector2(-hw - t, -ft))
		pts.append(Vector2(-hw - t, h))
	else:
		pts.append(Vector2(-hw, -ft))
	return pts


## Index in profile() of the last point of the channel's inside surface (the right wall
## top, or the floor's right edge when there's no right wall). Points 0..this run from the
## left wall top across the floor.
static func inner_last_index(left_wall: bool, right_wall: bool, arc_segments: int) -> int:
	var n_left := 1 + (arc_segments + 1 if left_wall else 0)
	var n_right := arc_segments + 2 if right_wall else 1
	return n_left + n_right - 1


## Per profile point: the average of the two neighbouring edge normals (only meaningful
## for points strictly inside 0..inner_last).
static func _smooth_normals(prof: PackedVector2Array, inner_last: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(prof.size())
	for k in range(1, inner_last):
		var e0 := prof[k] - prof[k - 1]
		var e1 := prof[k + 1] - prof[k]
		var n := Vector2(-e0.y, e0.x).normalized() + Vector2(-e1.y, e1.x).normalized()
		out[k] = n.normalized() if n.length_squared() > 1e-8 else Vector2(-e1.y, e1.x).normalized()
	return out


## Returns {"mesh": ArrayMesh, "faces": PackedVector3Array}.
static func build(path: TrackPath, left_wall := true, right_wall := true, ring_step := 0.5) -> Dictionary:
	var stride := maxi(1, roundi(ring_step / TrackConst.SAMPLE_STEP))
	var rings: Array[int] = []
	var i := 0
	while i < path.size() - 1:
		rings.append(i)
		i += stride
	rings.append(path.size() - 1)

	var inner_last := inner_last_index(left_wall, right_wall, ARC_SEGMENTS)
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	var faces := PackedVector3Array()
	var prev_ring := PackedVector3Array()
	var prev_col := PackedVector3Array()
	for r in rings.size():
		var idx := rings[r]
		var pos := path.points[idx]
		var right := path.right_at(idx)
		var up := path.up_at(idx)
		var hw := path.half_widths[idx]
		var prof := profile(hw, left_wall, right_wall, ARC_SEGMENTS)
		var m := prof.size()
		var vn := _smooth_normals(prof, inner_last)
		# Render mesh: each profile edge gets its own pair of vertices. The inside of the
		# channel (walls, rounded corners, floor) shares smoothed normals so its facets don't
		# show; the wall tops and the outside keep crisp edges.
		var ring := PackedVector3Array()
		for j in m:
			var p2 := prof[j]
			ring.append(pos + right * p2.x + up * p2.y)
		if r > 0:
			for j in m:
				var j2 := (j + 1) % m
				var e := prof[j2] - prof[j]
				var n2 := Vector2(-e.y, e.x).normalized()
				var na := n2
				var nb := n2
				if j < inner_last:
					if j > 0:
						na = vn[j]
					if j2 < inner_last:
						nb = vn[j2]
				var pr := path.right_at(rings[r - 1])
				var pu := path.up_at(rings[r - 1])
				var n0a := (pr * na.x + pu * na.y).normalized()
				var n0b := (pr * nb.x + pu * nb.y).normalized()
				var n1a := (right * na.x + up * na.y).normalized()
				var n1b := (right * nb.x + up * nb.y).normalized()
				var base := verts.size()
				verts.append_array([prev_ring[j], prev_ring[j2], ring[j], ring[j2]])
				normals.append_array([n0a, n0b, n1a, n1b])
				indices.append_array([base, base + 2, base + 1, base + 1, base + 2, base + 3])
		prev_ring = ring
		# Collision: coarser profile, rings every other step.
		var cprof := profile(hw, left_wall, right_wall, COLLISION_ARC_SEGMENTS)
		var cring := PackedVector3Array()
		for p2 in cprof:
			cring.append(pos + right * p2.x + up * p2.y)
		if r > 0:
			var cm := cprof.size()
			for j in cm:
				var j2 := (j + 1) % cm
				faces.append_array([prev_col[j], cring[j], prev_col[j2], prev_col[j2], cring[j], cring[j2]])
		prev_col = cring

	# Cap both ends of the swept profile, so a channel end never shows the hollow inside
	# of its walls and floor.
	_cap(path, 0, profile(path.half_widths[0], left_wall, right_wall, ARC_SEGMENTS), -path.tangents[0], verts, normals, indices)
	var last := path.size() - 1
	_cap(path, last, profile(path.half_widths[last], left_wall, right_wall, ARC_SEGMENTS), path.tangents[last], verts, normals, indices)

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return {"mesh": mesh, "faces": faces}


static func _cap(path: TrackPath, i: int, prof: PackedVector2Array, n: Vector3,
		verts: PackedVector3Array, normals: PackedVector3Array, indices: PackedInt32Array) -> void:
	var tri := Geometry2D.triangulate_polygon(prof)
	if tri.is_empty():
		return
	var base := verts.size()
	var pos := path.points[i]
	var right := path.right_at(i)
	var up := path.up_at(i)
	for p2 in prof:
		verts.append(pos + right * p2.x + up * p2.y)
		normals.append(n)
	for k in tri:
		indices.append(base + k)


## Funnel bowl: gently inclined outer ring, cone down to the hole, rim wall. Older specs
## (no "mouth_y") have the bowl level with the chute and a gap in the wall for it; newer
## ones sit below the chute's end, so the wall runs all the way round, just under it.
## Off: funnel collision uses every drawn ring, top and underside (--heavy_funnel, for
## comparing).
static var light_funnel_collision := true


static func funnel(part: Dictionary) -> Dictionary:
	var c: Vector3 = part.center
	var rim: float = part.rim_radius
	var rp: float = part.path_radius
	var rh: float = part.hole_radius
	var k: float = part.slope
	var y0: float = part.rim_y
	var ring_k: float = float(part.get("ring_slope", 0.0))
	var dropped := part.has("mouth_y")
	var ft := TrackConst.FLOOR_THICKNESS
	var segs := 64
	var radii := PackedFloat32Array()
	var steps := 10
	for i in steps + 1:
		radii.append(lerpf(rh, rp, float(i) / float(steps)))
	radii.append(rim)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := PackedVector3Array()
	var floor_y := func(r: float) -> float:
		return y0 - k * maxf(rp - r, 0.0) + ring_k * maxf(r - rp, 0.0)
	for s in segs:
		var a0 := TAU * float(s) / float(segs)
		var a1 := TAU * float(s + 1) / float(segs)
		var d0 := Vector3(TrackMath.cos(a0), 0, TrackMath.sin(a0))
		var d1 := Vector3(TrackMath.cos(a1), 0, TrackMath.sin(a1))
		for i in radii.size() - 1:
			var ra := radii[i]
			var rb := radii[i + 1]
			var ya: float = floor_y.call(ra)
			var yb: float = floor_y.call(rb)
			var q := [c + d0 * ra + Vector3.UP * (ya - c.y), c + d1 * ra + Vector3.UP * (ya - c.y),
				c + d0 * rb + Vector3.UP * (yb - c.y), c + d1 * rb + Vector3.UP * (yb - c.y)]
			var slope_n := Vector3(-k if rb <= rp else -ring_k, 1.0, 0.0).normalized()
			var n0 := (d0 * slope_n.x + Vector3.UP * slope_n.y).normalized()
			var n1 := (d1 * slope_n.x + Vector3.UP * slope_n.y).normalized()
			_quad(st, q[0], q[1], q[2], q[3], n0, n1, n0, n1)
			var down := Vector3.DOWN * ft
			_quad(st, q[0] + down, q[2] + down, q[1] + down, q[3] + down, -n0, -n0, -n1, -n1)
			if not light_funnel_collision:
				faces.append_array([q[0], q[2], q[1], q[1], q[2], q[3]])
				faces.append_array([q[0] + down, q[1] + down, q[2] + down, q[1] + down, q[3] + down, q[2] + down])
			if i == 0:
				# The hole's edge: a band joining the bowl's top to its underside, facing
				# into the hole, so there's no gap between the two surfaces.
				var e0 := q[0] as Vector3
				var e1 := q[1] as Vector3
				_quad(st, e0, e0 + down, e1, e1 + down, -d0, -d0, -d1, -d1)
				faces.append_array([e0, e1, e0 + down, e1, e1 + down, e0 + down])
		# Collision: the cone and the ring are straight in r, so a few wide bands give the
		# same surface as the drawn rings with far fewer triangles (a pack of marbles in
		# the bowl touches fewer of them). The underside is kept too, so a marble that
		# lands hard can't tunnel through a single layer.
		var cr := PackedFloat32Array([rh, lerpf(rh, rp, 0.5), rp, rim]) if light_funnel_collision \
				else PackedFloat32Array()
		for i in maxi(0, cr.size() - 1):
			var ya: float = floor_y.call(cr[i])
			var yb: float = floor_y.call(cr[i + 1])
			var a0p := Vector3(c.x, ya, c.z) + d0 * cr[i]
			var a1p := Vector3(c.x, ya, c.z) + d1 * cr[i]
			var b0p := Vector3(c.x, yb, c.z) + d0 * cr[i + 1]
			var b1p := Vector3(c.x, yb, c.z) + d1 * cr[i + 1]
			faces.append_array([a0p, b0p, a1p, a1p, b0p, b1p])
			var dn := Vector3.DOWN * ft
			faces.append_array([a0p + dn, a1p + dn, b0p + dn, a1p + dn, b1p + dn, b0p + dn])
	var lo := y0 - ft
	var top: float = floor_y.call(rim) + TrackConst.WALL_HEIGHT
	var a_start: float = part.gap_to
	var a_end: float = float(part.gap_from) + TAU
	a_end = a_start + wrapf(a_end - a_start, 0.0, TAU)
	if dropped:
		# Full circle, topped just under the chute floor where the chute passes over it.
		top = minf(top, float(part.mouth_y) - ft)
		a_end = a_start + TAU
	var wsegs := maxi(8, ceili((a_end - a_start) / (TAU / float(segs))))
	var ring_pt := func(a: float, r: float, y: float) -> Vector3:
		return Vector3(c.x + TrackMath.cos(a) * r, y, c.z + TrackMath.sin(a) * r)
	for s in wsegs:
		var a0 := lerpf(a_start, a_end, float(s) / float(wsegs))
		var a1 := lerpf(a_start, a_end, float(s + 1) / float(wsegs))
		var d0 := Vector3(TrackMath.cos(a0), 0, TrackMath.sin(a0))
		for off in [0.0, TrackConst.WALL_THICKNESS]:
			var r: float = rim + off
			var p00: Vector3 = ring_pt.call(a0, r, lo)
			var p01: Vector3 = ring_pt.call(a1, r, lo)
			var p10: Vector3 = ring_pt.call(a0, r, top)
			var p11: Vector3 = ring_pt.call(a1, r, top)
			var nn := -d0 if off == 0.0 else d0
			_quad(st, p00, p01, p10, p11, nn, nn, nn, nn)
			faces.append_array([p00, p10, p01, p01, p10, p11])
		var t0: Vector3 = ring_pt.call(a0, rim, top)
		var t1: Vector3 = ring_pt.call(a1, rim, top)
		var t2: Vector3 = ring_pt.call(a0, rim + TrackConst.WALL_THICKNESS, top)
		var t3: Vector3 = ring_pt.call(a1, rim + TrackConst.WALL_THICKNESS, top)
		_quad(st, t0, t1, t2, t3, Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP)
	if not dropped:
		# Close both wall ends.
		for a in [a_start, a_end]:
			var tn := Vector3(-TrackMath.sin(a), 0, TrackMath.cos(a))
			var q0: Vector3 = ring_pt.call(a, rim, lo)
			var q1: Vector3 = ring_pt.call(a, rim + TrackConst.WALL_THICKNESS, lo)
			var q2: Vector3 = ring_pt.call(a, rim, top)
			var q3: Vector3 = ring_pt.call(a, rim + TrackConst.WALL_THICKNESS, top)
			_quad(st, q0, q1, q2, q3, tn, tn, tn, tn)
	st.index()
	return {"mesh": st.commit(), "faces": faces}


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		na: Vector3, nb: Vector3, nc: Vector3, nd: Vector3) -> void:
	for v in [[a, na], [c, nc], [b, nb], [b, nb], [c, nc], [d, nd]]:
		st.set_normal(v[1])
		st.add_vertex(v[0])
