extends "res://tests/relaunch/day.gd"
## Continue the orbital checkpoint through atmospheric recovery. Save
## the closed canopy and prove the prior orbit can still be reopened.
const Catalog = preload("res://core/parts/catalog.gd")
const Orbit = preload("res://core/rigid/orbit.gd")


func _canopy(s: Dictionary) -> float:
	for part in s.parts:
		if part.part_id == "veil_400":
			return part.canopy
	return NAN


func _terminal(s: Dictionary) -> float:
	# Quasi-steady chute-only drag balance. Residual body drag and
	# falling through a density gradient perturb the exact result.
	var canopy: Dictionary = Catalog.get_part("veil_400").specs
	var r: float = s.environment.radius_m + s.altitude_m
	var weight: float = s.mass_kg*s.environment.mu/(r*r)
	return sqrt(2.0*weight/(s.density_kg_m3*canopy.area_m2*canopy.cd))


func _lower_orbit(ship) -> bool:
	var start: float = ship.state.fuel_kg
	var spent: float = ship.state.burned_kg
	await _open()
	await text_in(_path("Epoch"), str(ship.state.elapsed_s + 30.0))
	await text_in(_path("Forward"), "-68")
	await _desk("Apply")
	check("recover.burn", planner.reading.nodes.size(), 1)
	if planner.reading.nodes.is_empty():
		return false
	check("recover.retrograde", planner.reading.nodes.front().forward_mps, -68.0)
	await _desk("Arm")
	await _desk("Return")
	await _advance("70")
	var s: Dictionary = ship.state
	var history: Array = line.burns().view(ship).history
	check("recover.burn_status", line.burns().status, "Maneuver complete")
	check("recover.receipts", history.size(), 8)
	check("recover.debit", start > s.fuel_kg and s.fuel_kg > 0.0, true)
	check("recover.receipt", history and absf(history.back().used_kg - (start-s.fuel_kg)) < 1e-8, true)
	check("recover.burned", absf(s.burned_kg-spent - (start-s.fuel_kg)) < 1e-8, true)
	var inside: bool = s.specific_energy < 0.0 and s.periapsis_m != null and s.periapsis_m > 0.0 \
		and s.periapsis_m < Orbit.boundary(s.environment)
	check("recover.entry", inside, true)
	print("Entry ellipse ", s.periapsis_m, " × ", s.apoapsis_m, " m   ", s.fuel_kg, " kg left")
	return inside


func _enter(ship) -> bool:
	await click("Range/Power/Secure")
	check("recover.anchor_armed", ship.state.secure_on_contact, true)
	if not await _open_departure("entry"):
		return false
	# A different attitude at ignition can produce a skip in this
	# atmosphere. Fly from the altimeter instead of using a timer
	# to open the canopy on a possibly hypersonic vehicle.
	await _step("1180")
	var s: Dictionary = ship.state
	while s.altitude_m > 1200.0 and s.specific_energy < 0.0 and s.phase != "orbit" and not s.secured:
		var before := line.clock_s
		await _step("30" if s.altitude_m > 2400.0 else "10")
		if line.clock_s <= before:
			check("recover.clock", false, true)
			return false
		s = ship.state
	await click(PATH+"Back")
	print("Canopy ", s.altitude_m, " m    ", s.airspeed_mps, " m/s   Mach ", s.mach)
	var ready: bool = s.altitude_m > 0.0 and s.altitude_m <= 1200.0 and s.density_kg_m3 > 0.0 \
		and s.vertical_mps < 0.0 and s.mach < 1.0
	check("recover.in_air", ready, true)
	check("recover.stowed", not s.controls.parachute and _canopy(s) == 0.0, true)
	return ready


