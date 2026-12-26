extends "res://tests/descent/controls.gd"
## Six fresh sandbox processes exercise one complete player route. The
## vehicle is built by the public library and flown by the actual range.
const MAP := "Range/Atlas/Console/"
const PATH := "Range/Departure/"
const Monitor = preload("res://core/descent/monitor.gd")
const Recipe = preload("res://tests/relaunch/courier.gd")
var departure


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	failed = failed or not ok
	count += 1
	print("CASE ", JSON.stringify({"id": "RETURN_DAY." + id, "ok": ok, "actual": actual, "expected": expected}))


func _travel(id: String, altitude_km: int) -> bool:
	await click("Range/Map")
	await click("Range/Chart/System")
	await click(MAP + "Transfer")
	var atlas = deck.get_node("Atlas")
	check(id+".destination", atlas.target_id, id)
	await text_in(MAP + "Altitude", str(altitude_km))
	await click(MAP + "Find")
	check(id+".solved", atlas.solution.get("ok", false), true)
	if not atlas.solution:
		return false
	check(id+".budget", atlas.solution.required_mps < atlas.solution.available_mps, true)
	var before := line.snapshot()
	await click(MAP + "Refine")
	while atlas.working():
		await process_frame
	check(id+".rehearsed", atlas.solution.get("finite", false), true)
	check(id+".detached", before == line.snapshot(), true)
	if not atlas.solution.get("finite", false):
		return false
	var end: float = atlas.solution.arrival_s
	await click(MAP + "Review")
	planner = deck.get_node("Planner")
	await _wait()
	await _desk("UsePair")
	await _desk("Arm")
	await _desk("Return")
	await _advance(str(ceilf(end + 4500.0) - line.clock_s))
	var s: Dictionary = line.active().state
	check(id+".world", line.primary_id(), id)
	check(id+".physical", s.phase, "orbit")
	check(id+".capture", line.burns().status, "Maneuver complete")
	check(id+".low", absf(s.periapsis_m - altitude_km*1000.0) < 1000.0, true)
	check(id+".high", absf(s.apoapsis_m - altitude_km*1000.0) < 1000.0, true)
	check(id+".remaining", s.fuel_kg > 0.0, true)
	print("Physical capture ", id, " at ", line.clock_s, " s   ", s.periapsis_m,
		" × ", s.apoapsis_m, " m   ", s.fuel_kg, " kg left")
	return s.phase == "orbit" and line.primary_id() == id


func _outbound() -> void:
	var sentinel := FileAccess.open(app.slot, FileAccess.WRITE)
	sentinel.store_string(NEIGHBOR)
	sentinel.close()
	check("new.default", app.session.library.bench.title, "Spire")
	await click("Workshop/Files")
	check("new.choice", app.has_node("Workshop/Overlay/Courier"), true)
	if not app.has_node("Workshop/Overlay/Courier"):
		return
	await inspect("courier_choices")
	await click("Workshop/Overlay/Courier")
	var plan = app.session.library.bench
	check("new.title", plan.title, "Courier")
	check("new.parts", plan.resolved().parts.map(func(p): return p.part_id), Recipe.PARTS)
	await click("Workshop/SaveDesign")
	await click("Workshop/Fly")
	deck = app.panels.Range
	line = app.session.line
	check("new.craft", line.active().state.name, "Courier")
	check("new.mass", absf(line.active().state.mass_kg - 29931.0) < 1e-8, true)
	_tap("Range/Power/Guide")
	_tap("Range/Time/Speed0")
	await _advance("420")
	check("new.release", line.pieces().size(), 2)
	check("new.guide", line.computer().status, "Orbit established")
	if not await _travel("skein", 120):
		return
	await click("Nav/Save")
	check("new.separate", _separate(), true)


func _surface() -> void:
	if not await _restore("descent") or not await open_page("descent"):
		return
	var before: Dictionary = line.active().state
	check("surface.name", before.name, "Courier")
	check("surface.skein", line.primary_id(), "skein")
	check("surface.unsecured", before.secure_on_contact, false)
	await click(ROOT + "Anchor")
	await click(ROOT + "Simulate")
	while panel.working():
		await process_frame
	check("surface.plan", panel.proposal.get("ok", false), true)
	if not panel.proposal:
		print(panel.issue)
		return
	var prediction: Dictionary = panel.proposal
	check("surface.soft", prediction.impact_mps < 1.0, true)
	await click(ROOT + "Use")
	await click(ROOT + "Arm")
	await click(ROOT + "Touch")
	await _wait()
	await text_in(ROOT + "Interval", "3")
	await click(ROOT + "Advance")
	await _wait()
	var s: Dictionary = line.active().state
	check("surface.contact", s.contact_count > 0 and s.secured, true)
	check("surface.impact", s.impact_mps > 0.0 and s.impact_mps < 1.0, true)
	check("surface.site", panel.reading.status, "grounded")
	check("surface.reserve", absf(s.fuel_kg-prediction.remaining_kg) < 1e-5, true)
	check("surface.receipts", line.burns().view(line.active()).history.size(), 5)
	print("Landed ", s.elapsed_s, " s   ", s.impact_mps, " m/s   ", s.fuel_kg, " kg left")
	await click("Nav/Save")


