extends "res://tests/program.gd"
## Keyboard entry is shared with the original Sensors report. Each trial
## starts without keyboard focus, even if the preceding return failed.
const LOADS := "Range/LoadPaths/"
const BINDINGS := {"ui_accept": JOY_BUTTON_A, "ui_cancel": JOY_BUTTON_B}
var deck
var page
var ship
var saved: Dictionary
var requests := []
var returns := 0
var presses := 0


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("load_return." + id, actual, expected)


func _event(key: JoyButton, down: bool) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.button_index = key
	event.pressed = down
	return event


func _send(key: JoyButton, down: bool, device := 0) -> void:
	var event := _event(key, down)
	event.device = device
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _edge(key: JoyButton, down: bool) -> void:
	_send(key, down)
	await process_frame


func _tap(key: JoyButton) -> void:
	await _edge(key, true)
	await _edge(key, false)


func _quiet() -> bool:
	var line = app.session.line
	return app.page == "Range" and line.active() == ship and line.control_owner() == "manual" \
		and line.clock_s == 0.0 and deck.rate == 0.0 and not deck.busy() and requests.is_empty() \
		and ship.state.stage == 0 and ship.state.tick == 0 and ship.state.controls.throttle == 0.0 \
		and app.session.snapshot() == saved


func _focused(button: Button) -> bool:
	return button.has_focus(true) and button.is_visible_in_tree() and not button.disabled


func _record(id: String) -> void:
	requests.append(id)


func _open(tag: String) -> bool:
	returns = 0
	presses = 0
	requests.clear()
	await click("Range/Measure")
	var report = deck.get_node("Report")
	var first := _focused(report.get_node("Loads"))
	await press(KEY_TAB)
	var second := _focused(report.get_node("Propellants"))
	await press(KEY_TAB)
	var ready := _focused(report.get_node("Structure"))
	check(tag + ".route", [first, second, ready], [true, true, true])
	if ready:
		await press(KEY_ENTER)
	var current = deck.pages.current
	var opened: bool = current != null and current.name == "LoadPaths" and current.is_visible_in_tree()
	check(tag + ".entry", [opened, report.visible, root.gui_get_focus_owner() == null, _quiet()],
		[true, false, true, true])
	if not opened:
		if current or report.visible:
			await press(KEY_ESCAPE)
		return false
	if page != current:
		page = current
		page.back.connect(func(): returns += 1)
		page.get_node("Back").pressed.connect(func(): presses += 1)
		for id in ["Full", "Cut", "Stage", "Play", "Advance", "Watch"]:
			page.get_node(id).pressed.connect(_record.bind(id))
	return true


func _finish(tag: String, button := false) -> void:
	check(tag + ".return", [deck.pages.current == null, deck.get_node("Measure").is_visible_in_tree(), returns, presses],
		[true, true, 1, int(button)])
	# Record the failed return before using Escape to isolate the next trial.
	if deck.pages.current:
		await press(KEY_ESCAPE)
	check(tag + ".safe", [deck.pages.current == null, _quiet(), requests], [true, true, []])


func _direction(tag: String, key: JoyButton) -> void:
	if not await _open(tag):
		return
	await _tap(key)
	check(tag + ".focus", [_focused(page.get_node("Back")), returns, presses, _quiet()], [true, 0, 0, true])
	if deck.pages.current:
		await press(KEY_ESCAPE)
	await _finish(tag)


func _return_key(tag: String, key: JoyButton, focused: bool, held := false) -> void:
	if not await _open(tag):
		return
	if held:
		await _edge(key, true)
	if focused:
		await press(KEY_TAB)
		check(tag + ".focus", _focused(page.get_node("Back")), true)
	if held:
		# A was already down when Back took focus. A duplicate down from
		# the same device and its release must not count as a new press.
		var down := Input.is_joy_button_pressed(0, key)
		await _edge(key, true)
		await _edge(key, false)
		check(tag + ".repeat", [down, deck.pages.current == page, returns, presses, _quiet()], [true, true, 0, 0, true])
	if deck.pages.current == page and (not focused or _focused(page.get_node("Back"))):
		if key == JOY_BUTTON_INVALID:
			await press(KEY_ENTER if focused else KEY_ESCAPE)
		else:
			await _tap(key)
	await _finish(tag, focused and key != JOY_BUTTON_B)


