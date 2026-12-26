extends "res://tests/burn_day.gd"
## Launch the same actual workshop build from three independent sites.
## Each phase runs in a new game process and uses the ordinary save.
const Wire = preload("res://core/storage/wire.gd")
const RECEIPT := "user://site-day-observed.json"


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	failed = failed or not ok
	count += 1
	print("CASE ", JSON.stringify({"id": "SITES." + id, "ok": ok, "actual": actual, "expected": expected}))


func run() -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://departure-site-day.json"
	root.add_child(app)
	await process_frame
	var phase := OS.get_cmdline_user_args()
	match phase[0] if phase else "site_workshop":
		"site_workshop": await _choose()
		"site_moon": await _moon()
		"site_outer": await _outer()
		"site_compare": await _compare()
		_: check("unknown", false, true)
	print("DONE ", count)
	quit(1 if failed else 0)


func _save_state(tag: String) -> void:
	await click("Nav/Save")
	check(tag + ".file", FileAccess.file_exists(app.slot + ".workshop"), true)
	var file := FileAccess.open(RECEIPT, FileAccess.WRITE)
	file.store_string(JSON.stringify(Wire.encode(app.session.snapshot())))
	file.close()


func _resume(tag: String) -> bool:
	if not await _restore(tag):
		return false
	var original: Variant = Wire.decode(JSON.parse_string(FileAccess.get_file_as_string(RECEIPT)))
	check(tag + ".same", app.session.snapshot() == original, true)
	return not failed


func _pick(index: int, id: String) -> void:
	var previous: Dictionary = app.session.library.bench.snapshot()
	var n: int = app.session.line.flights.size()
	await click("Workshop/Site")
	check(id + ".info", app.get_node("Workshop/Overlay").visible, true)
	if index == 1:
		await inspect("site_selector")
	await click("Workshop/Overlay/Site%d" % index)
	check(id + ".origin", app.session.launch_site().key.body_id, id)
	check(id + ".left", app.get_node("Workshop/Overlay").visible, false)
	check(id + ".untouched", app.session.library.bench.snapshot() == previous, true)
	check(id + ".no_launch", app.session.line.flights.size(), n)


func _choose() -> void:
	var neighbor := FileAccess.open(app.slot, FileAccess.WRITE)
	neighbor.store_string(NEIGHBOR)
	neighbor.close()
	check("entry", app.has_node("Workshop/Site"), true)
	if failed:
		return
	check("home.body", app.session.launch_site().key.body_id, "vela")
	var twr: float = app.panels.Workshop.stats.twr
	await click("Workshop/Fly")
	deck = app.panels.Range
	line = app.session.line
	await click("Range/Power/Secure")
	check("home.rest", line.active().state.secured, true)
	await _advance("623.125")
	check("home.clock", line.clock_s, 623.125)
	await click("Nav/Workshop")
	await _pick(1, "skein")
	check("home.better_weight", app.panels.Workshop.stats.twr > 6.0 * twr, true)
	check("home.unchanged", line.primary_id(), "vela")
	await _save_state("home")


func _take_off(tag: String, id: String, start: float) -> void:
	await click("Nav/Workshop")
	check(tag + ".still_chosen", app.session.launch_site().key.body_id, id)
	await click("Workshop/Fly")
	line = app.session.line
	deck = app.panels.Range
	check(tag + ".world", line.primary_id(), id)
	check(tag + ".clock", line.current().epoch_s, start)
	check(tag + ".age", line.active().state.elapsed_s, 0.0)
	check(tag + ".pad", line.active().state.phase, "pad")
	check(tag + ".vacuum", line.active().state.pressure_pa, 0.0)
	check(tag + ".nav", app.nav._focus.text.contains(id.capitalize()), true)
	check(tag + ".live", deck.sky.visible and not deck.chart.visible, true)
	await click("Range/Power/Stage")
	await text_in("Range/Power/Target", "120")
	_tap("Range/Power/Guide")
	_tap("Range/Time/Speed0")
	check(tag + ".engaged", line.control_owner(), "ascent")
	await _advance("12.03125")
	check(tag + ".power", line.active().state.thrust_n > 0.0, true)
	check(tag + ".fuel", line.active().state.burned_kg > 0.0, true)
	check(tag + ".lift", line.active().state.altitude_m > 20.0, true)
	check(tag + ".phase", line.active().state.partial_tick, 0.75)
	check(tag + ".local", line.active().state.elapsed_s, 12.03125)
	check(tag + ".spent", line.clock_s, start + 12.03125)
	await _save_state(tag)


func _moon() -> void:
	if not await _resume("pad"):
		return
	check("pad.compare", line.primary_id(), "vela")
	check("pad.ground", line.active().state.secured, true)
	await _take_off("lunar", "skein", 623.125)
	check("lunar.both", line.flights.size(), 2)


func _finish_ascent(tag: String, id: String, interval: String) -> void:
	check(tag + ".restart", line.control_owner(), "ascent")
	check(tag + ".thrust", line.active().state.thrust_n > 0.0, true)
	await _advance(interval)
	var s: Dictionary = line.active().state
	check(tag + ".body", line.primary_id(), id)
	check(tag + ".guided", line.computer().status, "Orbit established")
	check(tag + ".ellipse", s.phase, "orbit")
	check(tag + ".peri", absf(s.periapsis_m - 120000.0) < 100.0, true)
	check(tag + ".apo", absf(s.apoapsis_m - 120000.0) < 100.0, true)
	check(tag + ".remaining", s.fuel_kg > 0.0 and s.fuel_kg < 25700.0, true)
	check(tag + ".release", line.control_owner(), "manual")
	print("Flown ", id, " ", s.periapsis_m, " x ", s.apoapsis_m, " m, ", s.fuel_kg, " kg left")
	await click("Range/Map")
	check(tag + ".local_name", deck.chart.primary_name, id.capitalize())
	check(tag + ".single", deck.chart.traces.size(), 1)
	await inspect("site_" + id + "_orbit")


func _outer() -> void:
	if not await _resume("lunar_resume"):
		return
	await _finish_ascent("lunar_end", "skein", "1987.96875")
	check("lunar_end.epoch", line.clock_s, 2623.125)
	await click("Nav/Workshop")
	await _pick(2, "orra")
	check("outer.previous", line.primary_id(), "skein")
	await _take_off("planet", "orra", 2623.125)
	check("planet.all", line.flights.size(), 3)


func _compare() -> void:
	if not await _resume("planet_resume"):
		return
	var before := line.snapshot()
	await _finish_ascent("planet_end", "orra", "2487.96875")
	check("planet_end.time", line.clock_s, 5123.125)
	for index in 3:
		await click("Range/Flights")
		await click("Range/Report/Focus%d" % index)
		check("visit.frame.%d" % index, line.primary_id(), ["vela", "skein", "orra"][index])
		check("visit.phase.%d" % index, line.active().state.phase, ["secured", "orbit", "orbit"][index])
		check("visit.age.%d" % index, line.active().state.elapsed_s, [5123.125,4500.0,2500.0][index])
		check("visit.identity.%d" % index, line.current().id, index + 1)
	check("visit.protected", _separate(), true)
	await click("Nav/Save")
	var final := line.snapshot()
	await click("Nav/Backup")
	check("visit.backup", app.session.line.snapshot() == before, true)
	await click("Nav/Restore")
	check("visit.reload", app.session.line.snapshot() == final, true)
	check("visit.site", app.session.launch_site().key.body_id, "orra")
