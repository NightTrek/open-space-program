extends "res://tests/cruise_day.gd"
## Start with the workshop rocket. Select one timed escape, approve the
## measured command list and resume a live correction on the stellar leg.
const DESK := "Range/Atlas/Routes/"


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	failed = failed or not ok
	count += 1
	print("CASE ", JSON.stringify({"id": "VOYAGE." + id, "ok": ok, "actual": actual, "expected": expected}))


func inspect(tag: String) -> void:
	await super.inspect("parking_" + tag)


func run() -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://parking-day.json"
	root.add_child(app)
	await process_frame
	match OS.get_cmdline_user_args()[0]:
		"parking_find": await _compare()
		"parking_depart": await _escape()
		"parking_live": await _course_correction()
		"parking_arrive": await _park()
		_: check("unknown_phase", false, true)
	print("DONE ", count)
	quit(1 if failed else 0)


func _compare() -> void:
	await _lift()
	if failed or not await _chart("departure") or not await _target_orra():
		return
	var before := line.snapshot()
	await click(PANEL + "Transfer")
	check("board.available", app.get_node(PANEL + "Compare").disabled, false)
	if failed:
		return
	await click(PANEL + "Compare")
	var routes = deck.get_node_or_null("Atlas/Routes")
	check("board.open", routes and routes.is_visible_in_tree(), true)
	if not routes:
		return
	var locked := true
	while routes.working():
		locked = locked and routes.get_node("Preview").disabled and routes.get_node("Grid/Cell17").disabled
		await process_frame
	check("board.unfinished", locked, true)
	check("board.valid", routes.selection != null and routes.result != null, true)
	if not routes.selection:
		print(routes.get_node("Notice").text)
		return
	check("board.min", routes.selection == routes.result.selected, true)
	check("board.fares", routes.result.attempted, 70)
	var cell: Button = routes.get_node("Grid/Cell31")
	check("board.reachable", cell.disabled, false)
	if cell.disabled:
		return
	await click(DESK + "Grid/Cell31")
	var selected = routes.selection
	check("board.choice", selected == cell.get_meta("candidate"), true)
	check("board.three", absf(selected.required_mps - selected.departure_mps - selected.correction_mps - selected.capture_mps) < 1e-5, true)
	check("board.time", selected.capture_s > selected.encounter_s and selected.encounter_s > selected.escape_s, true)
	check("board.coast", absf(selected.encounter_s - selected.escape_s - selected.duration_s) < 0.0001, true)
	check("board.budget", selected.deficit_mps, 0.0)
	check("board.passive", line.snapshot() == before, true)
	print("Departure ", selected.departure_s, ", coast ", selected.duration_s, " s. Estimate ", selected.required_mps,
		" m/s for three burns. Paths ", routes.result.candidates.size())
	await inspect("compare")
	await click(DESK + "Preview")
	check("trial.show", atlas.solution.get("ok", false), true)
	if not atlas.solution:
		print(atlas.warning)
		return
	check("trial.nodes", atlas.solution.nodes.size(), 3)
	check("trial.estimate", atlas.solution.finite, false)
	check("trial.frames", atlas.proposed.burns.map(func(b): return b.primary), ["vela", "star", "orra"])
	check("trial.exit", absf(atlas.solution.escape_s - 420.0 - selected.escape_s) < 1e-7, true)
	check("trial.entry", absf(atlas.solution.encounter_s - 420.0 - selected.encounter_s) < 1e-7, true)
	check("trial.capture", absf(atlas.solution.arrival_s - 420.0 - selected.capture_s) < 1e-7, true)
	check("trial.departure", absf(atlas.solution.nodes.front().epoch_s - 420.0 - selected.departure_s) < 1e-7, true)
	await click(PANEL + "Refine")
	while atlas.working():
		await process_frame
	var offer: Dictionary = atlas.solution.duplicate(true)
	check("trial.rehearsed", offer.get("finite", false), true)
	if not offer.get("finite", false):
		print(atlas.warning)
		return
	check("trial.scored", offer.has("capture_search"), true)
	if not offer.has("capture_search"):
		return
	var record: Dictionary = offer.capture_search
	check("trial.physical", offer.firings.size(), 3)
	check("trial.limit", offer.converged, true)
	check("trial.improvement", record.improved and record.selected_scale > 0.0, true)
	check("trial.error", offer.distance_m < record.baseline.distance_m, true)
	check("trial.inertia", offer.speed_mps <= 0.02 and offer.distance_m <= 50.0, true)
	check("trial.feedback", app.get_node(PANEL + "Refine").text, "Rehearsed")
	check("trial.control", line.snapshot() == before, true)
	print("Capture improved ", record.baseline.distance_m, " → ", offer.distance_m, " m, ", offer.speed_mps,
		" m/s, used ", offer.fuel_kg, " kg, with scale ", record.selected_scale)
	await inspect("arrival")
	await click(PANEL + "Review")
	planner = deck.get_node_or_null("Planner")
	await _wait()
	check("plan.review", planner and planner.visible and not atlas.visible, true)
	check("plan.complete", planner and planner.proposed().size() == 3, true)
	if not planner or planner.proposed().size() != 3:
		return
	check("plan.measured", planner.trace.get("measured", false), true)
	check("plan.unchanged", before == line.snapshot(), true)
	await _desk("UsePair")
	check("plan.passive", line.burns().active(), false)
	for i in 3:
		check("plan.time.%d" % i, planner.reading.nodes[i].epoch_s, offer.nodes[i].epoch_s)
	await _desk("Arm")
	check("plan.armed", line.burns().active(), true)
	var file := FileAccess.open(CRUISE, FileAccess.WRITE)
	file.store_string(JSON.stringify({"start_kg": line.active().state.fuel_kg, "cost": offer.fuel_kg,
		"end": offer.arrival_s, "pe": offer.periapsis_m, "ap": offer.apoapsis_m,
		"escape": offer.escape_s, "correction": offer.nodes[1].epoch_s, "arrival": offer.encounter_s}, "", true, true))
	file.close()
	await click("Nav/Save")
