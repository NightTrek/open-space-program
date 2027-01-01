extends "res://tests/sandbox/world_keys.gd"
## Schedule can select a saved burn and discard an edit without changing
## the flight. Observe the highlighted row, the editor and the queue.
const DRAFT := [1, "", true, 2.0]
const SAVED := [0, "node-1", false, 1.0]
var planner
var schedule: OptionButton
var menu: PopupMenu
var picks := []
var indices := []
var visits := []
var requests := []


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("schedule_hold." + id, actual, expected)


func _accept(down: bool, device := 0) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.device = device
	event.button_index = JOY_BUTTON_A
	event.pressed = down
	return event


# Use the same window dispatch for the first press and the embedded menu.
func _deliver(event: InputEvent) -> void:
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _editor() -> Array:
	return [schedule.selected, planner.selected_id, planner.dirty, planner.editing.forward_mps]


func _menu_state() -> Array:
	return [menu.visible, menu.get_focused_item(), _editor(), picks.duplicate(), indices.duplicate(), visits.duplicate()]


func _settle() -> void:
	await process_frame
	while deck.pages.current == planner and planner.busy():
		await process_frame
	await physics_frame
	await process_frame


func _set_forward(digit: Key) -> void:
	# Click the populated field, then replace its whole value with Ctrl+A and a digit.
	await type_digits(str(app.get_path_to(planner.ui.fields.Forward)), "")
	for code in [KEY_A, digit]:
		for down in [true, false]:
			var event := InputEventKey.new()
			event.keycode = code
			event.ctrl_pressed = code == KEY_A
			event.unicode = 0 if event.ctrl_pressed else digit
			event.pressed = down
			root.push_input(event, true)


func _save_burn(tag: String, via_map := false) -> void:
	await _pad_scene(tag)
	await press(KEY_Z)
	await press(KEY_ENTER)
	check(tag + ".advance", await _advance(2.0), true)
	if via_map:
		await _point(Vector2(455, 30))
		await press(KEY_M)
	await press(KEY_N)
	planner = deck.pages.current
	check(tag + ".planner", planner != null and planner.name == "Planner", true)
	if not planner:
		return
	await _settle()
	schedule = planner.ui.nodes
	menu = schedule.get_popup()
	await _set_forward(KEY_1)
	await press(KEY_ESCAPE)
	await click(str(app.get_path_to(planner.ui.buttons.Apply)))
	await _settle()
	_queue = app.session.line.burns().snapshot().duplicate(true)
	_flight = app.session.snapshot().duplicate(true)
	check(tag + ".saved", [_editor(), _queue.nodes.size()], [SAVED, 1])
	requests.clear()
	planner.command_requested.connect(func(action, _args): requests.append(action))
	planner.advance.connect(func(_seconds): requests.append("advance"))
	planner.play_requested.connect(func(_enabled): requests.append("play"))
	deck.get_node("Power").request.connect(func(action, _value): requests.append(action))
	deck.get_node("Power").guide.connect(func(_metres): requests.append("guide"))
	deck.get_node("Time").request.connect(func(action, _value): requests.append(action))
	deck.get_node("Time").set_speed.connect(func(_rate): requests.append("speed"))
	deck.get_node("Time").jump.connect(func(_seconds): requests.append("jump"))


func _new_draft(tag: String, keep_focus := false) -> void:
	await click(str(app.get_path_to(planner.ui.buttons.NewBurn)))
	await _set_forward(KEY_2)
	if not keep_focus:
		await press(KEY_ESCAPE)
	await _settle()
	check(tag + ".draft", [_editor(), planner.ui.number("Forward"), schedule.item_count], [DRAFT, 2.0, 2])
	picks.clear()
	indices.clear()
	visits.clear()
	schedule.item_selected.connect(picks.append)
	menu.index_pressed.connect(indices.append)
	menu.about_to_popup.connect(visits.append.bind("open"))
	menu.popup_hide.connect(visits.append.bind("hide"))


