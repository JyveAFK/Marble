class_name SampleHash
extends RefCounted
## Spatial hash of track samples used to keep pieces from overlapping. Each sample is a
## vertical capsule (centre, radius, y range) tagged with its piece and track progress.

const CELL := 6.0

var px := PackedFloat32Array()
var pz := PackedFloat32Array()
var ylo := PackedFloat32Array()
var yhi := PackedFloat32Array()
var rad := PackedFloat32Array()
var prog := PackedFloat32Array()
var piece := PackedInt32Array()
var self_check := PackedByteArray()
var keys: Array[Vector2i] = []
var cells := {}
var max_rad := 0.0


func count() -> int:
	return px.size()


func _key(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / CELL), floori(z / CELL))


func add(x: float, z: float, lo: float, hi: float, r: float, progress: float, piece_index: int, check_self: bool) -> void:
	var id := px.size()
	px.append(x)
	pz.append(z)
	ylo.append(lo)
	yhi.append(hi)
	rad.append(r)
	prog.append(progress)
	piece.append(piece_index)
	self_check.append(1 if check_self else 0)
	var k := _key(x, z)
	keys.append(k)
	if not cells.has(k):
		cells[k] = []
	cells[k].append(id)
	max_rad = maxf(max_rad, r)


## Removes every sample with id >= n (samples are only ever removed from the end).
func truncate(n: int) -> void:
	for id in range(px.size() - 1, n - 1, -1):
		var arr: Array = cells[keys[id]]
		arr.pop_back()
	px.resize(n)
	pz.resize(n)
	ylo.resize(n)
	yhi.resize(n)
	rad.resize(n)
	prog.resize(n)
	piece.resize(n)
	self_check.resize(n)
	keys.resize(n)


## Adds the overlap samples for a placed piece: every channel part (about every metre)
## plus its extra bounds volumes.
func add_piece(spec: PieceSpec, piece_index: int) -> void:
	var check_self := spec.family == "curve"
	var main := spec.path
	for part in spec.parts:
		if part.type != "channel":
			continue
		var p: TrackPath = part.path
		var offset := 0.0
		if p != main:
			offset = _nearest_distance(main, p.first())
		var d := p.distances()
		var stride := maxi(1, roundi(1.0 / TrackConst.SAMPLE_STEP))
		var i := 0
		while i < p.size():
			_add_path_sample(p, i, spec.start_progress + offset + d[i], piece_index, check_self)
			if i == p.size() - 1:
				break
			i = mini(i + stride, p.size() - 1)
	for b in spec.bounds:
		add(b.pos.x, b.pos.z, b.ylo, b.yhi, b.radius, spec.start_progress + float(b.get("progress", 0.0)), piece_index, false)


func _add_path_sample(p: TrackPath, i: int, progress: float, piece_index: int, check_self: bool) -> void:
	var pt := p.points[i]
	var hw := p.half_widths[i]
	var tilt := hw * absf(TrackMath.sin(p.banks[i]))
	add(pt.x, pt.z, pt.y - TrackConst.BODY_BELOW - tilt, pt.y + TrackConst.BODY_ABOVE + tilt,
		hw + TrackConst.WALL_THICKNESS, progress, piece_index, check_self)


static func _nearest_distance(path: TrackPath, q: Vector3) -> float:
	var best := INF
	var best_i := 0
	for i in path.size():
		var dd := path.points[i].distance_squared_to(q)
		if dd < best:
			best = dd
			best_i = i
	return path.distances()[best_i]


func _conflicts(a: int, b: int) -> bool:
	if piece[a] == piece[b] and (self_check[a] == 0 or self_check[b] == 0):
		return false
	if absf(prog[a] - prog[b]) < TrackConst.ADJACENT_EXCLUSION:
		return false
	var dx := px[a] - px[b]
	var dz := pz[a] - pz[b]
	var rr := rad[a] + rad[b] + TrackConst.HORIZONTAL_MARGIN
	if dx * dx + dz * dz >= rr * rr:
		return false
	var gap := maxf(ylo[a] - yhi[b], ylo[b] - yhi[a])
	return gap < TrackConst.VERTICAL_GAP


## Checks samples with id >= from_id against everything. Returns [] or [a, b].
func find_conflict(from_id: int) -> Array:
	for a in range(from_id, px.size()):
		var reach := rad[a] + max_rad + TrackConst.HORIZONTAL_MARGIN
		var k0 := _key(px[a] - reach, pz[a] - reach)
		var k1 := _key(px[a] + reach, pz[a] + reach)
		for cx in range(k0.x, k1.x + 1):
			for cz in range(k0.y, k1.y + 1):
				var arr = cells.get(Vector2i(cx, cz))
				if arr == null:
					continue
				for b in arr:
					if b == a or (b >= from_id and b < a):
						continue
					if _conflicts(a, b):
						return [a, b]
	return []
