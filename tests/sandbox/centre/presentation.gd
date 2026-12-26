extends "res://tests/drafting_ui.gd"
## Check the same header in assembly, at the range and on the paused centre.
const Nav = preload("res://client/sandbox/navigation.gd")
const NAME := "Aster\u2028Western shore return with secondary payload"


func _contrast(ink: Color, fill: Color) -> float:
	var a := fill.blend(ink).srgb_to_linear().get_luminance()
	var b := fill.srgb_to_linear().get_luminance()
	return (maxf(a, b) + 0.05) / (minf(a, b) + 0.05)


func _readable(button: Button) -> bool:
	var focus: StyleBoxFlat = button.get_theme_stylebox("focus")
	if focus.border_width_top < 2:
		return false
	for state in ["normal", "hover", "pressed", "disabled"]:
		var fill := Nav.BAR.blend(button.get_theme_stylebox(state).bg_color)
		var key := "font_color" if state == "normal" else "font_%s_color" % state
		if _contrast(button.get_theme_color(key), fill) < 4.5:
			return false
		if state != "disabled" and _contrast(focus.border_color, fill) < 3.0:
			return false
		for item in button.get_children():
			if item is Label and item.visible and _contrast(item.get_theme_color("font_color"), fill) < 4.5:
				return false
	return true


func _save_action(tag: String) -> void:
	var save: Button = app.nav.get_node("Save")
	var idle: StyleBoxFlat = save.get_theme_stylebox("normal")
	var ring: StyleBoxFlat = save.get_theme_stylebox("focus")
	var hover: StyleBoxFlat = save.get_theme_stylebox("hover")
	var held: StyleBoxFlat = save.get_theme_stylebox("pressed")
	check("centre_style.save_" + tag, save.is_visible_in_tree() and not save.disabled and
		save.get_rect() == Rect2(931, 15, 95, 42) and save.text == "Save all" and
		save.accessibility_description == save.tooltip_text and save.tooltip_text.contains("flights") and
		idle.bg_color.a == 0.0 and idle.shadow_size == 0 and hover.bg_color.a > 0.0 and
		held.bg_color != hover.bg_color and ring.border_color == Nav.GOLD and _readable(save), true)


func _strip() -> void:
	var nav: Control = app.nav
	var save: Button = nav.get_node("Save")
	var quiet := true
	var readable := true
	var fits := true
	var bounds := []
	for item in nav.get_children():
		if not item is Button:
			continue
		var idle: StyleBoxFlat = item.get_theme_stylebox("normal")
		if item != save:
			quiet = quiet and idle.bg_color.a == 0.0 and idle.shadow_size == 0
		readable = readable and _readable(item)
		fits = fits and nav.get_global_rect().encloses(item.get_global_rect())
		for taken in bounds:
			fits = fits and not taken.intersects(item.get_rect())
		bounds.append(item.get_rect())
	check("centre_style.quiet_strip", quiet and Nav.BAR.s < 0.2, true)
	check("centre_style.save_scope", save.text == "Save all" and save.tooltip_text.contains("flights") and
		save.text != app.get_node("Workshop/SaveDesign").text, true)
	check("centre_style.header_contrast", readable, true)
	check("centre_style.header_fit", fits, true)
	check("centre_style.assembly_tab", nav.get_node("Workshop").get_theme_color("font_color") !=
		nav.get_node("Range").get_theme_color("font_color"), true)


func _empty(menu: Control) -> void:
	var first := menu.get_node("FirstFlight")
	var labels := first.get_children().filter(func(c): return c is Label and c.visible)
	check("centre_style.first_step", labels.size() == 1 and labels[0].text.contains("Roll out"), true)
	check("centre_style.restore", menu.get_children().any(func(c):
		return c is Label and c.visible and c.text.contains("Resume") and c.text.contains("Restore")), true)
	for id in ["Bearing", "Resume"]:
		var action: Button = menu.get_node(id)
		check("centre_style.quiet_" + id, action.is_visible_in_tree() and action.disabled and
			action.get_theme_stylebox("disabled").bg_color.a == 0.0 and _readable(action), true)
	check("centre_style.bay_contrast", _readable(menu.get_node("Vertical")) and
		_readable(menu.get_node("Horizontal")) and _readable(menu.get_node("Back")), true)


