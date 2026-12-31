extends "res://tests/sandbox/world_keys.gd"
## With a live stage on the wide map, a lost Enter can separate the ship.
## Exercise the real Tab route and observe which button receives confirmation.
var clear_pin: Button
var find_ship: Button
var parts: Array
var requests := []
var calls := []


func _boot(tag: String) -> void:
	await _pad_scene(tag)
	await press(KEY_Z)
	await press(KEY_ENTER)
	check(tag + ".advance", await _advance(2.0), true)
	await press(KEY_M)
	var fleet = app.session.line
	var state: Dictionary = fleet.active().state
	check(tag + ".ready", [state.name, state.stage, state.tick, deck.rate, chart.tracking,
		view.is_visible_in_tree(), chart.end_s > 0.0], ["Spire", 1, 240, 0.0, false, true, true])
	_flight = app.session.snapshot().duplicate(true)
	_queue = fleet.burns().snapshot().duplicate(true)
	parts = state.parts.duplicate(true)
	requests.clear()
	deck.get_node("Power").request.connect(func(id, _value): requests.append(id))
	clear_pin = view.get_node("Clear")
	find_ship = view.get_node("Ship")
	clear_pin.pressed.connect(func(): calls.append("Clear"))
	find_ship.pressed.connect(func(): calls.append("Ship"))


func _unchanged(tag: String) -> void:
	var fleet = app.session.line
	var state: Dictionary = fleet.active().state
	check(tag + ".pilot", [requests, fleet.control_owner(), state.stage, state.tick, fleet.clock_s,
		deck.rate, deck.busy()], [[], "manual", 1, 240, 2.0, 0.0, false])
	check(tag + ".session", [fleet.pieces().size(), state.parts == parts, fleet.burns().snapshot() == _queue,
		app.session.snapshot() == _flight, deck.pages.current == null], [1, true, true, true, true])


func _pin(tag: String) -> void:
	var at: Vector2 = view.get_node("Ruler").get_global_rect().get_center()
	await _point(at)
	await _mouse(at, true)
	await _mouse(at, false)
	await _reach(clear_pin, [])
	check(tag + ".pin", _focused(clear_pin) and chart.pinned
		and is_equal_approx(chart.probe.get("time_s", -1.0), chart.end_s / 2.0), true)
	calls.clear()


func _pin_controls() -> void:
	await _pin("clear.direct")
	var pin: Dictionary = chart.probe.duplicate(true)
	var zoom: float = chart.zoom
	await _wheel(1)
	check("clear.wheel", _focused(clear_pin) and chart.zoom > zoom and chart.pinned and chart.probe == pin, true)
	if _focused(clear_pin):
		await press(KEY_ENTER)
	check("clear.direct.target", [calls, _focused(find_ship), clear_pin.visible, chart.pinned], [["Clear"], true, false, false])
	await _pin("clear.other")
	var help: Button = view.get_node("Help")
	await _reach(help, [])
	check("clear.other.focus", _focused(help) and clear_pin.is_visible_in_tree(), true)
	await press(KEY_C)
	check("clear.other.keep", _focused(help) and chart.tracking and not chart.pinned and not clear_pin.visible, true)
	_unchanged("clear.controls")


func _confirm(key: Key) -> void:
	if key != KEY_NONE:
		_key_now(key)
		return
	for down in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = JOY_BUTTON_A
		event.pressed = down
		root.push_input(event, true)


func _switch(tag: String, key: Key, painted: bool) -> void:
	await _pin(tag)
	var capture_pair := painted and key == KEY_ENTER
	if capture_pair:
		await capture("clear_focus_pin")
	var was_tracking: bool = chart.tracking
	var start := Engine.get_process_frames()
	_key_edge(KEY_C, true)
	if painted:
		_key_edge(KEY_C, false)
		await process_frame
		await process_frame
		if capture_pair:
			await capture("clear_focus_ship")
	# Confirm can reach FlightView before C is released and before the map has drawn again.
	check(tag + ".owner", [chart.tracking, chart.pinned, _focused(find_ship), calls], [not was_tracking, false, true, []])
	_confirm(key)
	if not painted:
		_key_edge(KEY_C, false)
	check(tag + ".timing", Engine.get_process_frames() > start, painted)
	check(tag + ".target", [calls, _focused(find_ship), clear_pin.visible], [["Ship"], true, false])
	_unchanged(tag)
	# Stop an unexpected Play before it advances the next case.
	if deck.rate != 0.0:
		deck.pause()


func _escape() -> void:
	# Use a fresh vehicle for the deliberate stage command.
	await _boot("clear.escape")
	await _pin("clear.escape")
	_key_now(KEY_C)
	check("clear.escape.transfer", _focused(find_ship) and not clear_pin.visible, true)
	_key_now(KEY_ESCAPE)
	check("clear.escape.free", root.gui_get_focus_owner() == null and view.is_visible_in_tree(), true)
	_key_now(KEY_SPACE)
	check("clear.escape.play", deck.rate, 1.0)
	_key_now(KEY_SPACE)
	check("clear.escape.pause", [deck.rate, app.session.snapshot() == _flight], [0.0, true])
	_key_now(KEY_ENTER)
	check("clear.escape.stage", [requests, app.session.line.active().state.stage, app.session.line.pieces().size()],
		[["stage"], -1, 2])


