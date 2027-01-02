extends "res://tests/sandbox/world_keys.gd"
## A press accepted in Flight centre can outlive the page. Follow real Tab
## stops to a live flight control before delivering another down on that pad.
const STAGE := OUT + "Stage"
const PLAY := TOP + "Play"
const PAUSE := TOP + "Pause"
const PAD := {"body": 0, "kind": "On pad", "time": 0.0}
const FIRE := {"body": 0, "kind": "Stage 0", "time": 0.0}
var slot := 0
var arrivals := []
var visits := []
var calls := []
var commands := []
var ship
var flight


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("centre_release." + id, actual, expected)


func _accept(device: int, down: bool) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.device = device
	event.button_index = JOY_BUTTON_A
	event.pressed = down
	return event


func _observe(event: InputEvent) -> void:
	if event is InputEventJoypadButton and event.button_index == JOY_BUTTON_A:
		arrivals.append([event.device, event.pressed, Input.is_joy_button_pressed(event.device, JOY_BUTTON_A)])


func _send(id: String, device: int, down: bool) -> void:
	arrivals.clear()
	Input.parse_input_event(_accept(device, down))
	Input.flush_buffered_events()
	check(id, arrivals, [[device, down, down]])


func _held() -> Array:
	return [Input.is_joy_button_pressed(slot, JOY_BUTTON_A), Input.is_joy_button_pressed(slot + 1, JOY_BUTTON_A)]


func _safe() -> bool:
	var fleet = app.session.line
	var state: Dictionary = ship.state
	return app.page == "Range" and not deck.pages.current and not deck.get_node("Report").visible \
		and app.get_node("FlightView/Exterior").is_visible_in_tree() and not deck.busy() \
		and fleet.current() == flight and flight.id == 1 and fleet.active() == ship and fleet.flights.size() == 1 and fleet.focus == 0 \
		and fleet.clock_s == 0.0 and state.tick == 0 and state.partial_tick == 0.0 and state.elapsed_s == 0.0 \
		and state.controls.throttle == 0.0 and state.thrust_n == 0.0 and state.flow_kg_s == 0.0 and state.fuel_kg == 25700.0 \
		and not flight.burns.active() and flight.burns.snapshot() == _queue


func _effect() -> Array:
	var motors := []
	for part in ship.state.parts:
		if part.part_id in ["kite", "towline"]:
			motors.append([part.id, part.enabled, part.lit])
	return [deck.rate, ship.state.stage, motors, flight.events.duplicate(true)]


func _expected(lit := false, running := false) -> Array:
	return [1.0 if running else 0.0, int(lit), [[4, true, false], [7, true, lit]], [PAD, FIRE] if lit else [PAD]]


func _open(tag: String, back := false) -> bool:
	# The current Sandbox scene installs the shared pilot input handler.
	await _pad_scene(tag)
	ship = app.session.line.active()
	flight = app.session.line.current()
	_flight = app.session.snapshot().duplicate(true)
	_queue = flight.burns.snapshot().duplicate(true)
	calls.clear()
	commands.clear()
	visits.clear()
	for path in [STAGE, PLAY, PAUSE]:
		app.get_node(path).pressed.connect(calls.append.bind(path))
	for id in ["Power", "Time"]:
		deck.get_node(id).request.connect(func(key, amount): commands.append([key, amount]))
	deck.get_node("Power").guide.connect(func(value): commands.append(["guide", value]))
	deck.get_node("Time").set_speed.connect(func(value): commands.append(["speed", value]))
	deck.get_node("Time").jump.connect(func(value): commands.append(["jump", value]))
	var ready: bool = _safe() and ship.state.name == "Spire" and _effect() == _expected() and _held() == [false, false]
	check(tag + ".pad", ready, true)
	if not ready:
		return false
	await press(KEY_F1)
	var centre = app.panels.Centre
	centre.resume_requested.connect(func(scope, instrument): visits.append([scope.flight_id, scope.piece, instrument]))
	centre.return_requested.connect(visits.append.bind("Back"))
	if back:
		await press(KEY_TAB)
		await press(KEY_TAB)
	var source: Button = centre.get_node("Back" if back else "Resume")
	ready = app.page == "Centre" and _focused(source) and app.session.snapshot() == _flight
	check(tag + ".source", ready, true)
	return ready


func _quiet() -> bool:
	return _safe() and _effect() == _expected() and calls.is_empty() and commands.is_empty() and app.session.snapshot() == _flight


func _pause_now() -> void:
	# Stop even an unexpected 1× before a physics step can intervene.
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		event.position = app.get_node(PAUSE).get_global_rect().get_center()
		event.pressed = down
		root.push_input(event, true)


