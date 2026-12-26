extends "res://tests/program.gd"
## Follow the production bay route that puts the same name in two groups.
const FILES := "Workshop/Files"
const MENU := "Workshop/Overlay/"
const COPY_HELP := "Choose “Save a new copy” to add this design to the Library.\n" + \
	"Save from the top bar to keep the entire workshop on disk."
var menu: Control


func _layout(tag: String) -> void:
	var buttons := []
	var clear := true
	for item in menu.get_children():
		if item is Button and item.visible:
			var rect: Rect2 = item.get_rect()
			clear = clear and Rect2(Vector2.ZERO, menu.size).encloses(rect)
			for other in buttons:
				clear = clear and not other.intersects(rect)
			buttons.append(rect)
	check(tag + ".hit_areas", clear, true)


func _contrast(ink: Color, fill: Color) -> float:
	var a := ink.srgb_to_linear().get_luminance()
	var b := fill.srgb_to_linear().get_luminance()
	return (maxf(a, b) + 0.05) / (minf(a, b) + 0.05)


func _text_fits(item: Control) -> bool:
	var font := item.get_theme_font("font")
	var size := item.get_theme_font_size("font_size")
	return font.get_string_size(item.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x <= item.size.x


func _copy_help() -> void:
	var copy: Button = menu.get_node("Duplicate")
	check("library.copy_focus", root.gui_get_focus_owner() == copy and copy.text == "Save a new copy" and _text_fits(copy), true)
	check("library.copy_accessible", copy.accessibility_name == copy.text and copy.accessibility_description == COPY_HELP, true)
	check("library.copy_tooltip", _hover(copy) == copy and copy.get_tooltip() == COPY_HELP, true)
	check("library.copy_instructions", menu.get_children().any(func(item):
		if not item is Label or not item.is_visible_in_tree() or item.text != COPY_HELP:
			return false
		var font: Font = item.get_theme_font("font")
		var size: int = item.get_theme_font_size("font_size")
		var extent := font.get_multiline_string_size(item.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size)
		return extent.x <= item.size.x and extent.y <= item.size.y), true)


func _hover(item: Control) -> Control:
	var motion := InputEventMouseMotion.new()
	motion.position = item.get_global_rect().get_center()
	root.push_input(motion, true)
	return root.gui_get_hovered_control()


func _analysis_frame() -> Array:
	# The two panels share their shade, heading, subtitle and Close controls.
	await click("Workshop/Analysis")
	if not menu.visible or menu.get("mode") != "Analysis":
		return []
	var heading: Label = menu.get_node("Heading")
	var subtitle: Label = menu.get_node("Subtitle")
	var panel: Panel = menu.get("_panel")
	return [menu.get("_shade").color, panel.get_rect(), panel.get_theme_stylebox("panel").bg_color,
		heading.get_rect(), heading.get_theme_font_size("font_size"), heading.get_theme_color("font_color"),
		subtitle.get_rect(), subtitle.get_theme_color("font_color"), menu.get_node("Close").get_rect()]


func _presentation() -> void:
	# Check a full page, including both page controls and every creation action.
	var sheet: Panel = menu.get("_panel")
	var surface: Color = sheet.get_theme_stylebox("panel").bg_color
	var last: Button = menu.get_node("Open4")
	var example: Button = menu.get_node("Spire")
	var backup: Button = menu.get_node("Backup")
	var copy: Button = menu.get_node("Duplicate")
	check("library.filed_copy", copy.tooltip_text == COPY_HELP and copy.accessibility_description == COPY_HELP, true)
	check("library.saved_first", last.get_rect().end.y <= menu.get_node("BlankRocket").position.y and
		last.get_rect().end.y <= example.position.y and example.get_rect().end.y <= backup.position.y, true)
	var warning := "Replace the entire workshop, including all flights, with the prior save."
	check("library.backup_warning", menu.get_children().any(func(item):
		return item is Label and item.is_visible_in_tree() and item.text == warning and _text_fits(item)), true)
	check("library.backup_accessible", backup.accessibility_name.begins_with(backup.text) and
		backup.accessibility_name.contains(warning) and backup.tooltip_text.contains(warning), true)
	var ink := backup.get_theme_color("font_color")
	check("library.backup_ink", ink.r > ink.g and ink.g > ink.b, true)
	var flat := true
	var rings := true
	var readable := true
	var fits := true
	var clipped := []
	for item in menu.get_children():
		if (item is Button or item is Label) and not _text_fits(item):
			clipped.append(item.text)
		if item is Label:
			readable = readable and _contrast(item.get_theme_color("font_color"), surface) >= 4.5
			fits = fits and sheet.get_rect().encloses(item.get_rect())
		if not item is Button:
			continue
		fits = fits and sheet.get_rect().encloses(item.get_rect())
		var normal: StyleBoxFlat = item.get_theme_stylebox("normal")
		var hover: StyleBoxFlat = item.get_theme_stylebox("hover")
		var focus: StyleBoxFlat = item.get_theme_stylebox("focus")
		flat = flat and normal.shadow_size == 0 and surface.blend(normal.bg_color) != surface.blend(hover.bg_color)
		rings = rings and focus.border_width_top >= 2 and focus.border_color.r > focus.border_color.g and \
			focus.border_color.g > focus.border_color.b and _contrast(focus.border_color, surface) >= 3.0
		for label in item.get_children():
			if label is Label:
				fits = fits and item.get_global_rect().encloses(label.get_global_rect())
				if not _text_fits(label):
					clipped.append(label.text)
		for state in ["normal", "hover", "pressed", "disabled"]:
			var fill := surface.blend(item.get_theme_stylebox(state).bg_color)
			var key := "font_color" if state == "normal" else "font_%s_color" % state
			readable = readable and _contrast(item.get_theme_color(key), fill) >= 4.5
			for label in item.get_children():
				if label is Label:
					readable = readable and _contrast(label.get_theme_color("font_color"), fill) >= 4.5
	check("library.flat_actions", flat and backup.get_theme_stylebox("normal").bg_color.a == 0, true)
	check("library.focus_contrast", rings, true)
	check("library.text_contrast", readable, true)
	check("library.sheet_fit", fits, true)
	check("library.clipped", clipped, [])


func _journey() -> void:
	var library = app.session.library
	var before: Dictionary = app.session.snapshot()
	await click(FILES)
	check("library.groups", menu.has_node("Saved") and menu.has_node("Examples"), true)
	if failed:
		return
	check("library.empty", menu.has_node("Empty") and not menu.has_node("Open0"), true)
	check("library.unfiled", menu.get_node("Subtitle").text.contains("Unfiled"), true)
	check("library.initial", root.gui_get_focus_owner() == menu.get_node("Close"), true)
	check("library.focus_width", menu.get_node("Close").get_theme_stylebox("focus").border_width_top >= 2, true)
	await capture("library_empty")
	await press(KEY_TAB)
	check("library.assemblies", root.gui_get_focus_owner() == menu.get_node("Assemblies"), true)
	await press(KEY_TAB)
	_copy_help()
	await press(KEY_ESCAPE)
	check("library.dismiss", root.gui_get_focus_owner() == app.get_node(FILES), true)
	check("library.no_edit", app.session.snapshot() == before, true)
	await click("Nav/New")
	await click("Workshop/Horizontal")
	await click("Workshop/Vertical")
	await click(FILES)
	check("library.route", library.files.keys(), [1, 3, 2])
	check("library.saved", menu.get_node("Open0").accessibility_name.contains("01") and
		menu.get_node("Open0").accessibility_name.contains("Spire"), true)
	check("library.sample", menu.get_node("Spire").accessibility_name.contains("example"), true)
	check("library.active", menu.get_node("Open2").accessibility_name.contains("Editing"), true)
	check("library.current", menu.get_node("Subtitle").text.contains("02"), true)
	_layout("library")
	await capture("library_menu")
	await click(MENU + "Open0")
	check("library.recall", [library.current, library.bench.title, library.files.size()], [1, "Spire", 3])
	# Stress pagination with identical names and an edit to the current file.
	for i in 3:
		library.file(true)
	var title := "Long prototype " + "W".repeat(48)
	library.bench.rename_design(title)
	library.file(true)
	await click(FILES)
	var subtitle: Label = menu.get_node("Subtitle")
	check("library.long_subtitle", subtitle.tooltip_text.ends_with(title) and not _text_fits(subtitle) and
		subtitle.text_overrun_behavior == TextServer.OVERRUN_TRIM_ELLIPSIS and
		subtitle.get_rect().end.x <= menu.get_node("Assemblies").position.x, true)
	check("library.subtitle_hover", _hover(subtitle) == subtitle and subtitle.get_tooltip().ends_with(title), true)
	await press(KEY_ESCAPE)
	library.bench.rename_design("Bench revision")
	before = app.session.snapshot()
	await click(FILES)
	check("library.dirty", menu.get_node("Subtitle").text.contains("Unsaved") and
		menu.get_node("Subtitle").text.contains("Bench revision"), true)
	menu.get_node("NextPage").grab_focus()
	await press(KEY_ENTER)
	check("library.next_focus", root.gui_get_focus_owner() == menu.get_node("Open0"), true)
	_layout("library.page2")
	check("library.long", menu.get_node("Open1").tooltip_text.contains(title), true)
	var number: Label = menu.get_node("Open1").get_child(2)
	check("library.long_id", number.text == "%02d" % library.current and _text_fits(number), true)
	check("library.editing", menu.get_node("Open1").accessibility_name.contains("Editing"), true)
	await capture("library_page")
	await click(MENU + "PrevPage")
	check("library.prev_focus", root.gui_get_focus_owner() == menu.get_node("Open0"), true)
	await press(KEY_ESCAPE)
	check("library.browse", app.session.snapshot() == before, true)
	await click(FILES)
	for i in menu.get_child_count() + 1:
		if root.gui_get_focus_owner() == menu.get_node("Spire"):
			break
		await press(KEY_TAB)
	check("library.tab_sample", root.gui_get_focus_owner() == menu.get_node("Spire"), true)
	await press(KEY_ENTER)
	check("library.example", [library.current, library.bench.title], [0, "Spire"])
	check("library.kept_edit", library.files[library.next - 1].name, "Bench revision")


func _multiline_title() -> void:
	var library = app.session.library
	var title := "\u0085Spire\u2028Study\u2029B\u0085C\u2029"
	library.bench.rename_design(title)
	var id: int = library.file(true)
	await click(FILES)
	await click(MENU + "NextPage")
	var last: int = (library.files.size() - 1) % 5
	var row: Button = menu.get_node("Open%d" % last)
	var caption: Label = row.get_child(0)
	var subtitle: Label = menu.get_node("Subtitle")
	check("library.single_line", caption.text == "Spire Study B C", true)
	check("library.subtitle", subtitle.text.ends_with("Spire Study B C"), true)
	check("library.title_fit", caption.get_rect().end.y <= row.get_child(1).position.y and
		subtitle.get_rect().end.y < menu.get_node("Saved").position.y, true)
	# Keep the raw separators out of the line-delimited test report.
	check("library.original", [library.files[id].name == title, library.bench.title == title], [true, true])
	await press(KEY_ESCAPE)
	library.bench.rename_design("Ordinary title")
	await click(FILES)
	check("library.after_unicode", subtitle.text.ends_with("Ordinary title") and
		subtitle.get_rect().end.y < menu.get_node("Saved").position.y, true)


func run() -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://library-menu.json"
	root.add_child(app)
	await process_frame
	menu = app.get_node("Workshop/Overlay")
	var original := await _analysis_frame()
	await press(KEY_ESCAPE)
	await _journey()
	if not failed:
		await _multiline_title()
		_presentation()
		await press(KEY_ESCAPE)
		var current := await _analysis_frame()
		check("library.analysis_reset", not original.is_empty() and current == original, true)
		var subtitle: Label = menu.get_node("Subtitle")
		check("library.analysis_hover", _hover(subtitle) == menu and subtitle.mouse_filter == Control.MOUSE_FILTER_IGNORE, true)
	print("DONE ", count)
	quit(1 if failed else 0)
