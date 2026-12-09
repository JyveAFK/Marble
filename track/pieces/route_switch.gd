class_name RouteSwitch
extends Node3D
## The switch at the T-piece of a toggle or crossover. Gates block every route but the
## open one; a sensor on each route reports each marble that goes through.
##   alternate: flips to the other route after every marble.
##   one_off:   starts on the longer route; the first marble flips it for good.
##   sweep:     three exits, moving one step per marble: 1, 2, 3, 2, 1, 2, 3 ...

signal switched(open_route: int)

var mode := "alternate"
var open_route := 0
var route_count := 2
var gates: Array[Node3D] = []
var _direction := 1
var _used := false


func setup(p_mode: String, initial: int, p_gates: Array[Node3D], sensors: Array[Area3D]) -> void:
	mode = p_mode
	gates = p_gates
	route_count = gates.size()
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
		if shape:
			shape.set_deferred("disabled", not closed)
	switched.emit(open_route)


## Called once per marble that passes through the open route.
func marble_passed(route: int) -> void:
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
