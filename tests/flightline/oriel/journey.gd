extends "res://tests/drafting_ui.gd"
## Three fresh launches of the stock sandbox. Swift crosses the prime
## meridian and turns through crosswind while Oriel watches a coastal fix.
const Local := preload("res://client/storage/local_record.gd")
const SITE := "Workshop/Overlay/Pad/"
const AIR := "Range/Aircraft/"
const PILOT := "Range/Time/Pilot"
const PAGE := "Range/Oriel/"
const HINT := "Range/Time/Hint"
const IDLE := "Advance by a flight interval in seconds"
var deck
var page


func check(id: String, actual: Variant, expected: Variant) -> void:
	_measure(id, actual, expected, 0.0)


func _measure(id: String, actual: Variant, expected: Variant, tolerance: float) -> void:
	var ok: bool = actual == expected if tolerance == 0.0 else actual is float and absf(actual - expected) < tolerance
	failed = failed or not ok
	count += 1
	print("CASE ", JSON.stringify({"id": "ORIEL_DAY." + id, "ok": ok, "actual": actual,
		"expected": expected, "tolerance": tolerance}, "", true, true))


func run() -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://oriel-day.json"
	root.add_child(app)
	await process_frame
	var args := OS.get_cmdline_user_args()
	match args[0] if args else "oriel_launch":
		"oriel_launch": await _launch()
		"oriel_turn": await _turn()
		"oriel_practice": await _practice()
		_: check("unknown_phase", false, true)
	app.queue_free()
	await process_frame
	print("DONE ", count)
	quit(1 if failed else 0)


## Independent Vela reference. Differentiate spherical coordinates of the
## inertial state about the -X pole. A positive X spin decreases longitude.
func _fix() -> Dictionary:
	var s: Dictionary = line.active().state
	var p: Array = s.position_m
	var v: Array = s.velocity_mps
	var spin: float = s.environment.rotation_rps[0]
	var epoch: float = line.current().epoch_s + s.tick / float(s.hz)
	var rho := sqrt(p[1] * p[1] + p[2] * p[2])
	var radius := sqrt(p[0] * p[0] + rho * rho)
	var drho: float = (p[1] * v[1] + p[2] * v[2]) / rho
	var east: float = (p[2] * v[1] - p[1] * v[2]) / rho + spin * rho
	var north: float = (p[0] * drho - rho * v[0]) / radius
	return {"lat_rad": atan2(-p[0], rho), "lon_rad": wrapf(atan2(-p[2], p[1]) + spin * epoch, -PI, PI),
		"track_rad": fposmod(atan2(east, north), TAU), "speed_mps": sqrt(north * north + east * east),
		"climb_mps": (p[0] * v[0] + rho * drho) / radius, "epoch_s": epoch}


## Haversine distance and initial azimuth over the reference sphere.
func _offset(here: Dictionary, point: Dictionary) -> Dictionary:
	var lat: float = here.lat_rad
	var dest: float = point.lat_rad
	var dlon: float = point.lon_rad - here.lon_rad
	var h := pow(sin((dest - lat) * 0.5), 2) + cos(lat) * cos(dest) * pow(sin(dlon * 0.5), 2)
	var n := cos(lat) * sin(dest) - sin(lat) * cos(dest) * cos(dlon)
	var e := sin(dlon) * cos(dest)
	return {"distance_m": line.active().state.environment.radius_m * 2.0 * asin(sqrt(h)),
		"bearing_rad": fposmod(atan2(e, n), TAU)}


func _launch() -> void:
	await click("Workshop/Horizontal")
	await click("Workshop/Site")
	await click("Workshop/Overlay/EditPad")
	await _number(SITE + "Latitude", "0.01")
	await _number(SITE + "Longitude", "-0.03")
	await _number(SITE + "Bearing", "37")
	await click(SITE + "Apply")
	await click("Workshop/Fly")
	deck = app.panels.Range
	line = app.session.line
	check("launch.swift", line.active().state.name, "Swift")
	check("launch.origin", line.current().events[0].kind, "On runway")
	await click("Range/Power/Runway")
	await click(AIR + "Circuit")
	await click(AIR + "Stage")
	await click(AIR + "Engage")
	check("launch.roll", line.aircraft().status, "Launch roll")
	await press(KEY_R)
	await _advance("12.03125")
	check("launch.air", line.active().state.contact_count, 0)
	check("launch.climb", line.active().state.vertical_mps > 0.0, true)
	check("launch.fraction", line.active().state.partial_tick, 0.75)
	check("launch.circuit", line.control_owner(), "aircraft")
	check("launch.point", line.current().pad, {"lat_rad": deg_to_rad(0.01),
		"lon_rad": deg_to_rad(-0.03), "azimuth_rad": deg_to_rad(37.0)})
	check("launch.oriel_available", app.has_node(PILOT), true)
	if failed:
		return
	await click("Nav/Save")
	var checkpoint := FileAccess.get_file_as_bytes(app.slot + ".workshop")
	check("launch.file", not checkpoint.is_empty(), true)
	var before: Dictionary = app.session.snapshot().duplicate(true)
	if not await _open("climb"):
		return
	_reading("climb", "launch", line.current().pad)
	await press(KEY_Z)
	await press(KEY_G)
	await press(KEY_M)
	await _mark("climb")
	await click(PAGE + "Watch")
	check("climb.closed", not page.visible and page.watching and deck.sky.visible, true)
	check("climb.pause", not deck.busy() and deck.rate == 0.0, true)
	check("climb.underfoot", app.get_node(HINT).text, "Mark —   ·   0.0 m   ·   Track 037°")
	check("climb.unchanged", before == app.session.snapshot(), true)
	await click("Nav/Save")
	check("climb.same_bytes", FileAccess.get_file_as_bytes(app.slot + ".workshop") == checkpoint, true)


