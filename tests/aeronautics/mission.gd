extends "res://tests/drafting_ui.gd"
## Four independent application sessions. Use the horizontal bay exactly
## as it opens and retain the same physical pilot and plane throughout.
const LOG := "user://runway-test.receipt"
const Wire = preload("res://core/storage/wire.gd")
const FLY := "Range/Aircraft/"
var deck
var page


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	failed = failed or not ok
	count += 1
	print("CASE ", JSON.stringify({"id": "RUNWAY." + id, "ok": ok, "actual": actual, "expected": expected}))


func run() -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://runway-journey.json"
	root.add_child(app)
	await process_frame
	var args := OS.get_cmdline_user_args()
	match args[0] if args else "airfield_launch":
		"airfield_launch": await _launch()
		"airfield_pattern": await _pattern()
		"airfield_landing": await _landing()
		"airfield_park": await _park()
		_: check("unknown", false, true)
	print("DONE ", count)
	quit(1 if failed else 0)


func _step(dt: String) -> void:
	await text_in(FLY + "Interval", dt)
	await click(FLY + "Advance")
	while deck.busy():
		await process_frame
	await process_frame


func _store(tag: String) -> void:
	await click("Nav/Save")
	check(tag + ".file", FileAccess.file_exists(app.slot + ".workshop"), true)
	var receipt := FileAccess.open(LOG, FileAccess.WRITE)
	receipt.store_string(JSON.stringify(Wire.encode(line.snapshot())))
	receipt.close()


func _resume(tag: String) -> bool:
	await click("Nav/Restore")
	check(tag + ".range", app.page, "Range")
	if app.page != "Range":
		return false
	line = app.session.line
	deck = app.panels.Range
	var expected: Variant = Wire.decode(JSON.parse_string(FileAccess.get_file_as_string(LOG)))
	check(tag + ".identical", line.snapshot() == expected, true)
	check(tag + ".pause", not deck.busy() and deck.rate == 0.0, true)
	check(tag + ".ship", line.active().state.name, "Swift")
	check(tag + ".owner", line.control_owner(), "aircraft")
	check(tag + ".takeover", app.get_node("Range/Power/Guide").text, "Take manual control")
	await press(KEY_R)
	page = app.get_node_or_null(FLY)
	check(tag + ".open", page != null and page.is_visible_in_tree(), true)
	return page != null and page.is_visible_in_tree()


func _launch() -> void:
	await click("Workshop/Horizontal")
	await click("Workshop/Fly")
	deck = app.panels.Range
	line = app.session.line
	check("launch.view", app.page, "Range")
	check("launch.button", deck.has_node("Power/Runway"), true)
	if failed:
		return
	check("launch.swift", line.active().state.name, "Swift")
	check("launch.gear", line.active().state.controls.gear, 1.0)
	check("launch.declared", line.active().state.fuel_kg, 500.0)
	var blank := line.snapshot()
	await click("Range/Power/Runway")
	page = app.get_node_or_null(FLY)
	check("launch.page", page != null and page.is_visible_in_tree(), true)
	if failed:
		return
	check("launch.only", not deck.sky.visible and not deck.chart.visible, true)
	await click(FLY + "Cruise")
	await press(KEY_Z)
	await press(KEY_M)
	await click(FLY + "Circuit")
	check("launch.no_command", line.snapshot() == blank, true)
	await click(FLY + "Stage")
	check("launch.ignite", line.active().state.stage, -1)
	check("launch.static", line.clock_s, 0.0)
	check("launch.unspent", line.active().state.burned_kg, 0.0)
	await click(FLY + "Engage")
	check("launch.handoff", line.control_owner(), "aircraft")
	check("launch.roll", line.aircraft().status, "Launch roll")
	await _step("12")
	check("launch.air", line.active().state.contact_count, 0)
	check("launch.lift", line.active().state.vertical_mps > 0.0, true)
	check("launch.retract", line.active().state.controls.gear, 0.0)
	await _step("33")
	var level: Dictionary = line.aircraft().view(line.active())
	check("launch.cruise", line.aircraft().status, "Cruise")
	check("launch.height", absf(line.active().state.altitude_m - 150.0) < 5.0, true)
	check("launch.trim", level.trim.converged, true)
	check("launch.speed", absf(level.airspeed_mps - 65.0) < 2.0, true)
	await _step("15.03125")
	check("launch.bank", absf(line.aircraft().view(line.active()).bank_deg - 32.0) < 0.5, true)
	check("launch.phase", line.active().state.partial_tick, 0.75)
	await inspect("runway_turn")
	await _store("launch")


