extends "res://tests/sandbox/orbit_overview.gd"
## Two rapid clicks can straddle the edge of Plan burn but both land on
## the incoming Add burn. Only a press after presentation may schedule it.
var planner
var plan: Button
var apply: Button
var face: Rect2
var incoming: Rect2
var first: Vector2
var second: Vector2
var pin: Dictionary
var burn: Dictionary
var ship
var queue
var body: Dictionary
var before: Dictionary
var requests := []
var presses := []
var paints := 0


func _left(at: Vector2, down: bool, double := false) -> void:
	var event := InputEventMouseButton.new()
	event.position = at
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	event.pressed = down
	event.double_click = double
	root.push_input(event, true)


func _settle() -> void:
	await process_frame
	await process_frame
	while planner and deck.pages.current == planner and planner.busy():
		await process_frame
	await physics_frame
	await process_frame


func _flight(expected: Dictionary) -> bool:
	var fleet = app.session.line
	return fleet.active() == ship and ship.state == body and fleet.control_owner() == "manual" \
		and fleet.burns() == queue and not queue.active() and queue.snapshot() == expected.line.flights[0].burns \
		and fleet.current().events == expected.line.flights[0].events and app.session.snapshot() == expected \
		and fleet.clock_s == 366.0 and deck.rate == 0.0 and not deck.busy()


func _safe() -> bool:
	return requests.is_empty() and _flight(before)


func _map_ready() -> bool:
	return not deck.pages.current and view.is_visible_in_tree() and chart.pinned and chart.probe == pin \
		and plan.is_visible_in_tree() and not plan.disabled and plan.get_global_rect() == face


func _local() -> bool:
	var row := burn.duplicate()
	row.id = "draft"
	return deck.pages.current == planner and planner.is_visible_in_tree() and not plan.is_visible_in_tree() \
		and planner.dirty and planner.selected_id == "" and planner.editing == row and planner.ui.read_edit() == row \
		and apply.is_visible_in_tree() and apply.text == "Add burn" and apply.get_global_rect() == incoming \
		and chart.pinned and chart.probe == pin


func _added() -> bool:
	var expected := before.duplicate(true)
	var schedule: Dictionary = expected.line.flights[0].burns
	var row := burn.duplicate()
	row.id = "node-" + str(schedule.next)
	schedule.next += 1
	schedule.previous.append([])
	schedule.nodes.append(row)
	schedule.status = "Draft"
	return requests == [["add", burn]] and _flight(expected) and not planner.dirty \
		and planner.selected_id == row.id and planner.editing == row and apply.text == "Update burn"


