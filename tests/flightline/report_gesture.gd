extends "res://tests/sandbox/world_keys.gd"
## Open the report from the keyboard while a flight view owns a mouse press.
## The release can arrive either inside the report or after Escape.
const DRAG := Vector2(28, 8)
const DRIFT := Vector2(23, 4)
var _commands := []
var _report


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("report_gesture." + id, actual, expected)


func _watch() -> void:
	_flight = app.session.snapshot().duplicate(true)
	_commands.clear()
	_report = deck.get_node("Report")
	deck.get_node("Power").request.connect(func(id, _value): _commands.append(id))
	deck.get_node("Power").guide.connect(func(_mode): _commands.append("guide"))
	deck.get_node("Time").request.connect(func(id, _value): _commands.append(id))
	deck.get_node("Time").set_speed.connect(func(_rate): _commands.append("speed"))
	deck.get_node("Time").jump.connect(func(_seconds): _commands.append("jump"))
	_report.choose.connect(func(_ship, _part): _commands.append("choose"))
	_report.analyze.connect(func(_enabled): _commands.append("analyze"))


func _paused(tag: String) -> void:
	var fleet = app.session.line
	check(tag + ".flight", [deck.rate, deck.busy(), fleet.control_owner(), deck.pages.current == null,
		app.session.snapshot() == _flight, _commands], [0.0, false, "manual", true, true, []])


func _motion(at: Vector2, delta: Vector2, mask: int) -> void:
	var event := InputEventMouseMotion.new()
	event.position = at
	event.global_position = at
	event.relative = delta
	event.button_mask = mask
	root.push_input(event, true)


func _button_at(at: Vector2, down: bool, right: bool) -> void:
	if right:
		_right(at, down)
		await process_frame
	else:
		await _mouse(at, down)


func _pose(surface) -> Array:
	if surface == deck.sky:
		return [surface.camera_name(), surface._angle, surface._zoom, surface.camera.transform]
	# A free hover can change the sample, but a pinned forecast must survive.
	return [chart._pan, chart.project(chart.coast.initial), chart._spin, chart.zoom, chart.tracking,
		chart.end_s, chart.pinned, chart.probe.duplicate(true) if chart.pinned else {}]


func _interrupt(tag: String, surface, opener: Button, at: Vector2, held: bool, sensors := false) -> void:
	var pose := _pose(surface)
	await _reach(opener, [])
	var dragging: bool = chart._drag == MOUSE_BUTTON_LEFT if surface == chart else deck.sky._drag
	check(tag + ".tab", _focused(opener) and dragging and _pose(surface) == pose, true)
	if _focused(opener):
		await press(KEY_ENTER)
	var first: Button = _report.get_node("Loads" if sensors else "Focus0")
	check(tag + ".open", [_report.is_visible_in_tree(), _report._tabs, _focused(first),
		_report.is_processing_input(), surface.is_processing_input(), _pose(surface) == pose],
		[true, "sensors" if sensors else "flights", true, true, false, true])
	if not held:
		var history: Control = _report._history
		var inside: bool = history.is_visible_in_tree() and history.get_global_rect().has_point(at)
		await _button_at(at, false, sensors)
		check(tag + ".inside", (sensors or inside) and _report.is_visible_in_tree()
			and not surface.is_processing_input() and _pose(surface) == pose, true)
	if sensors:
		await click("Range/Report/Focus1")
		check(tag + ".select", _report._focus == 1 and _report.get_node("Focus1/Selected").is_visible_in_tree()
			and _report._label.text == _report.get_node("Focus1").text and _pose(surface) == pose, true)
	if _report.is_visible_in_tree():
		await press(KEY_ESCAPE)
	check(tag + ".back", [not _report.visible, _focused(opener), surface.is_processing_input(),
		_pose(surface) == pose], [true, true, true, true])


func _chase(tag: String, held: bool, sensors := false) -> void:
	await _pad_scene(tag)
	if sensors:
		await press(KEY_F3)
	_watch()
	var sky = deck.sky
	var opener: Button = deck.get_node("Measure") if sensors else app.get_node(TOP + "Fleet")
	var at: Vector2 = sky.global_position + Vector2(612, 302)
	await _point(at)
	var zoom: float = sky._zoom
	await _wheel(-1, at)
	check(tag + ".ready", sky.is_visible_in_tree() and sky.is_processing_input() and sky.camera_name() == "Chase"
		and not chart.visible and not _report.visible and opener.is_visible_in_tree() and sky._zoom != zoom, true)
	for fresh in [false, true]:
		var prior := _pose(sky)
		await _button_at(at, true, sensors)
		at += DRAG
		_motion(at, DRAG, MOUSE_BUTTON_MASK_RIGHT if sensors else MOUSE_BUTTON_MASK_LEFT)
		await process_frame
		var turned := _pose(sky)
		check(tag + (".fresh" if fresh else ".drag"), sky._drag and turned[0] == "Chase"
			and turned[1] != prior[1] and turned[2] == prior[2] and turned[3] != prior[3], true)
		if fresh:
			await _button_at(at, false, sensors)
		else:
			await _interrupt(tag, sky, opener, at, held, sensors)
		at += DRIFT
		_motion(at, DRIFT, MOUSE_BUTTON_MASK_LEFT if held and not fresh else 0)
		var stopped := _pose(sky) == turned
		if held and not fresh:
			await _mouse(at, false)
		else:
			await process_frame
		var step := ".stop" if fresh else (".held" if held else ".free")
		check(tag + step, [stopped, sky._angle, sky._zoom, _pose(sky) == turned],
			[true, turned[1], turned[2], true])
	_paused(tag)