func _editor() -> void:
	if not await _open("interval"):
		return
	var field: LineEdit = page.get_node("Interval")
	await type_digits(LOADS + "Interval", "")
	await press(KEY_END)
	await press(KEY_BACKSPACE)
	await type_digits(LOADS + "Interval", "2")
	await _tap(JOY_BUTTON_A)
	check("interval.edit", [field.has_focus(), field.text, returns, _quiet()], [true, "2", 0, true])
	await _tap(JOY_BUTTON_B)
	check("interval.dismiss", [field.has_focus(), field.text, deck.pages.current == page, returns], [false, "2", true, 0])
	if field.has_focus():
		await press(KEY_ESCAPE)
	if deck.pages.current:
		await press(KEY_ESCAPE)
	await _finish("interval")


func _picker() -> void:
	if not await _open("part"):
		return
	var picker: OptionButton = page.get_node("Part")
	var popup := picker.get_popup()
	var initial := picker.selected
	await click(LOADS + "Part")
	await press(KEY_DOWN)
	check("part.open", popup.visible and picker.item_count > 1 and _quiet(), true)
	await _tap(JOY_BUTTON_B)
	check("part.dismiss", [popup.visible, picker.selected, page.model.id, deck.pages.current == page, returns],
		[false, initial, ship.state.parts[0].id, true, 0])
	if popup.visible:
		await press(KEY_ESCAPE)
	if deck.pages.current:
		await press(KEY_ESCAPE)
	await _finish("part")


func _slot_edge(device: int, key: JoyButton, down: bool) -> void:
	var event := _event(key, down)
	event.device = device
	root.push_input(event, true)


func _reuse_slot() -> void:
	if not await _open("reuse"):
		return
	# Simulate notifications on unused IDs only. No hardware is reconfigured.
	var roster := Input.get_connected_joypads()
	var slot := 0
	while slot in roster or slot + 1 in roster:
		slot += 1
	var other := slot + 1
	_slot_edge(slot, JOY_BUTTON_A, true)
	_slot_edge(other, JOY_BUTTON_A, true)
	var field: LineEdit = page.get_node("Interval")
	await type_digits(LOADS + "Interval", "")
	var editing := field.has_focus()
	var draft := field.text
	_slot_edge(slot, JOY_BUTTON_B, true)
	check("reuse.dismiss", [editing, field.has_focus(), returns, _quiet()], [true, false, 0, true])

	# Both buttons on this device lose their releases. The other A is still down.
	Input.joy_connection_changed.emit(slot, false)
	Input.joy_connection_changed.emit(slot, true)
	check("reuse.slot", [Input.get_connected_joypads(), deck.pages.current == page, returns], [roster, true, 0])
	await type_digits(LOADS + "Interval", "")
	editing = field.has_focus()
	_slot_edge(slot, JOY_BUTTON_B, true)
	_slot_edge(slot, JOY_BUTTON_B, false)
	check("reuse.fresh_b", [editing, field.has_focus(), field.text, returns, _quiet()], [true, false, draft, 0, true])
	if field.has_focus():
		await press(KEY_ESCAPE)
	await press(KEY_TAB)
	var back: Button = page.get_node("Back")
	if _focused(back):
		_slot_edge(other, JOY_BUTTON_A, true)
	_slot_edge(other, JOY_BUTTON_A, false)
	check("reuse.other", [_focused(back), returns, presses, _quiet()], [true, 0, 0, true])
	if _focused(back):
		_slot_edge(slot, JOY_BUTTON_A, true)
		_slot_edge(slot, JOY_BUTTON_A, false)
	await _finish("reuse", true)