func _prepare() -> bool:
	await click("AssemblyFloor/Toolbar/Fly")
	await process_frame
	deck = app.panels.Range
	chart = deck.chart
	view = app.get_node(WIDE.trim_suffix("/"))
	# Pause in the same batch so the 366-second interval starts at tick zero.
	for path in [OUT + "Guide", TOP + "Pause"]:
		var at: Vector2 = app.get_node(path).get_global_rect().get_center()
		_left(at, true)
		_left(at, false)
	check("plan_entry.guide", [app.session.line.control_owner(), deck.rate, app.session.line.clock_s],
		["ascent", 0.0, 0.0])
	await press(KEY_F3)
	await text_in("Range/Time/Interval", "366")
	await click("Range/Time/Jump")
	while deck.busy():
		await process_frame
	await press(KEY_F3)
	await _settle()
	ship = app.session.line.active()
	queue = app.session.line.burns()
	body = ship.state.duplicate(true)
	before = app.session.snapshot().duplicate(true)
	# Local pointer events use the viewport, even on the headless dummy display.
	check("plan_entry.orbit", [root.get_visible_rect().size, view.size, body.name, body.phase,
		body.tick, body.hz, body.thrust_n, _safe()],
		[Vector2(1280, 800), Vector2(1280, 800), "Spire", "orbit", 43920, 120, 0.0, true])

	# Warm the real page through N and measure the visible button before hiding it.
	await press(KEY_N)
	planner = deck.pages.current
	if not planner:
		return false
	await _settle()
	apply = planner.ui.buttons.Apply
	incoming = apply.get_global_rect()
	check("plan_entry.warm", _safe() and not planner.has_burn_edit() and planner.editing.epoch_s == 426.0
		and apply.is_visible_in_tree() and not apply.disabled and apply.text == "Add burn", true)
	planner.command_requested.connect(func(cmd, args): requests.append([cmd, args.duplicate(true)]))
	planner.play_requested.connect(func(enabled): requests.append(["play", enabled]))
	planner.advance.connect(func(seconds): requests.append(["advance", seconds]))
	apply.button_down.connect(func(): presses.append("down"))
	apply.button_up.connect(func(): presses.append("up"))
	apply.pressed.connect(func(): presses.append("apply"))
	apply.draw.connect(func(): paints += 1)
	await press(KEY_ESCAPE)
	await press(KEY_M)
	await _settle()
	if not chart.markers.has("AP"):
		return false
	pin = chart.markers.AP.duplicate(true)
	burn = {"epoch_s":chart.coast.epoch_s + pin.time_s, "forward_mps":0.0, "outward_mps":0.0, "normal_mps":0.0}
	await click(WIDE + "Events/AP")
	await _settle()
	plan = view.get_node("PlanBurn")
	check("plan_entry.pin", _safe() and chart.coast.epoch_s == 366.0 and pin.time_s > 0.0
		and view.get_node("Events").event_at_pin() == "AP" and chart.probe == pin, true)
	var start := Vector2(590, 260)
	var shift := (incoming.get_center() - plan.get_global_rect().get_center()).round()
	await _point(start)
	check("plan_entry.pan", root.gui_get_hovered_control() == view.get_node("Plot")
		and shift != Vector2.ZERO and view.plot_rect.has_point(start + shift), true)
	await _mouse(start, true)
	await _move(start + shift, shift)
	await _mouse(start + shift, false)
	await _settle()
	face = plan.get_global_rect()
	first = Vector2(face.position.x + 1, floorf(face.intersection(incoming).get_center().y))
	second = first - Vector2(2, 0)
	print("Plan ", face, " Apply ", incoming, " gesture ", first, " -> ", second, " epoch ", burn.epoch_s)
	return _safe() and _map_ready() and face.has_point(first) and not face.has_point(second) \
		and incoming.has_point(first) and incoming.has_point(second) and not apply.is_visible_in_tree()


func _picture(name: String, button: Button) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	check("render." + name, image.save_png("res://reports/" + name + ".png"), OK)
	# Both light and dark strokes inside the face, away from the border.
	# Update burn and Add burn use opposite foregrounds.
	var area := Rect2i(button.get_global_rect().grow(-6))
	var light := false
	var dark := false
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var value := image.get_pixel(x, y).get_luminance()
			light = light or value > 0.51
			dark = dark or value < 0.51
	check(name + ".ink", image.get_size() == Vector2i(1280, 800) and button.is_visible_in_tree() and light and dark, true)


func _present() -> void:
	if DisplayServer.get_name() == "headless":
		await process_frame
	else:
		await RenderingServer.frame_post_draw
	await process_frame


func _return_to_pin(tag: String) -> void:
	# A broken build can already have committed. Undo only that exact Add
	# through the visible UI, keeping all earlier failures and the next ID.
	var expected := before.duplicate(true)
	var recovered := _safe()
	if _added():
		expected.line.flights[0].burns.next += 1
		await click(str(app.get_path_to(planner.ui.buttons.Undo)))
		await _settle()
		recovered = requests == [["add", burn], ["undo", {}]] and not planner.has_burn_edit()
	check(tag + ".recovered", recovered and _flight(expected), true)
	await press(KEY_ESCAPE)
	await _settle()
	check(tag + ".return", _map_ready() and _flight(expected), true)


