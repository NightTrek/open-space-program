extends "res://tests/burn_day.gd"
## Select a geographic launch in the real bay, change the next launch
## without moving the first one and fly both through the shared range.
const Wire = preload("res://core/storage/wire.gd")
const Runway = preload("res://core/aeronautics/runway.gd")
const GOAL := "user://geographic-pad-expectation.json"
const POINT := "Workshop/Overlay/Pad/"
const AIR := "Range/Aircraft/"
const EAST := {"lat_rad": deg_to_rad(41.6), "lon_rad": deg_to_rad(179.987), "azimuth_rad": deg_to_rad(37.0)}
const NORTH := {"lat_rad": PI * 0.5, "lon_rad": 0.0, "azimuth_rad": deg_to_rad(271.0)}


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	failed = failed or not ok
	count += 1
	print("CASE ", JSON.stringify({"id": "PADDAY." + id, "ok": ok, "actual": actual, "expected": expected}))


func run() -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://geographic-pad.json"
	root.add_child(app)
	await process_frame
	var phase := OS.get_cmdline_user_args()
	match phase[0] if phase else "pad_prepare":
		"pad_prepare": await _prepare()
		"pad_circuit": await _circuit()
		"pad_final": await _arrival()
		"pad_polar": await _polar()
		"pad_orbit": await _complete()
		_: check("unknown", false, true)
	print("DONE ", count)
	quit(1 if failed else 0)


func _save_state(tag: String) -> void:
	await click("Nav/Save")
	check(tag + ".file", FileAccess.file_exists(app.slot + ".workshop"), true)
	var file := FileAccess.open(GOAL, FileAccess.WRITE)
	file.store_string(JSON.stringify(Wire.encode(app.session.snapshot())))
	file.close()


func _resume(tag: String) -> bool:
	if not await _restore(tag):
		return false
	var original: Variant = Wire.decode(JSON.parse_string(FileAccess.get_file_as_string(GOAL)))
	check(tag + ".same", app.session.snapshot() == original, true)
	return not failed


func _edit(tag: String, lat: String, lon: String, bearing: String, expected: Dictionary) -> void:
	var old: Dictionary = line.snapshot()
	var articles := line.flights.map(func(f): return f.snapshot())
	var bench: Dictionary = app.session.library.bench.snapshot()
	await click("Workshop/Site")
	await click("Workshop/Overlay/EditPad")
	check(tag + ".open", app.get_node(POINT + "Apply").is_visible_in_tree(), true)
	await text_in(POINT + "Latitude", lat)
	await text_in(POINT + "Longitude", lon)
	await text_in(POINT + "Bearing", bearing)
	check(tag + ".preview", line.snapshot() == old, true)
	if tag == "swift":
		await inspect("geographic_bay")
	await click(POINT + "Apply")
	check(tag + ".applied", app.session.launch_site().pad, expected)
	check(tag + ".unmoved", line.flights.map(func(f): return f.snapshot()) == articles, true)
	check(tag + ".still", line.clock_s, old.clock_s)
	check(tag + ".design", app.session.library.bench.snapshot() == bench, true)
	check(tag + ".closed", app.get_node("Workshop/Overlay").visible, false)


func _prepare() -> void:
	var neighbor := FileAccess.open(app.slot, FileAccess.WRITE)
	neighbor.store_string(NEIGHBOR)
	neighbor.close()
	await click("Workshop/Fly")
	deck = app.panels.Range
	line = app.session.line
	await click("Range/Power/Secure")
	check("initial.anchor", line.active().state.secured, true)
	await _advance("751.25")
	check("initial.clock", line.clock_s, 751.25)
	await click("Nav/Workshop")
	await click("Workshop/Horizontal")
	await _edit("swift", "41.6", "179.987", "37", EAST)
	check("initial.primary", line.primary_id(), "vela")
	check("initial.site", line.current().pad, Line.Flight.Placement.DEFAULT)
	check("initial.only", line.flights.size(), 1)
	await _save_state("initial")


func _fly_for(dt: String) -> void:
	await text_in(AIR + "Interval", dt)
	await click(AIR + "Advance")
	await _wait()