func _trial(tag: String, path: String, mode: String) -> void:
	var back := mode == "back"
	if not await _open(tag, back):
		return
	_send(tag + ".down", slot, true)
	await process_frame
	await process_frame
	var expected := ["Back"] if back else [[1, 0, false]]
	var returned: bool = visits == expected and _quiet() and _held() == [true, false]
	check(tag + ".return", returned, true)
	var target: Button = app.get_node(path)
	if returned:
		await _reach(target, [])
	var ready: bool = returned and _focused(target) and _quiet() and _held() == [true, false]
	check(tag + ".target", ready, true)
	if not ready:
		_send(tag + ".abort", slot, false)
		return

	var frame := Engine.get_physics_frames()
	var peer := mode == "peer"
	var deliberate := peer or mode == "fresh" or mode == "reuse"
	if mode == "fresh":
		_send(tag + ".up", slot, false)
		check(tag + ".released", _quiet() and _focused(target) and _held() == [false, false], true)
	elif mode == "reuse":
		# Disconnect one of two held pads on unused logical slots. The other
		# must stay blocked even while the reused slot can act immediately.
		_send(tag + ".other", slot + 1, true)
		check(tag + ".both", [calls, _held()], [[PAUSE], [true, true]])
		Input.joy_connection_changed.emit(slot, false)
		Input.joy_connection_changed.emit(slot, true)
		_send(tag + ".duplicate", slot + 1, true)
		check(tag + ".retained", [calls, _held(), _focused(target)], [[PAUSE], [true, true], true])
	var device := slot + 1 if peer else slot
	if _focused(target):
		_send(tag + ".press", device, true)
	var wanted := [PAUSE, PAUSE] if mode == "reuse" else ([path] if deliberate else [])
	var lit := deliberate and path == STAGE
	check(tag + ".activation", [calls, commands], [wanted, [["stage", 0.0]] if lit else []])
	var after: Dictionary = app.session.snapshot().duplicate(true)
	var effect := _effect()
	check(tag + ".effect", [effect, after == _flight, _safe()], [_expected(lit, deliberate and path == PLAY), not lit, true])

	# Measure up against the actual down result, including on the failing build.
	var observed := calls.duplicate()
	var requests := commands.duplicate(true)
	if peer or mode == "reuse":
		_send(tag + ".peer_up", slot + 1, false)
		check(tag + ".held", _held(), [true, false])
	_send(tag + ".release", slot, false)
	check(tag + ".inert", [calls, commands, _effect(), app.session.snapshot() == after, _held()],
		[observed, requests, effect, true, [false, false]])
	if deck.rate != 0.0:
		_pause_now()
		observed.append(PAUSE)
		effect[0] = 0.0
	check(tag + ".paused", [deck.rate, Engine.get_physics_frames() - frame], [0.0, 0])
	await process_frame
	check(tag + ".settled", [calls, commands, visits, _effect(), _safe(), app.session.snapshot() == after],
		[observed, requests, expected, effect, true, true])


func _native(tag: String) -> void:
	if not await _open(tag):
		return
	var confirms := []
	app.get_node("FlightView").pad_confirmed.connect(confirms.append)
	if tag == "mapped":
		_send(tag + ".down", slot, true)
		_send(tag + ".up", slot, false)
	else:
		await press(KEY_ENTER)
	await process_frame
	check(tag + ".once", [visits, confirms, _quiet(), _held()], [[[1, 0, false]], [], true, [false, false]])


func run() -> void:
	var pads := Input.get_connected_joypads()
	while slot in pads or slot + 1 in pads:
		slot += 1
	var original := InputMap.action_get_events("ui_accept").duplicate()
	var binding := _accept(slot, true)
	check("raw", [_held(), binding.is_action("ui_accept"), _accept(slot + 1, true).is_action("ui_accept")],
		[[false, false], false, false])
	if not failed:
		root.window_input.connect(_observe)
		for mode in ["repeat", "fresh", "peer"]:
			await _trial("stage." + mode, STAGE, mode)
			await _trial("play." + mode, PLAY, mode)
		await _trial("back", STAGE, "back")
		await _trial("reuse", PAUSE, "reuse")
		await _native("keyboard")
		InputMap.action_add_event("ui_accept", binding)
		check("mapped.binding", _accept(slot, true).is_action_pressed("ui_accept"), true)
		await _native("mapped")
		InputMap.action_erase_event("ui_accept", binding)
		root.window_input.disconnect(_observe)
	check("cleanup", [InputMap.action_get_events("ui_accept") == original, Input.get_connected_joypads() == pads,
		_held(), Input.is_action_pressed("ui_accept")], [true, true, [false, false], false])
	print("DONE ", count)
	quit(1 if failed else 0)