func _trial(id: String) -> void:
	var tag := "plan_entry." + id
	var deliberate := id.begins_with("visible")
	var at := first if id == "same" else second
	requests.clear()
	presses.clear()
	before = app.session.snapshot().duplicate(true)
	await _point(first)
	if id == "plain":
		await _picture("plan_entry_map", plan)
	await _mouse(first, true)
	check(tag + ".down", _map_ready() and plan.is_pressed() and plan.is_hovered() and _safe()
		and queue.snapshot().nodes.is_empty() and queue.snapshot().previous.is_empty(), true)
	var frame := Engine.get_process_frames()
	var drawn := paints
	_left(first, false)
	check(tag + ".open", _local() and _safe() and presses.is_empty() and paints == drawn, true)
	if deliberate:
		await _present()
		await _point(at)
		check(tag + ".visible", _local() and _safe() and not apply.disabled and apply.is_hovered()
			and root.gui_get_hovered_control() == apply and paints > drawn, true)
	elif at != first:
		var motion := InputEventMouseMotion.new()
		motion.position = at
		motion.relative = at - first
		root.push_input(motion, true)
	# No yield between the opening release and the second down in the
	# protected cases. A held second down must not turn live during paint.
	_left(at, true, id.ends_with("double"))
	check(tag + ".timing", (Engine.get_process_frames() == frame and paints == drawn) != deliberate, true)
	check(tag + ".capture", apply.is_pressed() == deliberate and presses == (["down"] if deliberate else [])
		and _local() and _safe(), true)
	if id == "held":
		await _present()
		check(tag + ".held", paints > drawn and not apply.is_pressed() and presses.is_empty() and _local() and _safe(), true)
	_left(at, false)
	var expected := int(deliberate)
	check(tag + ".release", not apply.is_pressed() and presses.count("down") == expected
		and presses.count("apply") == expected and presses.count("up") == expected, true)
	check(tag + ".command", _added() if deliberate else (_local() and _safe()), true)
	await _settle()
	if id == "plain":
		await _picture("plan_entry_planner", apply)
	if not deliberate and (presses or requests):
		print(tag, " unexpected input ", presses, " requests ", requests, " schedule ", queue.snapshot())
	check(tag + ".settled", _added() if deliberate else (_local() and _safe()), true)
	await _return_to_pin(tag)


func _reopen() -> void:
	requests.clear()
	before = app.session.snapshot().duplicate(true)
	await _point(first)
	_left(first, true)
	_left(first, false)
	var draw := paints
	var opened := _local()
	_key_now(KEY_ESCAPE)
	check("plan_entry.early_close", opened and _map_ready() and _safe() and paints == draw, true)
	_key_now(KEY_N)
	await _settle()
	await _pad(JOY_BUTTON_B)
	check("plan_entry.ordinary", _local() and _safe() and not apply.disabled, true)
	await press(KEY_ESCAPE)
	await _settle()
	for i in 22:
		if plan.has_focus(true):
			break
		await press(KEY_TAB)
	check("plan_entry.focus", _map_ready() and plan.has_focus(true), true)
	await press(KEY_ENTER)
	check("plan_entry.keyboard", _local() and _safe(), true)
	await _pad(JOY_BUTTON_B)
	check("plan_entry.back", _map_ready() and plan.has_focus(true) and _safe(), true)
	await _pad(JOY_BUTTON_A)
	check("plan_entry.pad", _local() and _safe(), true)
	await press(KEY_ESCAPE)
	await _settle()
	check("plan_entry.exit", _map_ready() and _safe(), true)


func _align_plot(plot) -> void:
	var start := Vector2(590, 260)
	var shift := Vector2(plot.get_global_rect().end.x - 32 - face.get_center().x, 0)
	await _point(start)
	await _mouse(start, true)
	await _move(start + shift, shift)
	await _mouse(start + shift, false)
	await _settle()
	face = plan.get_global_rect()
	first = face.position + Vector2(1, floorf(face.size.y / 2))
	second = first - Vector2(2, 0)
	check("plan_entry.plot.map", _map_ready() and _safe() and face.has_point(first)
		and not face.has_point(second) and plot.get_global_rect().has_point(second)
		and queue.snapshot().nodes.is_empty() and queue.snapshot().previous.is_empty(), true)

	# Right-drag a visible coast sample in the warm planner under the second click.
	await press(KEY_N)
	await _settle()
	var sample := Vector2(236, 352)
	await _point(sample)
	check("plan_entry.plot.path", deck.pages.current == planner and not planner.has_burn_edit()
		and plot.is_visible_in_tree() and plot.probe and plot.probe.epoch_s != burn.epoch_s, true)
	var pan: Vector2 = plot.pan
	for down in [true, false]:
		var edge := InputEventMouseButton.new()
		edge.position = sample if down else second
		edge.button_index = MOUSE_BUTTON_RIGHT
		edge.button_mask = MOUSE_BUTTON_MASK_RIGHT if down else 0
		edge.pressed = down
		root.push_input(edge, true)
		if down:
			var drag := InputEventMouseMotion.new()
			drag.position = second
			drag.relative = second - sample
			drag.button_mask = MOUSE_BUTTON_MASK_RIGHT
			root.push_input(drag, true)
	await _point(second)
	check("plan_entry.plot.aligned", plot.pan == pan + (second - sample) and plot.probe
		and not planner.has_burn_edit() and _safe(), true)
	await press(KEY_ESCAPE)
	await _settle()