func _reading(tag: String) -> Dictionary:
	var page = app.get_node(AIR)
	var reading: Dictionary = page.reading
	var target := Runway.from_pad(line.active().state.environment, EAST)
	check(tag + ".angle", absf(reading.runway_deg - 37.0) < 1e-8, true)
	check(tag + ".strip", reading.options.runway == target, true)
	check(tag + ".origin", line.current().pad, EAST)
	return reading


func _circuit() -> void:
	if not await _resume("pad"):
		return
	await click("Nav/Workshop")
	check("start.point", app.session.launch_site().pad, EAST)
	await click("Workshop/Fly")
	check("start.active", line.active().state.name, "Swift")
	check("start.epoch", line.current().epoch_s, 751.25)
	check("start.phase_at_rest", line.active().state.phase, "runway")
	check("start.reading", line.current().local_pad(line.active()), EAST)
	check("start.foreign", line.current().local_pad(line.flights[0].bodies[0]), {})
	await inspect("geographic_runway")
	await click("Range/Power/Runway")
	var ready := _reading("ready")
	check("ready.nose", app.get_node(AIR + "Nose").text.contains("037°"), true)
	check("ready.center", absf(ready.cross_m) < 0.01 and absf(ready.along_m + Runway.DEFAULT.threshold_m) < 0.01, true)
	check("ready.idle", line.aircraft().active(), false)
	await click(AIR + "Circuit")
	await click(AIR + "Stage")
	check("start.ignition", line.active().state.stage, -1)
	await click(AIR + "Engage")
	check("start.launched", line.control_owner(), "aircraft")
	check("start.phase", line.aircraft().status, "Launch roll")
	await _fly_for("5")
	check("start.contact", line.active().state.contact_count, 3)
	check("start.pull", line.active().state.thrust_n > 0.0, true)
	await _fly_for("55.03125")
	var turn := _reading("bank")
	check("bank.turn", absf(turn.bank_deg - 32.0) < 0.5, true)
	check("bank.partial", line.active().state.partial_tick, 0.75)
	check("bank.time", line.clock_s, 811.28125)
	check("bank.air", line.active().state.contact_count, 0)
	await press(KEY_R)
	await click("Nav/Workshop")
	await click("Workshop/Vertical")
	await _edit("spire", "90", "-107", "271", NORTH)
	check("bank.independent", line.current().pad, EAST)
	check("bank.no_restart", line.active().state.elapsed_s, 60.03125)
	await _save_state("bank")


func _arrival() -> void:
	if not await _resume("turn"):
		return
	check("turn.next", app.session.launch_site().pad, NORTH)
	check("turn.authority", line.control_owner(), "aircraft")
	await press(KEY_R)
	await click(AIR + "Pattern")
	await _fly_for("69.96875")
	var down := _reading("opposite")
	check("opposite.track", absf(absf(down.track_deg) - 180.0) < 0.5, true)
	check("opposite.phase", line.aircraft().status, "Downwind")
	await inspect("geographic_return")
	await _fly_for("150")
	var final := _reading("final")
	check("final.phase", line.aircraft().status, "Final")
	check("final.aim", absf(final.cross_m) < 0.5, true)
	await _fly_for("42")
	var wheels := _reading("contact")
	check("contact.motion", line.aircraft().status, "Rollout")
	check("contact.wheels", wheels.contact_count, 3)
	check("contact.soft", wheels.impact_mps > 0.0 and wheels.impact_mps < 2.0, true)
	check("contact.aim", absf(wheels.cross_m) < 0.5, true)
	await _fly_for("10")
	var parked := _reading("stopped")
	check("stopped.over", parked.over, true)
	check("stopped.still", parked.ground_mps < 0.12, true)
	check("stopped.secured", line.active().state.secured, false)
	check("stopped.owner", line.control_owner(), "manual")
	check("stopped.clock", line.clock_s, 1083.25)
	check("stopped.unchanged", line.flights[0].bodies[0].state.secured, true)
	print("ARRIVAL ", [wheels.impact_mps, wheels.cross_m, parked.along_m, parked.burned_kg])
	await press(KEY_R)
	await _save_state("stopped")


const ASCENT := "Range/Departure/"
const F = preload("res://core/rigid/frame.gd")


