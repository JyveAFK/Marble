class_name PinballKicker
extends Area3D
## Kick zone around a pinball bumper or slingshot. A marble that enters gets a sideways
## shove away from it. The kick's backward part (up the board) is dropped, so a marble is
## deflected sideways and on down the board, never bounced back and forth in one place.

## Speed change of a kick, m/s.
const KICK_SPEED := 1.8
## A marble isn't kicked again by the same kicker within this many race seconds.
const COOLDOWN := 0.3

## "bumpers" (kick away from the centre) or "kickers" (kick off the bar's face).
var style := "bumpers"
## Down-the-board direction and the board's up, world space.
var forward := Vector3.RIGHT
var up := Vector3.UP
## Slingshot bar direction, world space (kickers only).
var bar_dir := Vector3.RIGHT
var _last := {}
## Physics seconds since this kicker was built (race time, not real time, so the cooldown
## holds at any Race.race_speed and in fast headless test runs).
var _time := 0.0


func _ready() -> void:
	monitorable = false
	body_entered.connect(_on_body_entered)


func _physics_process(delta: float) -> void:
	_time += delta


func _on_body_entered(body: Node3D) -> void:
	var rb := body as RigidBody3D
	if rb == null or not take_kick(rb.get_instance_id()):
		return
	rb.apply_central_impulse(kick_direction(rb.global_position) * KICK_SPEED * rb.mass)


## True, and starts the cooldown (less a hair: summed tick lengths land a rounding error
## either side of it, depending on how long the track took to build), if the marble with this instance id can be kicked now.
func take_kick(id: int) -> bool:
	if _time - float(_last.get(id, -10.0)) < COOLDOWN - 0.001:
		return false
	_last[id] = _time
	return true


## Unit direction to kick a marble at pos: away from the kicker, flat on the board, never
## back up it.
func kick_direction(pos: Vector3) -> Vector3:
	return direction(style, global_position, pos, forward, up, bar_dir)


static func direction(p_style: String, center: Vector3, pos: Vector3, p_forward: Vector3, p_up: Vector3,
		p_bar: Vector3) -> Vector3:
	var away := pos - center
	var dir: Vector3
	if p_style == "kickers":
		var n := p_up.cross(p_bar).normalized()
		dir = n if away.dot(n) >= 0.0 else -n
	else:
		dir = away
	dir -= p_up * dir.dot(p_up)
	var back := dir.dot(p_forward)
	if back < 0.0:
		dir -= p_forward * back
	if dir.length() < 0.05:
		# Hit dead centre from straight behind: kick to whichever side it's already on.
		var side := p_up.cross(p_forward).normalized()
		dir = side if away.dot(side) >= 0.0 else -side
	return (dir.normalized() + p_forward * 0.25).normalized()