func _blank(mid: Vector2) -> void:
	var at := Vector2(840, 340)
	await _point(at)
	check("blank.target", chart.PLOT.has_point(at - chart.global_position) and chart.probe.is_empty(), true)
	# Re-pin before the ordinary click even if a bad late release already cleared it.
	for fresh in [false, true]:
		var tag := "blank.fresh" if fresh else "blank"
		await _point(mid)
		await _mouse(mid, true)
		await _mouse(mid, false)
		var pose := _pose(chart)
		await _point(at)
		await _mouse(at, true)
		check(tag + ".down", [chart.pinned, chart.probe.get("time_s"), chart._drag, chart._moved,
			chart._scrubbing, _pose(chart) == pose], [true, chart.end_s / 2, MOUSE_BUTTON_LEFT, false, false, true])
		if not fresh:
			await _interrupt(tag, chart, deck.get_node("Flights"), at, true)
		await _mouse(at, false)
		check(tag + ".release", [chart.pinned, chart.probe.is_empty(), _pose(chart) == pose,
			_pose(chart).slice(0, 6) == pose.slice(0, 6)], [not fresh, fresh, not fresh, true])
	_paused("blank")


func _scrub(mid: Vector2) -> void:
	var step := Vector2(chart.SCRUB.size.x / 4, 0)
	for fresh in [false, true]:
		var tag := "scrub.fresh" if fresh else "scrub"
		await _point(mid)
		await _mouse(mid, true)
		var pose := _pose(chart)
		check(tag + ".down", [chart._scrubbing, chart.pinned, chart.probe.get("time_s")],
			[true, true, chart.end_s / 2])
		if not fresh:
			await _interrupt(tag, chart, deck.get_node("Flights"), mid, true)
		var expected: Dictionary = chart.coast.at(chart.end_s * 0.75) if fresh else pose[7]
		_motion(mid + step, step, MOUSE_BUTTON_MASK_LEFT)
		var selected: bool = chart.pinned and chart.probe == expected
		await process_frame
		var settled: bool = chart.pinned and chart.probe == expected
		await _mouse(mid + step, false)
		check(tag + ".motion", [selected, settled, chart.pinned, chart.probe == expected, chart.probe.get("time_s"),
			_pose(chart).slice(0, 6) == pose.slice(0, 6)], [true, true, true, true, expected.get("time_s"), true])
	_paused("scrub")


func _pan() -> void:
	var at := Vector2(612, 302)
	await _rotate(at)
	await _wheel(-1, at)
	await _point(at)
	check("pan.ready", chart._spin != Vector2.ZERO and chart.zoom != 1.0 and chart.pinned, true)
	for fresh in [false, true]:
		var tag := "pan.fresh" if fresh else "pan"
		var prior := _pose(chart)
		await _mouse(at, true)
		at += DRAG
		await _move(at, DRAG)
		var moved := _pose(chart)
		check(tag + ".drag", [chart._moved, moved[0], moved[1].distance_to(prior[1] + DRAG) < 0.01,
			moved.slice(2) == prior.slice(2)], [true, prior[0] + DRAG, true, true])
		if fresh:
			await _mouse(at, false)
		else:
			await _interrupt(tag, chart, deck.get_node("Flights"), at, false)
		at += DRIFT
		_motion(at, DRIFT, 0)
		var stopped := _pose(chart) == moved
		await process_frame
		check(tag + ".free", [stopped, chart._pan, _pose(chart) == moved], [true, moved[0], true])
	_paused("pan")


func _standard_chart() -> void:
	await _pad_scene("chart")
	await press(KEY_Z)
	await press(KEY_ENTER)
	await press(KEY_F3)
	var interval: LineEdit = deck.get_node("Time/Interval")
	await type_digits("Range/Time/Interval", "")
	await press(KEY_END)
	for i in interval.text.length():
		await press(KEY_BACKSPACE)
	await type_digits("Range/Time/Interval", "2")
	check("chart.interval", [interval.has_focus(), interval.text], [true, "2"])
	if interval.text == "2":
		await click("Range/Time/Jump")
	while deck.busy():
		await process_frame
	await process_frame
	await press(KEY_M)
	await process_frame
	var state: Dictionary = app.session.line.active().state
	check("chart.powered", [state.name, state.stage, state.tick, app.session.line.clock_s,
		chart.powered, chart.coast != null, chart.end_s > 0.0], ["Spire", 1, 240, 2.0, true, true, true])
	check("chart.standard", chart.is_visible_in_tree() and chart.is_processing_input() and not chart.tracking
		and not chart.pinned and not view.active and not deck.sky.is_visible_in_tree(), true)
	if chart.coast == null:
		return
	_watch()
	var mid: Vector2 = chart.global_position + chart.SCRUB.get_center()
	await _blank(mid)
	await _scrub(mid)
	await _pan()


func run() -> void:
	await _chase("chase", false)
	await _chase("hold", true)
	await _chase("sensors", false, true)
	await _standard_chart()
	print("DONE ", count)
	quit(1 if failed else 0)
