class_name Flipper
extends Node3D
## One pinball flipper in a flipper bay (Pinball mode). The node sits on the hinge, in the
## board's frame (X down the board, Y up, Z to the track's right). The arm reaches in
## toward the centre gap and down the board at rest; fire() swings it up the board fast,
## holds, then lets it fall back.
##
## The arm is always solid, so marbles can't roll through it. A fast kinematic arm would
## fling marbles off the track if the physics engine resolved the hit, so the flip does the
## hit itself: every marble in the arm's sweep gets a hard kick back up the board (harder
## toward the tip, like a real flipper), angled across to the other side, and ignores the
## arm for a moment so the arm can't push it a second time.
##
## A bay the player's marble has already passed is switched off (Race skips it).

const GROUP := "flippers"
## Arm swing up the board from straight across (degrees), and swing speeds (rad/s).
const UP_DEG := 25.0
const SWING_UP := 20.0
const SWING_DOWN := 4.0
## Seconds the arm stays up after a flip.
const HOLD := 0.18
## Arm thickness (capsule radius) and the height of its centre above the floor.
const RADIUS := 0.14
const LIFT := 0.15
## Sideways share of the kick (toward the far side of the table).
const KICK_ACROSS := 0.35
## A marble isn't kicked again by the same flipper within this many seconds.
const COOLDOWN := 0.25
## Kick strength at the hinge and at the tip, as a share of kick_speed.
const KICK_HINGE := 0.8
const KICK_TIP := 1.1
## Seconds a kicked marble ignores the arm (longer while it still overlaps it).
const PASS_TIME := 0.15
## Speed cap (x kick_speed) for marbles near the arm, a safety net against fling-offs.
const MAX_SPEED := 1.4
## Upward speed cap (m/s, off the board) for marbles near the arm, so a hit never lifts
## a marble over the side walls.
const MAX_LIFT_SPEED := 1.0

## Speed (m/s) a flip gives a marble back up the board (Race.flipper_kick sets it).
static var kick_speed := 5.0
## Prints when a marble near an arm is going far over the speed cap (Race --report).
static var debug_spikes := false

## -1 = left side of the track (A), +1 = right (D).
var side := -1.0
var length := 1.4
var rest := 0.5
## Index of the track piece (bay) this flipper is in.
var piece_index := -1
## False once the player's marble is past this bay: fire() does nothing.
var active := true
var _arm: AnimatableBody3D
var _zone: Area3D
## Marble instance id -> [marble, seconds left ignoring the arm].
var _passing := {}
var _angle := 0.0
var _hold := 0.0
var _swinging_up := false
var _last := {}
## Physics seconds since this flipper was built (game time, so the kick cooldown holds
## at any speed, including fast headless test runs).
var _time := 0.0


static func create(frame: Transform3D, p_side: float, p_length: float, p_rest: float, mat: Material) -> Flipper:
	var f := Flipper.new()
	f.transform = frame
	f.side = p_side
	f.length = p_length
	f.rest = p_rest
	f._angle = p_rest
	f._build(mat)
	return f


func _build(mat: Material) -> void:
	add_to_group(GROUP)
	_arm = AnimatableBody3D.new()
	_arm.name = "Arm"
	_arm.sync_to_physics = true
	add_child(_arm)
	# Along the arm = inward, -side * Z; the capsule's axis is its local Y.
	var along := Basis(Vector3.RIGHT, -side * PI * 0.5)
	var center := Transform3D(along, Vector3(0, LIFT, -side * length * 0.5))
	var cap := CapsuleShape3D.new()
	cap.radius = RADIUS
	cap.height = length + RADIUS * 2.0
	var cs := CollisionShape3D.new()
	cs.shape = cap
	cs.transform = center
	cs.set_meta("sfx", "diverter")
	_arm.add_child(cs)
	var mesh := CapsuleMesh.new()
	mesh.radius = RADIUS
	mesh.height = length + RADIUS * 2.0
	mesh.radial_segments = 16
	mesh.rings = 4
	var mi := MeshInstance3D.new()
	mi.name = "Mesh"
	mi.mesh = mesh
	mi.transform = center
	mi.material_override = mat
	_arm.add_child(mi)
	# Sweep area: fixed round the hinge (not turning with the arm), covering everywhere
	# the arm can reach.
	_zone = Area3D.new()
	_zone.name = "Zone"
	_zone.monitorable = false
	var cyl := CylinderShape3D.new()
	cyl.radius = length + RADIUS + TrackConst.MARBLE_RADIUS + 0.15
	cyl.height = 1.2
	var zs := CollisionShape3D.new()
	zs.shape = cyl
	zs.position = Vector3(0, 0.4, 0)
	_zone.add_child(zs)
	add_child(_zone)
	_apply_angle()


## Swings this flipper up (ignored while it's already up).
func fire() -> void:
	if not active or _hold > 0.0 or _swinging_up:
		return
	_swinging_up = true
	_hit_sweep()


## Fires every flipper on one side (-1 left / A, +1 right / D) in the scene tree.
## from_piece: bays in pieces before this one (already passed by the player) are skipped.
static func fire_side(tree: SceneTree, p_side: float, from_piece := -1) -> void:
	for n in tree.get_nodes_in_group(GROUP):
		var f := n as Flipper
		if f != null and f.side == p_side:
			f.active = f.piece_index < 0 or f.piece_index >= from_piece
			f.fire()


