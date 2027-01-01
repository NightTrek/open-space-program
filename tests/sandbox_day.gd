extends "res://tests/drafting_ui.gd"
## Each phase boots the configured main scene in a fresh game process. Mouse
## and keyboard input perform assembly, launch, staging, inspection and reload.


func _shortcut(code: Key, shift := false) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.ctrl_pressed = not OS.has_feature("macos")
		event.meta_pressed = OS.has_feature("macos")
		event.shift_pressed = shift
		event.pressed = down
		root.push_input(event, true)
		await process_frame


func _pick_part(id: String) -> bool:
	var shelf = app.panels.Workshop.shelf
	await text_in("Workshop/Browse/Search", id)
	var index: int = shelf.results.find_custom(func(p): return p.id == id)
	check("catalog." + id, index >= 0, true)
	if index < 0:
		return false
	while index >= shelf.start + shelf._rows.size():
		var before: int = shelf.start
		await click("Workshop/Browse/Next")
		if shelf.start <= before:
			return false
	await click("Workshop/Browse/Part%d" % (index - shelf.start))
	check("picked." + id, shelf.picked, id)
	return shelf.picked == id


func _attach(id: String, stage: int) -> bool:
	if not await _pick_part(id):
		return false
	if id == "veil_400":
		# Pick the pod's upper connector through the projected studio view.
		var view = app.panels.Workshop.studio
		var point: Vector2 = view.global_position + view.project_mount(1, "top")
		for down in [true, false]:
			var event := InputEventMouseButton.new()
			event.button_index = MOUSE_BUTTON_LEFT
			event.position = point
			event.pressed = down
			root.push_input(event, true)
			await process_frame
		check("pod.socket", app.panels.Workshop.inspector.port, "top")
	elif id != "pod":
		await click("Workshop/Inspector/Below")
	await text_in("Workshop/Inspector/Ignition", str(stage))
	await click("Workshop/Inspector/Commit")
	var plan = app.session.library.bench
	var part: Dictionary = plan.item(plan.selected)
	check("placed." + id, part.get("part_id"), id)
	check("stage." + id, part.get("stage"), stage)
	return part.get("part_id") == id


func _start() -> void:
	var book = app.session.library
	check("new.default", book.bench.title, "Spire")
	check("new.vertical", book.bench.bay, "vertical")
	check("new.catalog", app.panels.Workshop.shelf.results.size(), Library.Plan.Catalog.all().size())
	check("new.no_flights", app.session.line.flights.size(), 0)
	var buttons: Array[Rect2] = []
	for child in app.nav.get_children():
		if child is Button and child.visible:
			var area: Rect2 = child.get_rect()
			check("nav.bound." + str(child.name), Rect2(Vector2.ZERO, app.nav.size).encloses(area), true)
			check("nav.gap." + str(child.name), buttons.all(func(other): return not area.intersects(other)), true)
			buttons.append(area)
	await capture("sandbox_start")
	await click("Nav/Range")
	check("new.empty", app.page, "Workshop")
	var original: Dictionary = app.session.snapshot()
	await click("Nav/Restore")
	check("new.missing", app.session.snapshot() == original, true)
	await click("Nav/New")
	check("new.blank", book.bench.selected, 0)
	check("new.no_rollout", app.get_node("Workshop/Fly").disabled, true)
	await text_in("Workshop/Title", "Aster")
	for id in ["pod", "veil_400", "drum", "kite", "split_160", "cask", "towline"]:
		if id == "drum":
			await click("Workshop/Inspector/Prev")
			check("select.pod", book.bench.selected, 1)
		if not await _attach(id, 1 if id in ["kite", "split_160"] else 0):
			return
	await click("Workshop/Frame")
	var rocket: Dictionary = book.bench.snapshot()
	check("new.real_stack", book.bench.resolved().parts == Library._rocket(true).resolved().parts, true)
	check("new.mass", app.panels.Workshop.stats.mass_kg, 30278.0)
	check("new.name", book.bench.title, "Aster")
	await text_in("Workshop/Inspector/Ignition", "7")
	await click("Workshop/Horizontal")
	check("switch.swift", book.bench.title, "Swift")
	check("switch.catalog", app.panels.Workshop.shelf.results.size(), Library.Plan.Catalog.all().size())
	check("switch.empty_field", app.get_node("Workshop/Browse/Search").text, "")
	check("switch.ignition", app.get_node("Workshop/Inspector/Ignition").text, "0")
	await capture("sandbox_aircraft")
	check("switch.horizontal", book.bench.bay, "horizontal")
	check("switch.action", app.get_node("Nav/New").text, "New plane")
	await text_in("Workshop/Title", "Sable")
	await click("Workshop/Vertical")
	check("switch.retained_rocket", book.bench.snapshot() == rocket, true)
	await click("Workshop/Horizontal")
	check("switch.retained_plane", book.bench.title, "Sable")
	await click("Workshop/Vertical")
	await click("Workshop/SaveDesign")
	check("switch.library_only", FileAccess.file_exists(app.slot + ".workshop"), false)
	await click("Nav/Save")
	check("file.created", FileAccess.file_exists(app.slot + ".workshop"), true)
	check("file.separate", FileAccess.file_exists(app.slot), false)
	await click("Nav/Rotate")
	check("copy.orientation", book.bench.bay, "horizontal")
	check("copy.unfiled", book.current, 0)
	await click("Workshop/Undo")
	check("copy.undo", book.bench.bay, "vertical")
	await click("Nav/New")
	check("copy.blank_again", book.bench.selected, 0)
	await click("Nav/Restore")
	check("file.restore", app.session.library.bench.snapshot() == rocket, true)


