extends RefCounted
## Selection follows the item. The amber outline follows keyboard focus.
const UI = preload("res://client/program/palette.gd")


static func quiet(button: Button) -> void:
	button.add_theme_stylebox_override("normal", UI.box(Color.TRANSPARENT))
	button.add_theme_stylebox_override("hover", UI.box(UI.EDGE, 4))
	button.add_theme_stylebox_override("pressed", UI.box(UI.ROW, 4))
	button.add_theme_stylebox_override("disabled", UI.box(Color.TRANSPARENT))
	button.add_theme_stylebox_override("focus", UI.focus_ring())
	button.add_theme_color_override("font_disabled_color", Color("9ba5ab"))


static func mark(button: Button, active: bool, row := false) -> void:
	var line := button.get_node_or_null("Selected") as ColorRect
	if not line:
		line = ColorRect.new()
		line.name = "Selected"
		line.color = UI.LIME
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if row:
			line.position = Vector2(4, 9)
			line.size = Vector2(3, button.size.y-18)
		else:
			line.position = Vector2(floorf(button.size.x/2)-18, button.size.y-5)
			line.size = Vector2(36, 2)
		button.add_child(line)
	line.visible = active
	button.accessibility_description = "Selected" if active else ""
	if not row:
		for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			button.add_theme_color_override(key, UI.LIME if active else UI.TEXT)
