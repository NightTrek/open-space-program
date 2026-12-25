extends "res://tests/drafting_ui.gd"
## Six fresh game processes. Use only shipped controls to edit an installed
## tank, launch the design, follow a shed stage, fly a jet and reopen both.
var works


func _advance(seconds: String) -> void:
	await text_in("Range/Time/Interval", seconds)
	await click("Range/Time/Jump")
	while app.panels.Range.busy():
		await process_frame


func _restore(tag: String) -> bool:
	await click("Home/Vertical")
	await click("Nav/Restore")
	var ok: bool = app.page == "Range"
	check(tag + ".restored", ok, true)
	if not ok:
		return false
	line = works.session.line
	check(tag + ".paused", app.panels.Range.rate, 0.0)
	check(tag + ".original", line.flights[0].blueprint.name, "Caldera")
	return true


func _tower() -> void:
	await capture("engineering_home")
	await click("Nav/Save")
	check("campaign_exists", FileAccess.file_exists(app.slot), true)
	await click("Home/Vertical")
	check("tower_page", app.page, "Workshop")
	var library = works.session.library
	check("tower_shelf", app.panels.Workshop.shelf.results.size(), Library.Plan.Catalog.all().size())
	check("tower_ready", library.bench.bay, "vertical")
	var id: int = library.bench.selected
	check("installed", library.bench.item(id).part_id, "cask")
	await text_in("Workshop/Title", "Caldera")
	await click("Workshop/Inspector/Adjust")
	await text_in("Workshop/Inspector/Fill", "90")
	await click("Workshop/Inspector/Apply")
	check("tower_named", library.bench.title, "Caldera")
	check("partial_tank", library.bench.item(id).fill, 0.9)
	await click("Workshop/SaveDesign")
	check("saved_rocket", library.files.size(), 1)
	await capture("engineering_design")
	await click("Workshop/Fly")
	check("rollout_page", app.page, "Range")
	line = works.session.line
	check("launched", line.pieces().size(), 1)
	check("filled", line.active().state.fuel_kg, app.panels.Workshop.stats.fuel_kg)
	check("copied", line.blueprint() == library.bench.snapshot(), true)
	await capture("engineering_tower")
	await click("Nav/Save")
	check("range_exists", FileAccess.file_exists(app.slot + ".workshop"), true)
	await click("Nav/Home")
	await click("Nav/Restore")
	check("separate_save", app.world.ships.size(), 0)
	await click("Home/Range")
	check("same_vehicle", app.page, "Range")


func _takeoff() -> void:
	if not await _restore("ascent"):
		return
	await click("Range/Power/Guide")
	await click("Range/Time/Speed0")
	check("pilot_start", line.computer().active(), true)
	await _advance("15")
	check("lift", line.active().state.altitude_m > 100, true)
	check("flow", line.active().state.thrust_n > 0, true)
	check("campaign_static", app.world.clock_s, 0.0)
	await capture("engineering_ascent")
	await click("Nav/Save")


func _release() -> void:
	if not await _restore("coast"):
		return
	check("pilot_retained", line.computer().active(), true)
	await _advance("205")
	check("physical_release", line.pieces().size(), 2)
	check("released_event", line.current().events.any(func(e): return e.kind == "Separated"), true)
	await click("Range/Flights")
	await capture("engineering_log")
	await click("Range/Report/Focus1")
	check("focus_detached", line.focus, 1)
	check("shed_mass", line.active().state.mass_kg > 0, true)
	await capture("engineering_release")
	await click("Nav/Save")


func _orbit() -> void:
	if not await _restore("orbit"):
		return
	check("focus_reload", line.focus, 1)
	await _advance("165")
	var other: float = line.active().state.elapsed_s
	await click("Range/Flights")
	await click("Range/Report/Focus0")
	var s: Dictionary = line.active().state
	check("physical_epoch", absf(s.elapsed_s - other) < 0.00001, true)
	check("stable_orbit", s.phase, "orbit")
	check("goal_reached", absf(s.periapsis_m - 150000) < 1000 and absf(s.apoapsis_m - 150000) < 1000, true)
	check("guided_complete", line.computer().status, "Orbit established")
	await capture("engineering_orbit")
	await press(KEY_M)
	check("trajectory", app.panels.Range.chart.visible, true)
	await capture("engineering_chart")
	await click("Range/Camera")
	check("map_mode", app.panels.Range.chart.camera_name(), "Ground track")
	await capture("engineering_track")
	await click("Nav/Save")


func _aircraft() -> void:
	if not await _restore("aircraft"):
		return
	await click("Nav/Home")
	await click("Home/Horizontal")
	check("hangar_page", app.page, "Workshop")
	check("hangar_ready", works.session.library.bench.bay, "horizontal")
	await click("Workshop/SaveDesign")
	await capture("engineering_hangar")
	await click("Workshop/Fly")
	check("hangar_count", line.flights.size(), 2)
	await click("Range/Power/Damp")
	await click("Range/Power/Full")
	await click("Range/Power/Stage")
	await _advance("8")
	check("runway_speed", line.active().state.airspeed_mps > 40.0, true)
	await capture("engineering_roll")
	var event := InputEventKey.new()
	event.keycode = KEY_W
	event.pressed = true
	root.push_input(event, true)
	await process_frame
	check("pitch_in", line.active().state.controls.pitch, 1.0)
	await _advance("2")
	event.pressed = false
	root.push_input(event, true)
	await process_frame
	check("pitch_out", line.active().state.controls.pitch, 0.0)
	check("clear_runway", line.active().state.contact_count, 0)
	check("positive_climb", line.active().state.vertical_mps > 0.0, true)
	await press(KEY_G)
	check("retract", line.active().state.controls.gear, 0.0)
	await capture("engineering_flight")
	await click("Nav/Save")


func _return_to_work() -> void:
	if not await _restore("return"):
		return
	check("jet_selected", line.selected, 1)
	check("jet_flying", line.active().state.name, "Swift")
	check("jet_airspeed", line.active().state.airspeed_mps > 40.0, true)
	await click("Range/Flights")
	await click("Range/Report/Focus0")
	check("primary_preserved", line.active().state.phase, "orbit")
	await click("Range/Flights")
	await click("Range/Report/Duplicate")
	check("copy_page", app.page, "Workshop")
	check("an_editable_copy", works.session.library.current, 0)
	check("copy_of_original", works.session.library.bench.snapshot() == line.blueprint(), true)
	await text_in("Workshop/Title", "Prototype")
	await click("Workshop/SaveDesign")
	check("new_name", works.session.library.bench.title, "Prototype")
	await click("Workshop/Resume")
	check("original_name", line.active().state.name, "Caldera")
	await click("Range/Workshop")
	await click("Workshop/Files")
	await click("Workshop/Overlay/Backup")
	check("backup_to_orbit", works.session.line.flights.size(), 1)
	check("backup_focus", works.session.line.active().state.phase, "orbit")
	await click("Nav/Home")
	await click("Nav/Restore")
	check("campaign_intact", app.world.clock_s, 0.0)


func run() -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://engineering.json"
	root.add_child(app)
	await process_frame
	works = app.spaces.lookup("Workshop")
	if not works:
		check("range_available", false, true)
		quit(1)
		return
	match OS.get_cmdline_user_args()[0]:
		"works_tower": await _tower()
		"works_burn": await _takeoff()
		"works_coast": await _release()
		"works_orbit": await _orbit()
		"works_hangar": await _aircraft()
		"works_return": await _return_to_work()
		_: check("unknown_phase", false, true)
	print("DONE ", count)
	quit(1 if failed else 0)