func _jump(seconds: String) -> void:
	await text_in("Range/Time/Interval", seconds)
	await click("Range/Time/Jump")
	while app.panels.Range.busy():
		await process_frame
	await process_frame


func _launch() -> void:
	await click("Nav/Restore")
	check("launch.name", app.session.library.bench.title, "Aster")
	await click("Workshop/Fly")
	check("launch.page", app.page, "Range")
	line = app.session.line
	if not line.active():
		return
	check("launch.mass", line.active().state.mass_kg, 30278.0)
	check("launch.rest", line.active().state.speed_mps, 0.0)
	check("launch.queued", line.active().state.stage, 0)
	await click("Range/Power/Guide")
	await click("Range/Time/Speed0")
	check("launch.guide", line.computer().active(), true)
	await _shortcut(KEY_S)
	check("launch.still_guided", line.computer().active(), true)
	check("launch.no_deflection", line.active().state.controls.pitch, 0.0)
	check("launch.keyboard_save", FileAccess.file_exists(app.slot + ".workshop.bak"), true)
	if not line.computer().active():
		return
	await _jump("142")
	check("launch.released", line.pieces().size(), 2)
	check("launch.after_release", line.active().state.altitude_m > 60000.0, true)
	check("launch.split", line.current().events.any(func(e): return e.kind == "Separated" and e.time == 133.6), true)
	await capture("sandbox_release")
	await click("Range/Flights")
	await click("Range/Report/Focus1")
	check("launch.focus", line.focus, 1)
	await click("Nav/Save")
	check("launch.flight_file", FileAccess.file_exists(app.slot + ".workshop"), true)
	check("launch.legacy_file", FileAccess.file_exists(app.slot), false)


