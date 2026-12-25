extends "res://tests/atlas_day.gd"
## Fly the same sandbox booster to a different planet, correcting the
## stellar leg after departure. Every saved step resumes in a new process.
const CRUISE := "user://cruise-measurements.json"


func _lift() -> void:
	var neighbor := FileAccess.open(app.slot, FileAccess.WRITE)
	neighbor.store_string(NEIGHBOR)
	neighbor.close()
	await click("Workshop/Fly")
	deck = app.panels.Range
	line = app.session.line
	_tap("Range/Power/Guide")
	_tap("Range/Time/Speed0")
	await _advance("420")
	check("cruise.guidance", line.computer().status, "Orbit established")
	check("cruise.stock", line.active().state.name, "Spire")
	check("cruise.ready", line.clock_s, 420.0)
	await click("Nav/Save")


func _target_orra() -> bool:
	var destination: OptionButton = app.get_node(PANEL + "Destination")
	await click(PANEL + "Destination")
	var menu := destination.get_popup()
	check("choose.open", menu.visible, true)
	if not menu.visible:
		return false
	for i in menu.item_count:
		var focused := menu.get_focused_item()
		if focused >= 0 and destination.get_item_metadata(focused) == "orra":
			break
		await press(KEY_DOWN)
	await press(KEY_ENTER)
	check("choose.closed", not menu.visible, true)
	check("choose.selected", destination.get_item_metadata(destination.selected), "orra")
	check("choose.target", atlas.target_id, "orra")
	return atlas.target_id == "orra"


func _plot_course() -> void:
	if not await _restore("course") or not await _chart("course"):
		return
	if not await _target_orra():
		return
	var initial: Dictionary = line.snapshot()
	await click(PANEL + "Transfer")
	await click(PANEL + "Find")
	while atlas.working():
		await process_frame
	check("course.found", atlas.solution.get("ok", false), true)
	if not atlas.solution:
		print(atlas.warning)
		return
	check("course.count", atlas.solution.nodes.size(), 3)
	check("course.body", atlas.solution.destination, "orra")
	check("course.order", atlas.solution.escape_s < atlas.solution.encounter_s, true)
	await inspect("cruise_window")
	await click(PANEL + "Refine")
	while atlas.working():
		await process_frame
	var offer: Dictionary = atlas.solution.duplicate(true)
	check("course.refined", offer.get("finite", false), true)
	if not offer.get("finite", false):
		print(atlas.warning)
		return
	check("course.events", offer.firings.size(), 3)
	check("course.sun", offer.escape_s < offer.nodes[1].epoch_s and offer.nodes[1].epoch_s < offer.encounter_s, true)
	check("course.away", offer.encounter_s < offer.nodes.back().epoch_s, true)
	check("course.read_only", initial == line.snapshot(), true)
	await inspect("cruise_finite")
	await click(PANEL + "Review")
	planner = deck.get_node_or_null("Planner")
	await _wait()
	check("course.review", planner and planner.visible and not atlas.visible, true)
	check("course.complete", planner and planner.proposed().size() == 3, true)
	if not planner or planner.proposed().size() != 3:
		if planner:
			print(planner.warning)
		return
	check("course.label", planner.ui.buttons.UsePair.text.contains("3"), true)
	var middle: Label = planner.ui.labels.get("correction")
	check("course.correction_time", middle != null and middle.is_visible_in_tree()
		and middle.text.contains("%.2f" % offer.nodes[1].epoch_s), true)
	check("course.hint", planner.ui.labels.hint.text.contains("3 burns"), true)
	check("course.capture_time", planner.ui.labels.arrival.text.contains("%.2f" % offer.nodes.back().epoch_s), true)
	check("course.frame", planner.trace.orbit.get("primary", ""), "orra")
	check("course.measured", planner.trace.get("measured", false), true)
	check("course.preserve", initial == line.snapshot(), true)
	await inspect("cruise_review")
	await _desk("UsePair")
	check("course.nodes", planner.reading.nodes.size(), 3)
	for i in 3:
		check("course.epoch%d" % i, planner.reading.nodes[i].epoch_s, offer.nodes[i].epoch_s)
	check("course.draft", line.burns().active(), false)
	await _desk("Arm")
	check("course.armed", line.burns().active(), true)
	var file := FileAccess.open(CRUISE, FileAccess.WRITE)
	file.store_string(JSON.stringify({"start_kg": line.active().state.fuel_kg, "cost": offer.fuel_kg,
		"end": offer.arrival_s, "pe": offer.periapsis_m, "ap": offer.apoapsis_m,
		"escape": offer.escape_s, "correction": offer.nodes[1].epoch_s, "arrival": offer.encounter_s}, "", true, true))
	file.close()
	await click("Nav/Save")