func _live(menu: Control, empty_height: float) -> void:
	var bay: Button = menu.get_node("Vertical")
	var row: Button = menu.get_node("Fleet/Rows/Piece0")
	var resume: Button = menu.get_node("Resume")
	var clean := NAME.replace("\u2028", " ")
	check("centre_style.preview_space", empty_height > bay.get_node("Preview").size.y and
		bay.get_rect().end.y < menu.get_node("Fleet").position.y, true)
	check("centre_style.full_name", bay.accessibility_name.contains(clean) and row.accessibility_name.contains(clean)
		and resume.accessibility_name.contains(clean) and app.session.library.bench.title == NAME, true)
	var title := bay.get_node_or_null("Design") as Label
	var count_label := bay.get_node_or_null("Parts") as Label
	check("centre_style.parts_visible", title and count_label and count_label.text == "7 parts" and
		title.text == clean and title.get_line_count() == 1 and not title.get_rect().intersects(count_label.get_rect()), true)
	check("centre_style.flight_contrast", _readable(row) and _readable(resume) and _readable(menu.get_node("Bearing")), true)
	check("centre_style.live", resume.is_visible_in_tree() and resume.has_focus() and not resume.disabled and
		not menu.get_node("FirstFlight").visible and menu.get_node("Fleet").visible, true)


func _flight_label() -> void:
	# Retiring flights leaves their launch numbers in the range counter.
	await click("Centre/Vertical")
	var saved: Dictionary = app.session.line.snapshot()
	saved.serial = 9_999_999
	check("centre_style.serial", app.session.line.restore(saved), true)
	await click("Workshop/Fly")
	var label: Label = app.nav.get("_focus")
	var font := label.get_theme_font("font")
	var size := label.get_theme_font_size("font_size")
	var width := font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	check("centre_style.flight_clip", label.is_visible_in_tree() and label.text.begins_with("Flight 10000000")
		and label.text.ends_with("Vela") and width > label.size.x and
		label.text_overrun_behavior == TextServer.OVERRUN_TRIM_ELLIPSIS, true)
	var owner: Button = app.get_node("Nav/Range")
	owner.grab_focus()
	var motion := InputEventMouseMotion.new()
	motion.position = label.get_global_rect().get_center()
	root.push_input(motion, true)
	check("centre_style.flight_hover", root.gui_get_hovered_control() == label and label.get_tooltip() == label.text, true)
	check("centre_style.flight_accessible", label.accessibility_name == label.text and
		label.focus_mode == Control.FOCUS_NONE and root.gui_get_focus_owner() == owner, true)
	await press(KEY_F1)
	check("centre_style.flight_exit", not label.is_visible_in_tree() and app.get_node("Centre/Resume").has_focus(), true)


func _new_designs() -> void:
	# Empty drafts need explicit filing before starting over in either bay.
	await click("Centre/Vertical")
	var button: Button = app.get_node("Nav/New")
	var library = app.session.library
	for kind: String in ["rocket", "plane"]:
		if kind == "plane":
			await click("Workshop/Horizontal")
		await click("Nav/New")
		check("centre_style.new_" + kind, button.text == "New " + kind and
			button.tooltip_text.contains("Save design") and button.tooltip_text.contains("empty draft") and
			button.accessibility_description == button.tooltip_text, true)
		var title := "Unbuilt " + kind
		await text_in("Workshop/Title", title)
		await click("Workshop/SaveDesign")
		var id: int = library.current
		await click("Nav/New")
		check("centre_style.keep_" + kind, library.files.has(id) and library.files[id].name == title and
			library.files[id].parts.is_empty() and library.bench.title != title, true)


func run() -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://centre-presentation.json"
	root.add_child(app)
	await process_frame
	_strip()
	_save_action("assembly")
	await click("Nav/Centre")
	var menu: Control = app.get_node("Centre")
	_empty(menu)
	_save_action("first_visit")
	var empty_height: float = menu.get_node("Vertical/Preview").size.y
	await capture("centre_overview")
	await press(KEY_TAB)
	await press(KEY_TAB)
	check("centre_style.skip_disabled", menu.get_node("Back").has_focus(), true)
	await click("Centre/Vertical")
	await text_in("Workshop/Title", NAME)
	await click("Workshop/Fly")
	_save_action("flight")
	await press(KEY_F1)
	await process_frame
	_live(menu, empty_height)
	_save_action("fleet")
	var resume: Button = menu.get_node("Resume")
	check("centre_style.resume_primary", resume.get_theme_stylebox("normal").bg_color == Nav.PRIMARY and
		resume.has_focus() and _readable(resume), true)
	await capture("centre_long_title")
	await _flight_label()
	await _new_designs()
	app.queue_free()
	await process_frame
	print("DONE ", count)
	quit(1 if failed else 0)
