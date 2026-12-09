extends CanvasLayer
## Always-on debug readout: FPS, physics time per frame, and the current seed. F3 toggles.

var seed_text := "-"
var extra_text := ""
var _label: Label


func _ready() -> void:
	layer = 100
	_label = Label.new()
	_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_label.offset_left = -260
	_label.offset_right = -10
	_label.offset_top = 8
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 4)
	add_child(_label)


func _process(_delta: float) -> void:
	var physics_ms := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	_label.text = "FPS %d\nPhysics %.2f ms\nSeed %s%s" % [Engine.get_frames_per_second(), physics_ms, seed_text,
		("\n" + extra_text) if extra_text != "" else ""]


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F3:
		visible = not visible