func _numbers() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(CRUISE))


func _escape() -> void:
	if not await _restore("leave"):
		return
	var observation := _numbers()
	check("leave.schedule", line.burns().view(line.active()).nodes.size(), 3)
	check("leave.active", line.burns().active(), true)
	await _advance(str(ceilf(observation.escape - line.clock_s + 3600.0)))
	check("leave.entered_stellar_frame", System.primary(line.active().state.environment), "star")
	check("leave.booster", System.primary(line.pieces()[1].state.environment), "vela")
	check("leave.fired", line.burns().view(line.active()).history.size(), 1)
	check("leave.boundary", line.current().events.filter(func(e): return e.kind == "Gravity   Vela → Star").size(), 1)
	check("leave.next", line.burns().view(line.active()).nodes.front().epoch_s, observation.correction)
	if not await _chart("leave"):
		return
	check("leave.star", atlas.primary, "star")
	check("leave.coast", atlas.proposed.legs.any(func(leg): return leg.primary == "orra"), true)
	await inspect("cruise_stellar")
	await click("Nav/Save")


func _course_correction() -> void:
	if not await _restore("mid"):
		return
	var observation := _numbers()
	await _open()
	check("mid.body", planner.plot.primary_name, "Star")
	check("mid.another", line.burns().view(line.active()).nodes.size(), 2)
	await _desk("ToNode")
	check("mid.when", absf(line.clock_s - observation.correction) < 1e-7, true)
	await text_in(_path("Interval"), "0.125")
	await _desk("Advance")
	var live: Dictionary = line.active().state
	check("mid.star", System.primary(live.environment), "star")
	check("mid.correction", line.burns().view(line.active()).progress.get("achieved_mps", 0.0) > 0.0, true)
	check("mid.under_power", live.thrust_n > 0.0, true)
	await click("Nav/Save")


func _intercept() -> void:
	if not await _restore("intercept"):
		return
	var observation := _numbers()
	check("intercept.active", line.burns().active(), true)
	check("intercept.thrust", line.active().state.thrust_n > 0.0, true)
	await _advance(str(ceilf(observation.arrival - line.clock_s + 12.0)))
	check("intercept.frame", System.primary(line.active().state.environment), "orra")
	check("intercept.boundary", line.current().events.filter(func(e): return e.kind == "Gravity   Star → Orra").size(), 1)
	var receipt: Dictionary = line.burns().view(line.active())
	check("intercept.past", receipt.history.size(), 2)
	check("intercept.remaining", receipt.nodes.size(), 1)
	check("intercept.air", line.active().state.density_kg_m3, 0.0)
	check("intercept.booster", deck.sky.actors.size(), 1)
	await click("Nav/Save")


func _park() -> void:
	if not await _restore("planet"):
		return
	var observation := _numbers()
	await _advance(str(ceilf(observation.end - line.clock_s + 4500.0)))
	var s: Dictionary = line.active().state
	check("planet.achieved", System.primary(s.environment), "orra")
	check("planet.stable", s.phase, "orbit")
	check("planet.receipts", line.burns().view(line.active()).history.size(), 3)
	check("planet.finished", line.burns().status, "Maneuver complete")
	check("planet.safe", s.contact_count, 0)
	check("planet.low", absf(s.periapsis_m - observation.pe) < 1.0, true)
	check("planet.high", absf(s.apoapsis_m - observation.ap) < 1.0, true)
	check("planet.fuel", absf(observation.start_kg - s.fuel_kg - observation.cost) < 0.00001, true)
	print("Achieved Orra in metres ", s.periapsis_m, " ", s.apoapsis_m, "   Used kg ", observation.start_kg - s.fuel_kg)
	await inspect("cruise_planet")
	await click("Range/Map")
	check("planet.chart", deck.chart.primary_name, "Orra")
	await inspect("cruise_orbit")
	await click("Nav/Save")
	await click("Nav/Restore")
	check("planet.restore", System.primary(app.session.line.active().state.environment), "orra")
	check("planet.time", app.session.line.active().state.tick, s.tick)
	check("planet.continuation", app.session.line.active().state.period_s, s.period_s)
	check("planet.old_slot", _separate(), true)


func run() -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://cruise-day.json"
	root.add_child(app)
	await process_frame
	match OS.get_cmdline_user_args()[0]:
		"cruise_lift": await _lift()
		"cruise_plot": await _plot_course()
		"cruise_escape": await _escape()
		"cruise_course": await _course_correction()
		"cruise_intercept": await _intercept()
		"cruise_park": await _park()
		_: check("unknown_phase", false, true)
	print("DONE ", count)
	quit(1 if failed else 0)
