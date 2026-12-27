extends RefCounted
## Report selection and keyboard focus are independent. Keep both visible.
const UI = preload("res://client/program/palette.gd")
const ACTIVE := Color("bcf181")


static func ring() -> StyleBoxFlat:
	var edge := UI.box(Color.TRANSPARENT, 4, Color("ffcb62"))
	edge.set_border_width_all(2)
	return edge


static func quiet(button: Button, row := false) -> void:
	button.add_theme_stylebox_override("normal", UI.box(Color.TRANSPARENT))
	button.add_theme_stylebox_override("hover", UI.box(UI.EDGE, 4))
	button.add_theme_stylebox_override("pressed", UI.box(UI.EDGE.darkened(0.15), 4))
	button.add_theme_stylebox_override("focus", ring())
	button.add_theme_stylebox_override("disabled", UI.box(Color.TRANSPARENT))
	button.add_theme_color_override("font_disabled_color", Color("9ba5ab"))
	if row:
		button.clip_text = true
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		# Reserve the selection rail on either edge, even for long names.
		for state in ["normal", "hover", "pressed"]:
			var face := button.get_theme_stylebox(state)
			face.content_margin_left = 12
			face.content_margin_right = 12


static func select(button: Button, active: bool, row := false) -> void:
	var mark := button.get_node_or_null("Selected") as ColorRect
	if not mark:
		mark = ColorRect.new()
		mark.name = "Selected"
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mark.color = ACTIVE
		if row:
			mark.position = Vector2(4, 7)
			mark.size = Vector2(3, button.size.y - 14)
		else:
			mark.position = Vector2(floorf(button.size.x / 2) - 18, button.size.y - 5)
			mark.size = Vector2(36, 2)
		button.add_child(mark)
	mark.visible = active
	button.accessibility_description = "Selected" if active else ""
	for color in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
		button.add_theme_color_override(color, ACTIVE if active else UI.TEXT)


static func navigation(button: Button) -> void:
	button.gui_input.connect(_pad.bind(button))


static func _pad(event: InputEvent, button: Button) -> void:
	# Godot dispatches mapped presses itself. Only add the raw fallback on
	# browsing controls, never on a flight command or destructive action.
	if event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_A \
			and not event.is_action_pressed("ui_accept") and button.has_focus() \
			and button.is_visible_in_tree() and not button.disabled:
		button.accept_event()
		button.pressed.emit()
