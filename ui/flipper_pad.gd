class_name FlipperPad
extends Control
## Pinball mode: an on-screen flipper button for touch screens (phones, tablets, mobile
## web). A touch anywhere on the pad fires that side's flippers, like A / D. Several
## fingers work at once (each touch is checked against each pad), so both pads can be
## hit together.

signal fired(side: float)

## -1 = left flippers, 1 = right flippers.
var side := -1.0
var _flash := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var pos := Vector2.INF
	if event is InputEventScreenTouch and event.pressed:
		pos = event.position
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT \
			and not DisplayServer.is_touchscreen_available():
		# Mouse clicks too, for trying the pads on a desktop (touch screens already
		# send the touch itself, so their emulated mouse click is ignored).
		pos = event.position
	if pos == Vector2.INF or not get_global_rect().has_point(pos):
		return
	get_viewport().set_input_as_handled()
	_flash = 1.0
	queue_redraw()
	fired.emit(side)


func _process(delta: float) -> void:
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta * 4.0)
		queue_redraw()


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var box := StyleBoxFlat.new()
	box.set_corner_radius_all(int(minf(size.x, size.y) * 0.18))
	box.bg_color = Color(1.0, 1.0, 1.0, 0.10 + 0.25 * _flash)
	box.border_color = Color(UiStyle.ACCENT, 0.55 + 0.45 * _flash)
	box.set_border_width_all(3)
	draw_style_box(box, r)
	# One flipper: hinge on the outer side, tip angled down toward the middle of the screen.
	var w := size.x
	var h := size.y
	var hinge := Vector2(w * (0.22 if side < 0.0 else 0.78), h * 0.42)
	var tip := Vector2(w * (0.78 if side < 0.0 else 0.22), h * (0.42 - 0.22 * _flash) + h * 0.2 * (1.0 - _flash))
	var thick := h * 0.13
	var c := Color(UiStyle.ACCENT, 0.85)
	draw_line(hinge, tip, Color(0, 0, 0, 0.6), thick + 4.0, true)
	draw_line(hinge, tip, c, thick, true)
	draw_circle(hinge, thick * 0.8 + 2.0, Color(0, 0, 0, 0.6))
	draw_circle(hinge, thick * 0.8, c)
