extends "res://tests/program.gd"
## A release over the persistent flight header can arrive while Load paths
## still owns the press. Check both sides of the return to Sensors.
const PAD_SLOTS = preload("res://client/flightline/loads.gd").JOYPAD_SLOTS
const HEADER := "Nav/Range"
const SENSORS := "Range/Measure"
const HEAT := "Range/Report/Loads"
const STRUCTURE := "Range/Report/Structure"
const BACK := "Range/LoadPaths/Back"
const FRONT := "Range/LoadPaths/Front"
var deck
var ship
var page
var report: Control
var saved: Dictionary
var schedule: Dictionary
var pads := []
var mapped := false
var edges := []
var native := []
var calls := []
var nav := []
var returns := 0
var handed := []
var confirms := []
var commands := []


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("load_tap." + id, actual, expected)


func _owner() -> String:
	var focus := root.gui_get_focus_owner()
	return str(app.get_path_to(focus)) if focus and app.is_ancestor_of(focus) else "-"


func _ready_at(path: String) -> bool:
	var button := app.get_node_or_null(path) as Button
	return button and button.has_focus(true) and button.is_visible_in_tree() and not button.disabled


func _safe() -> bool:
	var line = app.session.line
	return current_scene == app and app.page == "Range" and line.active() == ship and line.flights.size() == 1 \
		and line.clock_s == 0.0 and line.control_owner() == "manual" and deck.rate == 0.0 and not deck.busy() \
		and ship.state.tick == 0 and ship.state.stage == 0 and ship.state.controls.throttle == 0.0 and commands.is_empty() \
		and not line.burns().active() and line.burns().snapshot() == schedule and app.session.snapshot() == saved


func _observe(event: InputEvent) -> void:
	if event is InputEventJoypadButton:
		edges.append([event.device, event.button_index, event.pressed, event.is_action("ui_accept"), _owner()])
	elif event is InputEventKey:
		edges.append([event.keycode, event.pressed, event.echo])
	elif event is InputEventMouseButton:
		edges.append([event.button_index, event.pressed, event.canceled, event.position])


func _send(event: InputEvent) -> void:
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _key(code: Key) -> bool:
	edges.clear()
	for down in [true, false]:
		var key := InputEventKey.new()
		key.window_id = root.get_window_id()
		key.keycode = code
		key.physical_keycode = code
		key.pressed = down
		_send(key)
		await process_frame
	return edges == [[code, true, false], [code, false, false]] and not Input.is_key_pressed(code)


func _click(path: String) -> bool:
	var button := app.get_node_or_null(path) as Button
	if not button or not button.is_visible_in_tree() or button.disabled:
		return false
	var inside := []
	var record := func(e: InputEvent):
		if e is InputEventMouseButton and Rect2(Vector2.ZERO, button.size).has_point(e.position):
			inside.append([e.button_index, e.pressed, e.canceled])
	button.gui_input.connect(record)
	edges.clear()
	var at := root.get_final_transform() * button.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.window_id = root.get_window_id()
	motion.position = at
	motion.global_position = at
	motion.relative = at - root.get_final_transform() * root.get_mouse_position()
	_send(motion)
	await process_frame
	var held := []
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.window_id = root.get_window_id()
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		event.position = at
		event.global_position = at
		event.pressed = down
		_send(event)
		held.append(Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT))
		await process_frame
	button.gui_input.disconnect(record)
	var pair := [[MOUSE_BUTTON_LEFT, true, false], [MOUSE_BUTTON_LEFT, false, false]]
	return held == [true, false] and edges == [pair[0] + [at], pair[1] + [at]] and (path != HEADER or inside == pair)


func _a(device: int, down: bool) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.device = device
	event.button_index = JOY_BUTTON_A
	event.pressed = down
	return event


func _buttons() -> Array:
	return pads.map(func(device): return Input.is_joy_button_pressed(device, JOY_BUTTON_A))


func _edge(slot: int, down: bool, owner: String) -> bool:
	edges.clear()
	_send(_a(pads[slot], down))
	return edges == [[pads[slot], JOY_BUTTON_A, down, mapped, owner]] and _buttons()[slot] == down


