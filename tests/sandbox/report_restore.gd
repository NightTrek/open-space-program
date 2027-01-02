extends "res://tests/program.gd"
## Restoring a save replaces the flight, not the controller holding A on Sensors.
var device := 0
var requests := []


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("report_restore." + id, actual, expected)


func _shortcut(code: Key, shift := false) -> void:
	for down in [true, false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.pressed = down
		key.ctrl_pressed = not OS.has_feature("macos")
		key.meta_pressed = OS.has_feature("macos")
		key.shift_pressed = shift
		root.push_input(key, true)
	await process_frame


func _a(pad: int, down: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.device = pad
	event.button_index = JOY_BUTTON_A
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _reach(button: Button) -> bool:
	var seen := []
	while not button.has_focus(true):
		await press(KEY_TAB)
		var owner := root.gui_get_focus_owner()
		if not owner or owner in seen:
			return false
		seen.append(owner)
	return button.is_visible_in_tree() and not button.disabled


func _trial(tag: String) -> void:
	# Start each case from the same saved Spire even if a prior press fired Stage.
	await _shortcut(KEY_O)
	await process_frame
	requests.clear()
	var previous = app.session
	var report: Control = app.get_node("Range/Report")
	var source: Button = report.get_node("Loads" if tag == "primary" else "Focus1")
	var selected := []
	var observe := func(): selected.append(true)
	await click("Range/Measure")
	var ready := await _reach(source)
	check(tag + ".source", ready and previous.line.active().state.stage == 0, true)
	if not ready:
		return
	source.pressed.connect(observe)
	_a(device, true)
	source.pressed.disconnect(observe)
	check(tag + ".selected", [selected, report.visible, Input.is_joy_button_pressed(device, JOY_BUTTON_A)],
		[[true], true, true])

	if tag == "escape":
		await press(KEY_ESCAPE)
	else:
		await _shortcut(KEY_O, tag == "backup")
	var stage: Button = app.get_node("Range/Power/Stage")
	ready = await _reach(stage)
	check(tag + ".target", [app.session != previous, ready, report.visible, requests, Input.is_joy_button_pressed(device, JOY_BUTTON_A)],
		[tag != "escape", true, false, [], true])
	if not ready:
		_a(device, false)
		return

	var before: Dictionary = app.session.snapshot().duplicate(true)
	if tag == "fresh":
		_a(device, false)
	elif tag == "disconnect":
		Input.joy_connection_changed.emit(device, false)
		Input.joy_connection_changed.emit(device, true)
	var pad := device + 1 if tag == "peer" else device
	var fire := tag in ["fresh", "peer", "disconnect"]
	_a(pad, true)
	var state: Dictionary = app.session.line.active().state
	check(tag + ".press", [requests, state.stage, state.tick, app.session.snapshot() == before],
		[[["stage", 0.0]] if fire else [], int(fire), 0, not fire])
	var after: Dictionary = app.session.snapshot().duplicate(true)
	var observed := requests.duplicate(true)
	_a(pad, false)
	if pad != device:
		_a(device, false)
	await process_frame
	check(tag + ".release", [requests, app.session.snapshot() == after, Input.is_joy_button_pressed(device, JOY_BUTTON_A)],
		[observed, true, false])


func run() -> void:
	var folder := "user://report-restore-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	check("private", DirAccess.make_dir_absolute(ProjectSettings.globalize_path(folder)), OK)
	if failed:
		quit(1)
		return
	var original := InputMap.action_get_events("ui_accept").duplicate()
	for event in original:
		if event is InputEventJoypadButton and event.button_index == JOY_BUTTON_A:
			InputMap.action_erase_event("ui_accept", event)
	var pads := Input.get_connected_joypads()
	while device in pads or device + 1 in pads:
		device += 1
	check("start", change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")), OK)
	await scene_changed
	app = current_scene
	app.slot = folder + "/flight"
	await process_frame
	await click("AssemblyFloor/Toolbar/Fly")
	await press(KEY_F3)
	app.get_node("Range/Power").request.connect(func(key, value): requests.append([key, value]))
	await _shortcut(KEY_S)
	await _shortcut(KEY_S)
	var file: String = app.slot + ".workshop"
	var saved := [FileAccess.get_sha256(file), FileAccess.get_sha256(file + ".bak")]
	check("seed", [app.session.line.active().state.name, saved[0].length(), saved[1].length()], ["Spire", 64, 64])
	for tag in ["primary", "backup", "escape", "fresh", "peer", "disconnect"]:
		await _trial(tag)
	check("files", [FileAccess.get_sha256(file), FileAccess.get_sha256(file + ".bak")], saved)
	check("cleanup", [DirAccess.remove_absolute(ProjectSettings.globalize_path(file)),
		DirAccess.remove_absolute(ProjectSettings.globalize_path(file + ".bak"))], [OK, OK])
	check("empty", DirAccess.remove_absolute(ProjectSettings.globalize_path(folder)), OK)
	if InputMap.action_get_events("ui_accept") != original:
		InputMap.action_erase_events("ui_accept")
		for event in original:
			InputMap.action_add_event("ui_accept", event)
	check("bindings", InputMap.action_get_events("ui_accept") == original, true)
	print("DONE ", count)
	quit(1 if failed else 0)
