extends "res://tests/sandbox/flight_focus.gd"
## The first flight event can outlive several clock changes on the pad or runway.
var note: Label
var hint: Label


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("pad_hint." + id, actual, expected)


func _shows(text: String) -> bool:
	return note.is_visible_in_tree() and note.text == text and note.tooltip_text == text


func _start(tag: String, plane := false) -> bool:
	var result := change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	check(tag + ".scene", result, OK)
	if result != OK:
		return false
	await scene_changed
	await process_frame
	app = current_scene
	if plane:
		await click("AssemblyFloor/Toolbar/Horizontal")
	await click("AssemblyFloor/Toolbar/Fly")
	line = app.session.line
	check(tag + ".rollout", [app.page, line.flights.size()], ["Range", 1])
	if app.page != "Range" or not line.active():
		return false
	deck = app.panels.Range
	await press(KEY_F3)
	note = deck.get_node("Time")._status
	hint = deck.get_node("Time/Hint")
	var s: Dictionary = line.active().state
	check(tag + ".initial", [s.name, s.stage, s.tick, line.clock_s, deck.rate, deck.busy(), line.current().events.size()],
		["Swift" if plane else "Spire", 0, 0, 0.0, 0.0, false, 1])
	var text := note.text.to_lower()
	check(tag + ".help", _shows(note.text) and "1×" in text and "stage" in text and
		("pull up" in text and "power" in text if plane else "guide" in text and "throttle" in text), true)
	return true


func _flight_advice(tag: String) -> void:
	var text := note.text.to_lower().replace("1×", "1x")
	var advice := "throttle" in text and "guide" in text
	if line.active().state.bay == "horizontal":
		advice = "power" in text and "pull up" in text
	check(tag + ".note", [_shows(note.text), advice, "select 1x" in text or "start the clock" in text], [true, true, false])


func _rates(tag: String, plane: bool) -> void:
	if not await _start(tag, plane):
		return
	var before: Dictionary = app.session.snapshot().duplicate(true)
	var help := note.text
	var idle := hint.text
	# Read each choice before the solver can advance or append an event.
	for rate in [1, 5, 25]:
		var id := tag + ".speed%d" % rate
		_tap("Time/Speed%d" % rate)
		check(id, [deck.rate, deck.busy(), app.session.snapshot() == before], [float(rate), false, true])
		_flight_advice(id)
		_tap("Time/Speed0")
		check(id + ".pause", [deck.rate, _shows(help), app.session.snapshot() == before], [0.0, true, true])

	# Advance owns the clock even though the selected multiplier is zero.
	await text_in("Range/Time/Interval", "0.125")
	_tap("Time/Jump")
	check(tag + ".advance", [deck.busy(), deck.rate, line.clock_s], [true, 0.0, 0.0])
	_flight_advice(tag + ".advance")
	await physics_frame
	await process_frame
	check(tag + ".arrived", [deck.busy(), deck.rate, line.clock_s, line.current().events.size()], [false, 0.0, 0.125, 1])
	_flight_advice(tag + ".arrived")
	_tap("Time/Speed1")
	await physics_frame
	await process_frame
	var s: Dictionary = line.active().state
	check(tag + ".running", [deck.rate, line.clock_s > 0.125, s.tick > 0, s.stage, line.control_owner(),
		line.current().events.size(), line.burns().snapshot() == before.line.flights[0].burns, hint.text],
		[1.0, true, true, 0, "manual", 1, true, idle])
	_flight_advice(tag + ".running")
	_tap("Time/Speed0")
	var paused: Dictionary = app.session.snapshot().duplicate(true)
	_flight_advice(tag + ".paused")
	check(tag + ".feedback", deck.rate == 0.0 and not note.text.strip_edges().is_empty() and _shows(note.text), true)
	await physics_frame
	await process_frame
	check(tag + ".steady", app.session.snapshot() == paused and deck.rate == 0.0, true)


func _priority() -> void:
	if not await _start("priority"):
		return
	var idle := hint.text
	var before: Dictionary = app.session.snapshot().duplicate(true)
	await text_in("Range/Power/Target", "0")
	_tap("Power/Guide")
	var error := note.text
	check("priority.error", "positive orbital altitude" in error and _shows(error) and app.session.snapshot() == before, true)
	for rate in [1, 0]:
		_tap("Time/Speed%d" % rate)
		check("priority.error%d" % rate, [deck.rate, _shows(error), app.session.snapshot() == before], [float(rate), true, true])

	_tap("Power/Full")
	_tap("Power/Stage")
	var event := note.text
	check("priority.stage", [line.current().events.back().kind, line.active().state.stage, "Stage 0" in event, _shows(event)],
		["Stage 0", 1, true, true])
	var lit := hint.text
	check("priority.lit", hint.is_visible_in_tree() and "Engine lit" in lit and "1×" in lit, true)
	var staged: Dictionary = app.session.snapshot().duplicate(true)
	for rate in [1, 0]:
		_tap("Time/Speed%d" % rate)
		var expected := idle if rate else lit
		check("priority.ignition%d" % rate, [deck.rate, _shows(event), hint.text, hint.accessibility_name,
			line.clock_s, app.session.snapshot() == staged], [float(rate), true, expected, expected, 0.0, true])


func run() -> void:
	await _rates("spire", false)
	await _rates("swift", true)
	await _priority()
	print("DONE ", count)
	quit(1 if failed else 0)
