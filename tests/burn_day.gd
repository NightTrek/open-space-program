extends "res://tests/drafting_ui.gd"
## Use the shipped player controls, pause and save after launch, then restart
## at the programmed burn and again while the physical engine is firing.
const NEIGHBOR := "Independent save slot"
var deck
var planner


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	if not ok and actual is float and expected is float:
		print("Clock difference in seconds ", String.num_scientific(actual - expected))
	failed = failed or not ok
	count += 1
	print("CASE ", JSON.stringify({"id": "BURN_DAY." + id, "ok": ok, "actual": actual, "expected": expected}))


func _tap(path: String) -> void:
	var control: Button = app.get_node(path)
	for down in [true, false]:
		var button := InputEventMouseButton.new()
		button.button_index = MOUSE_BUTTON_LEFT
		button.position = control.get_global_rect().get_center()
		button.pressed = down
		root.push_input(button, true)


func _wait() -> void:
	await process_frame
	while deck.busy() or (planner and planner.visible and planner.busy()):
		await process_frame


func _advance(seconds: String) -> void:
	await text_in("Range/Time/Interval", seconds)
	await click("Range/Time/Jump")
	await _wait()


func _path(id: String) -> String:
	return str(app.get_path_to(planner.find_child(id, true, false)))


func _desk(id: String) -> void:
	await click(_path(id))
	await _wait()


func _open() -> void:
	await click("Range/Burns")
	planner = deck.get_node("Planner")
	await _wait()


func _separate() -> bool:
	return FileAccess.get_file_as_string(app.slot) == NEIGHBOR


func _restore(tag: String) -> bool:
	await click("Nav/Restore")
	var loaded: bool = app.page == "Range"
	check(tag + ".restored", loaded, true)
	if not loaded:
		return false
	line = app.session.line
	deck = app.panels.Range
	check(tag + ".paused", deck.rate == 0.0 and not deck.busy(), true)
	check(tag + ".separate_slot", _separate(), true)
	return true


func _depart() -> void:
	# Use a private sentinel at the old slot to detect accidental writes in
	# any process, including when restoring through the active planner.
	var neighbor := FileAccess.open(app.slot, FileAccess.WRITE)
	neighbor.store_string(NEIGHBOR)
	neighbor.close()
	await click("Nav/Save")
	check("separate_start", _separate(), true)
	check("opened_bay", app.page, "Workshop")
	await click("Workshop/Fly")
	check("opened_range", app.page, "Range")
	line = app.session.line
	deck = app.panels.Range
	check("original", line.active().state.name, "Spire")
	check("burns_accessible", deck.has_node("Burns"), true)
	if not deck.has_node("Burns"):
		return
	_tap("Range/Time/Jump")
	check("jump_pending", deck.busy(), true)
	_tap("Range/Flights")
	await click("Range/Report/Close")
	check("jump_cancelled", deck.busy(), false)
	var strip: Control = app.get_node("Range/Time")
	check("clock_display", strip.get_children().any(func(n): return n is Label and n.text.contains("Advancing")), false)
	await press(KEY_M)
	await press(KEY_N)
	planner = deck.get_node("Planner")
	check("planner_open", planner.is_visible_in_tree(), true)
	check("planner_full", planner.get_global_rect() == Rect2(0, 76, 1280, 724), true)
	check("planner_modal", not deck.sky.visible and not deck.chart.visible, true)
	check("planner_paused", deck.rate, 0.0)
	await text_in(_path("Forward"), "9")
	await press(KEY_ESCAPE)
	await press(KEY_Z)
	await press(KEY_G)
	check("modal_no_throttle", line.active().state.controls.throttle, 0.0)
	check("modal_no_gear", line.active().state.controls.gear, 1.0)
	check("draft_private", line.burns().view(line.active()).nodes.size(), 0)
	await press(KEY_ESCAPE)
	check("map_back", deck.chart.visible and not planner.visible, true)
	await press(KEY_M)
	check("sky_back", deck.sky.visible, true)
	# Set the pilot and return to pause in one input batch. Display frame
	# time must not affect the launch epoch.
	_tap("Range/Power/Guide")
	_tap("Range/Time/Speed0")
	check("automatic", line.computer().active(), true)
	check("origin", line.clock_s, 0.0)
	await _open()
	check("guide_in_planner", line.computer().active(), true)
	await text_in(_path("Interval"), "120")
	await _desk("Advance")
	check("guide_still_active", line.computer().active(), true)
	await _desk("Return")
	check("airborne", line.active().state.altitude_m > 1000, true)
	check("ascent_clock", line.clock_s, 120.0)
	check("ascent_separate", _separate(), true)
	await click("Nav/Save")
	check("range_slot", FileAccess.file_exists(app.slot + ".workshop"), true)