func _launch() -> bool:
	var scene := change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	check("scene", scene, OK)
	if scene != OK:
		return false
	await scene_changed
	app = current_scene
	await process_frame
	var launched := await _click("AssemblyFloor/Toolbar/Fly")
	var detailed := await _key(KEY_F3)
	if app.page != "Range" or not app.session.line.active():
		check("launch", [app.page, app.session.line.active() != null], ["Range", true])
		return false
	deck = app.panels.Range
	ship = app.session.line.active()
	report = deck.get_node("Report")
	saved = app.session.snapshot().duplicate(true)
	schedule = app.session.line.burns().snapshot().duplicate(true)
	for id in ["Time", "Power"]:
		deck.get_node(id).request.connect(func(key, value): commands.append([key, value]))
	deck.get_node("Power/Stage").pressed.connect(commands.append.bind("Stage"))
	deck.get_node("Power").guide.connect(func(_value): commands.append("guide"))
	deck.get_node("Time").jump.connect(commands.append)
	deck.get_node("Time").set_speed.connect(commands.append)
	app.get_node("FlightView").pad_confirmed.connect(confirms.append)
	app.nav.action.connect(nav.append)
	app.get_node(HEADER).pressed.connect(calls.append.bind("Range"))
	app.get_node(SENSORS).pressed.connect(calls.append.bind("Sensors"))
	check("launch", [launched, detailed, ship.state.name, _buttons(), _safe()], [true, true, "Spire", [false, false], true])
	return not failed


# The deck reuses this page between visits. Connect each observer once.
func _watch(current: Control) -> void:
	page = current
	page.confirm_held.connect(handed.append)
	page.back.connect(func(): returns += 1)
	page.get_node("Stage").pressed.connect(commands.append.bind("Load paths Stage"))
	page.advance.connect(func(_value): commands.append("advance"))
	page.play_requested.connect(func(_value): commands.append("play"))
	page.get_node("Part").get_popup().about_to_popup.connect(commands.append.bind("popup"))
	for id in ["Back", "Front"]:
		var button: Button = page.get_node(id)
		button.button_down.connect(native.append.bind([id, "down"]))
		button.button_up.connect(native.append.bind([id, "up"]))
	for id in ["Back", "Front", "Watch", "Full", "Cut", "Stage", "Play", "Advance"]:
		page.get_node(id).pressed.connect(calls.append.bind(id))


func _tap(tag: String, slot: int) -> void:
	if not _ready_at(SENSORS):
		check(tag + ".target_lost", _owner(), SENSORS)
		return
	var first := calls.size()
	var prior := confirms.size()
	var state := func(): return [calls.slice(first), confirms.slice(prior), report.is_visible_in_tree(), _owner()]
	var frame := Engine.get_physics_frames()
	var down := _edge(slot, true, SENSORS)
	check(tag + ".input", [down, _buttons(), _safe()], [true, [true, slot == 1], true])
	var opened: Array = state.call()
	check(tag + ".open", opened, [["Sensors"], [pads[slot]], true, HEAT])
	# Even after a missed tap, check its release and try the next tap independently.
	var up := _edge(slot, false, _owner())
	var held := [slot == 1, false]
	check(tag + ".up", [up, state.call(), _buttons(), Engine.get_physics_frames() - frame, _safe()],
		[true, opened, held, 0, true])
	await process_frame
	var settled: bool = state.call() == opened
	var closed := true
	if report.visible:
		closed = await _key(KEY_ESCAPE)
	check(tag + ".back", [settled, closed, report.visible, _owner(), _buttons(), _safe()],
		[true, true, false, SENSORS, held, true])


func _repeat(tag: String) -> void:
	if not _ready_at(SENSORS):
		check(tag + ".target_lost", _owner(), SENSORS)
		return
	var first := calls.size()
	var prior := confirms.size()
	for down in [true, false]:
		var delivered := _edge(0, down, SENSORS if down else _owner())
		if not down:
			await process_frame
		check(tag + (".repeat" if down else ".release"),
			[delivered, _buttons(), calls.slice(first), confirms.slice(prior), report.visible, _owner(), _safe()],
			[true, [down, false], [], [], false, SENSORS, true])
	if report.visible:
		await _key(KEY_ESCAPE)


