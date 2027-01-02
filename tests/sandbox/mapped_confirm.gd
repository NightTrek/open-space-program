extends "res://tests/sandbox/world_keys.gd"
## Native buttons wait for mapped A-up. Dismissing the page can cancel
## the button without ending that device's hold over the flight controls.
const SOURCES := {
	"resume": "Centre/Resume",
	"row": "Centre/Fleet/Rows/Piece0",
	"close": "Range/Report/Close",
	"veil": "Range/Report/Focus1",
	"oriel": "Range/Oriel/Back",
}
var pad_id := 0
var arrivals := []
var calls := []
var requests := []


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("mapped_confirm." + id, actual, expected)


func _accept(device: int, down: bool) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.device = device
	event.button_index = JOY_BUTTON_A
	event.pressed = down
	return event


func _observe(event: InputEvent) -> void:
	if event is InputEventJoypadButton and event.button_index == JOY_BUTTON_A:
		arrivals.append([event.device, event.pressed, event.is_action("ui_accept")])


func _send(id: String, device: int, down: bool) -> void:
	arrivals.clear()
	Input.parse_input_event(_accept(device, down))
	Input.flush_buffered_events()
	check(id, [arrivals, Input.is_joy_button_pressed(device, JOY_BUTTON_A)], [[[device, down, true]], down])


func _held() -> Array:
	return [Input.is_joy_button_pressed(pad_id, JOY_BUTTON_A), Input.is_joy_button_pressed(pad_id + 1, JOY_BUTTON_A)]


func _safe() -> bool:
	var fleet = app.session.line
	var state: Dictionary = fleet.active().state
	var file: String = app.slot + ".workshop"
	return current_scene == app and fleet.current().id == 1 and fleet.focus == 0 and state.name == "Spire" \
		and fleet.clock_s == 0.0 and state.tick == 0 and state.controls.throttle == 0.0 and deck.rate == 0.0 \
		and fleet.burns().snapshot() == _queue and not FileAccess.file_exists(file) and not FileAccess.file_exists(file + ".bak")


func _quiet() -> bool:
	return _safe() and app.session.line.active().state.stage == 0 and calls.is_empty() and requests.is_empty() \
		and app.session.snapshot() == _flight


func _handoff(tag: String, mode: String, stage: Button) -> void:
	await _reach(stage, [])
	var ready := _focused(stage) and _quiet() and _held() == [true, false]
	check(tag + ".target", ready, true)
	if not ready:
		_send(tag + ".abort", pad_id, false)
		return

	# Keep the intentional taps on separate Spires so a premature Stage
	# cannot turn the next positive control into a separation.
	var frame := Engine.get_physics_frames()
	if mode == "fresh":
		_send(tag + ".first_up", pad_id, false)
		check(tag + ".released", [_quiet(), _focused(stage), _held()], [true, true, [false, false]])
		if not _focused(stage):
			return
	var peer := mode == "peer"
	var fire := mode != "repeat"
	_send(tag + ".press", pad_id + 1 if peer else pad_id, true)
	check(tag + ".activation", [calls, requests, app.session.line.active().state.stage, app.session.snapshot() == _flight],
		[["stage"] if fire else [], [["stage", 0.0]] if fire else [], int(fire), not fire])

	# Compare up with the observed down to isolate any additional action.
	var after: Dictionary = app.session.snapshot().duplicate(true)
	var observed := [calls.duplicate(), requests.duplicate(true)]
	if peer:
		_send(tag + ".peer_up", pad_id + 1, false)
		check(tag + ".held", _held(), [true, false])
	_send(tag + ".release", pad_id, false)
	check(tag + ".inert", [[calls, requests], app.session.snapshot() == after, _held(), Engine.get_physics_frames() - frame],
		[observed, true, [false, false], 0])
	await process_frame
	check(tag + ".settled", [[calls, requests], app.session.snapshot() == after, app.page, _safe()],
		[observed, true, "Range", true])


func _trial(origin: String, mode: String) -> void:
	var tag := origin + "." + mode
	await _pad_scene(tag)
	_flight = app.session.snapshot().duplicate(true)
	_queue = app.session.line.burns().snapshot().duplicate(true)
	calls.clear()
	requests.clear()
	deck.get_node("Power").request.connect(func(key, value): requests.append([key, value]))
	var veil := origin == "veil"
	var detailed := origin in ["close", "veil", "oriel"]
	if detailed:
		await press(KEY_F3)
		await process_frame
		if origin == "oriel":
			await press(KEY_I) # Oriel opens with Back to flight focused.
		else:
			await click("Range/Measure")
	else:
		await press(KEY_F1)
	var source := app.get_node_or_null(SOURCES[origin]) as Button
	if not source:
		check(tag + ".source", false, true)
		return
	if veil:
		await _reach(source, [])
	elif origin in ["row", "close"]:
		await _next(true) # Shift+Tab from Resume or Heat and loads.
	var stage: Button = app.get_node("Range/Power/Stage" if detailed else OUT + "Stage")
	var downs := []
	source.button_down.connect(downs.append.bind(true))
	source.pressed.connect(calls.append.bind("source"))
	stage.pressed.connect(calls.append.bind("stage"))
	var ready := _focused(source) and _quiet() and _held() == [false, false]
	if veil:
		ready = ready and source.text.contains("Veil 400")
	check(tag + ".source", ready, true)
	if not ready:
		return
	_send(tag + ".down", pad_id, true)
	check(tag + ".armed", [downs.size(), _focused(source), source.is_pressed(), Input.is_action_pressed("ui_accept"), _quiet()],
		[1, true, true, true, true])
	if mode == "normal":
		var selected := source.accessibility_description.contains("Selected")
		_send(tag + ".up", pad_id, false)
		await process_frame
		var row := origin == "row"
		check(tag + ".native", [calls, requests, source.is_pressed(), source.is_visible_in_tree(), app.page,
			_safe(), app.session.snapshot() == _flight], [["source"], [], false, row or veil, "Centre" if row else "Range", true, true])
		if veil:
			check(tag + ".selection", [selected, source.accessibility_description.contains("Selected")], [false, true])
		return

	await press(KEY_ESCAPE if detailed else KEY_F1)
	check(tag + ".exit", [source.is_visible_in_tree(), source.is_pressed(), app.page, _quiet(), _held()],
		[false, false, "Range", true, [true, false]])
	await _handoff(tag, mode, stage)


func run() -> void:
	var pads := Input.get_connected_joypads()
	while pad_id in pads or pad_id + 1 in pads:
		pad_id += 1
	var original := InputMap.action_get_events("ui_accept").duplicate()
	var binding := _accept(-1, false)
	var added := not InputMap.action_has_event("ui_accept", binding)
	if added:
		InputMap.action_add_event("ui_accept", binding)
	check("binding", [_accept(pad_id, true).is_action_pressed("ui_accept"),
		_accept(pad_id + 1, true).is_action_pressed("ui_accept"), _held()], [true, true, [false, false]])
	if not failed:
		root.window_input.connect(_observe)
		for origin in SOURCES:
			for mode in ["normal", "repeat", "fresh", "peer"]:
				await _trial(origin, mode)
		root.window_input.disconnect(_observe)
	if added:
		InputMap.action_erase_event("ui_accept", binding)
	check("cleanup", [InputMap.action_get_events("ui_accept") == original, _held(), Input.is_action_pressed("ui_accept")],
		[true, [false, false], false])
	print("DONE ", count)
	quit(1 if failed else 0)
