extends RefCounted
## Low-emphasis controls leave the raised treatment for filing and launch.
const UI = preload("res://client/program/palette.gd")
const SURFACE := Color("24282c")
const HOVER := Color("383f45")


static func surface(parent: Control, rect: Rect2, fill := SURFACE) -> void:
	var panel := ColorRect.new()
	panel.position = rect.position
	panel.size = rect.size
	panel.color = fill
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(panel)


static func action(button: Button, active := false, ink := UI.TEXT) -> void:
	for key in ["normal", "hover", "pressed", "disabled"]:
		var fill := Color.TRANSPARENT
		if key == "hover":
			fill = HOVER
		elif key == "pressed":
			fill = UI.DARK
		var face := UI.box(fill, 3)
		if active:
			face.border_width_bottom = 2
			face.border_color = UI.LIME
			face.content_margin_bottom = 0
		button.add_theme_stylebox_override(key, face)
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(key, UI.LIME if active else ink)
	button.add_theme_stylebox_override("focus", UI.focus_ring())


static func row(button: Button, active: bool) -> void:
	button.add_theme_stylebox_override("normal", UI.box(UI.SELECTED if active else SURFACE, 3))
	button.add_theme_stylebox_override("hover", UI.box(Color("40573c") if active else HOVER, 3))
	button.add_theme_stylebox_override("pressed", UI.box(UI.DARK, 3))
	button.add_theme_stylebox_override("focus", UI.focus_ring())
