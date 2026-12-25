class_name Knockout
extends RefCounted
## Knockout mode: the last marble of each round goes out, until one is left. Race runs the
## rounds (a new Very short track each, seed + 1); this keeps track of who is still in.

const FIELD := 8
const LENGTH_MINUTES := 1.0

## Marble indices still in, lowest first.
var alive: Array[int] = []
## Marble indices knocked out, first out first.
var out: Array[int] = []


func _init(field := FIELD) -> void:
	for i in field:
		alive.append(i)


## Number of the round being raced, or about to be, from 1.
func round_number() -> int:
	return out.size() + 1


func rounds() -> int:
	return alive.size() + out.size() - 1


func is_over() -> bool:
	return alive.size() <= 1


func knock_out(marble: int) -> void:
	if is_over() or not alive.has(marble):
		return
	alive.erase(marble)
	out.append(marble)


## The winner, or -1 while the knockout is still on.
func champion() -> int:
	return alive[0] if is_over() else -1


## A marble's final place (1 = champion), or 0 while it's still in.
func place_of(marble: int) -> int:
	var k := out.find(marble)
	if k >= 0:
		return alive.size() + out.size() - k
	return 1 if champion() == marble else 0