func _prepare(tag: String, row: int, paired := false) -> void:
	await _save_burn(tag, true)
	if not planner:
		return
	var fit: Button = view.get_node("Fit")
	await press(KEY_N)
	await _reach(fit, [])
	var calls := []
	fit.pressed.connect(func(): calls.append("Fit"))
	if _focused(fit):
		_deliver(_accept(true))
	check(tag + ".fit", [calls, Input.is_joy_button_pressed(0, JOY_BUTTON_A)], [["Fit"], true])
	if paired:
		if _focused(fit):
			_deliver(_accept(true, 1))
		check(tag + ".pair", [calls, _held_devices()], [["Fit", "Fit"], [true, true]])
	await press(KEY_N)
	await _settle()
	await _new_draft(tag)
	await click(str(app.get_path_to(schedule)))
	for i in schedule.item_count + 1:
		var current := menu.get_focused_item()
		if not menu.visible or current == row:
			break
		await press(KEY_UP if current > row else KEY_DOWN)
	check(tag + ".focus", menu.is_embedded() and menu.has_focus() and menu.item_count == 2 and not menu.is_item_disabled(row)
		and menu.get_item_text(0).begins_with("Burn 01") and Input.is_joy_button_pressed(0, JOY_BUTTON_A)
		and _menu_state() == [true, row, DRAFT, [], [], ["open"]], true)


func _exercise(tag: String, key: Key, row := 0) -> void:
	await _prepare(tag, row)
	if not planner:
		return
	var edges := []
	var observe := func(event):
		if event is InputEventJoypadButton and event.button_index == JOY_BUTTON_A:
			edges.append(event.pressed)
	root.window_input.connect(observe)
	var frame := Engine.get_process_frames()
	var draws := Engine.get_frames_drawn()
	if menu.visible and menu.has_focus():
		_deliver(_accept(true))
	var repeated := _menu_state()
	# A second input can arrive before deferred work. Never send Enter to
	# an underlying flight control if the duplicate closed Schedule.
	var ready := menu.visible and menu.has_focus()
	if key != KEY_NONE and ready:
		for down in [true, false]:
			var event := InputEventKey.new()
			event.keycode = key
			event.pressed = down
			_deliver(event)
	check(tag + ".duplicate", repeated, [true, row, DRAFT, [], [], ["open"]])
	check(tag + ".batch", [edges, Engine.get_process_frames() - frame, Engine.get_frames_drawn() - draws,
		key == KEY_NONE or ready, key != KEY_DOWN or menu.get_focused_item() == 1], [[true], 0, 0, true, true])
	await _settle()
	var selected := [false, -1, SAVED, [0], [0], ["open", "hide"]]
	var expected := [true, 1 if key == KEY_DOWN else row, DRAFT, [], [], ["open"]]
	if key == KEY_ENTER:
		expected = selected
	elif key == KEY_ESCAPE:
		expected = [false, -1, DRAFT, [], [], ["open", "hide"]]
	var held := _menu_state()
	check(tag + ".held", held, expected)
	_deliver(_accept(false))
	check(tag + ".release", [_menu_state(), edges, Input.is_joy_button_pressed(0, JOY_BUTTON_A)],
		[held, [true, false], false])
	await _settle()
	check(tag + ".settled", _menu_state(), held)
	if key == KEY_NONE:
		if menu.visible and menu.has_focus():
			_deliver(_accept(true))
			_deliver(_accept(false))
		await _settle()
		check(tag + ".fresh", [_menu_state(), edges], [selected, [true, false, true, false]])
	root.window_input.disconnect(observe)
	if menu.visible:
		await press(KEY_ESCAPE)
		await _settle()
	_quiet(tag)


func _quiet(tag: String) -> void:
	var fleet = app.session.line
	check(tag + ".quiet", requests.is_empty() and deck.pages.current == planner and not menu.visible
		and fleet.clock_s == 2.0 and fleet.active().state.tick == 240 and fleet.active().state.stage == 1
		and deck.rate == 0.0 and not deck.busy() and not fleet.burns().active()
		and fleet.burns().snapshot() == _queue and app.session.snapshot() == _flight, true)


