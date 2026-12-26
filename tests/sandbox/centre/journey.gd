extends "res://tests/drafting_ui.gd"
## Switch between flight, assembly and instrument views across three actual
## launches of the configured sandbox. Separate storage from active control.
const Local = preload("res://client/storage/local_record.gd")
const ROW = "Centre/Fleet/Rows/Piece"
const CENTRE = "Centre/"
const SLOT = "user://centre-trip.json"
const SAVE = SLOT + ".workshop"


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("centre_day." + id, actual, expected)


func run() -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = SLOT
	root.add_child(app)
	await process_frame
	var args := OS.get_cmdline_user_args()
	match args[0] if args else "centre_begin":
		"centre_begin": await _begin()
		"centre_fleet": await _fleet()
		"centre_recover": await _recover()
		_: check("invalid", true, false)
	app.queue_free()
	await process_frame
	print("DONE ", count)
	quit(1 if failed else 0)


# Dispatch guidance and Pause during the same display frame. The subsequent
# typed interval starts at zero regardless of the host's rendering rate.
func _tap(path: String) -> void:
	var target: Button = app.get_node(path)
	for down in [true, false]:
		var button := InputEventMouseButton.new()
		button.button_index = MOUSE_BUTTON_LEFT
		button.position = target.get_global_rect().get_center()
		button.pressed = down
		root.push_input(button, true)


func _begin() -> void:
	check("cold.workshop", app.page, "Workshop")
	check("cold.lazy", ResourceLoader.has_cached("res://client/sandbox/centre/page.gd"), false)
	check("cold.slot", FileAccess.file_exists(SAVE), false)
	var unfiled: Dictionary = app.session.snapshot().duplicate(true)
	await click("Nav/Centre")
	check("cold.page", app.page, "Centre")
	if failed:
		return
	var menu = app.panels.Centre
	check("cold.unfiled", unfiled == app.session.snapshot(), true)
	check("cold.range", app.panels.has("Range"), false)
	check("cold.slot_empty", FileAccess.file_exists(SAVE), false)
	check("cold.rocket", menu.get_node("Vertical").model.rig.actors.size(), 7)
	check("cold.jet", menu.get_node("Horizontal").model.rig.actors.size(), 17)
	check("cold.launches", menu.get_node("Fleet/Rows").get_child_count(), 0)
	check("cold.park", menu.get_node("Oriel").indicator.visible, false)
	await process_frame
	await inspect("centre_first")
	await click(CENTRE + "Vertical")
	await text_in("Workshop/Title", "Caldera")
	await click("Workshop/Fly")
	check("launch.page", app.page, "Range")
	line = app.session.line
	check("launch.title", line.active().state.name, "Caldera")
	_tap("Range/Power/Guide")
	_tap("Range/Time/Speed0")
	check("launch.clock", line.clock_s, 0.0)
	await text_in("Range/Time/Interval", "420.03125")
	await click("Range/Time/Jump")
	while app.panels.Range.busy():
		await process_frame
	check("orbit.coast", line.active().state.phase, "orbit")
	check("orbit.altitude", absf(line.active().state.altitude_m - 150000.0) < 100.0, true)
	check("orbit.two", line.pieces().size(), 2)
	check("orbit.focus", line.focus, 0)
	check("orbit.fraction", line.active().state.partial_tick, 0.75)
	check("orbit.fuel", absf(line.active().state.fuel_kg - 2920.6) < 1.0, true)
	var original: Dictionary = app.session.snapshot().duplicate(true)
	await press(KEY_F1)
	check("orbit.number", menu.get_node("Fleet/Rows").get_child_count(), 2)
	check("orbit.active", menu.get_node("Chosen").text.contains("Primary"), true)
	check("orbit.point", menu.get_node("Reading").text.contains("270°"), true)
	check("orbit.index", menu.get_node("Oriel").indicator.visible, true)
	check("orbit.bench", menu.get_node("Vertical").accessibility_name.contains("Caldera"), true)
	await click(ROW + "1")
	check("orbit.stage", menu.get_node("Chosen").text.contains("Stage 1"), true)
	check("orbit.no_change", original == app.session.snapshot(), true)
	await click("Nav/Save")
	check("orbit.saved", Local.read(SAVE) == original, true)
	check("orbit.live", line.focus, 0)
	check("orbit.unchanged", app.page, "Centre")