func _contact(s: Dictionary, from_s: float) -> void:
	var events: Array = line.current().events.filter(func(e): return e.time > from_s and e.body == 0)
	var strikes := events.filter(func(e): return e.kind == "Touchdown")
	var locks := events.filter(func(e): return e.kind == "Secured")
	check("recover.touch_events", strikes.size(), 1)
	check("recover.secure_events", locks.size(), 1)
	if not strikes or not locks or not s.anchor:
		return
	var tick: int = s.anchor.tick
	check("recover.touch_tick", absf(strikes.front().time*s.hz - tick) < 1.0, true)
	check("recover.lock_tick", roundi(locks.front().time*s.hz), tick)
	check("recover.after_touch", tick < s.tick and s.secured and s.ground_n > 0.0, true)
	print("Contact at ", tick/float(s.hz), " s    ", s.impact_mps, " m/s    ", s.fuel_kg, " kg left")


func _recover(ship) -> void:
	var previous: float = ship.state.impact_mps
	var reserve: float = ship.state.fuel_kg
	await click("Range/Power/Chute")
	check("recover.chute", ship.state.controls.parachute, true)
	await _advance("10")
	var s: Dictionary = ship.state
	print("Open canopy ", s.altitude_m, " m    ", s.airspeed_mps, " m/s")
	check("recover.inflated", _canopy(s), 1.0)
	check("recover.drag", s.airspeed_mps < 10.0 and s.altitude_m > 0.0, true)
	check("recover.balance", absf(s.airspeed_mps / _terminal(s) - 1.0) < 0.01, true)
	await inspect("courier_canopy")
	var start: float = s.elapsed_s
	if not await _open_departure("under_canopy"):
		return
	await _step("220")
	await click(PATH+"Back")
	s = ship.state
	check("recover.ground", s.contact_count > 0 and s.secured, true)
	check("recover.touchdown", s.impact_mps > previous and s.impact_mps < 10.0, true)
	check("recover.terminal", absf(s.impact_mps / _terminal(s) - 1.0) < 0.01, true)
	_contact(s, start)
	var tick: int = s.tick
	await click("Range/Power/Chute")
	await _advance(str(1.0 / s.hz))
	s = ship.state
	check("recover.closed", not s.controls.parachute and _canopy(s) == 0.0, true)
	check("recover.next_tick", s.tick, tick + 1)
	check("recover.clock", s.tick + s.partial_tick, (line.clock_s - line.current().epoch_s) * s.hz)
	check("recover.held", s.secured and s.contact_count > 0 and s.thrust_n == 0.0, true)
	check("recover.coast", s.fuel_kg, reserve)
	check("recover.hardware", line.pieces().size(), 2)
	var total := 0.0
	for body in line.pieces():
		total += body.state.mass_kg + body.state.burned_kg
	check("recover.conserved", absf(total - 29931.0) < 1e-6, true)
	await inspect("courier_recovery")


func _recovery() -> void:
	if not await _restore("recover") or not _separate():
		return
	var orbital := line.snapshot()
	var ship = line.active()
	check("recover.orbit", ship.state.phase, "orbit")
	check("recover.vela", line.primary_id(), "vela")
	check("recover.new_contact", ship.state.secure_on_contact, false)
	check("recover.chute_packed", not ship.state.controls.parachute and _canopy(ship.state) == 0.0, true)
	if not await _lower_orbit(ship):
		return
	var reserve: float = ship.state.fuel_kg
	if not await _enter(ship):
		return
	check("recover.unpowered", ship.state.fuel_kg, reserve)
	await _recover(ship)
	if failed:
		return
	await click("Nav/Save")
	var final := line.snapshot()
	await click("Nav/Backup")
	check("recover.backup", app.session.line.snapshot() == orbital, true)
	check("recover.still_orbit", app.session.line.active().state.phase, "orbit")
	await click("Nav/Restore")
	check("recover.exact", app.session.line.snapshot() == final, true)
	check("recover.neighbor", _separate(), true)


func run() -> void:
	if OS.get_cmdline_user_args()[0] != "courier_recover":
		await super.run()
		return
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://relaunch-flight.json"
	root.add_child(app)
	await process_frame
	await _recovery()
	print("DONE ", count)
	quit(1 if failed else 0)