# Back closes Loads on raw A-down. Keep that press held while moving
# through Pause to 1×. A different device can press 1× independently.
func _back_to_speed(other: bool) -> void:
	var tag := "speed.other" if other else "speed"
	if not await _open(tag):
		return
	await _tap(JOY_BUTTON_DPAD_RIGHT)
	var back: Button = page.get_node("Back")
	check(tag + ".back", [_focused(back), _quiet()], [true, true])
	if _focused(back):
		await _edge(JOY_BUTTON_A, true)
	var held := func(device: int): return Input.is_joy_button_pressed(device, JOY_BUTTON_A)
	check(tag + ".return", [deck.pages.current == null, returns, presses, held.call(0), _quiet()],
		[true, 1, 1, true, true])
	await _speed_after_return(tag, other, 1)


# Mapped A starts a normal button press. Cancelling the page must also
# keep that press away from the flight clock until its own release.
func _interrupt(target: String, escape: bool) -> void:
	var tag := "interrupt." + target.to_lower() + (".escape" if escape else ".b")
	if not await _open(tag):
		return
	var button: Button = page.get_node(target)
	if target == "Back":
		await _tap(JOY_BUTTON_DPAD_RIGHT)
	else:
		await type_digits(LOADS + "Interval", "")
		for down in [true, false]:
			await _key_edge(KEY_TAB, down, true)
	var signals := []
	var on_down := signals.append.bind("down")
	var on_up := signals.append.bind("up")
	button.button_down.connect(on_down)
	button.button_up.connect(on_up)
	if _focused(button):
		await _edge(JOY_BUTTON_A, true)
	check(tag + ".held", [_focused(button), button.is_pressed(), signals, returns, presses, _quiet()],
		[true, true, ["down"], 0, 0, true])
	if escape:
		await press(KEY_ESCAPE)
	else:
		await _tap(JOY_BUTTON_B)
	check(tag + ".cancel", [deck.pages.current == null, button.is_pressed(), signals, returns, presses,
		Input.is_joy_button_pressed(0, JOY_BUTTON_A), _quiet()], [true, false, ["down", "up"], 1, 0, true, true])
	button.button_down.disconnect(on_down)
	button.button_up.disconnect(on_up)
	await _speed_after_return(tag, false, 0)


func _speed_after_return(tag: String, other: bool, back_presses: int) -> void:
	var held := func(device: int): return Input.is_joy_button_pressed(device, JOY_BUTTON_A)
	var speed: Button = deck.get_node("Time/Speed1")
	if not deck.pages.current:
		await _tap(JOY_BUTTON_DPAD_RIGHT)
		await _tap(JOY_BUTTON_DPAD_RIGHT)
	check(tag + ".focus", [_focused(speed), held.call(0), held.call(1), _quiet()], [true, true, false, true])

	# Read each request synchronously. Even a failing repeat must not run
	# the clock for a physics tick or change the next trial's flight.
	var frame := Engine.get_physics_frames()
	var state := func():
		return [requests.duplicate(), deck.rate, held.call(0), held.call(1),
			app.session.line.clock_s, ship.state.tick, ship.state.stage]
	var source := 1 if other else 0
	var expected := ["speed"] if other else []
	var rate := 1.0 if other else 0.0
	if _focused(speed):
		_send(JOY_BUTTON_A, true, source)
	check(tag + ".down", state.call(), [expected, rate, true, other, 0.0, 0, 0])
	_send(JOY_BUTTON_A, false, source)
	check(tag + ".release", state.call(), [expected, rate, other, false, 0.0, 0, 0])

	# A release on device 1 must not rearm device 0. After its own release
	# the same down/up on device 0 must make exactly one speed request.
	var prior := requests.size()
	if _focused(speed):
		_send(JOY_BUTTON_A, true)
	_send(JOY_BUTTON_A, false)
	check(tag + ".tap", [_focused(speed), requests.slice(prior), deck.rate, held.call(0), held.call(1)],
		[true, [] if other else ["speed"], 1.0, false, false])
	deck.pause()
	check(tag + ".safe", [Engine.get_physics_frames() - frame, deck.pages.current == null, returns, presses,
		app.session.line.clock_s, ship.state.tick, ship.state.stage, deck.rate, deck.busy(), app.session.snapshot() == saved],
		[0, true, 1, back_presses, 0.0, 0, 0, 0.0, false, true])