func run() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = root.content_scale_size
		DirAccess.make_dir_recursive_absolute("res://reports")
	await _boot("clear")
	await _pin_controls()
	# Exercise each timing in both camera directions.
	await _switch("clear.pad.held", KEY_NONE, false)
	await _switch("clear.pad.painted", KEY_NONE, true)
	await _switch("clear.space.painted", KEY_SPACE, true)
	await _switch("clear.space.held", KEY_SPACE, false)
	await _switch("clear.enter.held", KEY_ENTER, false)
	# A misrouted first Enter may have spent the last stage.
	await _boot("clear.enter.painted")
	await _switch("clear.enter.painted", KEY_ENTER, true)
	await _escape()

	await _boot("clear.span")
	await _pin("clear.direct.space")
	if _focused(clear_pin):
		await press(KEY_SPACE)
	check("clear.direct.space.target", [calls, _focused(find_ship), clear_pin.visible, chart.pinned],
		[["Clear"], true, false, false])
	_unchanged("clear.direct.space")

	# Shorten the forecast while Clear pin owns the keyboard. The next Enter
	# must reach Find ship after the map has redrawn without Clear pin.
	await _pin("clear.span")
	var span: float = chart.end_s
	var zoom: float = chart.zoom
	await _wheel(-1, Vector2.INF, false, true)
	check("clear.span.retired", chart.end_s > 0.0 and chart.end_s < span and chart.zoom == zoom
		and not chart.pinned and not clear_pin.visible, true)
	var ready := _focused(find_ship)
	check("clear.span.owner", ready and calls.is_empty(), true)
	if ready:
		_key_now(KEY_ENTER)
	check("clear.span.target", [calls, _focused(find_ship), chart.pinned], [["Ship"], true, false])
	_unchanged("clear.span")
	await _span_confirm("clear.span.space", KEY_SPACE)
	await _span_confirm("clear.span.enter", KEY_ENTER)
	await _span_back("clear.back.immediate", false)
	await _span_back("clear.back.drawn", true)
	await _retire_ap("clear.short.enter", KEY_ENTER)
	await _retire_ap("clear.short.space", KEY_SPACE)
	await _retire_ap("clear.ap.enter", KEY_ENTER, true)
	await _ship_release("clear.ship.click", KEY_NONE)
	await _ship_release("clear.ship.enter", KEY_ENTER)
	await _ship_release("clear.ship.space", KEY_SPACE)
	print("DONE ", count)
	quit(1 if failed else 0)


func _shorten_now() -> void:
	# Send both wheel edges without the two frames that _wheel waits.
	for down in [true, false]:
		var wheel := InputEventMouseButton.new()
		wheel.position = view.plot_rect.get_center()
		wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
		wheel.shift_pressed = true
		wheel.pressed = down
		root.push_input(wheel, true)


func _span_confirm(tag: String, key: Key) -> void:
	await _pin(tag)
	var span: float = chart.end_s
	var zoom: float = chart.zoom
	var start := Engine.get_process_frames()
	_shorten_now()
	check(tag + ".shorter", chart.end_s > 0.0 and chart.end_s < span and chart.zoom == zoom and not chart.pinned, true)
	check(tag + ".owner", [calls, _focused(find_ship)], [[], true])
	if _focused(find_ship) or _focused(clear_pin):
		_key_now(key)
	check(tag + ".timing", Engine.get_process_frames() == start, true)
	check(tag + ".target", [calls, _focused(find_ship)], [["Ship"], true])
	_unchanged(tag)
	if deck.rate != 0.0:
		deck.pause()
	await process_frame
	await process_frame
	check(tag + ".settled", [calls, _focused(find_ship), clear_pin.visible, chart.pinned], [["Ship"], true, false, false])


func _span_back(tag: String, painted: bool) -> void:
	# Each fresh forecast keeps AP in range after one wheel step.
	await _boot(tag)
	await _pin(tag)
	var plan: Button = view.get_node("PlanBurn")
	var ap: Button = view.get_node("Events/AP")
	check(tag + ".plan", plan.is_visible_in_tree() and not plan.disabled, true)
	var span: float = chart.end_s
	var start := Engine.get_process_frames()
	_shorten_now()
	check(tag + ".handoff", chart.end_s < span and not chart.pinned and not clear_pin.visible and _focused(find_ship), true)
	if painted:
		await process_frame
	_key_now(KEY_TAB, true)
	check(tag + ".retired", plan.is_visible_in_tree(), false)
	check(tag + ".reverse", Engine.get_process_frames() - start == int(painted) and _focused(ap) and chart.markers.has("AP"), true)
	if _focused(ap):
		_key_now(KEY_ENTER)
	check(tag + ".apsis", calls.is_empty() and chart.pinned and chart.probe == chart.markers.get("AP"), true)
	_unchanged(tag)