func _resume(tag: String, clock: float) -> bool:
	var recorded: Variant = Local.read(app.slot + ".workshop")
	var previous = app.session
	await click("Nav/Restore")
	check(tag + ".restored", app.page == "Range" and previous != app.session, true)
	if failed:
		return false
	line = app.session.line
	deck = app.panels.Range
	check(tag + ".same", app.session.snapshot() == recorded, true)
	check(tag + ".age", line.clock_s, clock)
	check(tag + ".paused", deck.rate == 0.0 and not deck.busy(), true)
	check(tag + ".controller", line.control_owner(), "aircraft")
	check(tag + ".idle", app.get_node(HINT).text, IDLE)
	if not await _open(tag):
		return false
	check(tag + ".temporary", not page.watching and page.reading.source == "launch", true)
	return not failed


func _open(tag: String) -> bool:
	await click(PILOT)
	page = app.get_node_or_null("Range/Oriel")
	check(tag + ".modal", page != null and page.is_visible_in_tree() and not deck.sky.visible, true)
	if failed:
		return false
	check(tag + ".valid", page.reading.ok, true)
	return not failed


func _mark(tag: String) -> void:
	await click(PAGE + "Mark")
	check(tag + ".mark", page.reading.source, "mark")
	check(tag + ".target", page.reading.target, page.reading.point)
	check(tag + ".zero", page.reading.distance_m, 0.0)
	check(tag + ".undefined", page.reading.bearing_rad, null)
	check(tag + ".parked", page.get_node("Bearing").text, "—")


func _heading(angle: float) -> String:
	return "%03d°" % posmod(roundi(rad_to_deg(angle)), 360)


func _reading(tag: String, source: String, target: Dictionary) -> void:
	var row: Dictionary = page.reading
	var here := _fix()
	var aim := _offset(here, target)
	check(tag + ".source", row.source, source)
	check(tag + ".owner", page.get_node("ControlOwner").text, "Pilot   /   " + line.aircraft().status)
	check(tag + ".identity", [row.scope.flight_id, row.scope.piece, row.target.primary_key],
		[line.current().id, line.focus, line.primary_key()])
	check(tag + ".solved", row.epoch_s, here.epoch_s)
	check(tag + ".pending", row.pending_s, 0.75 / 120.0)
	for key in ["lat_rad", "lon_rad"]:
		_measure(tag + "." + key, row.point[key], here[key], 1e-12)
		_measure(tag + ".target_" + key, row.target[key], target[key], 1e-12)
	for key in ["track_rad", "speed_mps", "climb_mps"]:
		_measure(tag + "." + key, row[key], here[key], 1e-9)
	_measure(tag + ".bearing_rad", row.bearing_rad, aim.bearing_rad, 1e-9)
	_measure(tag + ".distance_m", row.distance_m, aim.distance_m, 1e-5)
	var delta: float = aim.bearing_rad - here.track_rad
	_measure(tag + ".along_m", row.along_m, aim.distance_m * cos(delta), 1e-5)
	_measure(tag + ".cross_m", row.cross_m, aim.distance_m * sin(delta), 1e-5)
	check(tag + ".needle", page.get_node("Track").text, _heading(here.track_rad))
	check(tag + ".diamond", page.get_node("Bearing").text, _heading(aim.bearing_rad))


func _callout(tag: String, name: String, target: Dictionary) -> void:
	var here := _fix()
	var aim := _offset(here, target)
	var expected := "%s %s   ·   %.1f km   ·   Track %s" % [name,
		_heading(aim.bearing_rad), aim.distance_m / 1000.0, _heading(here.track_rad)]
	check(tag + ".callout", app.get_node(HINT).text, expected)