func _assembly() -> void:
	# The assembly viewer shares the drawing but has no flight controller.
	var original: Dictionary = app.session.snapshot().duplicate(true)
	await click("AssemblyFloor/Tools/Analysis")
	await click("Workshop/Overlay/Loads")
	var viewer: Control = app.get_node("Workshop/LoadPaths")
	check("assembly.open", viewer.is_visible_in_tree(), true)
	await _tap(JOY_BUTTON_B)
	check("assembly.isolated", viewer.is_visible_in_tree() and app.session.snapshot() == original, true)
	if viewer.is_visible_in_tree():
		await click("Workshop/LoadPaths/Back")
	check("assembly.back", not viewer.visible and app.get_node("AssemblyFloor/Tools/Analysis").has_focus()
		and app.session.snapshot() == original, true)


func _bindings() -> Dictionary:
	var result := {}
	for action in BINDINGS:
		result[action] = InputMap.action_get_events(action)
	return result


func _launch() -> void:
	await click("AssemblyFloor/Toolbar/Fly")
	await press(KEY_F3)
	deck = app.panels.Range
	ship = app.session.line.active()
	saved = app.session.snapshot().duplicate(true)
	deck.get_node("Power").request.connect(func(id, _v): requests.append(id))
	deck.get_node("Time").request.connect(func(id, _v): requests.append(id))
	deck.get_node("Time").set_speed.connect(func(_v): requests.append("speed"))
	deck.get_node("Time").jump.connect(func(_v): requests.append("jump"))


func _key_edge(key: Key, down: bool, shift := false) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.shift_pressed = shift
	event.pressed = down
	root.push_input(event, true)
	await process_frame


