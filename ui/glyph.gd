class_name Glyph
extends Control
## Small line-drawn icons for buttons and stats (same idea as the icons in Downhill Surf and
## Solar Punk Glider): no font glyphs needed, so they look the same on every platform.

enum Kind { CLOCK, SPEED, OVERTAKE, OVERTAKEN, SPIN, REPLAY, NEXT, DICE, HOME, MARBLE, GEAR, TROPHY }

@export var kind: Kind = Kind.CLOCK
@export var color := Color(1, 1, 1, 0.92)
@export var line_width := 2.6


static func make(p_kind: Kind, px := 34.0, p_color := Color(1, 1, 1, 0.92)) -> Glyph:
	var g := Glyph.new()
	g.kind = p_kind
	g.color = p_color
	g.custom_minimum_size = Vector2(px, px)
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return g


func _draw() -> void:
	draw_icon(self, kind, Rect2(Vector2.ZERO, size), color, line_width * minf(size.x, size.y) / 34.0)


## Draws icon k into box on any CanvasItem.
static func draw_icon(ci: CanvasItem, k: int, box: Rect2, col: Color, w: float) -> void:
	var s := minf(box.size.x, box.size.y)
	var c := box.get_center()
	var r := s * 0.4
	match k:
		Kind.CLOCK:
			ci.draw_arc(c, r, 0.0, TAU, 40, col, w, true)
			ci.draw_line(c, c + Vector2(0, -r * 0.7), col, w, true)
			ci.draw_line(c, c + Vector2(r * 0.5, 0), col, w, true)
		Kind.SPEED:
			var hub := c + Vector2(0, r * 0.3)
			ci.draw_arc(hub, r, PI * 0.85, PI * 2.15, 32, col, w, true)
			var a := -PI * 0.3
			ci.draw_line(hub, hub + Vector2(cos(a), sin(a)) * r * 0.85, col, w * 1.2, true)
			ci.draw_circle(hub, w * 1.1, col)
		Kind.OVERTAKE, Kind.OVERTAKEN:
			# Two marbles; an arrow curving past (up the screen = passing, down = passed).
			var up := k == Kind.OVERTAKE
			ci.draw_arc(c + Vector2(-r * 0.45, r * 0.45), r * 0.32, 0.0, TAU, 20, col, w, true)
			ci.draw_arc(c + Vector2(r * 0.45, -r * 0.45), r * 0.32, 0.0, TAU, 20, col, w, true)
			var from := c + Vector2(r * 0.45, r * 0.8) if up else c + Vector2(-r * 0.45, -r * 0.8)
			var to := c + Vector2(r * 0.45, r * 0.05) if up else c + Vector2(-r * 0.45, -r * 0.05)
			ci.draw_line(from, to, col, w, true)
			var d := -1.0 if up else 1.0
			ci.draw_colored_polygon(PackedVector2Array([to + Vector2(0, d * r * 0.3), to + Vector2(-r * 0.25, 0), to + Vector2(r * 0.25, 0)]), col)
		Kind.SPIN:
			ci.draw_arc(c, r * 0.85, -PI * 0.1, PI * 1.6, 32, col, w, true)
			ci.draw_arc(c, r * 0.35, PI * 0.9, PI * 2.6, 20, col, w, true)
			var tip := c + Vector2(cos(-PI * 0.1), sin(-PI * 0.1)) * r * 0.85
			ci.draw_colored_polygon(PackedVector2Array([tip + Vector2(r * 0.3, -r * 0.15), tip + Vector2(-r * 0.25, -r * 0.2), tip + Vector2(0, r * 0.3)]), col)
		Kind.REPLAY:
			ci.draw_arc(c, r * 0.8, -PI * 0.35, PI * 1.45, 32, col, w, true)
			var tip := c + Vector2(cos(-PI * 0.35), sin(-PI * 0.35)) * r * 0.8
			ci.draw_colored_polygon(PackedVector2Array([tip + Vector2(r * 0.45, -r * 0.05), tip + Vector2(-r * 0.1, -r * 0.45), tip + Vector2(-r * 0.05, r * 0.3)]), col)
		Kind.NEXT:
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.8, -r * 0.7), c + Vector2(r * 0.3, 0), c + Vector2(-r * 0.8, r * 0.7)]), col)
			ci.draw_rect(Rect2(c + Vector2(r * 0.45, -r * 0.7), Vector2(r * 0.3, r * 1.4)), col, true)
		Kind.DICE:
			var h := r * 0.85
			var rect := Rect2(c - Vector2(h, h), Vector2(h, h) * 2.0)
			ci.draw_rect(rect, col, false, w)
			for p: Vector2 in [Vector2(-0.5, -0.5), Vector2(0.5, 0.5), Vector2.ZERO, Vector2(0.5, -0.5), Vector2(-0.5, 0.5)]:
				ci.draw_circle(c + p * h, w * 1.1, col)
		Kind.HOME:
			ci.draw_polyline(PackedVector2Array([c + Vector2(-r, -r * 0.05), c + Vector2(0, -r * 0.9), c + Vector2(r, -r * 0.05)]), col, w, true)
			ci.draw_polyline(PackedVector2Array([c + Vector2(-r * 0.7, -r * 0.3), c + Vector2(-r * 0.7, r * 0.85), c + Vector2(r * 0.7, r * 0.85), c + Vector2(r * 0.7, -r * 0.3)]), col, w, true)
			ci.draw_rect(Rect2(c + Vector2(-r * 0.2, r * 0.3), Vector2(r * 0.4, r * 0.55)), col, true)
		Kind.MARBLE:
			ci.draw_arc(c, r * 0.9, 0.0, TAU, 40, col, w, true)
			ci.draw_arc(c, r * 0.9, PI * 1.1, PI * 1.4, 12, col, w * 2.0, true)
			ci.draw_circle(c + Vector2(r * 0.3, r * 0.1), r * 0.28, col)
		Kind.GEAR:
			ci.draw_arc(c, r * 0.6, 0.0, TAU, 32, col, w, true)
			ci.draw_arc(c, r * 0.22, 0.0, TAU, 16, col, w, true)
			for i in 8:
				var a := TAU * i / 8.0
				var dir := Vector2(cos(a), sin(a))
				ci.draw_line(c + dir * r * 0.6, c + dir * r * 0.95, col, w * 1.6, true)
		Kind.TROPHY:
			ci.draw_polyline(PackedVector2Array([c + Vector2(-r * 0.6, -r * 0.8), c + Vector2(-r * 0.5, -r * 0.1), c + Vector2(0, r * 0.2), c + Vector2(r * 0.5, -r * 0.1), c + Vector2(r * 0.6, -r * 0.8), c + Vector2(-r * 0.6, -r * 0.8)]), col, w, true)
			ci.draw_line(c + Vector2(0, r * 0.2), c + Vector2(0, r * 0.6), col, w, true)
			ci.draw_line(c + Vector2(-r * 0.45, r * 0.75), c + Vector2(r * 0.45, r * 0.75), col, w * 1.4, true)
			ci.draw_arc(c + Vector2(-r * 0.6, -r * 0.5), r * 0.25, PI * 0.5, PI * 1.5, 10, col, w, true)
			ci.draw_arc(c + Vector2(r * 0.6, -r * 0.5), r * 0.25, -PI * 0.5, PI * 0.5, 10, col, w, true)
