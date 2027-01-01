extends Button
## Original, resolution-independent workshop pictograms. Use native Buttons so
## focus, screen readers and controller navigation also work without a mouse.
const GOLD := Color("ffda73")
const STEEL := Color("384350")
const PAINT := {
	"Vertical": '<path d="M12 2 Q17 6 15 16 H9 Q7 6 12 2ZM9 11 5 15 5 19 9 16M15 11 19 15 19 19 15 16M10 19 12 22 14 19"/><circle cx="12" cy="9" r="1.6"/>',
	"Horizontal": '<path d="M3 12 10 8 Q10 2 12 2 Q14 2 14 8 L22 13 22 15 14 13 14 18 17 20 17 22 12 21 7 22 7 20 10 18 10 13 2 15 2 13Z"/>',
	"Undo": '<path d="M8 5 3 10 8 15 M4 10 H15 C22 10 22 19 15 19 H12"/>',
	"Redo": '<path d="M16 5 21 10 16 15 M20 10 H9 C2 10 2 19 9 19 H12"/>',
	"Engineering": '<path d="M21 6 17 10 14 7 18 3 Q10 1 10 10 L3 17 Q1 21 6 21 L14 13 Q22 14 21 6Z"/><circle cx="5.8" cy="18" r=".6"/>',
	"Site": '<path d="M12 22 C7 16 4 13 4 9 A8 8 0 1 1 20 9 Q20 13 12 22Z"/><circle cx="12" cy="9" r="3"/>',
	"New": '<path d="M13 21 H4 V3 H14 L19 8 V11 M14 3 V8 H19 M18 14 V22 M14 18 H22"/>',
	"Files": '<path d="M3 19 V5 H9 L12 8 H20 V10 M3 19 6 11 H22 L19 20 H3Z" fill="#ffe092"/>',
	"Save": '<path d="M3 3 H17 L21 7 V21 H3 Z M8 3 V9 H16 V3 M7 21 V14 H17 V21 M14 6 V7"/>',
	"Fly": '<path d="M11 2 Q17 6 15 16 H8 Q6 6 11 2Z M8 11 4 15 4 18 8 16 M15 11 19 15 19 18 15 16 M9 19 11.5 22 14 19"/><circle cx="11.5" cy="9" r="1.6"/>',
	"Centre": '<path d="M13 4 H3 V20 H13 M9 12 H22 M17 7 22 12 17 17"/>',
	"Frame": '<path d="M3 9 V4 H8 M16 4 H21 V9 M3 15 V20 H8 M16 20 H21 V15"/><rect x="8" y="9" width="8" height="6" rx="1"/>',
	"Focus": '<circle cx="12" cy="12" r="7"/><path d="M12 2 V8 M12 16 V22 M2 12 H8 M16 12 H22"/>',
	"Axes": '<path d="M6 3 V18 H22 M6 18 16 8 M3 6 6 3 9 6 M19 15 22 18 19 21 M12 8 H16 V12"/>',
	"Mounts": '<path d="M8 14 5 17 2 14 5 11 M16 10 19 7 22 10 19 13 M8 16 16 8"/><circle cx="12" cy="12" r="8"/>',
	"Spread": '<path d="M6 7 12 4 18 7 12 10Z M6 12 12 15 18 12 M6 17 12 20 18 17"/>',
	"Analysis": '<path d="M4 19 V12 M9 19 V8 M14 19 V13 M19 19 V5 M2 22 H22"/>',
	"Cancel": '<path d="M6 6 18 18 M18 6 6 18"/>',
}


static func _plate(tint: Color, edge: Color) -> StyleBoxFlat:
	var surface := StyleBoxFlat.new()
	surface.bg_color = tint
	surface.border_color = edge
	surface.set_border_width_all(1)
	surface.border_width_bottom = 2
	surface.set_corner_radius_all(5)
	surface.content_margin_left = 6
	surface.content_margin_right = 6
	return surface


static func _art(id: String, ink: Color) -> Texture2D:
	if not PAINT.has(id):
		return null
	var data := '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24">'
	data += '<g fill="none" stroke="#%s" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">' % ink.to_html(false)
	var bitmap := Image.new()
	bitmap.load_svg_from_string(data + PAINT[id] + "</g></svg>", 2.0)
	return ImageTexture.create_from_image(bitmap)


func setup(id: String, rect: Rect2, label: String, tip: String, tint := STEEL, caption := "") -> void:
	name = id
	position = rect.position
	size = rect.size
	tooltip_text = tip
	accessibility_name = label
	accessibility_description = tip
	text = caption
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	var ink := Color("19212a") if tint.get_luminance() > 0.46 else Color("f1f5f8")
	# Let the disabled rocket use light ink without changing the dark plate.
	var rollout := id == "Fly"
	icon = _art(id, Color.WHITE if rollout else ink)
	icon_alignment = HORIZONTAL_ALIGNMENT_CENTER if caption.is_empty() else HORIZONTAL_ALIGNMENT_LEFT
	add_theme_constant_override("icon_max_width", 24)
	add_theme_constant_override("h_separation", 5)
	add_theme_font_size_override("font_size", 15)
	var edge := Color("171e28")
	add_theme_stylebox_override("normal", _plate(tint, edge))
	add_theme_stylebox_override("hover", _plate(tint.lightened(0.13), Color("eef6ff")))
	add_theme_stylebox_override("pressed", _plate(tint.darkened(0.19), GOLD))
	add_theme_stylebox_override("hover_pressed", _plate(tint, GOLD))
	add_theme_stylebox_override("disabled", _plate(STEEL.darkened(0.12), edge))
	var ring := _plate(Color.TRANSPARENT, Color.WHITE)
	ring.set_border_width_all(2)
	add_theme_stylebox_override("focus", ring)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		add_theme_color_override(state, ink)
	var pressed_ink := GOLD
	if rollout:
		for state in ["icon_normal_color", "icon_hover_color", "icon_focus_color"]:
			var modulation := get_theme_color(state) if has_theme_color(state) else Color.WHITE
			add_theme_color_override(state, ink * modulation)
		pressed_ink *= ink
		var muted := Color("a2adbb")
		add_theme_color_override("icon_disabled_color", muted)
		add_theme_color_override("font_disabled_color", muted)
	else:
		add_theme_color_override("icon_disabled_color", Color(1, 1, 1, 0.34))
	add_theme_color_override("icon_pressed_color", pressed_ink)
	add_theme_color_override("icon_hover_pressed_color", pressed_ink)
