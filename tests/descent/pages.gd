extends "res://tests/drafting_ui.gd"
## Switch instruments over the live range. No test-only setup, flight
## injection, or direct page changes can hide a missing control.
var deck


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("instruments." + id, actual, expected)


func _page() -> String:
	return str(deck.pages.current.name) if deck.pages.current else ""


func _flight() -> void:
	await click("Workshop/Fly")
	deck = app.panels.Range
	line = app.session.line
	var before := line.snapshot()
	var button := app.get_node_or_null("Range/Landing") as Button
	check("visible", button != null and button.is_visible_in_tree() and not button.disabled, true)
	if not button:
		return
	var edge := 0.0
	for id in ["Camera", "Fit", "Flights", "Measure", "Map", "Burns", "Landing", "Workshop"]:
		var control := app.get_node("Range/" + id) as Button
		var bounds := control.get_global_rect()
		check("hitbox." + id, bounds.position.x >= edge and bounds.end.x <= deck.size.x, true)
		edge = bounds.end.x
	await click("Range/Map")
	await click("Range/Landing")
	check("open", _page(), "Descent")
	if _page() != "Descent":
		return
	check("concealed", deck.chart.visible or deck.sky.visible, false)
	await press(KEY_L)
	check("map_back", deck.chart.visible and _page().is_empty(), true)
	await press(KEY_L)
	check("shortcut", _page(), "Descent")
	await press(KEY_N)
	check("planner", _page(), "Planner")
	await press(KEY_ESCAPE)
	check("foreground", deck.chart.visible and _page().is_empty(), true)
	await click("Range/Chart/System")
	check("atlas", _page(), "Atlas")
	await press(KEY_ESCAPE)
	await click("Range/Flights")
	await click("Range/Report/Rehearse")
	check("pairing", _page(), "Docking")
	await press(KEY_ESCAPE)
	check("map_again", deck.chart.visible and _page().is_empty(), true)
	check("preserved", line.snapshot() == before, true)
	await click("Nav/Save")
	await click("Range/Landing")
	await click("Nav/Restore")
	check("restore_closes", _page(), "")
	check("restored", app.session.line.snapshot() == before, true)
	await press(KEY_L)
	check("new_subject", _page() == "Descent" and deck.pages.current._owner == app.session.line.active(), true)
	check("old_released", app.session.line.active() != line.active(), true)
	await press(KEY_ESCAPE)
	check("stopped", deck.rate == 0.0 and not deck.busy(), true)


func run() -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://instruments-day.json"
	root.add_child(app)
	await process_frame
	await _flight()
	print("DONE ", count)
	quit(1 if failed else 0)