func _held_devices() -> Array:
	return [Input.is_joy_button_pressed(0, JOY_BUTTON_A), Input.is_joy_button_pressed(1, JOY_BUTTON_A)]


func _device_handoff() -> void:
	await _prepare("devices", 0, true)
	if not planner:
		return
	var fit: Button = view.get_node("Fit")
	var calls := []
	fit.pressed.connect(func(): calls.append("Fit"))
	var edges := []
	var observe := func(event):
		if event is InputEventJoypadButton and event.button_index == JOY_BUTTON_A:
			edges.append([event.device, event.pressed])
	root.window_input.connect(observe)
	# Both devices repeat. Only the second releases inside the popup.
	var batch := [[0, true], [1, true], [1, false], [0, true]]
	var steps := []
	var frame := Engine.get_process_frames()
	var draws := Engine.get_frames_drawn()
	for edge in batch:
		if not edge[1] or (menu.visible and menu.has_focus()):
			_deliver(_accept(edge[1], edge[0]))
		steps.append([_menu_state(), _held_devices()])
	var draft := [true, 0, DRAFT, [], [], ["open"]]
	var both := [draft, [true, true]]
	var first := [draft, [true, false]]
	check("devices.batch", [edges, Engine.get_process_frames() - frame, Engine.get_frames_drawn() - draws], [batch, 0, 0])
	check("devices.holds", steps, [both, both, first, first])
	edges.clear()
	if menu.visible and menu.has_focus():
		_deliver(_accept(true, 1))
		_deliver(_accept(false, 1))
	await _settle()
	check("devices.select", [edges, _menu_state(), _held_devices()],
		[[[1, true], [1, false]], [false, -1, SAVED, [0], [0], ["open", "hide"]], [true, false]])
	if menu.visible:
		await press(KEY_ESCAPE)
	await press(KEY_N)
	await _reach(fit, [])
	check("devices.return", [deck.pages.current == null, _focused(fit), _held_devices(), calls],
		[true, true, [true, false], []])
	edges.clear()
	if _focused(fit):
		_deliver(_accept(true))
	check("devices.blocked", [edges, calls], [[[0, true]], []])
	_deliver(_accept(false))
	check("devices.release", [edges, calls, _held_devices()], [[[0, true], [0, false]], [], [false, false]])
	if _focused(fit):
		_deliver(_accept(true))
		_deliver(_accept(false))
	root.window_input.disconnect(observe)
	await process_frame
	check("devices.fresh", [edges, calls], [[[0, true], [0, false], [0, true], [0, false]], ["Fit"]])
	var fleet = app.session.line
	check("devices.quiet", requests.is_empty() and deck.pages.current == null and view.is_visible_in_tree()
		and fleet.clock_s == 2.0 and fleet.active().state.tick == 240 and fleet.active().state.stage == 1
		and deck.rate == 0.0 and not deck.busy() and not fleet.burns().active()
		and fleet.burns().snapshot() == _queue and app.session.snapshot() == _flight, true)


func _schedule_key(code: Key, down: bool, echo := false) -> InputEventKey:
	var event := InputEventKey.new()
	event.window_id = root.get_window_id()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	event.echo = echo
	return event


