extends "res://tests/burn_day.gd"
## Keep all six instrument clocks consistent on the same paused range.
## A rejected interval must not dispatch even a zero-length advance.


func _submit(path: String, value: String) -> void:
	await text_in(path + "Interval", value)
	await click(path + "Advance")
	await _wait()


func _warning(panel: Control) -> bool:
	for item in panel.get_children():
		if item is Label and item.is_visible_in_tree() and "Enter" in item.text and "seconds" in item.text:
			return true
	return false


func _exercise(page: String, child := "") -> void:
	var tag := "interval." + page
	var path := "Range/" + page + "/" + child
	var panel: Control = app.get_node_or_null(path)
	check(tag + ".open", panel != null and panel.is_visible_in_tree(), true)
	if not panel or not panel.is_visible_in_tree():
		return
	var calls := []
	deck.pages.current.advance.connect(func(seconds): calls.append(seconds))
	var field: LineEdit = panel.get_node("Interval")
	for value in ["1e-", "1E+", "-1", "1e-500"]:
		var before: Dictionary = app.session.snapshot()
		await _submit(path, value)
		check(tag + ".reject." + value, [calls, field.text, _warning(panel), app.session.snapshot() == before,
			deck.rate, deck.busy()], [[], value, true, true, 0.0, false])
		calls.clear()
	var valid := {"1e-0": 1.0, "0": 0.0, ".125e+1": 1.25}
	for value in valid:
		var start := line.clock_s
		await _submit(path, value)
		check(tag + ".accept." + value, [calls, line.clock_s - start, _warning(panel), deck.rate, deck.busy()],
			[[valid[value]], valid[value], false, 0.0, false])
		calls.clear()
	await press(KEY_ESCAPE)


func run() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	app = current_scene
	app.slot = "user://instrument-interval.json"
	await process_frame
	await click("AssemblyFloor/Toolbar/Fly")
	deck = app.panels.Range
	line = app.session.line
	await press(KEY_F3)
	await press(KEY_T)
	await _exercise("Pointing")
	await press(KEY_L)
	await _exercise("Descent")
	await press(KEY_H)
	await _exercise("Departure")
	await press(KEY_R)
	await _exercise("Aircraft")
	await click("Range/Measure")
	await click("Range/Report/Structure")
	await _exercise("LoadPaths")
	await click("Range/Flights")
	await click("Range/Report/Rehearse")
	await click("Range/Docking/Pairing/Confirm")
	await _exercise("Docking", "Flight/Console/")
	print("DONE ", count)
	quit(1 if failed else 0)
