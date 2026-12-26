extends "res://tests/atlas_day.gd"
## A second navigation from the actual launch pad. Choose a computed
## departure, rehearse real thrust, save and execute it in another process.
const ROUTES := "Range/Atlas/Routes/"
const RECORD := "user://survey-day.receipt"


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	failed = failed or not ok
	count += 1
	print("CASE ", JSON.stringify({"id": "ROUTES." + id, "ok": ok, "actual": actual, "expected": expected}))


func run() -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://survey-day.json"
	root.add_child(app)
	await process_frame
	var phase := OS.get_cmdline_user_args()
	if phase.has("route_execute"):
		await _fly()
	elif phase.has("route_verify"):
		await _arrive()
	else:
		await _select()
	print("DONE ", count)
	quit(1 if failed else 0)


func _select() -> void:
	var neighbor := FileAccess.open(app.slot, FileAccess.WRITE)
	neighbor.store_string(NEIGHBOR)
	neighbor.close()
	await click("Workshop/Fly")
	deck = app.panels.Range
	line = app.session.line
	_tap("Range/Power/Guide")
	_tap("Range/Time/Speed0")
	await _advance("420")
	check("ascent", line.computer().status, "Orbit established")
	check("origin", line.active().state.name, "Spire")
	check("clock", line.clock_s, 420.0)
	if not await _chart("search"):
		return
	var initial := line.snapshot()
	await click(PANEL + "Transfer")
	await click(PANEL + "Compare")
	var routes = deck.get_node_or_null("Atlas/Routes")
	check("open", routes != null and routes.is_visible_in_tree(), true)
	if not routes:
		return
	while routes.working():
		await process_frame
	check("found", routes.selection != null, true)
	if not routes.selection:
		print(routes.get_node("Notice").text)
		return
	var coarse: float = routes.selection.required_mps
	await click(ROUTES + "Zoom")
	while routes.working():
		await process_frame
	check("refined", routes.selection != null and routes.selection.required_mps <= coarse + 1e-6, true)
	if not routes.selection:
		return
	var selected = routes.selection
	check("budget", selected.required_mps < atlas.reading.available_mps, true)
	check("wait", selected.departure_s > 0.0, true)
	check("paused", line.snapshot() == initial, true)
	print("Search ", routes.result.candidates.size(), " paths at ", selected.departure_s,
		" + ", selected.duration_s, " s to encounter, before ", coarse, " after ", selected.required_mps)
	await inspect("survey_grid")
	await click(ROUTES + "Preview")
	check("preview", atlas.solution.get("ok", false), true)
	if not atlas.solution:
		print(atlas.warning)
		return
	check("mapped", absf(atlas.solution.required_mps - selected.required_mps) < 1e-6, true)
	check("target", atlas.solution.destination, "skein")
	check("prediction", atlas.proposed.legs.back().primary, "skein")
	await click(PANEL + "Refine")
	while atlas.working():
		await process_frame
	check("finite", atlas.solution.get("finite", false), true)
	if not atlas.solution.get("finite", false):
		print(atlas.warning)
		return
	var offer: Dictionary = atlas.solution.duplicate(true)
	print("Rehearsed ", offer.fuel_kg, " kg to ", offer.periapsis_m, " x ", offer.apoapsis_m, " m")
	check("positive", offer.fuel_kg > 0.0 and offer.fuel_kg < line.active().state.fuel_kg, true)
	check("low", absf(offer.periapsis_m - 120000.0) < 1000.0, true)
	check("high", absf(offer.apoapsis_m - 120000.0) < 1000.0, true)
	check("trial.precision", app.get_node(PANEL + "Refine").text, "Rehearsed" if offer.converged else "Off target")
	check("rehearsal.only", line.snapshot() == initial, true)
	await inspect("survey_finite")
	await click(PANEL + "Review")
	planner = deck.get_node_or_null("Planner")
	check("proposal", planner != null and planner.visible and not atlas.visible, true)
	if not planner:
		return
	await _wait()
	check("schedule", planner.proposed().size(), 2)
	check("still", line.snapshot() == initial, true)
	await _desk("UsePair")
	check("unarmed", not line.burns().active(), true)
	check("start", planner.reading.nodes.front().epoch_s, offer.nodes.front().epoch_s)
	check("capture", planner.reading.nodes.back().epoch_s, offer.nodes.back().epoch_s)
	await _desk("Arm")
	check("armed", line.burns().active(), true)
	await click("Nav/Save")
	var file := FileAccess.open(RECORD, FileAccess.WRITE)
	file.store_string(JSON.stringify({"kg": line.active().state.fuel_kg, "cost": offer.fuel_kg,
		"end": offer.arrival_s, "pe": offer.periapsis_m, "ap": offer.apoapsis_m}, "", true, true))
	file.close()


func _fly() -> void:
	if not await _restore("fly"):
		return
	var armed := line.burns().active()
	check("fly.arm", armed, true)
	if not armed:
		return
	await _open()
	await _desk("ToNode")
	await text_in(_path("Interval"), "7.125")
	await _desk("Advance")
	check("fly.power", line.active().state.thrust_n > 0.0, true)
	check("fly.injection", planner.reading.progress.achieved_mps > 0, true)
	check("fly.propellant", line.active().state.burned_kg > 0.0, true)
	await click("Nav/Save")


func _arrive() -> void:
	if not await _restore("arrive"):
		return
	var expected: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(RECORD))
	check("arrive.power", line.active().state.thrust_n > 0.0, true)
	await _advance(str(ceilf(expected.end - line.clock_s + 4500.0)))
	var s: Dictionary = line.active().state
	check("arrive.primary", System.primary(s.environment), "skein")
	check("arrive.orbit", s.phase, "orbit")
	check("arrive.ap", absf(s.apoapsis_m - expected.ap) < 1.0, true)
	check("arrive.pe", absf(s.periapsis_m - expected.pe) < 1.0, true)
	check("arrive.cost", absf(expected.kg - s.fuel_kg - expected.cost) < 0.00001, true)
	check("arrive.receipts", line.burns().view(line.active()).history.size(), 2)
	check("arrive.done", line.burns().status, "Maneuver complete")
	check("arrive.transfer", line.current().events.filter(func(e): return e.kind == "Gravity   Vela → Skein").size(), 1)
	check("arrive.released", System.primary(line.pieces()[1].state.environment), "vela")
	print("Flown ", expected.kg - s.fuel_kg, " kg to ", s.periapsis_m, " x ", s.apoapsis_m, " m")
	await click("Range/Map")
	check("arrive.chart", deck.chart.primary_name, "Skein")
	await inspect("survey_orbit")
	await click("Nav/Save")
	await click("Nav/Restore")
	check("arrive.resumed", app.session.line.active().state.period_s, s.period_s)