# Back-tab from Tangential. Hold the Enter that opens Schedule while
# moving to Burn 01. Only a new press may replace the unsaved draft.
func _keyboard_schedule(mode: String) -> void:
	var tag := "keyboard." + mode
	await _save_burn(tag)
	if not planner:
		return
	await _new_draft(tag, true)
	var seen := []
	while not _focused(schedule) and root.gui_get_focus_owner() not in seen:
		seen.append(root.gui_get_focus_owner())
		for down in [true, false]:
			var tab := _schedule_key(KEY_TAB, down)
			tab.shift_pressed = true
			_deliver(tab)
		await process_frame
	check(tag + ".focus", not seen.is_empty() and seen.front() == planner.ui.fields.Forward and _focused(schedule)
		and not menu.visible and not Input.is_key_pressed(KEY_ENTER) and not Input.is_action_pressed("ui_accept"), true)

	var draft: Dictionary = planner.editing
	var saved := draft.duplicate(true)
	var edges := []
	var observe := func(event):
		if event is InputEventKey and event.keycode == KEY_ENTER:
			edges.append([event.pressed, event.echo])
	root.window_input.connect(observe)
	if _focused(schedule):
		_deliver(_schedule_key(KEY_ENTER, true))
	await _settle()
	var open := func(): return menu.visible and menu.is_embedded() and menu.has_focus()
	check(tag + ".open", open.call() and edges == [[true, false]] and Input.is_key_pressed(KEY_ENTER)
		and Input.is_action_pressed("ui_accept") and menu.item_count == 2 and menu.get_item_text(0).begins_with("Burn 01"), true)
	for i in schedule.item_count:
		if not open.call() or (i > 0 and menu.get_focused_item() == 0):
			break
		for down in [true, false]:
			_deliver(_schedule_key(KEY_UP, down))
		await process_frame
	var armed := [true, 0, DRAFT, [], [], ["open"]]
	var ready := func(): return open.call() and _menu_state() == armed and not menu.is_item_disabled(0) \
		and is_same(planner.editing, draft) and planner.editing == saved and planner.ui.number("Forward") == 2.0
	check(tag + ".up", ready.call() and Input.is_key_pressed(KEY_ENTER), true)
	var frame := Engine.get_process_frames()
	var draws := Engine.get_frames_drawn()
	var expected := [[true, false]]
	if mode != "retap":
		var echo := mode == "echo"
		if ready.call():
			_deliver(_schedule_key(KEY_ENTER, true, echo))
		expected.append([true, echo])
		check(tag + ".repeat", [_menu_state(), ready.call(), Input.is_key_pressed(KEY_ENTER)], [armed, true, true])
	# Release even if a broken repeat closed the popup. Never send the next
	# press to the underlying planner. No frame separates release and retap.
	_deliver(_schedule_key(KEY_ENTER, false))
	expected.append([false, false])
	check(tag + ".batch", [edges, Engine.get_process_frames() - frame, Engine.get_frames_drawn() - draws], [expected, 0, 0])
	check(tag + ".release", [_menu_state(), ready.call(), Input.is_key_pressed(KEY_ENTER), Input.is_action_pressed("ui_accept")],
		[armed, true, false, false])
	if ready.call():
		for down in [true, false]:
			_deliver(_schedule_key(KEY_ENTER, down))
	root.window_input.disconnect(observe)
	await _settle()
	check(tag + ".fresh", [_menu_state(), edges, Input.is_key_pressed(KEY_ENTER), Input.is_action_pressed("ui_accept")],
		[[false, -1, SAVED, [0], [0], ["open", "hide"]], expected + [[true, false], [false, false]], false, false])
	_quiet(tag)