func _polar() -> void:
	if not await _resume("restart"):
		return
	await click("Range/Power/Cut")
	check("park.cut", line.active().state.thrust_n, 0.0)
	await click("Range/Power/Secure")
	check("park.secured", line.active().state.secured, true)
	await click("Nav/Workshop")
	check("north.next", app.session.launch_site().pad, NORTH)
	await click("Workshop/Fly")
	check("north.vehicle", line.active().state.name, "Spire")
	check("north.epoch", line.current().epoch_s, 1083.25)
	check("north.pole", line.current().pad, NORTH)
	check("north.region", line.active().state.position_m[1] == 0.0 and line.active().state.position_m[2] == 0.0, true)
	check("north.rotation", line.active().state.velocity_mps, [0.0, 0.0, 0.0])
	var q: Array = line.active().state.attitude_q
	# Local right and the inertial plane normal point in opposite directions.
	var expected := F.rotate(q, [-1.0, 0.0, 0.0])
	await press(KEY_H)
	var instrument = app.get_node(ASCENT)
	check("north.preview", app.get_node(ASCENT + "Bearing").text.to_float(), 271.0)
	check("north.tangent", F.norm(F.add(instrument.reading.plan.normal, expected, -1.0)) < 1e-12, true)
	await inspect("geographic_heading")
	await click(ASCENT + "East")
	check("north.east", instrument.reading.plan.heading_deg, 90.0)
	await click(ASCENT + "Guide")
	check("north.override", line.computer().active(), true)
	check("north.opposite", F.dot(line.computer().state.normal, expected) < -0.999, true)
	await click(ASCENT + "Manual")
	check("north.no_motion", line.active().state.elapsed_s, 0.0)
	await click(ASCENT + "Back")
	_tap("Range/Power/Guide")
	_tap("Range/Time/Speed0")
	check("north.ascent", line.control_owner(), "ascent")
	check("north.plane", F.norm(F.add(line.computer().state.normal, expected, -1.0)) < 1e-12, true)
	if failed:
		return
	await _advance("25.03125")
	check("north.delay", line.clock_s, 1108.28125)
	check("north.partial", line.active().state.partial_tick, 0.75)
	check("north.motor", line.active().state.thrust_n > 0.0, true)
	check("north.height", line.active().state.altitude_m > 0.0, true)
	await _save_state("north")


func _complete() -> void:
	if not await _resume("flight"):
		return
	check("flight.resume", line.active().state.thrust_n > 0.0 and line.computer().active(), true)
	var wanted: Array = line.computer().state.normal.duplicate()
	await _advance("394.96875")
	var s: Dictionary = line.active().state
	check("flight.completed", line.computer().status, "Orbit established")
	check("flight.phase", s.phase, "orbit")
	check("flight.polar", absf(s.inclination_deg - 90.0) < 1e-6, true)
	check("flight.peri", absf(s.periapsis_m - 150000.0) < 100.0, true)
	check("flight.apo", absf(s.apoapsis_m - 150000.0) < 100.0, true)
	var normal := F.cross(s.position_m, s.velocity_mps)
	check("flight.momentum", F.dot(normal, wanted) / F.norm(normal) > 1.0 - 1e-12, true)
	check("flight.stages", line.pieces().size() > 1, true)
	check("flight.time", line.clock_s, 1503.25)
	check("flight.company", line.flights.size(), 3)
	check("flight.pads", line.flights.map(func(f): return f.pad), [Line.Flight.Placement.DEFAULT, EAST, NORTH])
	check("flight.parking", line.flights[1].bodies[0].state.secured, true)
	check("flight.rest", line.flights[0].bodies[0].state.secured, true)
	print("POLAR ", [s.periapsis_m, s.apoapsis_m, s.inclination_deg, s.fuel_kg])
	await click("Range/Map")
	await inspect("geographic_orbit")
	var before := line.snapshot()
	await click("Nav/Save")
	await click("Nav/Backup")
	check("flight.undo", app.session.line.active().state.elapsed_s, 25.03125)
	await click("Nav/Restore")
	check("flight.generation", app.session.line.snapshot() == before, true)
