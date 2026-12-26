extends "res://tests/program.gd"
## Follow the production bay route that puts the same name in two groups.
const FILES := "Workshop/Files"
const MENU := "Workshop/Overlay/"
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
	await _journey()
	if not failed:
		await _multiline_title()
	print("DONE ", count)
	quit(1 if failed else 0)
