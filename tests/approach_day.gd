extends "res://tests/docking_day.gd"
## Start with the workshop and use the same three desks as a player.
## Every operation routes through a visible button, field or key binding.
const ARC := ROOT + "Approach/"
const Commands = preload("res://tests/berthing_commands.gd")


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	failed = failed or not ok
	count += 1
	print("CASE ", JSON.stringify({"id": "APPROACH_DAY." + id, "ok": ok, "actual": actual, "expected": expected}))


func run() -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://approach-day.json"
	root.add_child(app)
	await process_frame
	if OS.get_cmdline_user_args().has("approach_lock"):
		await _lock()
	else:
		await _rendezvous()
	print("DONE ", count)
	quit(1 if failed else 0)


func _rendezvous() -> void:
	await click("Workshop/Fly")
	deck = app.panels.Range
	line = app.session.line
	await click("Range/Flights")
	await click("Range/Report/Rehearse")
	check("paired_control", app.has_node(FORM + "Plan"), true)
	if failed:
		return
	check("no_practice_plan", app.get_node(FORM + "Plan").is_visible_in_tree(), false)
	await text_in(FORM + "Gap", "800")
	await click(FORM + "Confirm")
	check("fresh", line.berth_ids(), [2, 3])
	await click(PILOT + "Return")
	await click("Range/Flights")
	await click("Range/Report/End")
	check("independent", line.berthing() == null, true)
	var before := line.snapshot()
	await click("Range/Flights")
	await click("Range/Report/Live")
	await click(FORM + "Plan")
	var desk = app.get_node_or_null(ARC)
	check("open", desk != null and desk.is_visible_in_tree(), true)
	if failed:
		return
	check("chaser", desk.plan.now().primary == line.flights[1].bodies[0], true)
	check("target", desk.plan.now().target == line.flights[2].bodies[0], true)
	check("awaiting", desk.get_node("Use").disabled and desk.get_node("Arrival").disabled, true)
	await press(KEY_M)
	await press(KEY_Z)
	await press(KEY_SPACE)
	check("keys", before == line.snapshot() and deck.rate == 0.0, true)
	await text_in(ARC + "Span", "-2")
	await click(ARC + "Solve")
	check("invalid", desk.get_node("Notice").text.contains("positive"), true)
	await text_in(ARC + "Span", "210")
	await click(ARC + "Solve")
	await text_in(ARC + "Gap", "42")
	while desk.working():
		await process_frame
	check("no_old", not desk.plan.result and desk.get_node("Use").disabled, true)
	await press(KEY_ESCAPE)
	check("field_escape", desk.is_visible_in_tree(), true)
	await press(KEY_ESCAPE)
	check("pairing_again", app.get_node(FORM).is_visible_in_tree(), true)
	check("dry_run", line.snapshot() == before, true)
	await click(FORM + "Plan")
	await text_in(ARC + "Delay", "60")
	await text_in(ARC + "Gap", "48")
	await text_in(ARC + "Span", "210")
	await click(ARC + "Solve")
	while desk.working():
		await process_frame
	var shot: Dictionary = desk.plan.result
	check("solution", not shot.is_empty(), true)
	if not shot:
		print(desk.get_node("Notice").text)
		return
	check("close", shot.distance_m < 0.1 and shot.speed_mps < 0.001, true)
	check("preview", desk.get_node("Preview").state.gap_m, shot.arrival.gap_m)
	check("offer", desk.get_node("Use").disabled, false)
	check("bare", desk.get_node("Arm").disabled, true)
	check("labels", desk.get_node("Status").text.contains("Rehearsal"), true)
	await inspect("approach_review")
	await click(ARC + "Live")
	check("now", desk.get_node("Preview").state.gap_m, desk.plan.now().view().gap_m)
	await click(ARC + "Arrival")
	check("unpaid", line.snapshot() == before, true)
	await click(ARC + "Use")
	check("scheduled", line.burns().snapshot().nodes.size(), 2)
	check("draft", line.burns().active(), false)
	check("wait_arm", desk.get_node("Fly").disabled, true)
	await click(ARC + "Arm")
	check("armed", line.burns().active(), true)
	check("clock", line.clock_s, 0.0)
	check("independent_after_arm", line.berthing() == null, true)
	await click(ARC + "Fly")
	while deck.busy():
		await process_frame
	await process_frame
	check("arrive", line.clock_s, shot.world_epoch_s)
	check("paid", line.active().state.burned_kg, shot.fuel_kg)
	check("turn", line.burns().status, "Maneuver complete")
	check("drift", line.berthing() == null, true)
	check("lead", line.active().snapshot() == shot.chaser_state, true)
	check("peer", line.flights[2].bodies[0].snapshot() == shot.receiver_state, true)
	check("actual_label", desk.get_node("Status").text.contains("Live"), true)
	check("readout", desk.get_node("Preview").state.a == shot.arrival.a, true)
	check("next", desk.get_node("Handoff").disabled, false)
	await inspect("approach_arrival")
	await click(ARC + "Handoff")
	check("accepted", line.berth_ids(), [2, 3])
	check("manual", line.berthing().view().mode, "manual")
	check("handoff", line.berthing().view().gap_m, shot.arrival.gap_m)
	await click(PILOT + "Guide")
	await _step("6")
	check("steering", line.berthing().view().mode, "guide")
	check("spent", line.active().state.burned_kg > shot.fuel_kg, true)
	await click("Nav/Save")
	check("written", FileAccess.file_exists(app.slot + ".workshop"), true)


