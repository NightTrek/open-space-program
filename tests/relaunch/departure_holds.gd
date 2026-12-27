extends "res://tests/relaunch/day.gd"
## A key released after arming belongs to the earlier manual input.
## Drive the production scene through the same viewport as relaunch_controls.


func _pad(tag: String, target_m: float) -> void:
	var s: Dictionary = line.active().state
	check("holds." + tag, [line.control_owner(), line.computer().state.get("target_m"),
		line.clock_s, deck.rate, deck.busy(), s.tick, s.stage, s.fuel_kg, s.thrust_n],
		["ascent", target_m, 0.0, 0.0, false, 0, 0, 25700.0, 0.0])


func _arm(tag: String, target_m: float) -> Dictionary:
	var craft: Dictionary = line.active().snapshot()
	await click(PATH + "Guide")
	_pad(tag + ".armed", target_m)
	check("holds." + tag + ".actuators", line.active().snapshot() == craft, true)
	return line.snapshot()


func _release_key() -> void:
	key(KEY_W, true)
	check("holds.manual", [line.control_owner(), line.active().state.controls.pitch], ["manual", 1.0])
	var armed := await _arm("release", 150000.0)
	var repeat := InputEventKey.new()
	repeat.keycode = KEY_W
	repeat.pressed = true
	repeat.echo = true
	root.push_input(repeat, true)
	check("holds.release.echo", line.snapshot() == armed, true)
	key(KEY_W, false)
	_pad("release.up", 150000.0)
	check("holds.release.unchanged", line.snapshot() == armed, true)
	key(KEY_S, true)
	check("holds.new_press", [line.control_owner(), line.active().state.controls.pitch], ["manual", -1.0])
	key(KEY_S, false)
	check("holds.manual_up", line.active().state.controls.pitch, 0.0)


func _rejected(tag: String, height: String, by_pilot: bool) -> void:
	await text_in(PATH + "Height", height)
	await press(KEY_ESCAPE)
	key(KEY_W, true)
	key(KEY_S, true)
	check(tag + ".opposed", line.active().state.controls.pitch, 0.0)
	var held := line.snapshot()
	await click(PATH + "Guide")
	check(tag + ".rejected", departure.get_node("Notice").text.contains("altitude"), true)
	check(tag + ".pilot_rejection", line.reason.contains("altitude"), by_pilot)
	check(tag + ".manual", line.control_owner() == "manual" and line.snapshot() == held, true)
	key(KEY_W, false)
	check(tag + ".remaining", line.active().state.controls.pitch, -1.0)
	root.propagate_notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	check(tag + ".neutral", line.active().state.controls.pitch, 0.0)
	key(KEY_S, false)


func _focus_and_closure() -> void:
	await text_in(PATH + "Height", "165")
	await text_in(PATH + "Bearing", "30")
	await press(KEY_ESCAPE)
	key(KEY_W, true)
	key(KEY_A, true)
	key(KEY_E, true)
	var sticks: Dictionary = line.active().state.controls
	check("holds.focus.sticks", [sticks.pitch, sticks.roll, sticks.yaw], [1.0, -1.0, 1.0])
	var armed := await _arm("focus", 165000.0)
	root.propagate_notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	_pad("focus.lost", 165000.0)
	key(KEY_W, false)
	key(KEY_A, false)
	key(KEY_E, false)
	check("holds.focus.unchanged", line.snapshot() == armed, true)

	key(KEY_W, true)
	key(KEY_S, true)
	check("holds.opposed.neutral", line.active().state.controls.pitch, 0.0)
	armed = await _arm("opposed", 165000.0)
	key(KEY_W, false)
	check("holds.opposed.first", line.snapshot() == armed, true)
	key(KEY_S, false)
	check("holds.opposed.last", line.snapshot() == armed, true)

	key(KEY_W, true)
	armed = await _arm("close", 165000.0)
	await click(PATH + "Back")
	check("holds.close.exterior", not departure.visible and deck.sky.visible, true)
	_pad("close.back", 165000.0)
	key(KEY_W, false)
	check("holds.close.unchanged", line.snapshot() == armed, true)
	if not await _open_departure("holds.reopen"):
		return
	check("holds.reopen.settings", [departure.get_node("Height").text, departure.get_node("Bearing").text,
		departure.get_node("Guide").disabled], ["165", "30", true])
	check("holds.reopen.unchanged", line.snapshot() == armed, true)


func _fresh_takeover() -> void:
	key(KEY_W, true)
	await _arm("takeover", 165000.0)
	# S is a new command while W is still physically held. The two keys
	# belong to different pilots and must not cancel each other.
	key(KEY_S, true)
	check("holds.takeover.new", [line.control_owner(), line.active().state.controls.pitch], ["manual", -1.0])
	var manual := line.snapshot()
	key(KEY_W, false)
	check("holds.takeover.old", line.snapshot() == manual, true)
	key(KEY_S, false)
	check("holds.takeover.neutral", line.active().state.controls.pitch, 0.0)


func _switch_craft() -> void:
	key(KEY_W, true)
	await _arm("switch", 165000.0)
	var rocket := line.current()
	var armed := rocket.snapshot()
	await click("Nav/Workshop")
	await click("Workshop/Horizontal")
	await click("Workshop/Fly")
	check("holds.switch.swift", [line.active().state.name, line.selected], ["Swift", 1])
	if not await _open_departure("holds.swift"):
		return
	key(KEY_S, true)
	check("holds.swift.stick", line.active().state.controls.pitch, -1.0)
	var fleet := line.snapshot()
	key(KEY_W, false)
	check("holds.swift.old_release", line.snapshot() == fleet, true)
	key(KEY_S, false)
	check("holds.swift.neutral", line.active().state.controls.pitch, 0.0)
	check("holds.switch.rocket", rocket.snapshot() == armed, true)


func run() -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://departure-holds.json"
	root.add_child(app)
	await process_frame
	await click("Workshop/Fly")
	deck = app.panels.Range
	line = app.session.line
	check("holds.spire", line.active().state.name, "Spire")
	if await _open_departure("holds.start"):
		await _release_key()
		await _rejected("holds.invalid", "-3", false)
		# A positive request too small to change the radius reaches the pilot.
		await _rejected("holds.declined", "1e-15", true)
		await _focus_and_closure()
		await _fresh_takeover()
		await _switch_craft()
	print("DONE ", count)
	quit(1 if failed else 0)
