class_name RouteSwitch
extends Node3D
## The invisible router at the T-piece of a toggle or crossover. There is no gate to see:
## each marble arriving at the T-piece is handed its route in turn (TrackFlow steers it
## there), and a sensor on each route counts the marbles that go through.
##   alternate: two routes, every marble takes the other one: 1, 2, 1, 2 ...
##   cycle:     every route in order: 1, 2, 3, 4, 1, 2 ...
##   one_off:   the first marble takes the longer route, everyone after it the shorter one.
##   sweep:     three exits, moving one step per marble: 1, 2, 3, 2, 1, 2, 3 ...

var mode := "alternate"
## The route the next marble will be sent down.
var open_route := 0
var route_count := 2
var _direction := 1
var _used := false
## How many marbles have taken each route (for the race report and tests).
var passes: Array[int] = []


func setup(p_mode: String, initial: int, p_route_count: int, sensors: Array[Area3D]) -> void:
	mode = p_mode
	route_count = p_route_count
	passes.resize(route_count)
	for i in sensors.size():
		sensors[i].body_entered.connect(_on_sensor.bind(i))
	open_route = initial


## Called once for each marble as it arrives: returns its route and moves the switch on.
func take_route() -> int:
	var route := open_route
	match mode:
		"alternate", "cycle":
			open_route = (open_route + 1) % route_count
		"one_off":
			if not _used:
				_used = true
				open_route = (open_route + 1) % route_count
		"sweep":
			if open_route + _direction < 0 or open_route + _direction >= route_count:
				_direction = -_direction
			open_route += _direction
	return route


## Counts a marble that went down a route.
func marble_passed(route: int) -> void:
	if route < passes.size():
		passes[route] += 1


func _on_sensor(body: Node3D, route: int) -> void:
	if body is RigidBody3D:
		marble_passed(route)
