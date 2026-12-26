extends "res://tests/astrodynamics/orbital_atlas.gd"
## A partial exponent is visible text, never an executed flight request.
const Settings = preload("res://client/atlas/perturbation_settings.gd")


func _run() -> void:
	var actor := vehicle(1750000.0, 0.0)
	var queue := Queue.new()
	atlas = Atlas.new()
	atlas.position = Vector2(0, 76)
	root.add_child(atlas)
	var state := [actor.snapshot(), queue.snapshot()]
	atlas.present(actor, [], 120.0, queue, false)
	await process_frame
	atlas.inspect(41.75, true)
	var duration: float = atlas.span_s
	await type_number("Time", "8e-")
	check("decimal.time", atlas.cursor_s, 41.75)
	check("decimal.time_reason", not atlas.warning.is_empty(), true)
	await type_number("Span", "1e+")
	check("decimal.span", atlas.span_s, duration)
	await type_number("Span", "4500")
	await type_number("Time", ".125e+2")
	check("decimal.pinned", atlas.cursor_s, 12.5)
	await click("Transfer")
	await type_number("Earliest", "4E-")
	await click("Compare")
	check("decimal.early", not atlas.has_node("Routes") or not atlas.get_node("Routes").visible, true)
	if atlas.has_node("Routes") and atlas.get_node("Routes").visible:
		press(KEY_ESCAPE)
	await type_number("Earliest", "0")
	await type_number("Altitude", "120e+")
	await click("Find")
	check("decimal.search", atlas.solution.is_empty() and not atlas.warning.is_empty(), true)
	await type_number("Altitude", "120")
	await click("Compare")
	var routes = atlas.get_node_or_null("Routes")
	check("decimal.route", routes and routes.visible, true)
	if routes and routes.visible:
		await _bad_entry(routes, "Stride", "1e-", "Search", "positive", "route")
		press(KEY_ESCAPE)
	await click("Target")
	await click("Passes")
	var passes = atlas.get_node_or_null("Passes")
	check("decimal.passes", passes and passes.visible, true)
	if passes and passes.visible:
		await _bad_entry(passes, "Metres", "1E+", "Scan", "positive", "passes")
		press(KEY_ESCAPE)
	check("decimal.isolated", [actor.snapshot(), queue.snapshot()] == state, true)
	atlas.queue_free()
	await process_frame
	_decimals()
	print("DONE ", count)
	quit(1 if failed else 0)


func _bad_entry(panel, field: String, raw: String, submit: String, hint: String, tag: String) -> void:
	var line := panel.get_node(field) as LineEdit
	line.text = raw
	line.text_changed.emit(raw)
	var where: Vector2 = panel.get_node(submit).get_global_rect().get_center()
	button(where, MOUSE_BUTTON_LEFT, true)
	button(where, MOUSE_BUTTON_LEFT, false)
	await process_frame
	check("decimal." + tag + "_reject", panel.get_node("Notice").text.contains(hint), true)


func _decimals() -> void:
	var bad := ["", "+", ".", "e", "1e+", "1.e-", "++2", "1 2", "1.2.3", "2e--1", "1e1e2",
		"NaN", "INF", "-inf", "1e350", "1e-350", "1e" + "9".repeat(300), "1e-" + "9".repeat(300)]
	for i in bad.size():
		check("decimal.reject." + str(i), is_nan(Settings.read_number(bad[i], 4.25)), true)
	for item in [[".125", 0.125], ["+12.", 12.0], ["1.e+2", 100.0], ["-.125E-1", -0.0125],
			["0e" + "9".repeat(300), 0.0], ["0." + "0".repeat(500) + "5E501", 5.0]]:
		check("decimal.valid." + str(item[1]), Settings.read_number(item[0], 4.25), item[1])
	var exact := 5931.228244312994
	check("decimal.precision", Settings.read_number(Settings.number(exact), exact), exact)
	check("decimal.subnormal", Settings.read_number("5e-324", 2.0) > 0.0, true)
	check("decimal.too_small", is_nan(Settings.read_number("1e-324", 2.0)), true)
