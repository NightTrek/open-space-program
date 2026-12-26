extends "res://tests/relaunch/day.gd"
## Flight-deck shortcuts, numeric entry, compass clicks and live manual
## takeover dispatch through the normal range and input event queue.


func _inputs() -> void:
	await click("Workshop/Fly")
	deck = app.panels.Range
	line = app.session.line
	var before := line.snapshot()
	check("controls.power_entry", deck.has_node("Power/Departure"), true)
	if not deck.has_node("Power/Departure"):
		return
	await click("Range/Power/Departure")
	var instrument = deck.get_node_or_null("Departure")
	check("controls.power_opens", instrument != null and instrument.is_visible_in_tree(), true)
	if not instrument:
		return
	await click(PATH+"Back")
	check("controls.no_launch", not instrument.visible and line.snapshot() == before, true)
	if not await _open_departure("controls"):
		return
	check("controls.bounds", departure.get_global_rect() == Rect2(0, 76, 1280, 724), true)
	check("controls.hidden", not deck.sky.visible and not deck.chart.visible, true)
	check("controls.available", not departure.get_node("Guide").disabled, true)
	check("controls.bearing", departure.get_node("Bearing").text, "90")
	check("controls.height", departure.get_node("Height").text, "150")
	var dial: Control = departure.get_node("Compass")
	var centre: Vector2 = dial.get_global_rect().get_center()
	await mark(centre + Vector2(90, -90), MOUSE_BUTTON_LEFT)
	check("controls.direction", departure.get_node("Bearing").text.to_float(), 45.0)
	check("controls.plane", absf(departure.reading.plan.inclination_deg-45.0) < 1e-8, true)
	await click(PATH+"West")
	check("controls.reverse", departure.reading.plan.heading_deg, 270.0)
	await text_in(PATH+"Height", "-3")
	await click(PATH+"Guide")
	check("controls.rejected", line.computer().active(), false)
	check("controls.message", departure.get_node("Notice").text.contains("altitude"), true)
	await text_in(PATH+"Height", "150")
	await text_in(PATH+"Bearing", "30")
	await press(KEY_Z)
	await press(KEY_ESCAPE)
	check("controls.private", before == line.snapshot(), true)
	await inspect("departure_heading")
	# A different launch can be armed while the page is closed.
	await press(KEY_H)
	await text_in("Range/Power/Target", "165")
	_tap("Range/Power/Guide")
	_tap("Range/Time/Speed0")
	if not await _open_departure("from_range"):
		return
	check("from_range.active", line.computer().active(), true)
	check("from_range.target", departure.get_node("Height").text.to_float(), 165.0)
	check("from_range.bearing", departure.get_node("Bearing").text.to_float(), 90.0)
	check("from_range.plane", departure.reading.plan.inclination_deg, 0.0)
	await click(PATH+"Manual")
	check("from_range.paused", line.clock_s, 0.0)
	await text_in(PATH+"Height", "150")
	await text_in(PATH+"Bearing", "30")
	await click(PATH+"Guide")
	check("controls.armed", line.computer().active(), true)
	check("controls.goal", absf(line.computer().state.normal[0]+0.5) < 1e-12, true)
	check("controls.disabled", not departure.get_node("Bearing").editable, true)
	await mark(centre + Vector2(-30, 60), MOUSE_BUTTON_LEFT)
	check("controls.locked", absf(line.computer().state.normal[0]+0.5) < 1e-12, true)
	await _step("1")
	check("controls.ignition", line.active().state.thrust_n > 0.0, true)
	key(KEY_W, true)
	check("controls.override", line.computer().active(), false)
	check("controls.pitch", line.active().state.controls.pitch, 1.0)
	key(KEY_S, true)
	check("controls.opposed", line.active().state.controls.pitch, 0.0)
	key(KEY_W, false)
	check("controls.reverse_pitch", line.active().state.controls.pitch, -1.0)
	await press(KEY_H)
	check("controls.release", line.active().state.controls.pitch, 0.0)
	check("controls.back", not departure.visible and deck.sky.visible, true)
	if not await _open_departure("again"):
		return
	await press(KEY_Z)
	check("controls.power", line.active().state.controls.throttle, 1.0)
	await press(KEY_X)
	check("controls.cut", line.active().state.controls.throttle, 0.0)
	await press(KEY_SPACE)
	check("controls.live", deck.rate, 1.0)
	await press(KEY_SPACE)
	check("controls.pause", deck.rate, 0.0)
	await press(KEY_ESCAPE)
	check("controls.leave", not departure.visible and deck.sky.visible, true)


func run() -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://relaunch-controls.json"
	root.add_child(app)
	await process_frame
	await _inputs()
	print("DONE ", count)
	quit(1 if failed else 0)