func is_up() -> bool:
	return _swinging_up or _hold > 0.0


func _physics_process(delta: float) -> void:
	_time += delta
	_update_passing(delta)
	_cap_speeds()
	var up := -deg_to_rad(UP_DEG)
	if _swinging_up:
		# Hit what lies between here and this tick's new angle, before the arm moves.
		_hit_sweep()
		_angle = maxf(up, _angle - SWING_UP * delta)
		if _angle <= up:
			_swinging_up = false
			_hold = HOLD
	elif _hold > 0.0:
		_hold -= delta
	elif _angle < rest:
		_angle = minf(rest, _angle + SWING_DOWN * delta)
	else:
		return
	_apply_angle()


## Angle (same sense as the arm's) and distance from the hinge of a point, in this
## flipper's frame.
func _polar(world: Vector3) -> Vector2:
	var q := to_local(world)
	var inward := -side * q.z
	return Vector2(atan2(q.x, inward), Vector2(q.x, inward).length())


## Kicks every marble between the arm's current angle and its top: the part of the board
## it is about to sweep through (plus a marble's width either side).
func _hit_sweep() -> void:
	var up := -deg_to_rad(UP_DEG)
	var reach := length + RADIUS + TrackConst.MARBLE_RADIUS
	for body in _zone.get_overlapping_bodies():
		var rb := body as RigidBody3D
		if rb == null:
			continue
		var pol := _polar(rb.global_position)
		if pol.y > reach or absf(to_local(rb.global_position).y - LIFT) > 0.5:
			continue
		var pad := asin(clampf((RADIUS + TrackConst.MARBLE_RADIUS) / maxf(pol.y, 0.3), 0.0, 1.0))
		if pol.x < up - pad or pol.x > _angle + pad:
			continue
		_kick(rb, clampf(pol.y / length, 0.0, 1.0))


## Counts down the marbles ignoring the arm; each is solid to it again once clear.
func _update_passing(delta: float) -> void:
	for id in _passing.keys():
		var entry: Array = _passing[id]
		var rb := entry[0] as RigidBody3D
		if not is_instance_valid(rb):
			_passing.erase(id)
			continue
		entry[1] = float(entry[1]) - delta
		if float(entry[1]) <= 0.0 and _clear_of(rb):
			rb.remove_collision_exception_with(_arm)
			_arm.remove_collision_exception_with(rb)
			_passing.erase(id)


## Safety net: nothing near the arm goes faster than MAX_SPEED x kick_speed, or rises off
## the board faster than MAX_LIFT_SPEED.
func _cap_speeds() -> void:
	var cap := kick_speed * MAX_SPEED
	var up := global_transform.basis.y.normalized()
	for body in _zone.get_overlapping_bodies():
		var rb := body as RigidBody3D
		if rb == null:
			continue
		var v := rb.linear_velocity
		if debug_spikes and v.length() > cap * 1.5:
			print("flipper spike %s %.1f m/s (swinging %s, hold %.2f, angle %.2f, passing %s)" % [rb.name, v.length(),
				_swinging_up, _hold, _angle, _passing.has(rb.get_instance_id())])
		var rise := v.dot(up)
		if rise > MAX_LIFT_SPEED:
			v -= up * (rise - MAX_LIFT_SPEED)
		rb.linear_velocity = v.limit_length(cap)


## True when a marble doesn't overlap the arm.
func _clear_of(rb: RigidBody3D) -> bool:
	var a := _arm.global_transform * Vector3(0, LIFT, 0)
	var b := _arm.global_transform * Vector3(0, LIFT, -side * length)
	var p := rb.global_position
	return p.distance_to(Geometry3D.get_closest_point_to_segment(p, a, b)) > RADIUS + TrackConst.MARBLE_RADIUS + 0.02


func _apply_angle() -> void:
	# Turning about Y by -side * angle moves the inward-pointing arm's tip down the board
	# (+X) for a positive angle, on either side.
	_arm.transform = Transform3D(Basis(Vector3.UP, -side * _angle), Vector3.ZERO)


## along: where on the arm it hits, 0 at the hinge to 1 at the tip.
func _kick(rb: RigidBody3D, along: float) -> void:
	if _time - float(_last.get(rb.get_instance_id(), -10.0)) < COOLDOWN - 0.001:
		return
	_last[rb.get_instance_id()] = _time
	rb.linear_velocity = kick_direction() * kick_speed * lerpf(KICK_HINGE, KICK_TIP, along)
	rb.angular_velocity = Vector3.ZERO
	rb.add_collision_exception_with(_arm)
	_arm.add_collision_exception_with(rb)
	_passing[rb.get_instance_id()] = [rb, PASS_TIME]


## World direction of a kick: back up the board and across toward the other side, flat
## on the board.
func kick_direction() -> Vector3:
	var b := (global_transform if is_inside_tree() else transform).basis
	var down_board := b.x.normalized()
	var right := b.z.normalized()
	var up := b.y.normalized()
	var dir := -down_board + right * (-side) * KICK_ACROSS
	dir -= up * dir.dot(up)
	return dir.normalized()
