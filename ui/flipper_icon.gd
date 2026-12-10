class_name FlipperIcon
extends Control
## Pinball mode warning icon: two flippers and a ball, drawn (no text). RaceHud pulses it
## as the watched marble nears a flipper bay.


func _draw() -> void:
	var w := size.x
	var h := size.y
	var c := UiStyle.ACCENT
	var thick := h * 0.16
	var y := h * 0.72
	# Left flipper: hinge near the left, tip angled down toward the centre. Right mirrors it.
	var lh := Vector2(w * 0.14, y - h * 0.16)
	var lt := Vector2(w * 0.43, y)
	var rh := Vector2(w * 0.86, y - h * 0.16)
	var rt := Vector2(w * 0.57, y)
	for seg: Array in [[lh, lt], [rh, rt]]:
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		draw_line(a, b, Color.BLACK, thick + 4.0, true)
		draw_line(a, b, c, thick, true)
		draw_circle(a, thick * 0.75 + 2.0, Color.BLACK)
		draw_circle(a, thick * 0.75, c)
	var ball := Vector2(w * 0.5, h * 0.28)
	draw_circle(ball, h * 0.17 + 2.0, Color.BLACK)
	draw_circle(ball, h * 0.17, Color.WHITE)