func _pattern() -> void:
	if not await _resume("pattern"):
		return
	check("pattern.clock", line.clock_s, 60.03125)
	await click(FLY + "Pattern")
	await _step("69.96875")
	var down: Dictionary = line.aircraft().view(line.active())
	check("pattern.downwind", line.aircraft().status, "Downwind")
	check("pattern.reciprocal", absf(absf(down.track_deg) - 180.0) < 0.5, true)
	await inspect("runway_pattern")
	await _step("75")
	check("pattern.base", line.aircraft().status, "Base")
	check("pattern.closing", line.aircraft().view(line.active()).cross_mps < -40.0, true)
	await _step("75")
	await click(FLY + "Horizon")
	check("pattern.final", line.aircraft().status, "Final")
	var approach: Dictionary = line.aircraft().view(line.active())
	check("pattern.glide", absf(approach.airspeed_mps - 48.0) < 0.25, true)
	check("pattern.centre", absf(approach.cross_m) < 0.5, true)
	check("pattern.gear", approach.controls.gear, 1.0)
	check("pattern.flaps", approach.controls.flap > 0.0, true)
	await inspect("runway_final")
	await _store("pattern")


func _landing() -> void:
	if not await _resume("land"):
		return
	check("land.time", line.clock_s, 280.0)
	await _step("37")
	var flare: Dictionary = line.aircraft().view(line.active())
	check("land.flare", line.aircraft().status, "Flare")
	check("land.clear", flare.wheel_gap_m > 0.0 and flare.wheel_gap_m < 2.0, true)
	await _step("5")
	var wheels: Dictionary = line.active().state
	check("land.wheels", wheels.contact_count, 3)
	check("land.rollout", line.aircraft().status, "Rollout")
	check("land.idle", wheels.controls.throttle, 0.0)
	check("land.brakes", wheels.controls.brake > 0.0, true)
	check("land.impact", wheels.impact_mps > 0.0 and wheels.impact_mps < 2.0, true)
	check("land.event", line.current().events.filter(func(e): return e.kind == "Touchdown").size(), 1)
	await _store("land")


func _park() -> void:
	if not await _resume("park"):
		return
	var moving := line.snapshot()
	await _step("9.125")
	var parked: Dictionary = line.aircraft().view(line.active())
	check("park.time", line.clock_s, 331.125)
	check("park.manual", line.control_owner(), "manual")
	check("park.released", line.aircraft().active(), false)
	check("park.wheels", parked.contact_count, 3)
	check("park.no_anchor", line.active().state.secured, false)
	check("park.over", parked.over, true)
	check("park.along", parked.along_m > 550.0 and parked.along_m < 580.0, true)
	check("park.still", parked.ground_mps < 0.12, true)
	check("park.usage", parked.burned_kg > 20.0 and parked.burned_kg < 30.0, true)
	check("park.tank", absf(parked.fuel_kg + parked.burned_kg - 500.0) < 1e-8, true)
	check("park.flight", line.current().events.filter(func(e): return e.kind == "Liftoff").size(), 1)
	check("park.exact", line.current().events.back().time, line.aircraft().released_s)
	await press(KEY_R)
	check("park.exterior", deck.sky.visible, true)
	check("park.command", app.get_node("Range/Power/Guide").text, "Guide to orbit")
	await click("Nav/Save")
	var final := line.snapshot()
	await click("Nav/Backup")
	check("park.previous", app.session.line.snapshot() == moving, true)
	await click("Nav/Restore")
	check("park.return", app.session.line.snapshot() == final, true)
