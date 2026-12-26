extends "res://tests/drafting_ui.gd"
## Real title input can contain Unicode line breaks. Fixed-height rows
## must show one line without changing the saved or launched design.
const ENTERED := "Spire\u2028Study\u2029B\u0085Prototype"
const LABEL := "Spire Study B Prototype"


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("centre_titles." + id, actual, expected)


func _caption(tag: String, parent: Control) -> void:
	var found := false
	for node in parent.get_children():
		if node is Label and node.text.contains("Spire"):
			found = true
			check(tag + ".name", node.text.contains(LABEL), true)
			check(tag + ".inside", node.get_rect().end.y <= parent.size.y, true)
			check(tag + ".rows", node.get_line_count(), 1)
			break
	check(tag + ".found", found, true)
	check(tag + ".accessible", parent.accessibility_name.contains(LABEL), true)


func run() -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://centre-titles.json"
	root.add_child(app)
	await process_frame
	await text_in("Workshop/Title", ENTERED)
	await click("Workshop/SaveDesign")
	check("entered", app.session.library.bench.title, ENTERED)
	await press(KEY_F1)
	_caption("bay", app.get_node("Centre/Vertical"))
	await press(KEY_F1)
	await click("Workshop/Fly")
	check("launched", app.page, "Range")
	if app.page == "Range":
		var title: Label = app.panels.Range._title
		check("range.name", title.text.contains(LABEL), true)
		check("range.rows", title.get_line_count(), 1)
		await press(KEY_F1)
		_caption("craft", app.get_node("Centre/Fleet/Rows/Piece0"))
		var chosen: Label = app.get_node("Centre/Chosen")
		var details: Label = app.get_node("Centre/Details")
		check("chosen.name", chosen.text.contains(LABEL), true)
		check("chosen.space", not chosen.get_rect().intersects(details.get_rect()), true)
		check("chosen.action", app.get_node("Centre/Resume").accessibility_name.contains(LABEL), true)
		await click("Centre/Bearing")
		var instrument: Label = app.get_node("Range/Oriel/Flight")
		check("instrument.name", instrument.text.contains(LABEL), true)
		check("instrument.rows", instrument.get_line_count(), 1)
		var before: Dictionary = app.session.snapshot().duplicate(true)
		await click("Nav/Save")
		await click("Nav/Restore")
		check("restore", app.session.snapshot() == before, true)
		check("stored", app.session.library.bench.title, ENTERED)
		check("flying", app.session.line.active().state.name, ENTERED)
	app.queue_free()
	await process_frame
	print("DONE ", count)
	quit(1 if failed else 0)