func _stage() -> void:
	if not await _restore("stage"):
		return
	check("launch_active", line.computer().active(), true)
	await _advance("130")
	check("staged", line.pieces().size(), 2)
	check("stage_clock", line.clock_s, 250.0)
	await click("Range/Flights")
	await click("Range/Report/Focus1")
	check("secondary", line.focus, 1)
	check("secondary_disabled", deck.get_node("Burns").disabled, true)
	await press(KEY_N)
	check("secondary_readonly", not deck.has_node("Planner"), true)
	await click("Range/Flights")
	await click("Range/Report/Focus0")
	check("primary_enabled", deck.get_node("Burns").disabled, false)
	await click("Nav/Save")


func _orbit() -> void:
	if not await _restore("orbit"):
		return
	await _open()
	await text_in(_path("Interval"), "121.25")
	await _desk("Advance")
	check("insertion_in_planner", planner.reading.now_s, 371.25)
	await _desk("Return")
	check("established", line.computer().status, "Orbit established")
	check("orbital_phase", line.active().state.phase, "orbit")
	check("insertion_epoch", line.clock_s, 371.25)
	check("two_bodies", line.pieces().size(), 2)
	await inspect("burn_range")
	await click("Nav/Save")


func _plan() -> void:
	if not await _restore("schedule"):
		return
	await _open()
	check("desk_clock", planner.reading.now_s, 371.25)
	check("primary", planner.ship == line.active(), true)
	check("unaccompanied", planner.peers.size(), 0)
	check("has_drive", planner.reading.available_mps > 30.0, true)
	var snapshot: Dictionary = line.active().snapshot()
	await text_in(_path("Epoch"), "455")
	await text_in(_path("Forward"), "30")
	await press(KEY_ENTER)
	await _wait()
	check("one_saved", planner.reading.nodes.size(), 1)
	check("first_epoch", planner.reading.nodes.front().epoch_s, 455.0)
	check("no_separation", line.pieces().size(), 2)
	check("confirmed", planner.reading.nodes.front().forward_mps, 30.0)
	check("projected_ap", planner.trace.orbit.apo_m > line.active().state.apoapsis_m, true)
	await inspect("burn_forecast")
	await text_in(_path("Horizon"), "100")
	await _desk("Preview")
	check("physical", planner.physical, true)
	check("forecast_success", planner.trace.status, "Maneuver complete")
	check("forecast_cost", planner.trace.fuel_kg > 0.0, true)
	check("preview_clean", line.active().snapshot() == snapshot, true)
	check("preview_history", planner.reading.history.is_empty(), true)
	await inspect("burn_simulation")
	await _desk("Arm")
	check("scheduled", line.burns().active(), true)
	check("idle_auto", line.computer().active(), false)
	check("planner_savable", app.page, "Range")
	await click("Nav/Save")
	check("saved_armed", app.nav.get_children().any(func(n): return n is Label and n.visible and n.text == "Workshop saved"), true)
	check("separate_after_arm", _separate(), true)


func _ignition() -> void:
	if not await _restore("firing"):
		return
	check("arm_reloaded", line.burns().active(), true)
	check("manual_option", deck.get_node("Power/Guide").text, "Take manual control")
	await press(KEY_N)
	planner = deck.get_node("Planner")
	await _wait()
	check("retained_time", planner.reading.nodes.front().epoch_s, 455.0)
	check("retained_amount", planner.reading.nodes.front().forward_mps, 30.0)
	await _desk("ToNode")
	check("ignition_epoch", line.clock_s, 455.0)
	check("ignition_pause", deck.rate, 0.0)
	await text_in(_path("Interval"), "0.5")
	await _desk("Advance")
	var live: Dictionary = planner.reading.progress
	check("ignition_armed", line.burns().active(), true)
	check("partial_thrust", line.active().state.thrust_n > 0.0, true)
	check("partial_cost", live.used_kg > 0.0, true)
	check("partial_impulse", live.achieved_mps > 0.0 and live.left_mps > 0.0, true)
	check("live_clock", line.active().state.elapsed_s, 455.5)
	var remaining: float = line.active().state.mass_kg * (1.0 - exp(-live.left_mps / planner.reading.exhaust_mps))
	check("live_estimate", absf(planner.trace.fuel_kg - remaining) < 1e-8, true)
	check("live_budget", planner.ui.labels.budget.text.contains("%.2f m/s" % live.left_mps), true)
	await _desk("Results")
	await inspect("burn_live")
	await click("Nav/Save")
	check("firing_saved", app.nav.get_children().any(func(n): return n is Label and n.visible and n.text == "Workshop saved"), true)