func _open_departure(tag: String) -> bool:
	await press(KEY_H)
	departure = deck.get_node_or_null("Departure")
	check(tag+".page", departure != null and departure.is_visible_in_tree(), true)
	return departure != null and departure.is_visible_in_tree()


func _step(seconds: String) -> void:
	await text_in(PATH+"Interval", seconds)
	await click(PATH+"Advance")
	await _wait()


func _depart_surface() -> void:
	if not await _restore("launch") or not await _open_departure("launch"):
		return
	var ship = line.active()
	var before := line.snapshot()
	check("launch.anchor", ship.state.secured, true)
	check("launch.handback", departure.get_node("Status").text, "Manual")
	check("launch.page_paused", deck.rate == 0.0 and not deck.busy(), true)
	await text_in(PATH+"Height", "120")
	await text_in(PATH+"Bearing", "90")
	await press(KEY_Z)
	await press(KEY_ESCAPE)
	check("launch.fields", before == line.snapshot(), true)
	await click(PATH+"Guide")
	check("launch.active", line.computer().active(), true)
	check("launch.secured", ship.state.secured and ship.state.thrust_n == 0.0, true)
	await click(PATH+"Manual")
	check("launch.abort", not line.computer().active() and ship.state.secured, true)
	await click(PATH+"Guide")
	await inspect("courier_liftoff")
	var available: float = ship.state.fuel_kg
	await _step("1.125")
	check("launch.release", not ship.state.secured and not ship.state.secure_on_contact, true)
	check("launch.working", line.computer().active() and ship.state.thrust_n > 0.0, true)
	check("launch.physical", ship.state.fuel_kg < available and ship.state.vertical_mps > 0.0, true)
	check("launch.hardware", line.pieces().size(), 2)
	await click("Nav/Save")


func _arc() -> void:
	if not await _restore("coast") or not await _open_departure("coast"):
		return
	var ship = line.active()
	check("coast.burning", ship.state.thrust_n > 0.0, true)
	await _step("31.875")
	var guide = line.computer()
	check("coast.phase", guide.state.get("phase"), "transfer")
	check("coast.cut", ship.state.thrust_n, 0.0)
	check("coast.next", not departure.get_node("Next").disabled, true)
	var fuel: float = ship.state.fuel_kg
	var trigger: int = guide.state.next_tick
	await click(PATH+"Next")
	await _wait()
	check("coast.epoch", ship.state.tick, trigger)
	check("coast.free", ship.state.fuel_kg, fuel)
	await _step("0.5")
	check("coast.insertion", ship.state.thrust_n > 0.0 and guide.active(), true)
	await click("Nav/Save")


func _insert() -> void:
	if not await _restore("insert") or not await _open_departure("insert"):
		return
	var ship = line.active()
	check("insert.active", line.computer().active() and ship.state.thrust_n > 0.0, true)
	await _step("13.5")
	var s: Dictionary = ship.state
	check("insert.world", line.primary_id(), "skein")
	check("insert.flight", s.phase, "orbit")
	check("insert.guide", line.computer().status, "Orbit established")
	check("insert.low", absf(s.periapsis_m - 120000.0) < 150.0, true)
	check("insert.high", absf(s.apoapsis_m - 120000.0) < 150.0, true)
	check("insert.plane", absf(s.inclination_deg) < 0.001, true)
	check("insert.heading", departure.get_node("Status").text, "Orbit established")
	await inspect("courier_insertion")
	await click("Nav/Save")


func _home() -> void:
	if not await _restore("home"):
		return
	var ship = line.active()
	var before: float = ship.state.fuel_kg
	if not await _travel("vela", 150):
		return
	var s: Dictionary = ship.state
	check("home.reserve", s.fuel_kg < before and s.fuel_kg > 0.0, true)
	check("home.stages", line.pieces().size(), 2)
	check("home.receipts", line.burns().view(ship).history.size(), 7)
	var fuel: float = s.fuel_kg
	var period: float = s.period_s
	var peri: float = s.periapsis_m
	await _advance(str(period))
	check("home.orbit", ship.state.phase, "orbit")
	check("home.stable", absf(ship.state.periapsis_m-peri) < 0.01, true)
	check("home.zero_flow", ship.state.fuel_kg, fuel)
	await click("Nav/Save")
	var final := line.snapshot()
	await click("Nav/Restore")
	check("home.exact", app.session.line.snapshot() == final, true)
	check("home.blueprint", app.session.library.bench.title, "Courier")
	check("home.neighbor", _separate(), true)


func run() -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://relaunch-flight.json"
	root.add_child(app)
	await process_frame
	match OS.get_cmdline_user_args()[0]:
		"courier_outbound": await _outbound()
		"courier_surface": await _surface()
		"courier_launch": await _depart_surface()
		"courier_arc": await _arc()
		"courier_insert": await _insert()
		"courier_home": await _home()
		_: check("unknown_phase", false, true)
	print("DONE ", count)
	quit(1 if failed else 0)