func _open_save(tag: String, backup := false) -> bool:
	var recorded: Variant = Local.read(SAVE + (".bak" if backup else ""))
	var previous = app.session
	await click("Nav/Backup" if backup else "Nav/Restore")
	check(tag + ".restored", app.page == "Range" and previous != app.session, true)
	if failed:
		return false
	line = app.session.line
	check(tag + ".same", app.session.snapshot() == recorded, true)
	check(tag + ".clock", line.clock_s, 420.03125)
	check(tag + ".paused", app.panels.Range.rate == 0.0 and not app.panels.Range.busy(), true)
	return not failed


func _fleet() -> void:
	# The invisible workshop still holds a reference to the pre-restore library.
	await click("Nav/Centre")
	if not await _open_save("orbit_reload"):
		return
	var stored := FileAccess.get_file_as_bytes(SAVE)
	check("orbit_reload.primary", [line.current().id, line.focus], [1, 0])
	var rocket: Dictionary = line.current().snapshot().duplicate(true)
	await click("Nav/Centre")
	await click(CENTRE + "Horizontal")
	check("hangar.page", app.page, "Workshop")
	check("hangar.swift", app.session.library.bench.title, "Swift")
	check("hangar.rocket", app.session.library.preview_bay("vertical").name, "Caldera")
	check("hangar.library", app.panels.Workshop.library == app.session.library, true)
	await click("Workshop/Fly")
	check("second.id", [line.current().id, line.focus], [2, 0])
	check("second.runway", line.active().state.name, "Swift")
	check("second.stationary", line.clock_s, 420.03125)
	var before: Dictionary = app.session.snapshot().duplicate(true)
	await click("Nav/Centre")
	var menu = app.panels.Centre
	check("fleet.three", menu.get_node("Fleet/Rows").get_child_count(), 3)
	check("fleet.default", menu.get_node("Chosen").text.contains("Swift"), true)
	await click(ROW + "1")
	check("fleet.stage", menu.get_node("Chosen").text.contains("Stage 1"), true)
	check("fleet.tank", menu.get_node("Details").text.contains("0.0 kg"), true)
	check("fleet.preview", app.session.snapshot() == before, true)
	var observation: String = menu.get_node("Reading").text
	await inspect("centre_roster")
	await click(CENTRE + "Bearing")
	check("bearing.page", app.page, "Range")
	check("bearing.vehicle", [line.current().id, line.focus], [1, 1])
	check("bearing.stage", line.control_owner(), "detached")
	var pilot = app.get_node("Range/Oriel")
	check("bearing.active", pilot.is_visible_in_tree() and pilot.reading.ok, true)
	check("bearing.distance", observation.contains(Builder.UI.distance(pilot.reading.distance_m)), true)
	check("bearing.scope", [pilot.reading.scope.flight_id, pilot.reading.scope.piece], [1, 1])
	check("bearing.here", absf(pilot.reading.altitude_m - line.active().state.altitude_m) < 0.00001, true)
	check("bearing.unmoved", line.current().snapshot() == rocket, true)
	await click("Range/Oriel/Watch")
	await click("Nav/Centre")
	check("bearing.put_away", pilot.watching, false)
	await click(ROW + "0")
	await click(CENTRE + "Resume")
	check("return.primary", [line.current().id, line.focus], [1, 0])
	check("return.paused", app.panels.Range.rate, 0.0)
	check("return.unmoved", line.current().snapshot() == rocket, true)
	check("return.disk", FileAccess.get_file_as_bytes(SAVE) == stored, true)
	await click("Range/Flights")
	await click("Range/Report/Rehearse")
	await click("Range/Docking/Pairing/Confirm")
	await press(KEY_ESCAPE)
	check("formation.created", line.flights.size(), 4)
	check("formation.release", line.current().events[0].kind, "In formation")
	await click("Nav/Save")
	check("formation.backup", FileAccess.get_file_as_bytes(SAVE + ".bak") == stored, true)
	check("formation.write", Local.read(SAVE) == app.session.snapshot(), true)