func _retire_ap(tag: String, key: Key, from_ap := false) -> void:
	await _boot(tag)
	var ap: Button = view.get_node("Events/AP")
	var fit: Button = view.get_node("Fit")
	if from_ap:
		calls.clear()
		await _reach(ap, [])
	else:
		await _pin(tag)
	ap.pressed.connect(func(): calls.append("AP"))
	fit.pressed.connect(func(): calls.append("Fit"))
	var eta: float = chart.markers.get("AP", {}).get("time_s", -1.0)
	var span: float = chart.end_s
	var zoom: float = chart.zoom
	check(tag + ".origin", _focused(ap if from_ap else clear_pin) and ap.is_visible_in_tree()
		and chart.pinned == (not from_ap) and eta > 0.0, true)
	# The sixth step puts AP just beyond the end of this forecast.
	var start := Engine.get_process_frames()
	for i in 5:
		_shorten_now()
	check(tag + ".inside", eta <= chart.end_s and chart.markers.has("AP")
		and _focused(ap if from_ap else find_ship), true)
	_shorten_now()
	var shortened: float = chart.end_s
	check(tag + ".outside", shortened > 0.0 and shortened < eta and not chart.markers.has("AP")
		and chart.zoom == zoom and not chart.pinned and not clear_pin.visible, true)
	if not from_ap:
		_key_now(KEY_TAB, true)
	var target := find_ship if from_ap else fit
	check(tag + ".immediate", Engine.get_process_frames() == start and _focused(target), true)
	await process_frame
	await process_frame
	check(tag + ".owner", _focused(target) and not ap.is_visible_in_tree() and calls.is_empty(), true)
	# A lost focus here sends Enter to Stage or Space to Play.
	_key_now(key)
	check(tag + ".target", [calls, _focused(target), chart.pinned, chart.end_s],
		[[String(target.name)], true, false, shortened if from_ap else span])
	_unchanged(tag)
	if deck.rate != 0.0:
		deck.pause()


func _left_edge(at: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	event.position = at
	event.global_position = at
	event.pressed = down
	root.push_input(event, true)


func _ship_release(tag: String, key: Key) -> void:
	# Each confirmation can spend a stage if the pointer steals keyboard focus.
	await _boot(tag)
	calls.clear()
	var at: Vector2 = view.get_node("Ruler").get_global_rect().get_center()
	await _point(at)
	for down in [true, false]:
		_left_edge(at, down)
		await process_frame
	var pin: Dictionary = chart.probe.duplicate(true)
	var edges := []
	find_ship.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			edges.append([event.pressed, event.button_mask]))
	var point := find_ship.get_global_rect().get_center()
	await _point(point)
	_left_edge(point, true)
	await process_frame
	check(tag + ".down", chart.pinned and pin.get("time_s", -1.0) == chart.end_s / 2.0
		and clear_pin.is_visible_in_tree() and not clear_pin.has_focus() and find_ship.is_pressed()
		and edges == [[true, MOUSE_BUTTON_MASK_LEFT]] and calls.is_empty(), true)
	if key != KEY_NONE:
		# Tab to Clear while the original left press on Find ship is outstanding.
		await _reach(clear_pin, [])
		check(tag + ".tab", _focused(clear_pin) and chart.pinned and chart.probe == pin and calls.is_empty(), true)
		await press(KEY_C)
		check(tag + ".handoff", [chart.tracking, chart.pinned, clear_pin.visible, _focused(find_ship), calls],
			[true, false, false, true, []])
	_left_edge(point, false)
	check(tag + ".edges", edges, [[true, MOUSE_BUTTON_MASK_LEFT], [false, 0]])
	if key == KEY_NONE:
		# A plain mouse click still leaves the cockpit shortcuts available.
		check(tag + ".click", [calls, root.gui_get_focus_owner() == null, chart.pinned, chart.probe == pin],
			[["Ship"], true, true, true])
		_key_now(KEY_SPACE)
		check(tag + ".play", deck.rate, 1.0)
		_key_now(KEY_SPACE)
		_unchanged(tag)
		_key_now(KEY_ENTER)
		check(tag + ".stage", [requests, app.session.line.active().state.stage, app.session.line.pieces().size()],
			[["stage"], -1, 2])
		return
	check(tag + ".release", [calls, _focused(find_ship), find_ship.is_pressed()], [[], true, false])
	await process_frame
	await process_frame
	check(tag + ".settled", [calls, _focused(find_ship)], [[], true])
	_key_now(key)
	check(tag + ".target", [calls, _focused(find_ship), chart.pinned, clear_pin.visible,
		chart.coast != null and chart.project(chart.coast.initial) == chart.CENTRE], [["Ship"], true, false, false, true])
	_unchanged(tag)
	if deck.rate != 0.0:
		deck.pause()
