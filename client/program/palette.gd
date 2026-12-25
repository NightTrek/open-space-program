extends RefCounted

const DARK := Color("07131f")
const PANEL := Color("0d2032")
const GLASS := Color("0b1c2ef0")
const TEXT := Color("edf6ff")
const SUB := Color("a6c0d3")
const SEA := Color("78f3cd")
const SUN := Color("ffbf72")
const EDGE := Color("294056")
const RED := Color("ff926f")


static func box(fill: Color, corners := 8, line := Color.TRANSPARENT) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.set_corner_radius_all(corners)
	if line.a > 0.0:
		style.set_border_width_all(1)
		style.border_color = line
	return style


static func panel(parent: Node, rect: Rect2, fill := GLASS) -> Panel:
	var n := Panel.new()
	n.position = rect.position
	n.size = rect.size
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	n.add_theme_stylebox_override("panel", box(fill, 10, EDGE))
	parent.add_child(n)
	return n


static func text(parent: Node, rect: Rect2, copy: String, size := 17, color := TEXT, right := false) -> Label:
	var n := Label.new()
	n.position = rect.position
	n.size = rect.size
	n.text = copy
	n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	n.add_theme_color_override("font_color", color)
	n.add_theme_font_size_override("font_size", size)
	n.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if right:
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(n)
	return n


static func paint(button: Button, fill := EDGE, color := TEXT) -> void:
	var bright := fill.get_luminance() > 0.45
	button.add_theme_stylebox_override("normal", box(fill))
	button.add_theme_stylebox_override("hover", box(fill.lightened(0.13)))
	button.add_theme_stylebox_override("pressed", box(fill.darkened(0.12)))
	button.add_theme_stylebox_override("focus", box(Color.TRANSPARENT, 8, DARK if bright else SEA))
	button.add_theme_stylebox_override("disabled", box(Color("112130")))
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(k, color)
	button.add_theme_color_override("font_disabled_color", Color("7791a5"))


static func button(parent: Node, id: String, rect: Rect2, copy: String, action: Callable, accent := false, size := 16) -> Button:
	var n := Button.new()
	n.name = id
	n.position = rect.position
	n.size = rect.size
	n.text = copy
	n.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	paint(n, SEA if accent else EDGE, DARK if accent else TEXT)
	n.add_theme_font_size_override("font_size", size)
	n.pressed.connect(action)
	parent.add_child(n)
	return n


static func distance(m: float) -> String:
	if not is_finite(m):
		return "Escape"
	return "%.1f km" % (m / 1000.0) if absf(m) >= 1000.0 else "%.1f m" % m


static func clock(seconds: float) -> String:
	var s := floori(seconds)
	return "%02d:%02d:%02d" % [floori(s / 3600.0), floori(s / 60.0) % 60, s % 60]
