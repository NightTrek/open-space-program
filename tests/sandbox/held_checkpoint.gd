extends "res://tests/sandbox_day.gd"
## Each case boots a fresh sandbox and uses its own disposable save slot.
## Only viewport input can steer, trim, save, restore or change vehicles.
const Record = preload("res://client/storage/local_record.gd")
const CENTRED := [0.0, 0.0, 0.0]
const NOSE_UP := [1.0, 0.0, 0.0]
var _case := ""


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("held_checkpoint." + _case + "." + id, actual, expected)


func _steer(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = down
	root.push_input(event, true)
	await process_frame


func _trim(axis: String, positive: bool, prefix := "") -> void:
	var slider: HSlider = app.get_node("Range/Time/" + axis)
	var box := slider.get_global_rect()
	var point := box.get_center()
	point.x = box.end.x - 1.0 if positive else box.position.x + 1.0
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		event.position = point
		event.pressed = down
		root.push_input(event, true)
		await process_frame
	check(prefix + "trim." + axis, [slider.is_visible_in_tree(), slider.value], [true, 1.0 if positive else -1.0])


func _axes(controls: Dictionary) -> Array:
	return [controls.pitch, controls.roll, controls.yaw]


func _sticks(id: String, expected: Array) -> void:
	var strip: Control = app.get_node("Range/Time")
	var shown := [strip.get_node("Pitch").value, strip.get_node("Roll").value, strip.get_node("Yaw").value]
	check(id, [_axes(app.session.line.active().state.controls), shown], [expected, expected])


func _station(id: String, flight := 1, vehicle := "Spire") -> void:
	var range_line = app.session.line
	var state: Dictionary = range_line.active().state
	check(id, [app.page, range_line.current().id, range_line.focus, state.name, range_line.control_owner(),
		state.tick, range_line.clock_s, app.panels.Range.rate, app.panels.Range.busy()],
		["Range", flight, 0, vehicle, "manual", 0, 0.0, 0.0, false])


func _save() -> Dictionary:
	var before: Dictionary = app.session.snapshot()
	await _shortcut(KEY_S)
	check("save.live", app.session.snapshot() == before, true)
	# Decode the file before the game restores it. Record the actual command
	# independently of the key release and the unchanged slider controls.
	var saved = Record.read(app.slot + ".workshop")
	check("save.readable", saved is Dictionary, true)
	if not saved is Dictionary:
		return {}
	var selected: int = before.line.selected
	var flight: Dictionary = saved.line.flights[selected]
	var body: Dictionary = flight.bodies[before.line.focus]
	check("save.design", saved.library == before.library and
		flight.blueprint == before.line.flights[selected].blueprint, true)
	check("save.flight", [saved.line.selected, saved.line.focus, flight.id, body.tick, saved.line.clock_s],
		[selected, before.line.focus, before.line.flights[selected].id, 0, 0.0])
	print("CHECKPOINT ", _case, " ", JSON.stringify({"live": _axes(app.session.line.active().state.controls),
		"disk": _axes(body.controls)}))
	return saved


func _restore(saved: Dictionary) -> void:
	var previous = app.session
	await _shortcut(KEY_O)
	check("restore.session", app.session != previous, true)
	check("restore.exact", app.session.snapshot() == saved, true)


func _held() -> void:
	await _steer(KEY_W, true)
	_sticks("down", NOSE_UP)
	var saved := await _save()
	await _restore(saved)
	_station("restored")
	await _steer(KEY_W, false)
	_sticks("released", CENTRED)
	_station("after_release")


func _slider() -> void:
	await _trim("Pitch", true)
	_sticks("full", NOSE_UP)
	var trimmed: Dictionary = app.session.snapshot()
	var saved := await _save()
	check("exact", saved == trimmed, true)
	await click("Range/Time/Reset")
	_sticks("reset", CENTRED)
	await _restore(saved)
	_sticks("persistent", NOSE_UP)
	_station("restored")


func _early() -> void:
	await _steer(KEY_W, true)
	_sticks("down", NOSE_UP)
	var saved := await _save()
	await _steer(KEY_W, false)
	_sticks("before_restore", CENTRED)
	await _restore(saved)
	_sticks("after_restore", CENTRED)
	_station("restored")


func _opposed() -> void:
	# Use roll so the save shortcut cannot be a release of either key.
	await _steer(KEY_A, true)
	_sticks("left", [0.0, -1.0, 0.0])
	await _steer(KEY_D, true)
	_sticks("both", CENTRED)
	var saved := await _save()
	await _restore(saved)
	await _steer(KEY_A, false)
	_sticks("first_up", CENTRED)
	await _steer(KEY_D, false)
	_sticks("both_up", CENTRED)
	_station("restored")


func _mixed() -> void:
	await _trim("Roll", false)
	await _steer(KEY_W, true)
	await _steer(KEY_E, true)
	_sticks("down", [1.0, -1.0, 1.0])
	var saved := await _save()
	await _restore(saved)
	await _steer(KEY_E, false)
	await _steer(KEY_W, false)
	_sticks("released", [0.0, -1.0, 0.0])
	_station("restored")


func _missing() -> void:
	var previous = app.session
	await _steer(KEY_W, true)
	_sticks("down", NOSE_UP)
	var before: Dictionary = app.session.snapshot()
	await _shortcut(KEY_O)
	check("rejected", app.session == previous and app.session.snapshot() == before, true)
	check("warning", app.nav._message.text, "No valid save. Try Load backup.")
	await _steer(KEY_W, false)
	_sticks("released", CENTRED)
	_station("unchanged")


func _different() -> void:
	await click("Nav/Workshop")
	await click("Workshop/Horizontal")
	await click("Workshop/Fly")
	_station("swift", 2, "Swift")
	await _trim("Pitch", false)
	_sticks("trimmed", [-1.0, 0.0, 0.0])
	var fleet: Dictionary = app.session.snapshot()
	var saved := await _save()
	check("exact", saved == fleet, true)
	await click("Range/Flights")
	await click("Range/Report/Focus0")
	_station("spire")
	await _steer(KEY_W, true)
	_sticks("down", NOSE_UP)
	await _restore(saved)
	_station("restored", 2, "Swift")
	await _steer(KEY_W, false)
	_sticks("released", [-1.0, 0.0, 0.0])
	check("both_flights", app.session.snapshot() == fleet, true)


# While W and Q steer, move Pitch away from W and deliberately back to
# the identical +1. Only the unrelated Yaw key still owns its axis.
func _replace() -> void:
	await _steer(KEY_W, true)
	await _steer(KEY_Q, true)
	await _trim("Pitch", false)
	_sticks("negative", [-1.0, 0.0, -1.0])
	await _trim("Pitch", true, "back.")
	_sticks("positive", [1.0, 0.0, -1.0])
	var saved := await _save()
	_sticks("still_steering", [1.0, 0.0, -1.0])
	await _steer(KEY_W, false)
	_sticks("old_up", [1.0, 0.0, -1.0])
	await _steer(KEY_Q, false)
	_sticks("both_up", NOSE_UP)
	check("file_matches_release", saved == app.session.snapshot(), true)
	await _restore(saved)
	_sticks("persistent", NOSE_UP)


func _centre() -> void:
	await _steer(KEY_A, true)
	await _steer(KEY_D, true)
	_sticks("opposed", CENTRED)
	await _trim("Roll", true)
	await _steer(KEY_D, false)
	_sticks("first_up", [0.0, 1.0, 0.0])
	await _steer(KEY_W, true)
	await _trim("Pitch", false)
	await _steer(KEY_E, true)
	_sticks("before", [-1.0, 1.0, 1.0])
	await press(KEY_F1)
	check("visit", [app.page, _axes(app.session.line.active().state.controls)], ["Centre", [-1.0, 1.0, 0.0]])
	await press(KEY_F1)
	_station("returned")
	await _steer(KEY_A, false)
	await _steer(KEY_W, false)
	await _steer(KEY_E, false)
	_sticks("late_up", [-1.0, 1.0, 0.0])


func _archive() -> void:
	var path: String = app.slot + ".workshop"
	var clean: Dictionary = app.session.snapshot()
	await _steer(KEY_W, true)
	var saved := await _save()
	_sticks("first_live", NOSE_UP)
	check("first_neutral", saved == clean, true)
	await _steer(KEY_W, false)
	await _trim("Yaw", true)
	var trimmed: Dictionary = app.session.snapshot()
	# Use the pointer for Save all while the S key itself is occupied.
	await _steer(KEY_S, true)
	await click("Nav/Save")
	_sticks("second_live", [-1.0, 0.0, 1.0])
	check("current", Record.read(path) == trimmed, true)
	check("backup", Record.read(path + ".bak") == clean, true)
	# Block only this fresh slot's temporary file. A failed save must
	# preserve both records and the original key through release.
	var primary := FileAccess.get_file_as_bytes(path)
	var backup := FileAccess.get_file_as_bytes(path + ".bak")
	var live: Dictionary = app.session.snapshot()
	var temp := ProjectSettings.globalize_path(path + ".tmp")
	var blocked := DirAccess.make_dir_absolute(temp)
	check("block", blocked, OK)
	if blocked != OK:
		return
	await click("Nav/Save")
	check("warning", app.nav._message.text, "Save failed. Previous file kept.")
	check("retained", app.session.snapshot() == live and not primary.is_empty() and not backup.is_empty()
		and FileAccess.get_file_as_bytes(path) == primary and FileAccess.get_file_as_bytes(path + ".bak") == backup, true)
	check("cleanup", DirAccess.remove_absolute(temp), OK)
	await _steer(KEY_S, false)
	check("released", app.session.snapshot() == trimmed, true)
	await _shortcut(KEY_O, true)
	check("previous", app.session.snapshot() == clean, true)
	await _shortcut(KEY_O)
	check("latest", app.session.snapshot() == trimmed, true)


func _guidance() -> void:
	await text_in("Range/Power/Target", "0")
	await press(KEY_ESCAPE)
	await _steer(KEY_W, true)
	await click("Range/Power/Guide")
	_station("rejected")
	_sticks("rejected_hold", NOSE_UP)
	await _steer(KEY_W, false)
	_sticks("rejected_up", CENTRED)
	await text_in("Range/Power/Target", "150")
	await press(KEY_ESCAPE)
	await _steer(KEY_W, true)
	await click("Range/Power/Guide")
	await click("Range/Time/Speed0")
	# Inspect the pilot in a turn, with a real nonzero steering command.
	await _jump("36.123")
	var guided: Dictionary = app.session.snapshot()
	var path: String = app.slot + ".workshop"
	check("turn", app.session.line.control_owner() == "ascent"
		and _axes(app.session.line.active().state.controls) != CENTRED, true)
	await _shortcut(KEY_S)
	check("saved", app.session.snapshot() == guided and Record.read(path) == guided, true)
	await _steer(KEY_W, false)
	check("old_up", app.session.snapshot() == guided, true)
	await _steer(KEY_W, true)
	await _trim("Roll", false)
	await _steer(KEY_Q, true)
	check("takeover", app.session.line.control_owner(), "manual")
	var manual: Dictionary = app.session.snapshot()
	await _shortcut(KEY_S)
	_sticks("live", [1.0, -1.0, -1.0])
	check("unchanged", app.session.snapshot() == manual, true)
	await _steer(KEY_Q, false)
	await _steer(KEY_W, false)
	_sticks("released", [0.0, -1.0, 0.0])
	check("exact", Record.read(path) == app.session.snapshot(), true)
	await _steer(KEY_A, true)
	await _shortcut(KEY_O, true)
	await _steer(KEY_A, false)
	check("backup", app.session.snapshot() == guided and app.session.line.control_owner() == "ascent"
		and app.panels.Range.rate == 0.0, true)


# Departure and Descent each handle their own keys. Let the actual
# release settle the command and compare it with the file saved mid-hold.
func _instrument(key: Key, page: String) -> void:
	await _trim("Roll", true)
	var trimmed: Dictionary = app.session.snapshot()
	await press(key)
	check("open", app.get_node("Range/" + page).is_visible_in_tree(), true)
	await _steer(KEY_W, true)
	check("held", _axes(app.session.line.active().state.controls), [1.0, 1.0, 0.0])
	var saved := await _save()
	await _steer(KEY_W, false)
	check("released", app.session.snapshot() == trimmed, true)
	check("neutral", saved == trimmed, true)
	await _restore(saved)
	_sticks("restored", [0.0, 1.0, 0.0])


func _fragment() -> void:
	var fleet = app.session.line
	await _trim("Roll", true)
	await _steer(KEY_W, true)
	await click("Range/Power/Stage")
	await click("Range/Power/Stage")
	check("separated", [fleet.pieces().size(), fleet.active().state.stage, fleet.clock_s], [2, -1, 0.0])
	var held: Dictionary = app.session.snapshot()
	await _shortcut(KEY_S)
	check("stage_live", app.session.snapshot() == held, true)
	await _steer(KEY_W, false)
	_sticks("primary", [0.0, 1.0, 0.0])
	check("primary_file", Record.read(app.slot + ".workshop") == app.session.snapshot(), true)
	# The separated stage inherited the physical controls at the cut.
	# W-up belongs only to the primary, even at the same tick.
	var primary: Dictionary = fleet.active().snapshot()
	await click("Range/Flights")
	await click("Range/Report/Focus1")
	check("piece", [fleet.focus, fleet.control_owner(), fleet.clock_s], [1, "detached", 0.0])
	_sticks("inherited", [1.0, 1.0, 0.0])
	await click("Range/Time/Reset")
	await _trim("Yaw", false)
	var trimmed: Dictionary = app.session.snapshot()
	await _steer(KEY_A, true)
	_sticks("held", [0.0, -1.0, -1.0])
	var saved := await _save()
	check("stage_only", saved == trimmed, true)
	await click("Range/Flights")
	await click("Range/Report/Focus0")
	await _steer(KEY_A, false)
	check("switch", fleet.focus == 0 and fleet.active().snapshot() == primary, true)
	await _steer(KEY_E, true)
	await _restore(saved)
	await _steer(KEY_E, false)
	check("restored", app.session.snapshot() == trimmed and app.session.line.control_owner() == "detached", true)


func _handoff() -> void:
	await press(KEY_H)
	await _steer(KEY_W, true)
	await click("Range/Departure/Guide")
	var fleet = app.session.line
	# Arming on Departure keeps the original stick value at the paused
	# epoch. The physical key no longer owns it, even before the first tick.
	check("accepted", [fleet.control_owner(), fleet.clock_s, fleet.active().state.controls.pitch], ["ascent", 0.0, 1.0])
	var armed: Dictionary = app.session.snapshot()
	var saved := await _save()
	await _steer(KEY_W, false)
	check("ascent", saved == armed and app.session.snapshot() == armed, true)
	await press(KEY_H)
	await _steer(KEY_D, true)
	check("manual", [fleet.control_owner(), fleet.active().state.controls.roll], ["manual", 1.0])
	await press(KEY_T)
	check("retired", app.get_node("Range/Pointing").is_visible_in_tree() and fleet.active().state.controls.roll == 0.0, true)
	await click("Range/Pointing/Engage")
	check("pointing", fleet.control_owner(), "attitude")
	await press(KEY_T)
	var tracking: Dictionary = app.session.snapshot()
	await _shortcut(KEY_S)
	check("saved", Record.read(app.slot + ".workshop") == tracking and app.session.snapshot() == tracking, true)
	await _steer(KEY_D, false)
	check("old_up", app.session.snapshot() == tracking, true)
	await _restore(tracking)
	check("owner", app.session.line.control_owner(), "attitude")


# The standalone layouts open over the same detailed controls. If a layer
# is installed, require it to mount before using its advertised shortcut.
func _details(layer: String, key: Key, path: String) -> bool:
	var overlay := app.get_node_or_null(layer) as Control
	var installed: bool = app.has_node(layer)
	var shown := overlay != null and overlay.is_visible_in_tree()
	check(layer + ".start", shown, installed)
	if installed and not shown:
		return false
	if installed:
		await press(key)
	var desk := app.get_node_or_null(path) as Control
	var ready := desk != null and desk.is_visible_in_tree() and (not overlay or not overlay.visible)
	check(layer + ".desk", ready, true)
	return ready


func _unused(slot: String) -> bool:
	for suffix in ["", ".tmp", ".bak", ".bak.tmp"]:
		if FileAccess.file_exists(slot + ".workshop" + suffix):
			return false
	return true


func run() -> void:
	var scene: String = ProjectSettings.get_setting("application/run/main_scene")
	var prefix := "user://held-checkpoint-%d-%d-" % [OS.get_process_id(), Time.get_ticks_usec()]
	for tag in ["held", "slider", "early", "opposed", "mixed", "missing", "different",
			"replace", "centre", "archive", "guidance", "departure", "descent", "fragment", "handoff"]:
		_case = tag
		var opened := change_scene_to_file(scene)
		check("boot", opened, OK)
		if opened != OK:
			break
		await scene_changed
		app = current_scene
		app.slot = prefix + tag + ".json"
		var fresh := _unused(app.slot)
		check("fresh", fresh, true)
		if not fresh:
			break
		await process_frame
		if not await _details("AssemblyFloor", KEY_F2, "Workshop/Fly"):
			continue
		await click("Workshop/Fly")
		check("rollout", app.page, "Range")
		if app.page != "Range":
			continue
		if not await _details("FlightView", KEY_F3, "Range/Time/Pitch"):
			continue
		_station("pad")
		match tag:
			"held": await _held()
			"slider": await _slider()
			"early": await _early()
			"opposed": await _opposed()
			"mixed": await _mixed()
			"missing": await _missing()
			"different": await _different()
			"replace": await _replace()
			"centre": await _centre()
			"archive": await _archive()
			"guidance": await _guidance()
			"departure": await _instrument(KEY_H, "Departure")
			"descent": await _instrument(KEY_L, "Descent")
			"fragment": await _fragment()
			"handoff": await _handoff()
	await process_frame
	print("DONE ", count)
	quit(1 if failed else 0)
