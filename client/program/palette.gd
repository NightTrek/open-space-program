extends RefCounted

const DARK := Color("16191b")
const PANEL := Color("282c30")
const GLASS := Color("24282cf5")
const TEXT := Color("f3f5f6")
const SUB := Color("c2cbd1")
const SEA := Color("78f3cd")
const SUN := Color("ffbf72")
const EDGE := Color("42494f")
const RED := Color("ff926f")
const ACTION := Color("426522")
const PRIMARY := Color("abd26a")
const SELECTED := Color("344d2e")
const LIME := Color("bcf181")
const ROW := Color("353b40")
const FOCUS := Color("ffcb62")
const RIM := Color("647078")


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
	n.add_theme_stylebox_override("panel", box(fill, 5, RIM))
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


static func _face(fill: Color, pressed := false) -> StyleBoxFlat:
	var style := box(fill, 4)
	style.border_color = fill.darkened(0.55) if pressed else fill.lightened(0.24)
	style.border_width_top = 1
	style.content_margin_top = 0
	if not pressed:
		style.shadow_color = Color("0d0e10b0")
		style.shadow_size = 1
		style.shadow_offset = Vector2(0, 1)
	return style


static func focus_ring(fill := Color.TRANSPARENT, line := FOCUS) -> StyleBoxFlat:
	var style := box(fill, 4, line)
	style.set_border_width_all(2)
	return style


static func paint(button: Button, fill := EDGE, color := TEXT) -> void:
	# Map the existing primary button pair here so chart and instrument
	# markers keep their original SEA color.
	if fill == SEA and color == DARK:
		fill = PRIMARY
	var bright := fill.get_luminance() > 0.45
	button.add_theme_stylebox_override("normal", _face(fill))
	button.add_theme_stylebox_override("hover", _face(fill.lightened(0.065)))
	button.add_theme_stylebox_override("pressed", _face(fill.darkened(0.17), true))
	button.add_theme_stylebox_override("focus", focus_ring(Color.TRANSPARENT, DARK if bright else FOCUS))
	button.add_theme_stylebox_override("disabled", box(Color("222629"), 4, Color("343a3e")))
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(k, color)
	button.add_theme_color_override("font_disabled_color", Color("9ba5ab"))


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