func _held_stage(pad: bool) -> void:
	var tag := "stage_a" if pad else "stage_enter"
	# A failed cancellation can fire a stage. Give each device a fresh flight.
	page = null
	requests.clear()
	check(tag + ".scene", change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")), OK)
	await scene_changed
	await process_frame
	app = current_scene
	await _launch()
	if not await _open(tag):
		return
	var stage: Button = page.get_node("Stage")
	await type_digits(LOADS + "Interval", "")
	var seen := []
	while deck.pages.current == page and not _focused(stage) and root.gui_get_focus_owner() not in seen:
		seen.append(root.gui_get_focus_owner())
		for down in [true, false]:
			await _key_edge(KEY_TAB, down, true)
	check(tag + ".focus", [_focused(stage), _quiet()], [true, true])
	if not _focused(stage):
		return
	var signals := []
	stage.button_down.connect(signals.append.bind("down"))
	stage.button_up.connect(signals.append.bind("up"))
	stage.pressed.connect(signals.append.bind("pressed"))
	var state := func():
		return [stage.is_pressed(), stage.disabled, signals, requests, ship.state.stage, _quiet()]
	if pad:
		await _edge(JOY_BUTTON_A, true)
	else:
		await _key_edge(KEY_ENTER, true)
	check(tag + ".held", [deck.pages.current == page, _focused(stage), returns, presses,
		Input.is_joy_button_pressed(0, JOY_BUTTON_A), state.call()],
		[true, true, 0, 0, pad, [true, false, ["down"], [], 0, true]])
	var cancelled := [false, false, ["down", "up"], [], 0, true]
	await _edge(JOY_BUTTON_B, true)
	check(tag + ".b_down", [Input.is_joy_button_pressed(0, JOY_BUTTON_A), Input.is_joy_button_pressed(0, JOY_BUTTON_B),
		deck.pages.current == null, deck.get_node("Measure").is_visible_in_tree(), returns, presses,
		requests.size(), state.call()], [pad, true, true, true, 1, 0, 0, cancelled])
	await _edge(JOY_BUTTON_B, false)
	check(tag + ".cancel", [deck.pages.current == null, deck.get_node("Measure").is_visible_in_tree(),
		returns, presses, Input.is_joy_button_pressed(0, JOY_BUTTON_A), state.call()],
		[true, true, 1, 0, pad, cancelled])
	# If Back failed, move off Stage before releasing the original input.
	var before_release := returns
	var before_page = deck.pages.current
	if deck.pages.current == page and stage.has_focus():
		await press(KEY_TAB)
	if pad:
		await _edge(JOY_BUTTON_A, false)
	else:
		await _key_edge(KEY_ENTER, false)
	check(tag + ".released", [deck.pages.current == before_page, returns - before_release, presses,
		Input.is_joy_button_pressed(0, JOY_BUTTON_A), Input.is_joy_button_pressed(0, JOY_BUTTON_B), state.call()],
		[true, 0, 0, false, false, cancelled])
	if deck.pages.current:
		await press(KEY_ESCAPE)


func run() -> void:
	check("scene", change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")), OK)
	await scene_changed
	await process_frame
	app = current_scene
	var original := _bindings()
	for action in BINDINGS:
		for event in original[action]:
			if event is InputEventJoypadButton and event.button_index == BINDINGS[action]:
				InputMap.action_erase_event(action, event)
	check("unbound", [_event(JOY_BUTTON_A, true).is_action("ui_accept"), _event(JOY_BUTTON_B, true).is_action("ui_cancel")],
		[false, false])
	await _assembly()
	await _launch()
	check("pad", [ship.state.name, _quiet()], ["Spire", true])
	await _return_key("fresh_b", JOY_BUTTON_B, false)
	await _direction("up", JOY_BUTTON_DPAD_UP)
	await _direction("down", JOY_BUTTON_DPAD_DOWN)
	await _direction("left", JOY_BUTTON_DPAD_LEFT)
	await _direction("right", JOY_BUTTON_DPAD_RIGHT)
	await _return_key("raw_a", JOY_BUTTON_A, true)
	await _return_key("raw_b", JOY_BUTTON_B, true)
	await _return_key("held_a", JOY_BUTTON_A, true, true)
	await _return_key("escape", JOY_BUTTON_INVALID, false)
	await _return_key("enter", JOY_BUTTON_INVALID, true)
	await _editor()
	await _picker()
	await _back_to_speed(false)
	await _back_to_speed(true)
	for action in BINDINGS:
		InputMap.action_add_event(action, _event(BINDINGS[action], false))
	check("mapped", [_event(JOY_BUTTON_A, true).is_action("ui_accept"), _event(JOY_BUTTON_B, true).is_action("ui_cancel")],
		[true, true])
	await _return_key("mapped_a", JOY_BUTTON_A, true)
	await _return_key("mapped_b", JOY_BUTTON_B, true)
	for target in ["Back", "Play"]:
		await _interrupt(target, false)
		await _interrupt(target, true)
	for action in BINDINGS:
		InputMap.action_erase_events(action)
		for event in original[action]:
			InputMap.action_add_event(action, event)
	check("restore", _bindings() == original, true)
	await _reuse_slot()
	var added := {}
	for action in BINDINGS:
		var binding := _event(BINDINGS[action], true)
		if not binding.is_action(action):
			InputMap.action_add_event(action, binding)
			added[action] = binding
	check("stage.mapped", [_event(JOY_BUTTON_A, true).is_action("ui_accept"),
		_event(JOY_BUTTON_B, true).is_action("ui_cancel")], [true, true])
	await _held_stage(false)
	await _held_stage(true)
	for action in added:
		InputMap.action_erase_event(action, added[action])
	check("stage.restore", _bindings() == original, true)
	print("DONE ", count)
	quit(1 if failed else 0)
