class_name TrackLayout
extends RefCounted
## Output of the generator: the ordered list of placed pieces plus summary numbers.

var track_seed := 0
var length_minutes := 0.0
var target_time := 0.0
var pieces: Array = []
var ok := true
var error := ""
var backtracks := 0
## Candidate pieces thrown away (overlap, or too long for the time left).
var rejections := 0
var gen_ms := 0.0
var obstacle_weights := {}


func est_time() -> float:
	var t := 0.0
	for p in pieces:
		t += p.est_time
	return t


func total_length() -> float:
	var l := 0.0
	for p in pieces:
		l += p.length
	return l


func total_drop() -> float:
	if pieces.is_empty():
		return 0.0
	return pieces[0].entry_pos.y - pieces[pieces.size() - 1].exit_pos.y


func obstacle_counts() -> Dictionary:
	var counts := {}
	for k in ObstacleBuilder.KINDS:
		counts[k] = 0
	for p in pieces:
		if p.family == "obstacle":
			counts[p.kind] = int(counts.get(p.kind, 0)) + 1
	return counts


func curve_counts() -> Dictionary:
	var counts := {}
	for p in pieces:
		if p.family == "curve":
			counts[p.kind] = counts.get(p.kind, 0) + 1
	return counts


## Hash of every centerline point, rounded to a millimetre. Equal seeds must give equal checksums.
func checksum() -> int:
	var parts := PackedStringArray()
	for p in pieces:
		parts.append(p.kind)
		for path in p.all_paths():
			for pt in path.points:
				parts.append("%d,%d,%d" % [roundi(pt.x * 1000.0), roundi(pt.y * 1000.0), roundi(pt.z * 1000.0)])
	return hash("|".join(parts))


## One continuous centerline through every piece's main path (for cameras and progress).
func main_path() -> TrackPath:
	var path := TrackPath.new()
	for p in pieces:
		path.append_path(p.path)
	return path


func bounds() -> AABB:
	var box := AABB()
	var first := true
	for p in pieces:
		for pt in p.path.points:
			if first:
				box = AABB(pt, Vector3.ZERO)
				first = false
			else:
				box = box.expand(pt)
	return box
