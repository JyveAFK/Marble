class_name UiStyle
extends RefCounted
## Shared look for the menus and cards (title, race setup, options, end card): dark rounded
## cards with a coloured top edge and round icon buttons, in the style of the end cards in
## Downhill Surf and Solar Punk Glider.

const GAME_NAME := "!Marbles"
const ACCENT := Color("ffd23f")
const CARD_BG := Color(0.07, 0.08, 0.12, 0.93)
const INK := Color(0.95, 0.96, 1.0)
const INK_DIM := Color(0.7, 0.74, 0.82)
const SHADE := Color(0.0, 0.0, 0.0, 0.55)


## A rounded card panel, its top edge in accent.
static func card(accent := ACCENT) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", card_box(accent))
	return p


static func card_box(accent := ACCENT) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = CARD_BG
	sb.set_corner_radius_all(18)
	sb.set_content_margin_all(28)
	sb.border_color = accent
	sb.border_width_top = 6
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 12
	return sb


static func label(text: String, font_size := 20, colour := INK) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", colour)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", maxi(2, roundi(font_size / 7.0)))
	return l


## The game's name, big.
static func title(font_size := 64) -> Label:
	var l := label(GAME_NAME, font_size, INK)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_constant_override("outline_size", maxi(4, roundi(font_size / 6.0)))
	return l


static func _box(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(20)
	sb.set_content_margin_all(10)
	return sb


## Styles a button: main = filled in accent with dark text, else outlined.
static func style_button(b: Button, main := false, accent := ACCENT) -> void:
	var normal := _box(accent if main else Color(INK, 0.06), accent)
	var hover := _box(accent.lightened(0.15) if main else Color(INK, 0.16), accent.lightened(0.2))
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover)
	b.add_theme_stylebox_override("focus", hover)
	var fc := Color(0.08, 0.08, 0.1) if main else INK
	for key: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(key, fc)


static func text_button(text: String, cb: Callable, main := false, font_size := 22, height := 52.0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, height)
	b.add_theme_font_size_override("font_size", font_size)
	style_button(b, main)
	b.pressed.connect(cb)
	return b


## A round icon button (Glyph) with a tooltip and its short name underneath.
static func icon_button(k: Glyph.Kind, tip: String, short: String, cb: Callable, main := false, accent := ACCENT) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(92, 84) if short != "" else Vector2(56, 52)
	b.tooltip_text = tip
	style_button(b, main, accent)
	b.pressed.connect(cb)
	var ink := Color(0.08, 0.08, 0.1) if main else INK
	var g := Glyph.make(k, 36.0, ink)
	g.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if short != "":
		g.offset_bottom = -24.0
		g.offset_top = 6.0
	b.add_child(g)
	if short != "":
		var l := Label.new()
		l.text = short
		l.add_theme_font_size_override("font_size", 14)
		l.add_theme_color_override("font_color", ink)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(l)
		l.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		l.offset_top = -26.0
		l.offset_bottom = -6.0
	return b


static var _check_on: Texture2D
static var _check_off: Texture2D


## Gives a CheckBox clear on/off boxes: an outlined light box when off, a filled accent
## box with a dark centre mark when on (the default theme's empty box is nearly invisible
## on the dark cards).
static func style_check(c: CheckBox) -> void:
	if _check_on == null:
		_check_off = _check_texture(false)
		_check_on = _check_texture(true)
	for key: String in ["unchecked", "unchecked_disabled"]:
		c.add_theme_icon_override(key, _check_off)
	for key: String in ["checked", "checked_disabled"]:
		c.add_theme_icon_override(key, _check_on)
	c.add_theme_color_override("font_color", INK)


static func _check_texture(on: bool) -> Texture2D:
	var n := 22
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var edge := ACCENT if on else INK_DIM
	img.fill_rect(Rect2i(1, 1, n - 2, n - 2), edge)
	img.fill_rect(Rect2i(4, 4, n - 8, n - 8), ACCENT if on else Color(0.1, 0.11, 0.15))
	if on:
		img.fill_rect(Rect2i(8, 8, n - 16, n - 16), Color(0.08, 0.08, 0.1))
	return ImageTexture.create_from_image(img)
