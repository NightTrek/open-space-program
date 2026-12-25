extends "res://tests/burn_day.gd"
## Follow a stock launch all the way to a second world through production UI.
## All physical state comes from the sandbox. Never install a test orbit.
const System = preload("res://core/astrodynamics/system.gd")
const PANEL := "Range/Atlas/Console/"
const AUDIT := "user://atlas-day-observations.json"
var atlas


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	failed = failed or not ok
	count += 1
	print("CASE ", JSON.stringify({"id": "ATLAS_DAY." + id, "ok": ok, "actual": actual, "expected": expected}))


func _chart(tag: String) -> bool:
	if not deck.chart.visible:
		await click("Range/Map")
	check(tag + ".chart", deck.chart.visible, true)
	await click("Range/Chart/System")
	atlas = deck.get_node_or_null("Atlas")
	check(tag + ".atlas", atlas != null and atlas.is_visible_in_tree(), true)
	if not atlas:
		return false
	check(tag + ".modal", not deck.sky.visible and not deck.chart.visible, true)
	check(tag + ".primary", atlas.ship == line.active(), true)
	return true


func _launch() -> void:
	var neighbor := FileAccess.open(app.slot, FileAccess.WRITE)
	neighbor.store_string(NEIGHBOR)
	neighbor.close()
	check("bay", app.page, "Workshop")
	await click("Workshop/Fly")
	deck = app.panels.Range
	line = app.session.line
	check("pad.air", deck.get_node("Time")._right.text.contains("Mach"), true)
	_tap("Range/Power/Guide")
	_tap("Range/Time/Speed0")
	await _advance("420")
	check("ascent", line.computer().status, "Orbit established")
	check("primary", line.active().state.name, "Spire")
	check("release", line.pieces().size(), 2)
	check("origin", line.clock_s, 420.0)
	await click("Nav/Save")
	if not await _chart("depart"):
		return
	check("source", atlas.primary, "vela")
	check("soon", atlas.target_id, "skein")
	var before := line.snapshot()
	await click(PANEL + "Moons")
	await click(PANEL + "ViewPlane")
	await text_in(PANEL + "Time", "123")
	await press(KEY_ENTER)
	await press(KEY_X)
	check("pin", atlas.cursor_s, 123.0)
	check("pin.no_throttle", line.snapshot() == before, true)
	await inspect("journey_local")
	await click(PANEL + "Plan")
	planner = deck.get_node_or_null("Planner")
	check("draft", planner != null and planner.visible and not atlas.visible, true)
	if not planner:
		return
	await _wait()
	check("pinned_age", planner.editing.epoch_s, 543.0)
	check("draft.no_mutation", line.snapshot() == before, true)
	await _desk("Return")
	check("returned_map", deck.chart.visible, true)
	await click("Range/Flights")
	await click("Range/Report/Focus1")
	if not await _chart("stage"):
		return
	check("stage.no_plan", atlas.get_node("Console/Plan").disabled, true)
	await press(KEY_N)
	check("stage.stay", atlas.visible and not planner.visible, true)
	await press(KEY_M)
	check("stage.back", deck.chart.visible and not atlas.visible, true)


