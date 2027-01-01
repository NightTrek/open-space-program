extends "res://tests/program.gd"
## Previewing a vehicle and rolling it out require separate confirmations.
var chooser
var requests := 0


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("chooser_press." + id, actual, expected)


func _pad(button: JoyButton, down: bool, device := 0) -> void:
	var event := InputEventJoypadButton.new()
	event.device = device
	event.button_index = button
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _open() -> void:
	await press(KEY_F1)
	await click("Centre/Site")
	if not chooser:
		chooser = app.get_node("LaunchChooser")
		chooser.rollout_requested.connect(func(_ticket): requests += 1)
	requests = 0


func _trial(tag: String) -> void:
	await _open()
	var line = app.session.line
	var flights: int = line.flights.size()
	var before: Dictionary = app.session.snapshot().duplicate(true)
	var rollout: Button = chooser.get_node("Rollout")
	if tag == "entry":
		# Cancel returns focus to Launch. Reopen on raw A-down, not on release.
		await press(KEY_ESCAPE)
		check("entry.site", app.get_node("Centre/Site").has_focus(), true)
	var previous = chooser.ticket
	_pad(JOY_BUTTON_A, true)
	await process_frame
	check(tag + ".preview", [chooser.visible, chooser.ticket != previous, chooser.get_node("Design").text,
		chooser.get_node("List/Rows/Bench").has_focus()], [true, true, "Spire", true])
	var selected = chooser.ticket
	_pad(JOY_BUTTON_DPAD_UP, true)
	_pad(JOY_BUTTON_DPAD_UP, false)
	await process_frame
	check(tag + ".move", [rollout.has_focus(), requests, Input.is_joy_button_pressed(0, JOY_BUTTON_A)],
		[true, 0, true])
	var unchanged := func():
		return [app.page, chooser.visible, rollout.has_focus(), chooser.ticket == selected, requests,
			line.flights.size(), app.session.snapshot() == before]
	var paused := ["Centre", true, true, true, 0, flights, true]
	if tag == "other":
		_pad(JOY_BUTTON_A, true, 1)
		_pad(JOY_BUTTON_A, false, 1)
		check(tag + ".independent", [requests, Input.is_joy_button_pressed(0, JOY_BUTTON_A)], [1, true])
		_pad(JOY_BUTTON_A, false)
	else:
		if tag == "disconnect":
			Input.joy_connection_changed.emit(0, false)
			Input.joy_connection_changed.emit(0, true)
		elif tag == "focus":
			root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
		else:
			_pad(JOY_BUTTON_A, true)
			check(tag + ".duplicate", unchanged.call(), paused)
			_pad(JOY_BUTTON_A, false)
			check(tag + ".release", unchanged.call(), paused)
		if chooser.visible:
			_pad(JOY_BUTTON_A, true)
			_pad(JOY_BUTTON_A, false)
	await process_frame
	var craft = line.active()
	check(tag + ".rollout", [requests, app.page, chooser.visible, line.flights.size(),
		[craft.state.name, craft.state.tick, craft.state.stage] if craft else []],
		[1, "Range", false, flights + 1, ["Spire", 0, 0]])


func _key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = down
	root.push_input(event, true)


func _keyboard() -> void:
	await _open()
	for tag in ["enter", "keypad", "space"]:
		var code: Key = {"enter": KEY_ENTER, "keypad": KEY_KP_ENTER, "space": KEY_SPACE}[tag]
		var previous = chooser.ticket
		_key(code, true)
		check(tag + ".preview", chooser.ticket != previous, true)
		await press(KEY_UP)
		_key(code, true)
		_key(code, false)
		check(tag + ".duplicate", [chooser.visible, chooser.get_node("Rollout").has_focus(), requests], [true, true, 0])
		await press(KEY_DOWN)
	_pad(JOY_BUTTON_A, true)
	await press(KEY_F1)
	_pad(JOY_BUTTON_A, false)
	check("cancel", [app.page, chooser.visible, requests], ["Centre", false, 0])
	_pad(JOY_BUTTON_A, true)
	_pad(JOY_BUTTON_A, false)
	check("reopen", [chooser.visible, chooser.get_node("List/Rows/Bench").has_focus(), requests], [true, true, 0])


func run() -> void:
	check("scene", change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")), OK)
	await scene_changed
	await process_frame
	app = current_scene
	app.slot = "user://chooser-press.json"
	var original := InputMap.action_get_events("ui_accept")
	for event in original:
		if event is InputEventJoypadButton and event.button_index == JOY_BUTTON_A:
			InputMap.action_erase_event("ui_accept", event)
	for tag in ["row", "entry", "other", "disconnect", "focus"]:
		await _trial(tag)
	await _keyboard()
	InputMap.action_erase_events("ui_accept")
	for event in original:
		InputMap.action_add_event("ui_accept", event)
	print("DONE ", count)
	quit(1 if failed else 0)