func _turn() -> void:
	if not await _resume("restart", 12.03125):
		return
	var mark := _fix()
	await _mark("departure")
	await click(PAGE + "Watch")
	await _advance("48")
	check("bank.time", line.clock_s, 60.03125)
	check("bank.phase", line.aircraft().status, "Crosswind")
	check("bank.roll", absf(line.aircraft().view(line.active()).bank_deg - 32.0) < 0.5, true)
	check("bank.crossed", mark.lon_rad < 0.0 and _fix().lon_rad > 0.0, true)
	_callout("bank", "Mark", mark)
	var bank: Dictionary = app.session.snapshot().duplicate(true)
	if not await _open("bank"):
		return
	_reading("bank", "mark", mark)
	var row: Dictionary = page.reading
	check("bank.directions", cos(row.track_rad - row.bearing_rad) < -0.5, true)
	await inspect("oriel_bearing")
	await click(PAGE + "Stop")
	check("bank.stopped", not page.watching and page.visible and page.reading.target == row.target, true)
	await click(PAGE + "Back")
	check("bank.idle", app.get_node(HINT).text, IDLE)
	if not await _open("again"):
		return
	check("bank.retained", page.reading.target, row.target)
	await click(PAGE + "Watch")
	check("bank.untouched", app.session.snapshot() == bank, true)
	await click("Nav/Save")
	var last_call: String = app.get_node(HINT).text
	await click("Range/Time/Speed1")
	# Live frames need not land on an exact tick. Compare the displayed
	# angles against whichever state is actually on screen after five seconds.
	while deck.rate > 0.0 and line.clock_s < 65.03125:
		await process_frame
	check("live.rate", deck.rate, 1.0)
	check("live.changed", last_call != app.get_node(HINT).text, true)
	_callout("live", "Mark", mark)
	await inspect("oriel_watch")
	if not await _resume("rewind", 60.03125):
		return
	check("rewind.bank", app.session.snapshot() == bank, true)
	_reading("rewind", "launch", line.current().pad)


func _practice() -> void:
	if not await _resume("reload", 60.03125):
		return
	var mark := _fix()
	await _mark("crosswind")
	await click(PAGE + "Watch")
	await _advance("29")
	check("return.time", line.clock_s, 89.03125)
	check("return.downwind", line.aircraft().status, "Downwind")
	if not await _open("return"):
		return
	_reading("return", "mark", mark)
	var swift := line.current().snapshot().duplicate(true)
	await click(PAGE + "Home")
	_reading("home", "launch", line.current().pad)
	await click(PAGE + "Watch")
	_callout("return", "Home", line.current().pad)
	await click("Range/Camera")
	await click("Range/Camera")
	await inspect("oriel_return")
	await click("Range/Flights")
	await click("Range/Report/Rehearse")
	await click("Range/Docking/Pairing/Confirm")
	await press(KEY_ESCAPE)
	check("pair.formation", line.current().events[0].kind, "In formation")
	check("pair.owner", line.control_owner(), "berthing")
	check("pair.watch_cancelled", not page.watching and app.get_node(HINT).text == IDLE, true)
	if not await _open("pair"):
		return
	check("pair.caption", page.get_node("ControlOwner").text, "Docking control")
	check("pair.no_site", [page.reading.launch, page.reading.target, page.reading.distance_m], [{}, {}, null])
	check("pair.no_home", page.get_node("Home").disabled and page.get_node("Watch").disabled, true)
	await _mark("orbit")
	await click(PAGE + "Watch")
	check("pair.orbit_mark", page.watching, true)
	await click("Range/Flights")
	await click("Range/Report/Focus0")
	check("pair.back", line.control_owner(), "aircraft")
	check("pair.unchanged", line.current().snapshot() == swift, true)
	check("pair.reset", not page.watching and app.get_node(HINT).text == IDLE, true)
	if await _open("swift"):
		check("swift.home", page.reading.target, page.reading.launch)
		check("swift.selector", page.reading.source, "launch")


## Focus and replace the text through pointer and Select All events.
func _number(path: String, value: String) -> void:
	var field: LineEdit = app.get_node(path)
	for down in [true, false]:
		var button := InputEventMouseButton.new()
		button.button_index = MOUSE_BUTTON_LEFT
		button.position = field.get_global_rect().get_center()
		button.pressed = down
		root.push_input(button, true)
	for ch in "A" + value:
		for down in [true, false]:
			var key := InputEventKey.new()
			key.keycode = ch.unicode_at(0)
			key.ctrl_pressed = ch == "A" and not OS.has_feature("macos")
			key.meta_pressed = ch == "A" and OS.has_feature("macos")
			key.unicode = 0 if ch == "A" else key.keycode
			key.pressed = down
			root.push_input(key, true)
	await process_frame


func _advance(seconds: String) -> void:
	await _number("Range/Time/Interval", seconds)
	await click("Range/Time/Jump")
	while deck.busy():
		await process_frame
