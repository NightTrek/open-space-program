extends "res://tests/program.gd"
## A delayed input batch can contain several ordinary downs for one press.
## Only a release distinguishes that hold from two deliberate taps.
var deck
var pad: Dictionary
var fired: Dictionary
var separated: Dictionary
var requests := []


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("pilot_press." + id, actual, expected)


func _edge(code: Key, down: bool, echo := false, ctrl := false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = down
	event.echo = echo
	event.ctrl_pressed = ctrl
	if down and code == KEY_SPACE:
		event.unicode = 32
	root.push_input(event, true)


func _tap(code: Key, ctrl := false) -> void:
	_edge(code, true, false, ctrl)
	_edge(code, false, false, ctrl)


func _repeat_press(code: Key) -> void:
	_edge(code, true)
	_edge(code, true)
	_edge(code, false)


func _pad_edge(button: JoyButton, down: bool, device := 0) -> void:
	var event := InputEventJoypadButton.new()
	event.device = device
	event.button_index = button
	event.pressed = down
	root.push_input(event, true)


func _pad_tap(button: JoyButton, device := 0) -> void:
	_pad_edge(button, true, device)
	_pad_edge(button, false, device)


func _state() -> Array:
	var line = app.session.line
	var ship = line.active().state
	return [ship.stage, line.pieces().size(), ship.tick, line.clock_s, deck.rate]


func _restore(tag: String) -> void:
	_tap(KEY_ESCAPE)
	var previous = app.session
	_tap(KEY_O, true)
	check(tag + ".restore", app.session != previous and app.session.snapshot() == pad
		and deck.rate == 0.0 and root.gui_get_focus_owner() == null, true)
	requests.clear()


func _stages() -> void:
	_edge(KEY_ENTER, true)
	fired = app.session.snapshot().duplicate(true)
	check("enter.first", _state(), [1, 1, 0, 0.0, 0.0])
	_edge(KEY_ENTER, true, true)
	check("enter.echo", app.session.snapshot() == fired, true)
	_edge(KEY_ENTER, true)
	_edge(KEY_ENTER, false)
	check("enter.once", _state(), [1, 1, 0, 0.0, 0.0])
	check("enter.commands", requests, ["stage"])
	check("enter.snapshot", app.session.snapshot() == fired, true)

	_restore("taps")
	var frame := Engine.get_process_frames()
	_tap(KEY_ENTER)
	check("taps.first", app.session.snapshot() == fired, true)
	_tap(KEY_ENTER)
	separated = app.session.snapshot().duplicate(true)
	check("taps.second", _state(), [-1, 2, 0, 0.0, 0.0])
	check("taps.frame", Engine.get_process_frames(), frame)
	_repeat_press(KEY_ENTER)
	check("spent.commands", requests, ["stage", "stage"])
	check("spent.same", app.session.snapshot() == separated, true)


func _clock() -> void:
	_restore("clock")
	_edge(KEY_SPACE, true)
	_edge(KEY_SPACE, true, true)
	check("clock.echo", deck.rate, 1.0)
	_edge(KEY_SPACE, true)
	_edge(KEY_SPACE, false)
	check("clock.once", deck.rate, 1.0)
	_restore("clock.taps")
	_tap(KEY_SPACE)
	check("clock.start", deck.rate, 1.0)
	_tap(KEY_SPACE)
	check("clock.pause", [deck.rate, app.session.snapshot() == pad], [0.0, true])

	# Hold both across a frame with time paused. Releasing one cannot
	# authorize another press of the other.
	_tap(KEY_SPACE)
	_edge(KEY_ENTER, true)
	_edge(KEY_SPACE, true)
	check("both.first", [app.session.snapshot() == fired, deck.rate], [true, 0.0])
	await process_frame
	_edge(KEY_SPACE, true)
	_edge(KEY_SPACE, false)
	check("both.clock", deck.rate, 0.0)
	_edge(KEY_ENTER, true)
	_edge(KEY_ENTER, false)
	check("both.stage", app.session.snapshot() == fired, true)


func _editing() -> void:
	_restore("panel")
	_tap(KEY_F3)
	var slider: Slider = deck.get_node("Time/Pitch")
	slider.grab_focus()
	_tap(KEY_RIGHT)
	var trim: Dictionary = app.session.snapshot().duplicate(true)
	check("slider.trim", slider.has_focus() and slider.value > 0.0 and trim != pad, true)
	_repeat_press(KEY_ENTER)
	check("slider.done", root.gui_get_focus_owner() == null, true)
	check("slider.once", app.session.snapshot() == trim and requests.is_empty(), true)
	_restore("field")
	var field: LineEdit = deck.get_node("Time/Interval")
	field.grab_focus()
	_tap(KEY_END)
	var before := field.text
	_repeat_press(KEY_SPACE)
	check("field.typing", [field.text, field.has_focus(), deck.rate], [before + "  ", true, 0.0])
	_repeat_press(KEY_ENTER)
	check("field.done", root.gui_get_focus_owner() == null, true)
	check("field.once", app.session.snapshot() == pad and requests.is_empty(), true)

	_restore("focus")
	var camera: Button = deck.get_node("Camera")
	camera.grab_focus()
	_repeat_press(KEY_KP_ENTER)
	check("keypad.once", [camera.has_focus(), deck.sky.camera_name()], [true, "Broadside"])
	check("keypad.safe", app.session.snapshot() == pad and deck.rate == 0.0, true)
	var stage: Button = deck.get_node("Power/Stage")
	stage.grab_focus()
	check("focus.ready", stage.has_focus() and not stage.disabled, true)
	_repeat_press(KEY_SPACE)
	check("focus.once", [app.session.snapshot() == fired, deck.rate, requests], [true, 0.0, ["stage"]])
	_tap(KEY_F3)


func _ownership() -> void:
	_restore("modifier")
	_edge(KEY_ENTER, true, false, true)
	_edge(KEY_ENTER, true)
	_edge(KEY_ENTER, false, false, true)
	check("modifier.blocked", app.session.snapshot() == pad and requests.is_empty(), true)
	_tap(KEY_ENTER)
	check("modifier.fresh", app.session.snapshot() == fired, true)

	_restore("loss")
	_edge(KEY_ENTER, true)
	root.propagate_notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	check("loss.unchanged", app.session.snapshot() == fired and deck.rate == 0.0, true)
	_tap(KEY_ENTER)
	check("loss.fresh", app.session.snapshot() == separated, true)


func _choose(rollout: Button) -> void:
	_tap(KEY_F1)
	await click("Centre/Site")
	rollout.grab_focus()


func _pages() -> void:
	_restore("pages")
	_edge(KEY_ENTER, true)
	_tap(KEY_F1)
	await click("Centre/Site")
	var rollout: Button = app.get_node("LaunchChooser/Rollout")
	check("pages.covered", rollout.is_visible_in_tree() and app.session.snapshot() == fired, true)
	# The chooser owns key-up. Returning to the pilot must allow a new tap.
	_edge(KEY_ENTER, false)
	_tap(KEY_ESCAPE)
	_tap(KEY_ESCAPE)
	check("pages.return", [app.page, app.session.snapshot() == fired], ["Range", true])
	_tap(KEY_ENTER)
	check("pages.fresh", app.session.snapshot() == separated, true)

	_restore("rollout")
	await _choose(rollout)
	check("rollout.ready", rollout.has_focus() and not rollout.disabled, true)
	# Releasing Ctrl during a rejected chord cannot confirm a launch.
	_edge(KEY_CTRL, true, false, true)
	_edge(KEY_ENTER, true, false, true)
	_edge(KEY_CTRL, false)
	check("rollout.modified", rollout.has_focus() and app.session.snapshot() == pad, true)
	_edge(KEY_ENTER, true)
	_edge(KEY_ENTER, false)
	check("rollout.repeat", app.page == "Centre" and rollout.has_focus() and app.session.snapshot() == pad, true)
	# If a duplicate already launched, isolate the deliberate tap as well.
	if app.page == "Range":
		_tap(KEY_O, true)
		await _choose(rollout)
	check("rollout.retry", rollout.has_focus() and not rollout.disabled and app.session.snapshot() == pad, true)
	_tap(KEY_ENTER)
	check("rollout.fresh", [app.page, app.session.line.flights.size(), _state()], ["Range", 2, [0, 1, 0, 0.0, 0.0]])

	_restore("held")
	await _choose(rollout)
	check("held.ready", rollout.has_focus() and not rollout.disabled, true)
	_edge(KEY_ENTER, true)
	var next: Dictionary = app.session.snapshot().duplicate(true)
	check("rollout.new", [app.page, app.session.line.flights.size(), _state()], ["Range", 2, [0, 1, 0, 0.0, 0.0]])
	_edge(KEY_ENTER, true)
	_edge(KEY_ENTER, false)
	check("rollout.held", app.session.snapshot() == next and requests.is_empty() and deck.rate == 0.0, true)


func _schedule_menu(tag: String, release_inside: bool) -> void:
	_restore(tag)
	_edge(KEY_ENTER, true)
	check(tag + ".stage", [app.session.snapshot() == fired, requests], [true, ["stage"]])
	await press(KEY_N)
	var planner = deck.pages.current
	check(tag + ".planner", planner != null and planner.name == "Planner", true)
	if not planner:
		return
	var choice: OptionButton = planner.ui.nodes
	var menu := choice.get_popup()
	await click(str(app.get_path_to(choice)))
	check(tag + ".open", menu.visible and app.session.snapshot() == fired, true)
	if release_inside:
		_edge(KEY_ENTER, false)
	await press(KEY_ESCAPE)
	await press(KEY_ESCAPE)
	check(tag + ".return", not menu.visible and not deck.pages.current and root.gui_get_focus_owner() == null
		and app.session.snapshot() == fired and requests == ["stage"], true)
	# Closing an embedded menu can transfer window focus twice during one
	# uninterrupted press. A release delivered to that menu still counts.
	_tap(KEY_ENTER)
	var expected: Dictionary = separated if release_inside else fired
	var calls := ["stage", "stage"] if release_inside else ["stage"]
	check(tag + ".after", [app.session.snapshot() == expected, requests, deck.rate], [true, calls, 0.0])
	if not release_inside:
		_tap(KEY_ENTER)
		check(tag + ".fresh", [app.session.snapshot() == separated, requests], [true, ["stage", "stage"]])


func _pad_handoff(fit: Button, calls: Array) -> void:
	# Simulate a missing release on an unused ID in this process only.
	var device := 1
	while device in Input.get_connected_joypads():
		device += 1
	calls.clear()
	fit.grab_focus()
	_pad_edge(JOY_BUTTON_A, true)
	_pad_edge(JOY_BUTTON_A, true, device)
	var held := calls.duplicate()
	Input.joy_connection_changed.emit(device, false)
	check("pad_a.disconnect", [held, calls], [["Fit", "Fit"], ["Fit", "Fit"]])
	calls.clear()
	_pad_edge(JOY_BUTTON_A, true)
	_pad_edge(JOY_BUTTON_A, false)
	check("pad_a.other_held", calls, [])

	# The reused ID can open Flights. Its release goes to the selected
	# flight row. Return with Escape, then confirm a flight button again.
	var fleet: Button = app.get_node("FlightView/Top/Fleet")
	var report: Control = deck.get_node("Report")
	var row: Button = report.get_node("Focus0")
	calls.clear()
	fleet.grab_focus()
	_pad_edge(JOY_BUTTON_A, true, device)
	check("pad_a.reused", report.visible and row.has_focus(true), true)
	_pad_edge(JOY_BUTTON_A, false, device)
	check("pad_a.flights_release", report.visible and row.has_focus(true), true)
	_tap(KEY_ESCAPE)
	fit.grab_focus()
	_pad_tap(JOY_BUTTON_A, device)
	check("pad_a.flights_return", [report.visible, calls], [false, ["Fit"]])


func _controller() -> void:
	_restore("pad_a")
	await press(KEY_M)
	var frame: Button = deck.chart.get_node("OrbitalView/Frame")
	var fit: Button = deck.chart.get_node("OrbitalView/Fit")
	var calls := []
	frame.pressed.connect(func(): calls.append("Frame"))
	fit.pressed.connect(func(): calls.append("Fit"))
	deck.get_node("Power").guide.connect(func(_metres): requests.append("guide"))
	deck.get_node("Time").set_speed.connect(func(_rate): requests.append("speed"))
	deck.get_node("Time").jump.connect(func(_seconds): requests.append("jump"))
	frame.grab_focus()
	check("pad_a.ready", frame.has_focus(true) and frame.is_visible_in_tree() and not frame.disabled, true)
	var initial: bool = deck.chart.tracking
	_pad_edge(JOY_BUTTON_A, true)
	check("pad_a.first", [calls, deck.chart.tracking], [["Frame"], not initial])
	_pad_edge(JOY_BUTTON_A, true)
	check("pad_a.once", [calls, deck.chart.tracking], [["Frame"], not initial])

	# A is still held while the D-pad moves to a different button.
	calls.clear()
	_pad_tap(JOY_BUTTON_DPAD_RIGHT)
	await process_frame
	check("pad_a.target", [fit.has_focus(true), calls], [true, []])
	_pad_edge(JOY_BUTTON_A, true)
	check("pad_a.held", calls, [])
	calls.clear()
	var batch := Engine.get_process_frames()
	_pad_edge(JOY_BUTTON_A, false)
	check("pad_a.release", calls, [])
	_pad_tap(JOY_BUTTON_A)
	check("pad_a.fresh", calls, ["Fit"])
	_pad_tap(JOY_BUTTON_A)
	check("pad_a.taps", [calls, Engine.get_process_frames()], [["Fit", "Fit"], batch])

	# Both devices can press A. Releasing 1 must leave 0 held.
	calls.clear()
	_pad_edge(JOY_BUTTON_A, true)
	_pad_edge(JOY_BUTTON_A, true, 1)
	check("pad_a.devices", calls, ["Fit", "Fit"])
	calls.clear()
	_pad_edge(JOY_BUTTON_A, true, 1)
	_pad_edge(JOY_BUTTON_A, false, 1)
	_pad_edge(JOY_BUTTON_A, true)
	_pad_edge(JOY_BUTTON_A, false)
	check("pad_a.device_holds", calls, [])

	# A release can reach another window or arrive after the map closes.
	for window in [true, false]:
		calls.clear()
		_pad_edge(JOY_BUTTON_A, true)
		root.propagate_notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT if window else Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
		root.propagate_notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN if window else Node.NOTIFICATION_APPLICATION_FOCUS_IN)
		_pad_tap(JOY_BUTTON_A)
		check("pad_a.window" if window else "pad_a.application", calls, ["Fit", "Fit"])
	calls.clear()
	_pad_edge(JOY_BUTTON_A, true)
	_tap(KEY_M)
	check("pad_a.away", [deck.sky.is_visible_in_tree(), fit.has_focus(), calls], [true, false, ["Fit"]])
	_pad_edge(JOY_BUTTON_A, false)
	_tap(KEY_M)
	frame.grab_focus()
	_pad_tap(JOY_BUTTON_A)
	check("pad_a.return", calls, ["Fit", "Frame"])
	_pad_handoff(fit, calls)
	check("pad_a.flight", [_state(), requests, deck.busy(), app.session.snapshot() == pad],
		[[0, 1, 0, 0.0, 0.0], [], false, true])


func run() -> void:
	check("start", change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")), OK)
	await scene_changed
	await process_frame
	app = current_scene
	app.slot = "user://pilot-press-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	var file: String = app.slot + ".workshop"
	check("fresh", FileAccess.file_exists(file) or FileAccess.file_exists(file + ".bak"), false)
	if failed:
		quit(1)
		return
	await click("AssemblyFloor/Toolbar/Fly")
	deck = app.panels.Range
	deck.get_node("Power").request.connect(func(key, _value): requests.append(key))
	pad = app.session.snapshot().duplicate(true)
	check("pad", [app.session.line.active().state.name, _state()], ["Spire", [0, 1, 0, 0.0, 0.0]])
	_tap(KEY_S, true)
	check("saved", FileAccess.file_exists(file), true)
	_stages()
	await _clock()
	_editing()
	_ownership()
	await _pages()
	await _schedule_menu("dismiss", false)
	await _schedule_menu("released", true)
	await _controller()
	check("cleanup", DirAccess.remove_absolute(ProjectSettings.globalize_path(file)), OK)
	print("DONE ", count)
	quit(1 if failed else 0)