func _review() -> void:
	if not await _restore("review") or not await _chart("review"):
		return
	var initial := line.snapshot()
	await click(PANEL + "Transfer")
	await click(PANEL + "Find")
	check("window", atlas.solution.get("ok", false), true)
	if not atlas.solution:
		print(atlas.warning)
		return
	check("candidate", atlas.solution.destination, "skein")
	check("initial_pass", atlas.solution.finite, false)
	check("coast", atlas.proposed.legs.any(func(leg): return leg.primary == "skein"), true)
	await inspect("journey_transfer")
	await click(PANEL + "Refine")
	while atlas.working():
		await process_frame
	check("finite", atlas.solution.get("finite", false), true)
	if not atlas.solution.get("finite", false):
		print(atlas.warning)
		return
	var offer: Dictionary = atlas.solution.duplicate(true)
	check("two_impulses", offer.nodes.size(), 2)
	check("budget", offer.fuel_kg > 0.0 and offer.fuel_kg < line.active().state.fuel_kg, true)
	check("rehearsal.altitude", absf(offer.periapsis_m - 120000.0) < 1000.0, true)
	check("rehearsal.apo", absf(offer.apoapsis_m - 120000.0) < 1000.0, true)
	check("physical_readonly", line.snapshot() == initial, true)
	await inspect("atlas_finite")
	await click(PANEL + "Review")
	planner = deck.get_node_or_null("Planner")
	check("reviewing", planner != null and planner.visible and not atlas.visible, true)
	if not planner:
		return
	await _wait()
	check("label", planner.ui.labels.near.text.contains("Skein"), true)
	check("no_ship_match", not planner.ui.labels.near.text.contains("Velocity match"), true)
	check("inspect_only", line.snapshot() == initial, true)
	check("both_nodes", planner.proposed().size(), 2)
	check("actual_trace", planner.trace.get("measured", false), true)
	check("arrival_body", planner.trace.orbit.get("primary", ""), "skein")
	check("arrival_cost", planner.trace.fuel_kg, offer.fuel_kg)
	check("arrival_altitude", absf(planner.trace.orbit.peri_m - offer.periapsis_m) < 0.1, true)
	check("arrival_axes", planner.trace.nodes.back().get("primary", ""), "skein")
	check("unarmed", not line.burns().active(), true)
	await inspect("atlas_review")
	await _desk("UsePair")
	check("scheduled", planner.reading.nodes.size(), 2)
	check("consent", not line.burns().active(), true)
	await _desk("Undo")
	check("undo_restores", planner.reading.nodes.size(), 0)
	await _desk("Return")
	if not await _chart("return"):
		return
	# Recover the saved plan first. Atlas has no active control authority.
	check("no_transfer_after_undo", not line.burns().active(), true)
	if not atlas.solution:
		await click(PANEL + "Transfer")
		await click(PANEL + "Find")
		await click(PANEL + "Refine")
		while atlas.working():
			await process_frame
	await click(PANEL + "Review")
	await _wait()
	await _desk("UsePair")
	check("kept_departure", planner.reading.nodes.front().epoch_s, offer.nodes.front().epoch_s)
	check("kept_capture", planner.reading.nodes.back().epoch_s, offer.nodes.back().epoch_s)
	await _desk("Arm")
	check("armed", line.burns().active(), true)
	await click("Nav/Save")
	var file := FileAccess.open(AUDIT, FileAccess.WRITE)
	file.store_string(JSON.stringify({"start_kg": line.active().state.fuel_kg, "cost": offer.fuel_kg,
		"end": offer.arrival_s, "pe": offer.periapsis_m, "ap": offer.apoapsis_m}, "", true, true))
	file.close()


func _depart_for_moon() -> void:
	if not await _restore("inject"):
		return
	check("restored.arm", line.burns().active(), true)
	var current: Dictionary = line.burns().view(line.active())
	if current.nodes.size() != 2:
		check("restored.nodes", current.nodes.size(), 2)
		return
	await _open()
	await _desk("ToNode")
	await text_in(_path("Interval"), "7.125")
	await _desk("Advance")
	check("injection.active", line.burns().active(), true)
	check("injection.force", line.active().state.thrust_n > 0, true)
	check("injection.impulse", planner.reading.progress.achieved_mps > 0, true)
	await click("Nav/Save")


