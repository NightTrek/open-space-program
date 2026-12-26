extends "res://tests/sandbox/library_focus.gd"
## These sheets sit beside the shared overlay. Use the same real header
## press, drag-off cancellation and keyboard shortcuts as the Library.


func _in_sheet(sheet: Control, previous: Control = null) -> bool:
	var owner := root.gui_get_focus_owner()
	return owner and owner != previous and owner.is_visible_in_tree() and sheet.is_ancestor_of(owner) \
		and not (owner is BaseButton and owner.disabled)


func _header(sheet: Control, first: String) -> void:
	var id := str(sheet.name)
	app.slot = "user://sheet-focus-%s.json" % id
	var owner: Control = sheet.get_node(first)
	check(id + ".initial", owner.has_focus(), true)
	await _drag_off_save(id)
	check(id + ".cancel_focus", owner.has_focus(), true)
	await click("Nav/Save")
	check(id + ".save", owner.has_focus() and FileAccess.file_exists(app.slot + ".workshop"), true)
	await _shortcut(KEY_S)
	check(id + ".shortcut", owner.has_focus() and FileAccess.file_exists(app.slot + ".workshop.bak"), true)


func _move(sheet: Control) -> void:
	var id := str(sheet.name)
	# Four Tabs from Save used to reach Aircraft bay underneath the sheet.
	await click("Nav/Save")
	for i in 4:
		var before := root.gui_get_focus_owner()
		await press(KEY_TAB)
		check(id + ".tab%d" % i, _in_sheet(sheet, before), true)
	var owner := root.gui_get_focus_owner()
	await _reverse_tab()
	check(id + ".reverse", _in_sheet(sheet, owner), true)
	await click("Nav/Save")
	await press(KEY_DOWN)
	check(id + ".down", _in_sheet(sheet), true)


func _round_trip(sheet: Control) -> void:
	var id := str(sheet.name)
	var owner := root.gui_get_focus_owner()
	await press(KEY_F1)
	check(id + ".centre", app.page, "Centre")
	await press(KEY_F1)
	check(id + ".return", _in_sheet(sheet) and owner and owner.has_focus(), true)


func _dismiss(sheet: Control, action: String, opener: String) -> void:
	var id := str(sheet.name)
	var target: Button = sheet.get_node(action)
	target.grab_focus()
	await click("Nav/Save")
	await press(KEY_ENTER)
	check(id + ".enter", not sheet.visible, true)
	check(id + ".opener", app.get_node(opener).has_focus(), true)
	if sheet.visible:
		await press(KEY_ESCAPE)
	await click("Nav/Workshop")
	await press(KEY_TAB)
	check(id + ".header", app.get_node("Nav/Range").has_focus(), true)


func _assemblies() -> void:
	await click(FILES)
	await click(SHEET + "/Assemblies")
	var sheet: Control = app.get_node("Workshop/Assemblies")
	check("assemblies.name", sheet.get_node("Name").has_focus(), true)
	await text_in("Workshop/Assemblies/Name", "Return stage")
	await _header(sheet, "Name")
	await _round_trip(sheet)
	check("assemblies.draft", sheet.get_node("Name").text, "Return stage")
	await _move(sheet)
	await _dismiss(sheet, "Back", FILES)


func _loads() -> void:
	await click("Workshop/Analysis")
	await click(SHEET + "/Loads")
	var sheet: Control = app.get_node("Workshop/LoadPaths")
	await _header(sheet, "Back")
	var back: Button = sheet.get_node("Back")
	await _reverse_tab()
	check("loads.wrap", _in_sheet(sheet, back), true)
	await _round_trip(sheet)
	await press(KEY_TAB)
	check("loads.first", back.has_focus(), true)
	await _move(sheet)
	await _dismiss(sheet, "Back", "Workshop/Analysis")


func _pattern() -> void:
	await text_in("Workshop/Browse/Search", "sprit")
	await click("Workshop/Browse/Part0")
	await click("Workshop/Inspector/Side")
	await click("Workshop/Inspector/Radial")
	var amount: int = app.panels.Workshop.inspector.preview_slots + 1
	await text_in("Workshop/Inspector/Count", str(amount))
	await click("Workshop/Inspector/Commit")
	var sheet: Control = app.get_node("Workshop/Pattern")
	await _header(sheet, "Cancel")
	await _move(sheet)
	await _dismiss(sheet, "Cancel", "Workshop/Inspector/Commit")
	# Leaving the bay cancels the pending work. Never start the build.
	await click("Workshop/Inspector/Commit")
	check("pattern.reopened", sheet.visible, true)
	await press(KEY_F1)
	check("pattern.cancelled", app.page == "Centre" and not sheet.visible, true)
	await press(KEY_F1)
	check("pattern.return", app.page == "Workshop" and not sheet.visible, true)
	await click("Nav/Workshop")
	check("pattern.after_return", app.get_node("Nav/Workshop").has_focus(), true)


func run() -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://sheet-focus.json"
	root.add_child(app)
	await process_frame
	await text_in("Workshop/Title", "Caldera")
	await _shortcut(KEY_S)
	check("sheets.title", app.session.library.bench.title, "Caldera")
	original = app.session.snapshot().duplicate(true)
	await _assemblies()
	await _loads()
	await _pattern()
	check("sheets.unchanged", app.session.snapshot() == original, true)
	app.queue_free()
	await process_frame
	print("DONE ", count)
	quit(1 if failed else 0)