func _lock() -> void:
	if not await _restore("inbound"):
		return
	check("active", line.berth_ids(), [2, 3])
	check("paid", line.burns().snapshot().history.size(), 2)
	check("guiding", line.berthing().view().mode, "guide")
	await click("Range/Flights")
	await click("Range/Report/Resume")
	await _step("49")
	check("joined", line.berthing().view().locked, true)
	check("event", line.berthing().view().events.back().kind, "Locked")
	await click("Nav/Save")
	await click("Nav/Restore")
	line = app.session.line
	check("persistent", line.berthing().view().locked, true)
	await click("Range/Flights")
	await click("Range/Report/Resume")
	var flight = app.get_node(ROOT + "Flight")
	var hint: Label = flight.ui.labels.Hint
	var joint: Dictionary = line.berthing().view()
	var saved := FileAccess.get_file_as_bytes(app.slot + ".workshop")
	var at := line.clock_s
	check("restored.lock", joint.gap_m < 0.0 and flight.reading == joint and hint.text.begins_with("Locked")
		and not flight.ui.buttons.Release.disabled and not saved.is_empty(), true)
	await capture("approach_locked")
	await click(PILOT + "Release")
	var spring: Dictionary = line.berthing().view()
	check("spring", spring.status == "Released" and spring.events.back().kind == "Released"
		and spring.mode == "manual" and not spring.locked and spring.closure_mps < 0.0
		and spring.gap_m == joint.gap_m and spring.used_kg == joint.used_kg and line.clock_s == at, true)
	check("spring.hint", hint.text, Commands.OPENING)
	check("spring.labels", Commands.spring_labels(flight.ui.labels, spring.gap_m), true)
	check("spring.help", hint.is_visible_in_tree() and hint.tooltip_text == hint.text
		and hint.accessibility_description == hint.text and hint.get_theme_color("font_color") == Commands.UI.SEA, true)
	var before: Dictionary = app.session.snapshot()
	await capture("approach_released")
	if DisplayServer.get_name() != "headless":
		check("spring.banner", await Commands.banner(flight.eye._glass, "SEPARATING", Commands.UI.SEA), true)
	check("spring.passive", before == app.session.snapshot() and flight.eye.state == spring and flight.reading == spring
		and flight.ui.buttons.Release.disabled and deck.rate == 0.0 and not deck.busy(), true)
	await _step("4")
	check("released", line.berthing().view().gap_m > 0.0, true)
	check("both", line.flights.size(), 3)
	check("clear.drift", flight.reading.status == "Released" and flight.reading.closure_mps < 0.0
		and line.clock_s == at + 4.0 and FileAccess.get_file_as_bytes(app.slot + ".workshop") == saved, true)
	check("clear.hint", hint.text, "Manual steering. Set inputs or choose Guide in, then Play or Advance.")
	await capture("approach_clear")
	if DisplayServer.get_name() != "headless":
		check("clear.banner", await Commands.banner(flight.eye._glass, ""), true)

	# Repeat from the same paid lock without drifting before Clear commands.
	await click("Nav/Restore")
	line = app.session.line
	await click("Range/Flights")
	await click("Range/Report/Resume")
	await click(PILOT + "Release")
	check("repeat.spring", line.berthing().view() == spring and line.clock_s == at, true)
	await click(PILOT + "Zero")
	flight = app.get_node(ROOT + "Flight")
	hint = flight.ui.labels.Hint
	check("zero.motion", Commands.same_release(spring, flight.reading, flight.ui.labels) and flight.reading == line.berthing().view()
		and line.clock_s == at and not flight.running and FileAccess.get_file_as_bytes(app.slot + ".workshop") == saved, true)
	check("zero.hint", [hint.text, hint.tooltip_text, hint.accessibility_description],
		[Commands.OPENING, Commands.OPENING, Commands.OPENING])
	await capture("approach_zero")
	if DisplayServer.get_name() != "headless":
		check("zero.banner", await Commands.banner(flight.eye._glass, "SEPARATING", Commands.UI.SEA), true)
