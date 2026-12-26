extends "res://tests/program.gd"
## Review the real workshop controls and keyboard path into the design library.


func _contrast(ink: Color, fill: Color) -> float:
	var a := ink.srgb_to_linear().get_luminance()
	var b := fill.srgb_to_linear().get_luminance()
	return (maxf(a, b) + 0.05) / (minf(a, b) + 0.05)


func _button(tag: String, button: Button) -> void:
	var normal := button.get_theme_stylebox("normal") as StyleBoxFlat
	var hover := button.get_theme_stylebox("hover") as StyleBoxFlat
	var down := button.get_theme_stylebox("pressed") as StyleBoxFlat
	var off := button.get_theme_stylebox("disabled") as StyleBoxFlat
	var focus := button.get_theme_stylebox("focus") as StyleBoxFlat
	check(tag + ".relief", normal.border_width_top > 0 and normal.border_color.get_luminance() >
		normal.bg_color.get_luminance() and normal.shadow_offset.y > 0, true)
	check(tag + ".states", hover.bg_color.get_luminance() > normal.bg_color.get_luminance() and
		normal.bg_color.get_luminance() > down.bg_color.get_luminance() and off.bg_color != normal.bg_color, true)
	check(tag + ".focus", focus.border_width_top >= 2 and
		_contrast(focus.border_color, normal.bg_color) >= 3.0, true)
	check(tag + ".text", _contrast(button.get_theme_color("font_color"), normal.bg_color) >= 4.5 and
		_contrast(button.get_theme_color("font_hover_color"), hover.bg_color) >= 4.5 and
		_contrast(button.get_theme_color("font_pressed_color"), down.bg_color) >= 4.5 and
		_contrast(button.get_theme_color("font_disabled_color"), off.bg_color) >= 4.5, true)


func _marked(bay: String) -> bool:
	var tab: Button = app.get_node("Workshop/" + bay)
	return tab.get_theme_stylebox("normal").border_width_bottom >= 2


func run() -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://menu-style.json"
	root.add_child(app)
	await process_frame
	var before: Dictionary = app.session.snapshot()
	var files: Button = app.get_node("Workshop/Files")
	var save: Button = app.get_node("Nav/Save")
	var title: LineEdit = app.get_node("Workshop/Title")
	var category: OptionButton = app.get_node("Workshop/Browse/Category")
	_button("library", files)
	_button("save", save)
	_button("category", category)
	_button("adjust", app.get_node("Workshop/Inspector/Adjust"))
	var steel: Color = files.get_theme_stylebox("normal").bg_color
	var green: Color = save.get_theme_stylebox("normal").bg_color
	check("menu.neutral", steel.s < 0.20, true)
	check("menu.action", green.g > green.r and green.g > green.b, true)
	# Primary controls must stand out even without their text. The docking
	# picker is also rendered over charcoal when it covers an instrument.
	var panel := preload("res://client/program/palette.gd").PANEL
	for state in ["normal", "hover", "pressed"]:
		var fill: Color = save.get_theme_stylebox(state).bg_color
		check("menu.action_surface." + state, _contrast(fill, panel) >= 3.0, true)
	var focus: Color = files.get_theme_stylebox("focus").border_color
	check("menu.amber", focus.r > focus.g and focus.g > focus.b, true)
	check("menu.entry", title.get_theme_stylebox("focus").border_color == focus, true)
	var popup: Color = category.get_popup().get_theme_stylebox("panel").bg_color
	check("menu.popup", popup.s < 0.20, true)
	check("menu.vertical", _marked("Vertical") and not _marked("Horizontal"), true)
	files.grab_focus()
	await capture("workshop_controls")
	await press(KEY_ENTER)
	check("menu.open", app.get_node("Workshop/Overlay").visible, true)
	check("menu.close_focus", root.gui_get_focus_owner() == app.get_node("Workshop/Overlay/Close"), true)
	await capture("workshop_library")
	await press(KEY_ESCAPE)
	check("menu.return", root.gui_get_focus_owner() == files, true)
	check("menu.preserve", app.session.snapshot() == before, true)
	var row: Button = app.get_node("Workshop/Browse/Part0")
	var idle: Color = row.get_theme_stylebox("normal").bg_color
	check("menu.shelf", idle.s < 0.20, true)
	await click("Workshop/Browse/Part0")
	var selected: Color = row.get_theme_stylebox("normal").bg_color
	check("menu.picked", selected.g > selected.r and selected.g > selected.b and selected != idle, true)
	check("menu.selection", app.get_node("Workshop/Browse").picked == row.part.id, true)
	await click("Workshop/Browse/Part1")
	check("menu.released", row.get_theme_stylebox("normal").bg_color == idle, true)
	await capture("workshop_selection")
	await click("Workshop/Horizontal")
	check("menu.horizontal", _marked("Horizontal") and not _marked("Vertical"), true)
	print("DONE ", count)
	quit(1 if failed else 0)
