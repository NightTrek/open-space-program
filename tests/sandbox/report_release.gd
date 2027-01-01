extends "res://tests/program.gd"
## Close acts on raw A-down. A repeated down can arrive after focus has
## returned to the deck, before the controller sends its first release.
var deck
var report: Control
var owner := 0
var peer := 1
var calls := []


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("report_release." + id, actual, expected)


func _pad(device: int, button: JoyButton, down: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.device = device
	event.button_index = button
	event.pressed = down
	root.push_input(event, true)


func _tap(device: int, button: JoyButton) -> void:
	_pad(device, button, true)
	_pad(device, button, false)


func _ready_button(button: Button) -> bool:
	return button.has_focus(true) and button.is_visible_in_tree() and not button.disabled


func _open(tag: String) -> void:
	# The deck blocks pointer presses on controls newly exposed this frame.
	await process_frame
	calls.clear()
	await click("Range/Measure")
	_tap(owner, JOY_BUTTON_DPAD_UP)
	await process_frame
	check(tag + ".focus", [report.visible, _ready_button(report.get_node("Close")), calls], [true, true, ["Sensors"]])
	calls.clear()


func _dismiss(tag: String) -> void:
	await _open(tag)
	_pad(owner, JOY_BUTTON_A, true)
	await process_frame
	check(tag + ".return", [report.visible, deck.get_node("Measure").has_focus(), calls],
		[false, true, ["Close"]])
	calls.clear()


func _controls() -> void:
	await _dismiss("peer")
	_tap(peer, JOY_BUTTON_A)
	_pad(owner, JOY_BUTTON_A, false)
	check("peer.reopen", [report.visible, calls], [true, ["Sensors"]])
	await press(KEY_ESCAPE)
	check("keyboard", report.visible, false)
	await _dismiss("disconnect")
	Input.joy_connection_changed.emit(owner, false)
	_tap(owner, JOY_BUTTON_A)
	check("disconnect.reopen", [report.visible, calls], [true, ["Sensors"]])
	await process_frame
	await click("Range/Report/Close")
	check("pointer", report.visible, false)
	calls.clear()


func _mapped() -> void:
	var accept := InputEventJoypadButton.new()
	accept.device = owner
	accept.button_index = JOY_BUTTON_A
	InputMap.action_add_event("ui_accept", accept)
	await _open("mapped")
	_pad(owner, JOY_BUTTON_A, true)
	check("mapped.down", [report.visible, calls], [true, []])
	_pad(owner, JOY_BUTTON_A, false)
	check("mapped.up", [report.visible, calls], [false, ["Close"]])
	InputMap.action_erase_event("ui_accept", accept)
	calls.clear()


func _stage() -> void:
	var before: Dictionary = app.session.snapshot().duplicate(true)
	await _dismiss("stage")
	var stage: Button = deck.get_node("Power/Stage")
	var seen := []
	while root.gui_get_focus_owner() and root.gui_get_focus_owner() not in seen and not stage.has_focus():
		seen.append(root.gui_get_focus_owner())
		await press(KEY_TAB)
	check("stage.ready", [_ready_button(stage), calls], [true, []])
	_pad(owner, JOY_BUTTON_A, true)
	check("stage.repeat", [calls, app.session.snapshot() == before], [[], true])
	_pad(owner, JOY_BUTTON_A, false)
	check("stage.release", [calls, app.session.snapshot() == before], [[], true])
	var frame := Engine.get_process_frames()
	_tap(owner, JOY_BUTTON_A)
	var state: Dictionary = app.session.line.active().state
	check("stage.fresh", [calls, state.stage, state.tick, deck.rate, Engine.get_process_frames() == frame],
		[["stage"], 1, 0, 0.0, true])


func _clock() -> void:
	var before: Dictionary = app.session.snapshot().duplicate(true)
	await _dismiss("clock")
	for button in [JOY_BUTTON_B, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_RIGHT]:
		_tap(owner, button)
		await process_frame
	check("clock.ready", [_ready_button(deck.get_node("Time/Speed1")), calls], [true, []])
	_tap(owner, JOY_BUTTON_A)
	check("clock.repeat", [calls, deck.rate, app.session.snapshot() == before], [[], 0.0, true])
	_tap(owner, JOY_BUTTON_A)
	check("clock.fresh", [calls, deck.rate], [[1.0], 1.0])


func _mount(tag: String) -> void:
	check(tag + ".scene", change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")), OK)
	await scene_changed
	await process_frame
	app = current_scene
	app.slot = "user://report-release-%s-%d-%d" % [tag, OS.get_process_id(), Time.get_ticks_usec()]
	await click("AssemblyFloor/Toolbar/Fly")
	await press(KEY_F3)
	deck = app.panels.Range
	report = deck.get_node("Report")
	calls.clear()
	deck.get_node("Measure").pressed.connect(func(): calls.append("Sensors"))
	report.get_node("Close").pressed.connect(func(): calls.append("Close"))
	deck.get_node("Power").request.connect(func(id, _value): calls.append(id))
	deck.get_node("Time").set_speed.connect(func(rate): calls.append(rate))
	check(tag + ".paused", [app.page, deck.rate, app.session.line.clock_s], ["Range", 0.0, 0.0])


func run() -> void:
	while owner in Input.get_connected_joypads():
		owner += 1
	peer = owner + 1
	while peer in Input.get_connected_joypads():
		peer += 1
	var original := InputMap.action_get_events("ui_accept").duplicate()
	for event in original:
		if event is InputEventJoypadButton and event.button_index == JOY_BUTTON_A:
			InputMap.action_erase_event("ui_accept", event)
	await _mount("pad")
	await _controls()
	await _mapped()
	await _stage()
	await _mount("time")
	await _clock()
	InputMap.action_erase_events("ui_accept")
	for event in original:
		InputMap.action_add_event("ui_accept", event)
	print("DONE ", count)
	quit(1 if failed else 0)
