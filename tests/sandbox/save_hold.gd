extends "res://tests/program.gd"
## One header confirmation per controller hold. A second Save all can
## replace the last distinct backup without changing the primary file.
const Record = preload("res://client/storage/local_record.gd")
var folder := ""
var mapped := false
var actions := []
var edges := []


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("save_hold." + id, actual, expected)


func _scene(tag: String) -> void:
	check(tag + ".start", change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")), OK)
	await scene_changed
	app = current_scene
	app.slot = folder + "/" + tag
	actions.clear()
	app.nav.action.connect(actions.append)
	await process_frame


func _key(code: Key, reverse := false) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.shift_pressed = reverse
		event.ctrl_pressed = code == KEY_N and not OS.has_feature("macos")
		event.meta_pressed = code == KEY_N and OS.has_feature("macos")
		event.pressed = down
		root.push_input(event, true)
	await process_frame


func _reach(tag: String, button: Button, reverse := true) -> bool:
	var seen := []
	while not button.has_focus(true):
		await _key(KEY_TAB, reverse)
		var owner := root.gui_get_focus_owner()
		if not owner or owner in seen:
			break
		seen.append(owner)
	var ready := button.has_focus(true) and button.is_visible_in_tree() and not button.disabled
	check(tag, ready, true)
	return ready


func _a(device: int, down: bool) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.button_index = JOY_BUTTON_A
	event.device = device
	event.pressed = down
	return event


func _observe(event: InputEvent) -> void:
	if event is InputEventJoypadButton:
		edges.append([event.device, event.button_index, event.pressed, event.is_action("ui_accept")])


# Require the duplicate to reach the window even when it has no effect.
func _send(tag: String, down: bool, saves := 0, device := 0) -> void:
	var before := actions.count("Save")
	edges.clear()
	Input.parse_input_event(_a(device, down))
	Input.flush_buffered_events()
	check(tag, [edges, Input.is_joy_button_pressed(device, JOY_BUTTON_A), actions.count("Save") - before],
		[[[device, JOY_BUTTON_A, down, mapped]], down, saves])


func _workshop(tag: String) -> void:
	await _scene(tag)
	var file: String = app.slot + ".workshop"
	var backup := file + ".bak"
	var save: Button = app.get_node("Nav/Save")
	await _key(KEY_F2)
	if not await _reach(tag + ".focus", save):
		return
	var prior: Dictionary = app.session.snapshot().duplicate(true)
	var empty := not FileAccess.file_exists(file) and not FileAccess.file_exists(backup)
	check(tag + ".empty", empty, true)
	if not empty:
		return
	_send(tag + ".seed", true, 1)
	_send(tag + ".seed_up", false)
	check(tag + ".spire", [app.session.library.bench.title, Record.read(file) == prior, FileAccess.file_exists(backup)],
		["Spire", true, false])
	await _key(KEY_N)
	var current: Dictionary = app.session.snapshot().duplicate(true)
	var ready := current != prior and save.has_focus(true) and actions == ["Save", "New"]
	check(tag + ".edit", ready, true)
	if not ready:
		check(tag + ".cleanup", DirAccess.remove_absolute(ProjectSettings.globalize_path(file)), OK)
		return
	var frame := Engine.get_physics_frames()
	_send(tag + ".changed", true, 1)
	check(tag + ".distinct", [Record.read(file) == current, Record.read(backup) == prior], [true, true])
	_send(tag + ".repeat", true)
	check(tag + ".retained", [Record.read(file) == current, Record.read(backup) == prior], [true, true])
	_send(tag + ".release", false)
	_send(tag + ".fresh", true, 1)
	check(tag + ".rotated", Record.read(backup) == current, true)
	_send(tag + ".peer", true, 1, 1)
	_send(tag + ".peer_up", false, 0, 1)
	check(tag + ".still_held", Input.is_joy_button_pressed(0, JOY_BUTTON_A), true)
	_send(tag + ".after_peer", true)
	_send(tag + ".last_up", false)
	check(tag + ".batch", Engine.get_physics_frames() - frame, 0)
	await process_frame
	check(tag + ".settled", save.has_focus(true) and app.session.snapshot() == current
		and Record.read(file) == current and Record.read(backup) == current, true)
	check(tag + ".cleanup", [DirAccess.remove_absolute(ProjectSettings.globalize_path(file)),
		DirAccess.remove_absolute(ProjectSettings.globalize_path(backup))], [OK, OK])


func _flight() -> void:
	# Flight is a header button that hides itself and bypasses nav.action.
	await _scene("flight")
	await click("AssemblyFloor/Toolbar/Fly")
	await _key(KEY_F3)
	var flight: Button = app.get_node("Nav/Flight")
	if not await _reach("flight.header", flight):
		return
	var pad: Dictionary = app.session.snapshot().duplicate(true)
	var stage: Button = app.get_node("FlightView/Exterior/Stage")
	var requests := []
	app.panels.Range.get_node("Power").request.connect(func(id, _value): requests.append(id))
	_send("flight.down", true)
	await process_frame
	check("flight.compact", not flight.is_visible_in_tree() and stage.is_visible_in_tree(), true)
	if await _reach("flight.stage", stage, false):
		check("flight.held", Input.is_joy_button_pressed(0, JOY_BUTTON_A) and app.session.snapshot() == pad, true)
		_send("flight.repeat", true)
	_send("flight.up", false)
	var line = app.session.line
	check("flight.protected", [requests, line.active().state.stage, line.clock_s, app.panels.Range.rate,
		app.session.snapshot() == pad], [[], 0, 0.0, 0.0, true])


func run() -> void:
	folder = "user://save-hold-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	check("private", DirAccess.make_dir_absolute(ProjectSettings.globalize_path(folder)), OK)
	if failed:
		quit(1)
		return
	var original := InputMap.action_get_events("ui_accept").duplicate()
	for event in original:
		if event is InputEventJoypadButton and event.button_index == JOY_BUTTON_A:
			InputMap.action_erase_event("ui_accept", event)
	root.window_input.connect(_observe)
	await _workshop("raw")
	await _flight()
	mapped = true
	var binding := _a(-1, false)
	InputMap.action_add_event("ui_accept", binding)
	await _workshop("mapped")
	root.window_input.disconnect(_observe)
	InputMap.action_erase_event("ui_accept", binding)
	if InputMap.action_get_events("ui_accept") != original:
		InputMap.action_erase_events("ui_accept")
		for event in original:
			InputMap.action_add_event("ui_accept", event)
	check("restored", [InputMap.action_get_events("ui_accept") == original, Input.is_action_pressed("ui_accept"),
		Input.is_joy_button_pressed(0, JOY_BUTTON_A), Input.is_joy_button_pressed(1, JOY_BUTTON_A)], [true, false, false, false])
	check("empty", DirAccess.remove_absolute(ProjectSettings.globalize_path(folder)), OK)
	print("DONE ", count)
	quit(1 if failed else 0)
