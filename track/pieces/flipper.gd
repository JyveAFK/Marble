class_name Flipper
extends Node3D
## One pinball flipper in a flipper bay (Pinball mode). The node sits on the hinge, in the
## board's frame (X down the board, Y up, Z to the track's right). The arm reaches in
## toward the centre gap and down the board at rest; fire() swings it up the board fast,
## holds, then lets it fall back.
##
## At rest the arm is solid, so marbles roll along it toward the gap. During a flip its
## collision is off (a fast kinematic arm, or one switched back on inside a marble, would
## fling marbles off the track): every marble in its sweep gets a set kick back up the
## board (kick_speed), angled across to the other side like a real table, and the arm is
## solid again once it is back at rest with no marble overlapping it.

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

## Speed (m/s) a flip gives a marble back up the board (Race.flipper_kick sets it).
static var kick_speed := 5.0

## -1 = left side of the track (A), +1 = right (D).
var side := -1.0
var length := 1.4
var rest := 0.5
var _arm: AnimatableBody3D
var _zone: Area3D
var _angle := 0.0
var _hold := 0.0
var _swinging_up := false
var _last := {}
var _shape: CollisionShape3D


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
	_shape = cs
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
	_zone = Area3D.new()
	_zone.name = "Zone"
	_zone.monitorable = false
	var zcap := CapsuleShape3D.new()
	zcap.radius = RADIUS + TrackConst.MARBLE_RADIUS + 0.12
	zcap.height = length + zcap.radius * 2.0
	var zs := CollisionShape3D.new()
	zs.shape = zcap
	zs.transform = center
	_zone.add_child(zs)
	_arm.add_child(_zone)
	_zone.body_entered.connect(_on_body_entered)
	_apply_angle()


## Swings this flipper up (ignored while it's already up).
func fire() -> void:
	if _hold > 0.0 or _swinging_up:
		return
	_swinging_up = true
	_shape.set_deferred("disabled", true)
	for b in _zone.get_overlapping_bodies():
		_kick(b)


## Fires every flipper on one side (-1 left / A, +1 right / D) in the scene tree.
static func fire_side(tree: SceneTree, p_side: float) -> void:
	for n in tree.get_nodes_in_group(GROUP):
		var f := n as Flipper
		if f != null and f.side == p_side:
			f.fire()


func is_up() -> bool:
	return _swinging_up or _hold > 0.0


func _physics_process(delta: float) -> void:
	var up := -deg_to_rad(UP_DEG)
	if _swinging_up:
		_angle = maxf(up, _angle - SWING_UP * delta)
		if _angle <= up:
			_swinging_up = false
			_hold = HOLD
	elif _hold > 0.0:
		_hold -= delta
	elif _angle < rest:
		_angle = minf(rest, _angle + SWING_DOWN * delta)
	else:
		if _shape.disabled and _clear():
			_shape.disabled = false
		return
	_apply_angle()


## True when no marble overlaps the arm at rest (safe to make it solid again).
func _clear() -> bool:
	var a := _arm.global_transform * Vector3(0, LIFT, 0)
	var b := _arm.global_transform * Vector3(0, LIFT, -side * length)
	var reach := RADIUS + TrackConst.MARBLE_RADIUS + 0.02
	for body in _zone.get_overlapping_bodies():
		if body is RigidBody3D:
			var p: Vector3 = (body as Node3D).global_position
			if p.distance_to(Geometry3D.get_closest_point_to_segment(p, a, b)) < reach:
				return false
	return true


func _apply_angle() -> void:
	# Turning about Y by -side * angle moves the inward-pointing arm's tip down the board
	# (+X) for a positive angle, on either side.
	_arm.transform = Transform3D(Basis(Vector3.UP, -side * _angle), Vector3.ZERO)


func _on_body_entered(body: Node3D) -> void:
	if _swinging_up:
		_kick(body)


func _kick(body: Node3D) -> void:
	var rb := body as RigidBody3D
	if rb == null:
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - float(_last.get(rb.get_instance_id(), -10.0)) < COOLDOWN:
		return
	_last[rb.get_instance_id()] = now
	rb.linear_velocity = kick_direction() * kick_speed
	rb.angular_velocity = Vector3.ZERO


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