func _approach() -> void:
	if not await _restore("approach"):
		return
	check("resume.engine", line.active().state.thrust_n > 0, true)
	await _advance("290")
	check("injected", line.burns().view(line.active()).history.size(), 1)
	if not await _chart("approach"):
		return
	var crossing: Dictionary = {}
	for event in atlas.proposed.events:
		if event.kind == "ENCOUNTER":
			crossing = event
			break
	check("transition", not crossing.is_empty(), true)
	if not crossing:
		return
	var before := floori(crossing.time_s) - 5
	check("ahead", before > 0, true)
	await text_in(PANEL + "Time", str(before))
	await press(KEY_ENTER)
	await click(PANEL + "Advance")
	await _wait()
	check("pre_crossing", System.primary(line.active().state.environment), "vela")
	check("time_jump", absf(line.active().state.elapsed_s - (crossing.epoch_s - crossing.time_s + before)) < 0.01, true)
	check("same_stage", line.pieces().size(), 2)
	await click("Nav/Save")


func _capture_moon() -> void:
	if not await _restore("capture"):
		return
	await _advance("12")
	check("gravity", System.primary(line.active().state.environment), "skein")
	check("released_at_home", System.primary(line.pieces()[1].state.environment), "vela")
	check("stage_hidden", deck.sky.actors.size(), 1)
	check("crossing_log", line.current().events.filter(func(e): return e.kind == "Gravity   Vela → Skein").size(), 1)
	await click("Range/Map")
	check("local_label", deck.chart.primary_name, "Skein")
	check("local_arcs", deck.chart.traces.size(), 1)
	await inspect("atlas_skein_map")
	if not await _chart("capture"):
		return
	check("world", atlas.primary, "skein")
	await click(PANEL + "Local")
	await inspect("atlas_arrival")
	await click("Nav/Save")
	await click(PANEL + "Back")
	check("map_back", deck.chart.visible, true)


func _hold() -> void:
	if not await _restore("hold"):
		return
	var expected: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(AUDIT))
	check("hold.world", System.primary(line.active().state.environment), "skein")
	check("hold.arm", line.burns().active(), true)
	await _advance(str(ceilf(expected.end - line.clock_s + 4500.0)))
	var s: Dictionary = line.active().state
	check("hold.ellipse", s.phase, "orbit")
	check("hold.pe", absf(s.periapsis_m - expected.pe) < 1.0, true)
	check("hold.ap", absf(s.apoapsis_m - expected.ap) < 1.0, true)
	check("hold.cost", absf(expected.start_kg - s.fuel_kg - expected.cost) < 0.00001, true)
	check("hold.receipts", line.burns().view(line.active()).history.size(), 2)
	check("hold.ended", line.burns().status, "Maneuver complete")
	check("hold.active", not line.burns().active(), true)
	check("hold.airless", s.density_kg_m3, 0.0)
	check("hold.contact", s.contact_count, 0)
	check("hold.readout", deck.get_node("Time")._right.text.contains("Vacuum"), true)
	check("hold.primary", app.nav._focus.text.contains("Skein"), true)
	print("Achieved orbit in metres ", s.periapsis_m, " ", s.apoapsis_m, "   Used kg ", expected.start_kg-s.fuel_kg)
	await inspect("atlas_skein_flight")
	await click("Nav/Save")
	await click("Nav/Restore")
	check("hold.reloaded", System.primary(app.session.line.active().state.environment), "skein")
	check("hold.period", app.session.line.active().state.period_s, s.period_s)
	check("hold.old_slot", _separate(), true)