func _visit(tag: String, hold: bool) -> void:
	for trace in [native, calls, nav, handed, confirms]:
		trace.clear()
	returns = 0
	var shown := await _click(SENSORS)
	var steps := [_owner()]
	for i in 2:
		var delivered := await _key(KEY_TAB)
		steps.append(_owner() if delivered else "missing")
	check(tag + ".route", [shown, steps, calls, _buttons(), _safe()],
		[true, [HEAT, "Range/Report/Propellants", STRUCTURE], ["Sensors"], [false, false], true])
	if not _ready_at(STRUCTURE):
		return
	var entered := await _key(KEY_ENTER)
	var current = deck.pages.current
	var opened: bool = current != null and current.name == "LoadPaths" and current.is_visible_in_tree()
	check(tag + ".entry", [entered, opened, report.visible, _owner(), _safe()], [true, true, false, "-", true])
	if not opened:
		return
	if current != page:
		_watch(current)

	# Raw A on Back would leave immediately. Front keeps the raw hold on the page.
	var source := BACK if mapped else FRONT
	var tab := await _key(KEY_TAB)
	var back := _ready_at(BACK)
	if not mapped:
		tab = (await _key(KEY_TAB)) and tab
	check(tag + ".source", [tab, back, _owner(), _ready_at(source), _buttons(), _safe()],
		[true, true, source, true, [false, false], true])
	if not _ready_at(source):
		return
	var down := _edge(0, true, source)
	await process_frame
	check(tag + ".down", [down, native, app.get_node(source).is_pressed(), _buttons(), _owner(), calls, _safe()],
		[true, [["Back", "down"]] if mapped else [], mapped, [true, false], source, ["Sensors"], true])
	var moved := await _click(HEADER)
	var expected := ["Sensors", "Range"]
	check(tag + ".header", [moved, _owner(), calls, nav, _buttons(), deck.pages.current == page,
		app.get_node(HEADER).has_focus(), returns, handed, confirms, _safe()],
		[true, HEADER, expected, ["Range"], [true, false], true, true, 0, [], [], true])
	var edge := true
	if not hold:
		edge = _edge(0, false, HEADER)
	await process_frame
	check(tag + ".before_exit", [edge, _buttons(), _owner(), calls, deck.pages.current == page, returns, handed, confirms, _safe()],
		[true, [hold, false], HEADER, expected, true, 0, [], [], true])
	var escaped := await _key(KEY_ESCAPE)
	await process_frame
	check(tag + ".returned", [escaped, deck.pages.current == null, returns, native, calls, nav, report.visible,
		app.get_node(SENSORS).is_visible_in_tree(), _buttons(), _safe()],
		[true, true, 1, [["Back", "down"], ["Back", "up"]] if mapped else [], expected,
		["Range"], false, true, [hold, false], true])
	var signals := [pads[0]] if hold else []
	check(tag + ".handoff", [handed, confirms], [signals, signals])

	var visited := []
	while not _ready_at(SENSORS):
		var valid := await _key(KEY_TAB)
		var owner := _owner()
		if not valid or owner == "-" or owner in visited:
			break
		visited.append(owner)
	check(tag + ".target", [_owner(), _ready_at(SENSORS), _buttons(), _safe()], [SENSORS, true, [hold, false], true])
	if hold:
		# A different pad can open Sensors. Its release must not free the held pad.
		await _tap(tag + ".peer", 1)
		await _repeat(tag)
		await _tap(tag + ".first", 0)
	else:
		await _tap(tag + ".first", 0)
		await _tap(tag + ".retry", 0)
	check(tag + ".safe", [_safe(), commands, _buttons(), returns, nav, report.visible,
		page.get_node("Part").get_popup().visible, Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)],
		[true, [], [false, false], 1, ["Range"], false, false, false])


func run() -> void:
	# Use two unoccupied controller slots and restore the exact original bindings.
	var connected := Input.get_connected_joypads()
	for device in PAD_SLOTS:
		if device not in connected:
			pads.append(device)
		if pads.size() == 2:
			break
	check("pads", [pads.size(), _buttons(), Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)], [2, [false, false], false])
	if failed:
		print("DONE ", count)
		quit(1)
		return
	var original := InputMap.action_get_events("ui_accept").duplicate()
	for event in original:
		if event is InputEventJoypadButton and event.button_index == JOY_BUTTON_A:
			InputMap.action_erase_event("ui_accept", event)
	root.window_input.connect(_observe)
	check("raw", pads.map(func(device): return _a(device, true).is_action("ui_accept")), [false, false])
	var launched := await _launch()
	if launched:
		await _visit("raw", false)
		await _visit("raw_hold", true)
	InputMap.action_add_event("ui_accept", _a(-1, false))
	mapped = true
	check("mapped", pads.map(func(device): return _a(device, true).is_action("ui_accept")), [true, true])
	if launched:
		await _visit("mapped", false)
		await _visit("mapped_hold", true)
	for slot in pads.size():
		if _buttons()[slot]:
			_edge(slot, false, _owner())
	root.window_input.disconnect(_observe)
	InputMap.action_erase_events("ui_accept")
	for event in original:
		InputMap.action_add_event("ui_accept", event)
	check("restore", [InputMap.action_get_events("ui_accept") == original, _buttons(), Input.is_action_pressed("ui_accept")],
		[true, [false, false], false])
	check("total", count + 1, 83)
	print("DONE ", count)
	quit(1 if failed else 0)