func _plot_trial() -> void:
	# The last visible Add was undone. Keep its real next ID and history.
	requests.clear()
	presses.clear()
	before = app.session.snapshot().duplicate(true)
	var plot = planner.plot
	await _align_plot(plot)
	await _point(first)
	await _mouse(first, true)
	check("plan_entry.plot.down", _map_ready() and _safe() and plan.is_pressed() and plan.is_hovered(), true)

	# No yield from Plan release through the next click. The plot reads raw input.
	var frame := Engine.get_process_frames()
	var drawn := paints
	_left(first, false)
	var draft: Dictionary = planner.editing
	var motion := InputEventMouseMotion.new()
	motion.position = second
	motion.relative = second - first
	root.push_input(motion, true)
	var at: Vector2 = second - plot.get_global_rect().position
	var near: Dictionary = plot.nearest(at)
	check("plan_entry.plot.open", _local() and _safe() and plot.is_visible_in_tree()
		and near and near.epoch_s > 366.0 and near.epoch_s != burn.epoch_s and not plot._knob(at), true)
	check("plan_entry.plot.hover", not near.is_empty() and plot.probe == near, true)
	_left(second, true)
	check("plan_entry.plot.capture", plot._held == MOUSE_BUTTON_NONE and _local() and _safe(), true)
	_left(second, false)
	check("plan_entry.plot.timing", Engine.get_process_frames() == frame and paints == drawn
		and plot._held == MOUSE_BUTTON_NONE and _safe(), true)
	var kept := _local() and is_same(draft, planner.editing)
	await _present()
	await _settle()
	check("plan_entry.plot.draft", kept and _local() and is_same(draft, planner.editing), true)

	# The displayed path can be resampled. Read the new hit at the very same pixel.
	await _point(second)
	var row := burn.duplicate()
	row.id = "draft"
	row.epoch_s = snappedf(plot.probe.get("epoch_s", -1.0), 0.001)
	check("plan_entry.plot.visible", paints > drawn and plot.probe == plot.nearest(at)
		and row.epoch_s > 366.0 and row.epoch_s != burn.epoch_s and _safe(), true)
	draft = planner.editing
	_left(second, true)
	var caught: bool = plot._held == MOUSE_BUTTON_LEFT
	_left(second, false)
	await _settle()
	check("plan_entry.plot.replace", caught and not is_same(draft, planner.editing) and planner.dirty
		and planner.selected_id == "" and planner.editing == row and planner.ui.read_edit() == row, true)
	check("plan_entry.plot.live", _safe() and presses.is_empty() and chart.pinned and chart.probe == pin
		and deck.pages.current == planner and plot._held == MOUSE_BUTTON_NONE, true)


func run() -> void:
	check("plan_entry.start", change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")), OK)
	await scene_changed
	await process_frame
	app = current_scene
	DirAccess.make_dir_recursive_absolute("res://reports")
	var ready := await _prepare()
	check("plan_entry.overlap", ready, true)
	if ready:
		for id in ["plain", "same", "double", "held"]:
			await _trial(id)
		await _reopen()
		await _trial("visible")
		await _trial("visible_double")
		await _plot_trial()
	print("DONE ", count)
	quit(1 if failed else 0)