func _homeward() -> void:
	if not await _restore("home") or not await _chart("home"):
		return
	check("home.body", atlas.primary, "skein")
	check("home.destination", atlas.target_id, "vela")
	var initial: Dictionary = line.snapshot()
	await click(PANEL + "Transfer")
	await click(PANEL + "Find")
	while atlas.working():
		await process_frame
	check("home.solution", atlas.solution.get("ok", false), true)
	if not atlas.solution:
		print(atlas.warning)
		return
	await click(PANEL + "Refine")
	while atlas.working():
		await process_frame
	var offer: Dictionary = atlas.solution.duplicate(true)
	check("home.refined", offer.get("finite", false), true)
	if not offer.get("finite", false):
		print(atlas.warning)
		return
	check("home.offer", [offer.origin, offer.destination], ["skein", "vela"])
	check("home.plan", line.snapshot() == initial, true)
	check("home.leave", offer.nodes.front().epoch_s < offer.encounter_s, true)
	check("home.before_capture", offer.encounter_s < offer.nodes.back().epoch_s, true)
	check("home.altitude", absf(offer.periapsis_m - 120000.0) < 1000.0, true)
	check("home.altitude_high", absf(offer.apoapsis_m - 120000.0) < 1000.0, true)
	await inspect("atlas_homeward")
	await click(PANEL + "Review")
	planner = deck.get_node_or_null("Planner")
	await _wait()
	check("home.label", planner.ui.labels.near.text.contains("Vela"), true)
	check("home.plot", planner.plot.primary_name, "Skein")
	check("home.finish", planner.trace.orbit.get("primary", ""), "vela")
	check("home.preserve", line.snapshot() == initial, true)
	await _desk("UsePair")
	await _desk("Arm")
	check("home.departure", line.burns().active(), true)
	await _desk("ToNode")
	await text_in(_path("Interval"), "3")
	await _desk("Advance")
	var live: Dictionary = line.active().state
	check("home.skein", System.primary(live.environment), "skein")
	check("home.consumption", live.thrust_n > 0.0, true)
	var file := FileAccess.open(AUDIT, FileAccess.WRITE)
	file.store_string(JSON.stringify({"spent": live.burned_kg, "fuel": live.fuel_kg, "cross": offer.encounter_s,
		"end": offer.arrival_s, "pe": offer.periapsis_m, "ap": offer.apoapsis_m}, "", true, true))
	file.close()
	await click("Nav/Save")


func _return_to_vela() -> void:
	if not await _restore("return"):
		return
	var expected: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(AUDIT))
	check("return.under_power", line.active().state.thrust_n > 0.0, true)
	check("return.fuel", line.active().state.fuel_kg, expected.fuel)
	await _advance(str(ceilf(expected.cross - line.clock_s + 2.0)))
	check("return.primary", System.primary(line.active().state.environment), "vela")
	check("return.event", line.current().events.filter(func(e): return e.kind == "Gravity   Skein → Vela").size(), 1)
	check("return.companion", line.pieces().size(), 2)
	check("return.approach", line.burns().view(line.active()).history.size(), 3)
	await _advance(str(ceilf(expected.end - line.clock_s + 4500.0)))
	var s: Dictionary = line.active().state
	check("return.orbit", s.phase, "orbit")
	check("return.periapsis", absf(expected.pe - s.periapsis_m) < 1.0, true)
	check("return.apoapsis", absf(expected.ap - s.apoapsis_m) < 1.0, true)
	check("return.debit", absf(expected.spent + expected.fuel - s.burned_kg - s.fuel_kg) < 0.00001, true)
	check("return.inactive", line.burns().active(), false)
	check("return.receipts", line.burns().view(line.active()).history.size(), 4)
	await click("Range/Map")
	check("return.chart", deck.chart.primary_name, "Vela")
	check("return.primary_name", app.nav._focus.text.contains("Vela"), true)
	await inspect("atlas_home")
	await click("Nav/Save")
	await click("Nav/Restore")
	check("return.reloaded", System.primary(app.session.line.active().state.environment), "vela")
	check("return.continuation", app.session.line.active().state.period_s, s.period_s)
	check("return.old_slot", _separate(), true)
	print("Achieved return in metres ", s.periapsis_m, " ", s.apoapsis_m, "   Left kg ", s.fuel_kg)


func run() -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://atlas-day.json"
	root.add_child(app)
	await process_frame
	match OS.get_cmdline_user_args()[0]:
		"atlas_launch": await _launch()
		"atlas_review": await _review()
		"atlas_depart": await _depart_for_moon()
		"atlas_approach": await _approach()
		"atlas_capture": await _capture_moon()
		"atlas_hold": await _hold()
		"atlas_homeward": await _homeward()
		"atlas_return": await _return_to_vela()
		_: check("unknown_phase", false, true)
	print("DONE ", count)
	quit(1 if failed else 0)