func _orbit() -> void:
	await click("Nav/Restore")
	check("orbit.range", app.page, "Range")
	line = app.session.line
	if not line.active():
		return
	check("orbit.resume_paused", app.panels.Range.rate, 0.0)
	check("orbit.released", line.focus, 1)
	await click("Range/Flights")
	await click("Range/Report/Focus0")
	check("orbit.primary", line.focus, 0)
	check("orbit.resumed", line.computer().active(), true)
	await _jump("225")
	var s: Dictionary = line.active().state
	check("orbit.complete", line.computer().status, "Orbit established")
	check("orbit.safe", s.periapsis_m > 80000.0, true)
	check("orbit.target", absf(s.periapsis_m - 150000.0) < 100.0 and absf(s.apoapsis_m - 150000.0) < 100.0, true)
	check("orbit.idle", s.thrust_n, 0.0)
	# Hide the first vehicle's cockpit behind the map before changing bays.
	var sky = app.panels.Range.sky
	await click("Range/Camera")
	await click("Range/Camera")
	check("orbit.pilot", [sky.camera_name(), sky.visor.is_visible_in_tree()], ["Pilot", true])
	await click("Range/Map")
	check("orbit.chart", app.panels.Range.chart.visible, true)
	await capture("sandbox_orbit")
	await click("Nav/Workshop")
	check("orbit.assembly", app.page, "Workshop")
	await click("Workshop/Horizontal")
	check("orbit.other_bay", app.session.library.bench.title, "Sable")
	await click("Workshop/Fly")
	check("orbit.second", line.flights.size(), 2)
	check("orbit.runway", line.active().state.bay, "horizontal")
	check("orbit.exterior", app.panels.Range.sky.visible and not app.panels.Range.chart.visible, true)
	check("orbit.runway_camera", [sky.camera_name(), app.get_node("Range/Camera").text,
		sky.visor.is_visible_in_tree()], ["Chase", "Chase", false])
	await click("Range/Power/Damp")
	await click("Range/Power/Full")
	await click("Range/Power/Stage")
	await _jump("8")
	check("orbit.takeoff_roll", line.active().state.airspeed_mps > 40.0, true)
	var event := InputEventKey.new()
	event.keycode = KEY_W
	event.pressed = true
	root.push_input(event, true)
	await process_frame
	await _jump("2")
	event.pressed = false
	root.push_input(event, true)
	await process_frame
	check("orbit.airborne", line.active().state.contact_count, 0)
	check("orbit.jet_climb", line.active().state.vertical_mps > 0.0, true)
	check("orbit.still_safe", line.flights[0].bodies[0].state.periapsis_m > 80000.0, true)
	await click("Nav/Save")


func _backup() -> void:
	await _shortcut(KEY_O)
	line = app.session.line
	check("backup.flights", line.flights.size(), 2)
	if line.flights.size() != 2:
		return
	check("backup.jet", line.active().state.name, "Sable")
	var prior := line.snapshot()
	await click("Nav/Workshop")
	await click("Nav/Range")
	check("backup.return", app.page, "Range")
	check("backup.time", line.snapshot() == prior, true)
	await click("Range/Flights")
	await click("Range/Report/Focus0")
	check("backup.rocket", line.active().state.name, "Aster")
	# A malformed primary must neither replace live work nor rotate over
	# the older valid save the next time we write a checkpoint.
	var stream := FileAccess.open(app.slot + ".workshop", FileAccess.WRITE)
	stream.store_string("{")
	stream.close()
	var live: Dictionary = app.session.snapshot()
	await click("Nav/Restore")
	check("backup.rejected", app.session.snapshot() == live, true)
	await click("Nav/Save")
	await click("Nav/Backup")
	check("backup.one_earlier", app.session.line.flights.size(), 1)
	check("backup.piece", app.session.line.focus, 1)
	check("backup.earlier_time", app.session.line.clock_s < line.clock_s, true)
	await click("Nav/Restore")
	check("backup.valid_primary", app.session.snapshot() == live, true)
	await _shortcut(KEY_O, true)
	check("backup.shortcut", app.session.line.flights.size(), 1)
	await click("Nav/Workshop")
	await click("Workshop/Horizontal")
	await _shortcut(KEY_N)
	check("backup.new_airframe", app.session.library.bench.bay, "horizontal")
	check("backup.airframe_empty", app.session.library.bench.selected, 0)
	await text_in("Workshop/Title", "Sunbird")
	await _shortcut(KEY_S)
	await click("Nav/Restore")
	check("backup.focused_edit", app.session.library.bench.title, "Sunbird")
	check("backup.restored_paused", app.panels.Range.rate, 0.0)


func run() -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://sandbox-day.json"
	root.add_child(app)
	await process_frame
	var phase := OS.get_cmdline_user_args()[0] if not OS.get_cmdline_user_args().is_empty() else "sandbox_start"
	check(phase + ".boot", app.name, "Sandbox")
	check(phase + ".independent", not app.has_node("Nav/Home") and not app.has_node("Trade"), true)
	check(phase + ".workshop", app.page, "Workshop")
	if not failed:
		match phase:
			"sandbox_start": await _start()
			"sandbox_launch": await _launch()
			"sandbox_orbit": await _orbit()
			"sandbox_backup": await _backup()
			_: check("unknown_phase", false, true)
	print("DONE ", count)
	quit(1 if failed else 0)
