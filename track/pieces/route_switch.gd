class_name RouteSwitch
extends Node3D
## The switch at the T-piece of a toggle or crossover. Gates block every route but the
## open one; a sensor on each route reports each marble that goes through.
##   alternate: flips to the other route after every marble.
##   one_off:   starts on the longer route; the first marble flips it for good.
##   sweep:     three exits, moving one step per marble: 1, 2, 3, 2, 1, 2, 3 ...

signal switched(open_route: int)

## How far before a gate a marble holds it open...
const GATE_ZONE_BEFORE := 1.6
## ...and how far after it (a marble just through must not have the gate appear in it).
const GATE_ZONE_AFTER := 0.6

var mode := "alternate"
var open_route := 0
var route_count := 2
var gates: Array[Node3D] = []
var _direction := 1
var _used := false
## Gates waiting to become solid until no marble is touching them.
var _pending_close := {}
## How many marbles have taken each route (for the HUD and tests).
var passes: Array[int] = []


func setup(p_mode: String, initial: int, p_gates: Array[Node3D], sensors: Array[Area3D]) -> void:
	mode = p_mode
	gates = p_gates
	route_count = gates.size()
	passes.resize(route_count)
	for i in sensors.size():
		sensors[i].body_entered.connect(_on_sensor.bind(i))
	set_open(initial)


func set_open(route: int) -> void:
	open_route = route
	for i in gates.size():
		var closed := i != open_route
		var gate := gates[i]
		gate.visible = closed
		var shape := gate.get_node_or_null("Shape") as CollisionShape3D
		if shape == null:
			continue
		if not closed:
			_pending_close.erase(i)
			shape.set_deferred("disabled", true)
		elif is_inside_tree() and shape.disabled:
			# A marble may be rolling through this gate right now: close it once it's clear,
			# so a gate never appears inside a marble and flings it.
			_pending_close[i] = true
		else:
			shape.set_deferred("disabled", false)
	switched.emit(open_route)


func _physics_process(_delta: float) -> void:
	for i in _pending_close.keys():
		if _gate_clear(gates[i]):
			_pending_close.erase(i)
			(gates[i].get_node("Shape") as CollisionShape3D).disabled = false


func _gate_clear(gate: Node3D) -> bool:
	var shape := gate.get_node("Shape") as CollisionShape3D
	# The zone covers the gate and the route mouth just before it: a marble there is
	# already committed to this route, so the gate waits for it.
	var box := BoxShape3D.new()
	box.size = (shape.shape as BoxShape3D).size + Vector3(GATE_ZONE_BEFORE + GATE_ZONE_AFTER, 0.1, 0.1)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = box
	q.transform = gate.global_transform.translated_local(Vector3((GATE_ZONE_AFTER - GATE_ZONE_BEFORE) * 0.5, 0, 0))
	q.collide_with_areas = false
	for hit in get_world_3d().direct_space_state.intersect_shape(q, 8):
		if hit.collider is RigidBody3D:
			return false
	return true


## Called once per marble that passes through the open route.
func marble_passed(route: int) -> void:
	if route < passes.size():
		passes[route] += 1
	if route != open_route:
		return
	match mode:
		"alternate":
			set_open((open_route + 1) % route_count)
		"one_off":
			if not _used:
				_used = true
				set_open((open_route + 1) % route_count)
		"sweep":
			if open_route + _direction < 0 or open_route + _direction >= route_count:
				_direction = -_direction
			set_open(open_route + _direction)


func _on_sensor(body: Node3D, route: int) -> void:
	if body is RigidBody3D:
		marble_passed(route)