# Hold the mapped A that opens Schedule itself. Escape can dismiss that
# visit while the same button is still down when the mouse opens it again.
func _mapped_opener(reopen: bool) -> void:
	var tag := "direct.reopen" if reopen else "direct.hold"
	await _save_burn(tag)
	if not planner:
		return
	await _new_draft(tag, true)
	var seen := []
	while not _focused(schedule) and root.gui_get_focus_owner() not in seen:
		seen.append(root.gui_get_focus_owner())
		await _next(true)
	check(tag + ".focus", [_focused(schedule), menu.visible, _held_devices(), _accept(true).is_action_pressed("ui_accept")],
		[true, false, [false, false], true])

	var draft: Dictionary = planner.editing
	var saved := draft.duplicate(true)
	var intact := func(): return is_same(planner.editing, draft) and planner.editing == saved \
		and _editor() == DRAFT and planner.ui.number("Forward") == 2.0
	var open := func(): return menu.visible and menu.is_embedded() and menu.has_focus()
	var edges := []
	var observe := func(event):
		if event is InputEventJoypadButton and event.button_index == JOY_BUTTON_A and event.device == 0:
			edges.append(event.pressed)
	root.window_input.connect(observe)
	if _focused(schedule):
		_deliver(_accept(true))
	await _settle()
	check(tag + ".open", [open.call(), intact.call(), visits, edges, _held_devices()],
		[true, true, ["open"], [true], [true, false]])
	if reopen:
		if open.call():
			for down in [true, false]:
				_deliver(_schedule_key(KEY_ESCAPE, down))
			await _settle()
		check(tag + ".dismiss", [_menu_state(), intact.call(), _held_devices()],
			[[false, -1, DRAFT, [], [], ["open", "hide"]], true, [true, false]])
		if not menu.visible and deck.pages.current == planner:
			await click(str(app.get_path_to(schedule)))
	for i in schedule.item_count + 1:
		var row := menu.get_focused_item()
		if not open.call() or row == 0:
			break
		await press(KEY_UP if row > 0 else KEY_DOWN)
	var opened := ["open", "hide", "open"] if reopen else ["open"]
	var armed := [true, 0, DRAFT, [], [], opened]
	var ready := func(): return open.call() and intact.call() and _menu_state() == armed and menu.item_count == 2 \
		and not menu.is_item_disabled(0) and menu.get_item_text(0).begins_with("Burn 01")
	check(tag + ".highlight", [_menu_state(), ready.call(), _held_devices()], [armed, true, [true, false]])
	var frame := Engine.get_process_frames()
	if ready.call():
		_deliver(_accept(true))
	check(tag + ".repeat", [_menu_state(), ready.call(), edges, _held_devices()], [armed, true, [true, true], [true, false]])
	_deliver(_accept(false))
	check(tag + ".release", [ready.call(), edges, _held_devices(), Engine.get_process_frames() - frame],
		[true, [true, true, false], [false, false], 0])
	if ready.call():
		_deliver(_accept(true))
		_deliver(_accept(false))
	root.window_input.disconnect(observe)
	await _settle()
	check(tag + ".fresh", [_menu_state(), edges, _held_devices(), planner.ui.number("Forward")],
		[[false, -1, SAVED, [0], [0], opened + ["hide"]], [true, true, false, true, false], [false, false], 1.0])
	_quiet(tag)


func run() -> void:
	var original := InputMap.action_get_events("ui_accept").duplicate()
	var binding := _accept(true)
	var added := not InputMap.action_has_event("ui_accept", binding)
	if added:
		InputMap.action_add_event("ui_accept", binding)
	check("mapped", _accept(true).is_action_pressed("ui_accept"), true)
	await _exercise("retap", KEY_NONE)
	await _exercise("move", KEY_DOWN)
	await _exercise("enter", KEY_ENTER)
	await _exercise("cancel", KEY_ESCAPE, 1)
	if added:
		InputMap.action_erase_event("ui_accept", binding)
	check("restored", InputMap.action_get_events("ui_accept") == original
		and not Input.is_joy_button_pressed(0, JOY_BUTTON_A) and not Input.is_action_pressed("ui_accept"), true)
	var shared := _accept(false, -1)
	var installed := not InputMap.action_has_event("ui_accept", shared)
	if installed:
		InputMap.action_add_event("ui_accept", shared)
	check("devices.mapped", [_accept(true).is_action_pressed("ui_accept"), _accept(true, 1).is_action_pressed("ui_accept"),
		_held_devices()], [true, true, [false, false]])
	await _device_handoff()
	if installed:
		InputMap.action_erase_event("ui_accept", shared)
	check("devices.restored", [InputMap.action_get_events("ui_accept") == original,
		_held_devices(), Input.is_action_pressed("ui_accept")], [true, [false, false], false])
	for mode in ["retap", "echo", "duplicate"]:
		await _keyboard_schedule(mode)
	if added:
		InputMap.action_add_event("ui_accept", binding)
	await _mapped_opener(false)
	await _mapped_opener(true)
	if added:
		InputMap.action_erase_event("ui_accept", binding)
	check("direct.restored", [InputMap.action_get_events("ui_accept") == original, _held_devices(),
		Input.is_action_pressed("ui_accept")], [true, [false, false], false])
	print("DONE ", count)
	quit(1 if failed else 0)