func _wheel(direction: MouseButton) -> void:
	for down in [true, false]:
		var button := InputEventMouseButton.new()
		button.button_index = direction
		button.position = app.get_node("Centre/Fleet").get_global_rect().get_center()
		button.pressed = down
		root.push_input(button, true)
		await process_frame


func _recover() -> void:
	if not await _open_save("formation_reload"):
		return
	var recent := FileAccess.get_file_as_bytes(SAVE)
	var first := FileAccess.get_file_as_bytes(SAVE + ".bak")
	check("formation_reload.count", line.flights.size(), 4)
	check("formation_reload.docked", line.control_owner(), "berthing")
	var active: int = line.current().id
	var before: Dictionary = app.session.snapshot().duplicate(true)
	await click("Nav/Centre")
	await process_frame
	var menu = app.panels.Centre
	var list: ScrollContainer = menu.get_node("Fleet")
	check("scroll.rows", menu.get_node("Fleet/Rows").get_child_count(), 5)
	check("scroll.current", list.scroll_vertical > 0, true)
	check("scroll.no_home", menu.get_node("Reading").text.contains("No ground launch"), true)
	check("scroll.park", menu.get_node("Oriel").indicator.visible, false)
	await click(CENTRE + "Bearing")
	check("scroll.focus", line.current().id, active)
	check("scroll.no_site", app.get_node("Range/Oriel").reading.target, {})
	check("scroll.unmoved", app.session.snapshot() == before, true)
	await press(KEY_F1)
	await process_frame
	var bottom := list.scroll_vertical
	await _wheel(MOUSE_BUTTON_WHEEL_UP)
	check("scroll.moves", list.scroll_vertical < bottom, true)
	while list.scroll_vertical > 0:
		var prior := list.scroll_vertical
		await _wheel(MOUSE_BUTTON_WHEEL_UP)
		if prior == list.scroll_vertical:
			break
	check("scroll.first", list.scroll_vertical, 0)
	await click(ROW + "1")
	check("scroll.select", menu.get_node("Chosen").text.contains("Stage 1"), true)
	check("scroll.no_mutation", app.session.snapshot() == before, true)
	# Emulate a delayed activation across a successful restore. The same
	# launch and piece numbers exist in the backup, but have new identities.
	var stale: Dictionary = menu.Roster.seats(line)[1].scope
	if not await _open_save("backup", true):
		return
	check("backup.one", line.flights.size(), 1)
	var earlier: Dictionary = app.session.snapshot().duplicate(true)
	await press(KEY_F1)
	menu.resume_requested.emit(stale, false)
	await process_frame
	check("backup.rejected", app.page, "Centre")
	check("backup.unchanged", app.session.snapshot() == earlier, true)
	check("backup.reset", menu.get_node("Chosen").text.contains("Primary"), true)
	check("backup.two_rows", menu.get_node("Fleet/Rows").get_child_count(), 2)
	await click(ROW + "1")
	await click(CENTRE + "Resume")
	check("backup.now_live", app.page, "Range")
	check("backup.new_seat", [line.current().id, line.focus], [1, 1])
	check("disk.recent", FileAccess.get_file_as_bytes(SAVE) == recent, true)
	check("disk.first", FileAccess.get_file_as_bytes(SAVE + ".bak") == first, true)
