class_name TrackPath
extends RefCounted
## A sampled centerline: points on the channel floor, unit tangents, bank angles and
## the channel's inner half width at each sample.

var points := PackedVector3Array()
var tangents := PackedVector3Array()
var banks := PackedFloat32Array()
var half_widths := PackedFloat32Array()

var _dists := PackedFloat32Array()
var _rights := PackedVector3Array()
var _ups := PackedVector3Array()


func size() -> int:
	return points.size()


func add(p: Vector3, t: Vector3, bank: float = 0.0, hw: float = TrackConst.CHANNEL_HALF_WIDTH) -> void:
	points.append(p)
	tangents.append(t.normalized())
	banks.append(bank)
	half_widths.append(hw)
	_invalidate()


func _invalidate() -> void:
	_dists = PackedFloat32Array()
	_rights = PackedVector3Array()
	_ups = PackedVector3Array()


func first() -> Vector3:
	return points[0]


func last() -> Vector3:
	return points[points.size() - 1]


func distances() -> PackedFloat32Array:
	if _dists.size() != points.size():
		_dists.resize(points.size())
		var d := 0.0
		for i in points.size():
			if i > 0:
				d += points[i].distance_to(points[i - 1])
			_dists[i] = d
	return _dists


func length() -> float:
	var d := distances()
	return d[d.size() - 1] if d.size() > 0 else 0.0


func _compute_frames() -> void:
	var n := points.size()
	_rights.resize(n)
	_ups.resize(n)
	var prev_r := Vector3(0, 0, 1)
	for i in n:
		var t := tangents[i]
		var r := t.cross(Vector3.UP)
		if r.length() < 0.05:
			r = prev_r - t * t.dot(prev_r)
		r = r.normalized()
		prev_r = r
		var u := r.cross(t).normalized()
		var b := banks[i]
		_ups[i] = u * TrackMath.cos(b) + r * TrackMath.sin(b)
		_rights[i] = r * TrackMath.cos(b) - u * TrackMath.sin(b)


func right_at(i: int) -> Vector3:
	if _rights.size() != points.size():
		_compute_frames()
	return _rights[i]


func up_at(i: int) -> Vector3:
	if _ups.size() != points.size():
		_compute_frames()
	return _ups[i]


## Interpolated frame at distance s along the path.
func sample(s: float) -> Dictionary:
	var d := distances()
	var n := points.size()
	s = clampf(s, 0.0, d[n - 1])
	var lo := 0
	var hi := n - 1
	while hi - lo > 1:
		var mid := (lo + hi) >> 1
		if d[mid] <= s:
			lo = mid
		else:
			hi = mid
	var seg := d[hi] - d[lo]
	var f := 0.0 if seg <= 0.0 else (s - d[lo]) / seg
	return {
		"pos": points[lo].lerp(points[hi], f),
		"tangent": tangents[lo].lerp(tangents[hi], f).normalized(),
		"up": up_at(lo).lerp(up_at(hi), f).normalized(),
		"right": right_at(lo).lerp(right_at(hi), f).normalized(),
		"half_width": lerpf(half_widths[lo], half_widths[hi], f),
	}


## Transform (position, basis) at distance s: x = tangent, y = up, z = right.
func xform_at(s: float, lift: float = 0.0) -> Transform3D:
	var f := sample(s)
	var t: Vector3 = f.tangent
	var u: Vector3 = f.up
	var r: Vector3 = f.right
	return Transform3D(Basis(t, u, r), f.pos + u * lift)


func transformed(xf: Transform3D) -> TrackPath:
	var p := TrackPath.new()
	p.points.resize(points.size())
	p.tangents.resize(points.size())
	for i in points.size():
		p.points[i] = xf * points[i]
		p.tangents[i] = (xf.basis * tangents[i]).normalized()
	p.banks = banks.duplicate()
	p.half_widths = half_widths.duplicate()
	return p


func copy() -> TrackPath:
	return transformed(Transform3D.IDENTITY)


## Appends another path; drops its first sample when it repeats our last one.
func append_path(other: TrackPath) -> void:
	var start := 0
	if size() > 0 and other.size() > 0 and other.points[0].distance_to(last()) < 1e-4:
		start = 1
	for i in range(start, other.size()):
		points.append(other.points[i])
		tangents.append(other.tangents[i])
		banks.append(other.banks[i])
		half_widths.append(other.half_widths[i])
	_invalidate()


func slice(from_s: float, to_s: float) -> TrackPath:
	var d := distances()
	var p := TrackPath.new()
	for i in points.size():
		if d[i] >= from_s - 1e-5 and d[i] <= to_s + 1e-5:
			p.add(points[i], tangents[i], banks[i], half_widths[i])
	return p


## Rebuilds the tangents from point differences, keeping the given end tangents.
func recompute_tangents(first_t: Vector3 = Vector3.ZERO, last_t: Vector3 = Vector3.ZERO) -> void:
	var n := points.size()
	for i in n:
		var a := points[maxi(i - 1, 0)]
		var b := points[mini(i + 1, n - 1)]
		tangents[i] = (b - a).normalized()
	if first_t != Vector3.ZERO:
		tangents[0] = first_t.normalized()
	if last_t != Vector3.ZERO:
		tangents[n - 1] = last_t.normalized()
	_invalidate()


## Evenly respaced copy with spacing no larger than step.
func resampled(step: float = TrackConst.SAMPLE_STEP) -> TrackPath:
	var d := distances()
	var total := length()
	var n := maxi(1, ceili(total / step - 1e-6))
	var out := TrackPath.new()
	var j := 0
	for k in n + 1:
		var s := total * float(k) / float(n)
		while j < points.size() - 2 and d[j + 1] < s:
			j += 1
		var seg := d[j + 1] - d[j]
		var f := 0.0 if seg <= 0.0 else clampf((s - d[j]) / seg, 0.0, 1.0)
		out.points.append(points[j].lerp(points[j + 1], f))
		out.tangents.append(tangents[j].lerp(tangents[j + 1], f).normalized())
		out.banks.append(lerpf(banks[j], banks[j + 1], f))
		out.half_widths.append(lerpf(half_widths[j], half_widths[j + 1], f))
	out.points[0] = points[0]
	out.tangents[0] = tangents[0]
	out.points[n] = points[points.size() - 1]
	out.tangents[n] = tangents[tangents.size() - 1]
	return out