func _finish() -> void:
	if not await _restore("finish"):
		return
	var before: Dictionary = line.burns().view(line.active())
	check("progress_present", before.progress.used_kg > 0.0, true)
	check("clock_retained", line.clock_s, 455.5)
	await click("Range/Flights")
	await click("Range/Report/Focus1")
	check("follow_stage", line.focus, 1)
	await _advance("16")
	var shed: float = line.active().state.elapsed_s
	await click("Range/Flights")
	await click("Range/Report/Focus0")
	check("same_epoch", absf(line.active().state.elapsed_s - shed) < 1e-8, true)
	var reading: Dictionary = line.burns().view(line.active())
	check("finished", reading.armed, false)
	check("history", reading.history.size(), 1)
	check("consumed", reading.nodes.size(), 0)
	var event: Dictionary = reading.history.front()
	check("success", event.outcome, "Maneuver complete")
	check("achieved", absf(event.achieved_mps - 30.0) < 1e-4, true)
	check("spent_fuel", event.used_kg > before.progress.used_kg, true)
	check("coasted", line.active().state.thrust_n, 0.0)
	check("raised", line.active().state.apoapsis_m > 155000.0, true)
	check("real_event", line.current().events.any(func(e): return e.kind.begins_with("Maneuver complete")), true)
	await _open()
	await _desk("Results")
	await inspect("burn_receipt")
	await _desk("Return")
	check("return", deck.sky.visible, true)
	await click("Nav/Save")


func _company() -> void:
	if not await _restore("company"):
		return
	check("receipt_kept", line.burns().view(line.active()).history.size(), 1)
	var previous = line.active()
	await click("Range/Workshop")
	await text_in("Workshop/Title", "Osprey")
	await click("Workshop/SaveDesign")
	await click("Workshop/Fly")
	check("flying_pair", line.flights.size(), 2)
	check("new_selected", line.selected, 1)
	await _open()
	await _desk("Target")
	check("has_target", planner.peers.size(), 1)
	check("is_previous", planner.target == previous, true)
	check("stable_number", planner.ui.peers.text.begins_with("01"), true)
	check("new_primary", planner.ship == line.active(), true)
	check("companion_history", planner.reading.history.is_empty(), true)
	check("parked", planner.ui.labels.ap.text, "—")
	await inspect("burn_companion")
	var endpoint: float = line.clock_s + 0.127
	await text_in(_path("Interval"), "0.127")
	await _desk("Advance")
	var now: Dictionary = line.active().state
	check("unaltered_endpoint", line.clock_s, endpoint)
	check("new_age", now.tick, floori((endpoint - line.current().epoch_s) * now.hz))
	check("prior_age", previous.state.tick, floori(endpoint * previous.state.hz))
	await _desk("Return")
	await click("Range/Flights")
	await click("Range/Report/Focus0")
	await _open()
	await _desk("NewBurn")
	await text_in(_path("Forward"), "1")
	await _desk("Apply")
	await _desk("Arm")
	check("another_live", line.burns().active(), true)
	await _desk("Return")
	await click("Range/Power/Guide")
	check("take_over", line.burns().active(), false)
	check("manual_draft", line.burns().view(line.active()).nodes.size(), 1)
	await click("Nav/Workshop")
	await click("Nav/Restore")
	check("previous_checkpoint", app.session.line.flights.size(), 1)
	check("other_slot_after_restore", _separate(), true)


func run() -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://burn-day.json"
	root.add_child(app)
	await process_frame
	match OS.get_cmdline_user_args()[0]:
		"burn_depart": await _depart()
		"burn_stage": await _stage()
		"burn_orbit": await _orbit()
		"burn_plan": await _plan()
		"burn_ignition": await _ignition()
		"burn_finish": await _finish()
		"burn_company": await _company()
		_: check("unknown_phase", false, true)
	print("DONE ", count)
	quit(1 if failed else 0)
