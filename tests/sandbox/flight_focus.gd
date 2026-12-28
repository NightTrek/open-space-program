extends "res://tests/mount_input.gd"
## The window that gains focus can receive the release of a steering key.
## Exercise the actual flight surfaces without advancing the simulation.
const ZERO := [0.0, 0.0, 0.0]
var deck


func _key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = down
	root.push_input(event, true)


# Dispatch the entire press and release before the next physics tick.
func _tap(path: String) -> void:
	var button: Button = deck.get_node(path)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = button.get_global_rect().get_center()
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		event.pressed = down
		root.push_input(event, true)


func _full(axis: String) -> void:
	var area: Rect2 = deck.get_node("Time/" + axis).get_global_rect()
	var point := Vector2(area.end.x - 1.0, area.get_center().y)
	await _mouse(point, true)
	await _mouse(point, false)


func _axes() -> Array:
	var sticks: Dictionary = line.active().state.controls
	return [sticks.pitch, sticks.roll, sticks.yaw]


func _switch(tag: String, expected: Array, rate := 0.0, goal := -1.0) -> void:
	root.propagate_notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	check("flight_focus." + tag + ".lost", _axes(), expected)
	root.propagate_notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	check("flight_focus." + tag + ".clock", [deck.rate, deck._goal, line.clock_s, line.active().state.tick],
		[rate, goal, 0.0, 0])


func _compact() -> void:
	var initial: Dictionary = app.session.snapshot()
	_key(KEY_W, true)
	check("flight_focus.compact.down", _axes(), [1.0, 0.0, 0.0])
	_switch("compact", ZERO)
	# A new opposite press must work even if the old key-up never arrives.
	_key(KEY_S, true)
	check("flight_focus.compact.fresh", _axes(), [-1.0, 0.0, 0.0])
	_key(KEY_W, false)
	check("flight_focus.compact.late", _axes(), [-1.0, 0.0, 0.0])
	_key(KEY_S, false)
	check("flight_focus.compact.released", app.session.snapshot() == initial, true)

	await press(KEY_M)
	check("flight_focus.map.open", deck.chart.get_node("OrbitalView").is_visible_in_tree(), true)
	_key(KEY_A, true)
	check("flight_focus.map.left", _axes(), [0.0, -1.0, 0.0])
	_key(KEY_D, true)
	_key(KEY_E, true)
	check("flight_focus.map.opposed", _axes(), [0.0, 0.0, 1.0])
	_switch("map", ZERO)
	_key(KEY_E, false)
	_key(KEY_A, false)
	check("flight_focus.map.first_up", _axes(), ZERO)
	_key(KEY_D, false)
	check("flight_focus.map.released", deck.chart.visible and app.session.snapshot() == initial, true)
	await press(KEY_M)


func _details() -> void:
	await press(KEY_F3)
	var strip := deck.get_node("Time") as Control
	check("flight_focus.panel", strip.is_visible_in_tree(), true)
	await _full("Pitch")
	await _full("Roll")
	check("flight_focus.trim.full", _axes(), [1.0, 1.0, 0.0])
	var trimmed: Dictionary = app.session.snapshot()
	_switch("trim", [1.0, 1.0, 0.0])
	check("flight_focus.trim.exact", app.session.snapshot() == trimmed, true)
	await click("Range/Time/Reset")
	await _full("Roll")
	trimmed = app.session.snapshot()
	_key(KEY_W, true)
	_key(KEY_Q, true)
	_tap("Time/Speed5")
	check("flight_focus.running.before", [_axes(), deck.rate], [[1.0, 1.0, -1.0], 5.0])
	_switch("running", [0.0, 1.0, 0.0], 5.0)
	check("flight_focus.running.sliders", [strip.get_node("Pitch").value, strip.get_node("Roll").value,
		strip.get_node("Yaw").value], [0.0, 1.0, 0.0])
	_key(KEY_W, false)
	_key(KEY_Q, false)
	_tap("Time/Speed0")
	check("flight_focus.running.settled", app.session.snapshot() == trimmed and deck.rate == 0.0, true)

	_key(KEY_S, true)
	_tap("Time/Jump")
	var goal: float = deck._goal
	check("flight_focus.advance.started", goal > line.clock_s and _axes() == [-1.0, 1.0, 0.0], true)
	_switch("advance", [0.0, 1.0, 0.0], 0.0, goal)
	_key(KEY_S, false)
	_tap("Time/Speed0")
	check("flight_focus.advance.settled", app.session.snapshot() == trimmed and not deck.busy(), true)


func _ownership() -> void:
	await click("Range/Time/Reset")
	_key(KEY_W, true)
	_tap("Power/Guide")
	check("flight_focus.guide.accepted", [line.control_owner(), deck.rate, _axes()], ["ascent", 1.0, [1.0, 0.0, 0.0]])
	var guided: Dictionary = app.session.snapshot()
	_switch("guide", [1.0, 0.0, 0.0], 1.0)
	_key(KEY_W, false)
	_tap("Time/Speed0")
	check("flight_focus.guide.unchanged", app.session.snapshot() == guided and deck.rate == 0.0, true)

	# A second flight shares the clock with the guided primary.
	var first = line.current()
	var original: Dictionary = first.snapshot()
	await click("Nav/Workshop")
	await click("AssemblyFloor/Toolbar/Horizontal")
	await click("AssemblyFloor/Toolbar/Fly")
	check("flight_focus.other.flight", [line.current() != first, line.control_owner(), line.active().state.name],
		[true, "manual", "Swift"])
	_key(KEY_D, true)
	check("flight_focus.other.down", _axes(), [0.0, 1.0, 0.0])
	_switch("other", ZERO)
	check("flight_focus.other.untouched", first.snapshot() == original, true)
	await click("Range/Flights")
	await click("Range/Report/Focus0")
	_key(KEY_D, false)
	check("flight_focus.other.late", line.current() == first and line.control_owner() == "ascent"
		and first.snapshot() == original, true)


func run() -> void:
	check("flight_focus.boot", change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")), OK)
	await scene_changed
	app = current_scene
	await process_frame
	await click("AssemblyFloor/Toolbar/Fly")
	deck = app.panels.Range
	line = app.session.line
	check("flight_focus.compact.open", app.get_node("FlightView").is_visible_in_tree() and deck.sky.visible, true)
	await _compact()
	await _details()
	await _ownership()
	await process_frame
	print("DONE ", count)
	quit(1 if failed else 0)
