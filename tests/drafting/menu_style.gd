extends "res://tests/program.gd"
## Review the real workshop controls and keyboard path into the design library.
const Nav = preload("res://client/sandbox/navigation.gd")
const UI = preload("res://client/program/palette.gd")


func _contrast(ink: Color, fill: Color) -> float:
	var a := fill.blend(ink).srgb_to_linear().get_luminance()
	var b := fill.srgb_to_linear().get_luminance()
	return (maxf(a, b) + 0.05) / (minf(a, b) + 0.05)


func _button(tag: String, button: Button) -> void:
	var normal := button.get_theme_stylebox("normal") as StyleBoxFlat
	var hover := button.get_theme_stylebox("hover") as StyleBoxFlat
	var down := button.get_theme_stylebox("pressed") as StyleBoxFlat
	var off := button.get_theme_stylebox("disabled") as StyleBoxFlat
	var focus := button.get_theme_stylebox("focus") as StyleBoxFlat
	check(tag + ".relief", normal.border_width_top > 0 and normal.border_color.get_luminance() >
		normal.bg_color.get_luminance() and normal.shadow_offset.y > 0 and
		normal.shadow_size > 0 and normal.shadow_color.a > 0.0, true)
	check(tag + ".states", hover.bg_color.get_luminance() > normal.bg_color.get_luminance() and
		normal.bg_color.get_luminance() > down.bg_color.get_luminance() and off.bg_color != normal.bg_color, true)
	check(tag + ".focus", focus.border_width_top >= 2 and
		_contrast(focus.border_color, normal.bg_color) >= 3.0, true)
	check(tag + ".text", _contrast(button.get_theme_color("font_color"), normal.bg_color) >= 4.5 and
		_contrast(button.get_theme_color("font_hover_color"), hover.bg_color) >= 4.5 and
		_contrast(button.get_theme_color("font_pressed_color"), down.bg_color) >= 4.5 and
		_contrast(button.get_theme_color("font_disabled_color"), off.bg_color) >= 4.5, true)


func _primary_surface(launch: Button) -> void:
	# The docking picker also uses the primary action over charcoal.
	for state in ["normal", "hover", "pressed"]:
		var fill: Color = launch.get_theme_stylebox(state).bg_color
		check("menu.action_surface." + state, fill.a == 1.0 and
			_contrast(UI.PANEL.blend(fill), UI.PANEL) >= 3.0, true)


func _header_save(save: Button) -> void:
	# Save lives on the navigation bar. Composite transparent faces over
	# their actual background before measuring text and keyboard focus.
	var face := save.get_theme_stylebox("normal") as StyleBoxFlat
	var ring := save.get_theme_stylebox("focus") as StyleBoxFlat
	var idle := Nav.BAR.blend(face.bg_color)
	var over := Nav.BAR.blend(save.get_theme_stylebox("hover").bg_color)
	var down := Nav.BAR.blend(save.get_theme_stylebox("pressed").bg_color)
	var off := Nav.BAR.blend(save.get_theme_stylebox("disabled").bg_color)
	check("save.available", save.is_visible_in_tree() and not save.disabled and
		save.get_rect() == Rect2(931, 15, 95, 42) and save.tooltip_text.contains("flights"), true)
	# The original header raises Save. The Flight centre header groups
	# Save all with Restore and keeps the primary action on the page.
	var raised: bool = (face.bg_color == UI.PRIMARY and face.border_width_top > 0 and
		face.border_color.get_luminance() > idle.get_luminance() and face.shadow_offset.y > 0 and
		face.shadow_size > 0 and face.shadow_color.a > 0.0 and
		off != idle and _contrast(idle, UI.PANEL) >= 3.0 and _contrast(over, UI.PANEL) >= 3.0 and
		_contrast(down, UI.PANEL) >= 3.0)
	var grouped: bool = (save.text == "Save all" and face.bg_color.a == 0.0 and face.shadow_size == 0 and
		save.get_theme_stylebox("disabled").bg_color.a == 0.0 and ring.border_color == UI.FOCUS and
		app.get_node("Nav/Restore").get_theme_stylebox("normal").bg_color == face.bg_color)
	check("save.relief", raised or grouped, true)
	check("save.states", over.get_luminance() > idle.get_luminance() and
		idle.get_luminance() > down.get_luminance() and
		save.get_theme_color("font_disabled_color") != save.get_theme_color("font_color"), true)
	save.grab_focus()
	check("save.focus", save.has_focus() and ring.border_width_top >= 2 and
		_contrast(ring.border_color, idle) >= 3.0 and _contrast(ring.border_color, over) >= 3.0 and
		_contrast(ring.border_color, down) >= 3.0, true)
	check("save.text", _contrast(save.get_theme_color("font_color"), idle) >= 4.5 and
		_contrast(save.get_theme_color("font_focus_color"), idle) >= 4.5 and
		_contrast(save.get_theme_color("font_hover_color"), over) >= 4.5 and
		_contrast(save.get_theme_color("font_pressed_color"), down) >= 4.5 and
		_contrast(save.get_theme_color("font_disabled_color"), off) >= 4.5, true)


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
	var launch: Button = app.get_node("Workshop/Fly")
	var title: LineEdit = app.get_node("Workshop/Title")
	var category: OptionButton = app.get_node("Workshop/Browse/Category")
	_button("library", files)
	# Before a part preview the active workshop action is always Roll out.
	check("menu.rollout", launch.is_visible_in_tree() and not launch.disabled and
		launch.text.begins_with("Roll out"), true)
	_button("rollout", launch)
	_header_save(app.get_node("Nav/Save"))
	_button("category", category)
	_button("adjust", app.get_node("Workshop/Inspector/Adjust"))
	var steel: Color = files.get_theme_stylebox("normal").bg_color
	var green: Color = launch.get_theme_stylebox("normal").bg_color
	check("menu.neutral", steel.s < 0.20, true)
	check("menu.action", green == UI.PRIMARY and green.g > green.r and green.g > green.b, true)
	_primary_surface(launch)
	var focus: Color = files.get_theme_stylebox("focus").border_color
	check("menu.amber", focus.r > focus.g and focus.g > focus.b, true)
	check("menu.entry", title.get_theme_stylebox("focus").border_color == focus, true)
	var popup: Color = category.get_popup().get_theme_stylebox("panel").bg_color
	check("menu.popup", popup.s < 0.20, true)
	check("menu.vertical", _marked("Vertical") and not _marked("Horizontal"), true)
	var save_design: Button = app.get_node("Workshop/SaveDesign")
	save_design.grab_focus()
	var from_save := save_design.has_focus()
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = KEY_TAB
		event.shift_pressed = true
		event.pressed = down
		root.push_input(event, true)
		await process_frame
	check("menu.library_tab", from_save and root.gui_get_focus_owner() == files, true)
	check("menu.library_focus_text", _contrast(files.get_theme_color("font_focus_color"), steel) >= 4.5, true)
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
