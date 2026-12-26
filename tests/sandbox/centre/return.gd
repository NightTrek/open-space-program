extends "res://tests/drafting_ui.gd"
## Leave a workshop dialog for the fleet. Only an explicit change of
## workshop or checkpoint should replace its pending controls.
const LIB := "Workshop/Overlay/"
const PAD := LIB + "Pad/"
const SHELF := "Workshop/Assemblies/"


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("centre_return." + id, actual, expected)


func _inside(path: String) -> bool:
	var owner := root.gui_get_focus_owner()
	return owner != null and owner.is_visible_in_tree() and str(app.get_path_to(owner)).begins_with(path)


func run() -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://centre-return.json"
	root.add_child(app)
	await process_frame
	await click("Workshop/SaveDesign")
	var saved: Dictionary = app.session.snapshot().duplicate(true)
	await _library()
	await _pad()
	await _parts()
	check("unchanged", app.session.snapshot() == saved, true)
	check("no_save", FileAccess.file_exists(app.slot + ".workshop"), false)
	await _replace()
	app.queue_free()
	await process_frame
	print("DONE ", count)
	quit(1 if failed else 0)


func _library() -> void:
	for mouse in [false, true]:
		var tag := "pointer." if mouse else "key."
		await click("Workshop/Files")
		check(tag + "before", app.has_node(LIB + "Open0"), true)
		await press(KEY_TAB)
		check(tag + "focus_before", _inside(LIB), true)
		var focused := root.gui_get_focus_owner()
		if mouse:
			await click("Nav/Centre")
		else:
			await press(KEY_F1)
		check(tag + "visiting", app.page, "Centre")
		check(tag + "centre_focus", _inside("Centre/"), true)
		await press(KEY_ESCAPE if mouse else KEY_F1)
		check(tag + "back", app.page, "Workshop")
		check(tag + "list", app.has_node(LIB + "Open0") and app.has_node(LIB + "Backup"), true)
		check(tag + "focus", _inside(LIB), true)
		if not mouse:
			check(tag + "same", is_instance_valid(focused) and focused.has_focus(), true)
		await press(KEY_TAB)
		check(tag + "next", _inside(LIB), true)
		await press(KEY_ESCAPE)
		check(tag + "closed", not app.get_node("Workshop/Overlay").visible, true)
		check(tag + "cleanup", app.has_node(LIB + "Open0"), false)
		check(tag + "launcher", app.get_node("Workshop/Files").has_focus(), true)


func _pad() -> void:
	await click("Workshop/Site")
	await click(LIB + "EditPad")
	await text_in(PAD + "Latitude", "41.625")
	await text_in(PAD + "Longitude", "-123.45")
	await press(KEY_F1)
	check("pad.visiting", app.page, "Centre")
	await click("Centre/Back")
	var lat := app.get_node_or_null(PAD + "Latitude") as LineEdit
	var lon := app.get_node_or_null(PAD + "Longitude") as LineEdit
	check("pad.latitude", lat.text if lat else "", "41.625")
	check("pad.longitude", lon.text if lon else "", "-123.45")
	check("pad.focus", lon != null and lon.has_focus(), true)
	await press(KEY_ESCAPE)
	check("pad.cancel", app.has_node(LIB + "EditPad"), true)
	if app.get_node("Workshop/Overlay").visible:
		await press(KEY_ESCAPE)


func _parts() -> void:
	await click("Workshop/Files")
	await click(LIB + "Assemblies")
	await text_in(SHELF + "Search", "fin")
	await press(KEY_F1)
	check("parts.visiting", app.page, "Centre")
	await press(KEY_F1)
	check("parts.field", app.get_node(SHELF + "Search").text, "fin")
	check("parts.focus", app.get_node(SHELF + "Search").has_focus(), true)
	await press(KEY_TAB)
	check("parts.next", _inside(SHELF), true)
	await press(KEY_ESCAPE)
	check("parts.closed", app.get_node("Workshop/Assemblies").visible, false)


func _replace() -> void:
	await click("Workshop/Files")
	await press(KEY_F1)
	await click("Centre/Horizontal")
	check("other.bay", app.session.library.bench.bay, "horizontal")
	check("other.closed", not app.get_node("Workshop/Overlay").visible, true)
	check("other.cleared", app.has_node(LIB + "Open0"), false)
	await click("Workshop/Files")
	check("other.reopened", app.has_node(LIB + "Backup") and _inside(LIB), true)
	await click(LIB + "Close")
	check("other.no_stale_action", app.session.library.bench.bay, "horizontal")
