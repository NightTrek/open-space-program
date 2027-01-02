extends "res://tests/astrodynamics/atlas_occlusion.gd"
## Keep a stationary click attached to its visible burn or flight when
## input arrives between a forecast change and the next draw.


func _run() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = root.content_scale_size
	await _press_group([_frame_press, _command_press, _peer_press, _apsis_press, _disk_press, _reversal_press])
	check("press.commands", receipts, [])
	await _press_group([_diamond_press])
	check("diamond.commands", receipts, [])
	await _press_group([_live_diamond.bind(false), _live_diamond.bind(true)])
	await _press_group([_rim_press.bind("out", false), _rim_press.bind("in", false),
		_rim_press.bind("replace", false), _rim_press.bind("replace", true),
		_rim_press.bind("path", false), _rim_press.bind("path", true)])
	await _press_group([_zoom_press.bind(true), _zoom_press.bind(false)])
	print("DONE ", count)
	quit(1 if failed else 0)


func _press_group(cases: Array) -> void:
	for scenario: Callable in cases:
		atlas = Atlas.new()
		atlas.position = Vector2(0, 76)
		root.add_child(atlas)
		atlas.plan_requested.connect(func(_t, _p): receipts.append("plan"))
		atlas.proposal_requested.connect(func(_o): receipts.append("review"))
		atlas.advance.connect(func(_t): receipts.append("advance"))
		atlas.play_requested.connect(func(_p): receipts.append("play"))
		atlas.back.connect(func(): receipts.append("back"))
		await scenario.call()
		atlas.queue_free()
		await process_frame


func _only_burn() -> Dictionary:
	var burns: Array = atlas.marks.filter(func(m): return m.kind == "BURN")
	return burns.front() if burns.size() == 1 else {}


func _frame_wheel(aim: Vector2, key: MouseButton, held := true, factor := 1.0) -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.position = aim
		e.global_position = aim
		e.button_index = key
		e.factor = factor
		e.pressed = down
		e.shift_pressed = true
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
		root.push_input(e, true)


func _frame_key(code: Key) -> void:
	for down in [true, false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.unicode = code if down and code >= KEY_0 and code <= KEY_9 else 0
		key.pressed = down
		root.push_input(key, true)


func _tab_to_span(span: LineEdit) -> Array:
	var visited := []
	while not span.has_focus() and root.gui_get_focus_owner() not in visited:
		visited.append(root.gui_get_focus_owner())
		_frame_key(KEY_TAB)
		await process_frame
	return visited


# Cross the right edge by two pixels, below the drag threshold.
# Mouse up may carry the new position without a preceding motion.
func _caption_edges(box: Rect2, edges: Array, pin: Callable, prior: Array) -> void:
	var plot = atlas.plot
	var edge := Vector2(box.end.x, box.get_center().y).round()
	var selected := [true, 180.0, String.num(180.0, 4)]
	var now := [false, 0.0, String.num(0.0, 4)]
	for motion: bool in [false, true]:
		for route in [["enter", 1, -1, prior], ["leave", -1, 1, prior],
				["inside", -1, -3, selected], ["outside", 1, 3, now]]:
			var tag: String = "frame.edge." + route[0] + (".motion" if motion else ".direct")
			var start: Vector2 = edge + Vector2.RIGHT * route[1]
			var finish: Vector2 = edge + Vector2.RIGHT * route[2]
			await type_number("Time", "123")
			move(plot.global_position + start)
			await _settle()
			var mark := _only_burn()
			var owns := func(at: Vector2, inside: bool) -> bool:
				return plot._nearest(at) < 0.0 and box.has_point(at) == inside \
					and is_same(plot._ink.pick(at), mark if inside else null)
			edges.clear()
			button(plot.global_position + start, MOUSE_BUTTON_LEFT, true)
			var expected := [[true, start]]
			if motion:
				var event := InputEventMouseMotion.new()
				event.position = plot.global_position + finish
				event.global_position = event.position
				event.relative = finish - start
				event.button_mask = MOUSE_BUTTON_MASK_LEFT
				root.push_input(event, true)
				expected.append(finish)
			check(tag + ".held", _caption(mark) == box and mark.get("time_s") == 180.0 and pin.call() == prior
				and owns.call(start, route[1] < 0) and owns.call(finish, route[2] < 0)
				and plot._pressed == MOUSE_BUTTON_LEFT and not plot._moved and plot._start == start
				and plot._last == (finish if motion else start) and edges == expected, true)
			button(plot.global_position + finish, MOUSE_BUTTON_LEFT, false)
			var released: Array = pin.call()
			await _settle()
			check(tag + ".release", [released, pin.call(), edges, plot._pressed],
				[route[3], route[3], expected + [[false, finish]], MOUSE_BUTTON_NONE])


func _frame_press() -> void:
	var actor := vehicle(1750000.0, 0.0)
	var queue := Queue.new()
	var burn := {"epoch_s": 180.0, "forward_mps": 12.0, "outward_mps": 1.0, "normal_mps": 0.0}
	check("frame.order", queue.command(actor, "add", burn) and not queue.active(), true)
	var before := [actor.snapshot(), queue.snapshot()].duplicate(true)
	atlas.present(actor, [], 0.0, queue, false)
	await _settle()
	await click("Orbit")
	await click("ViewPlane")
	await type_number("Span", "183")
	await type_number("Time", "123")
	await _settle()
	var p = atlas.plot
	var ink = p._ink
	var box := _caption(_only_burn())
	check("frame.caption", box.has_area() and _only_burn().get("time_s") == 180.0, true)
	if not box.has_area():
		return
	var at := box.get_center().round()
	var aim: Vector2 = p.global_position + at
	var view := [p.basis, p._center.duplicate(), p.scale_px]
	var pin := func(): return [atlas.pinned, atlas.cursor_s, atlas.console.get_node("Time").text]
	await type_number("Span", "150")
	move(aim)
	await _settle()
	check("frame.blank", root.gui_get_hovered_control() == p and atlas.span_s == 150.0 and not _only_burn()
		and ink.pick(at) == null and p._nearest(at) < 0.0 and pin.call() == [true, 123.0, String.num(123.0, 4)], true)
	var paints := []
	var edges := []
	ink.draw.connect(func(): paints.append(atlas.span_s))
	p.gui_input.connect(func(e):
		if e is InputEventMouseMotion:
			edges.append(e.position)
		elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
			edges.append([e.pressed, e.position]))
	button(aim, MOUSE_BUTTON_LEFT, true)
	_frame_wheel(aim, MOUSE_BUTTON_WHEEL_UP)
	await _settle()
	var mark := _only_burn()
	check("frame.wide", paints.has(183.0) and atlas.span_s == 183.0 and _caption(mark) == box
		and is_same(ink.pick(at, false), mark) and p._pressed == MOUSE_BUTTON_LEFT and not p._moved, true)
	var stamp := [Engine.get_process_frames(), paints.size()]
	_frame_wheel(aim, MOUSE_BUTTON_WHEEL_DOWN)
	check("frame.restored", atlas.span_s == 150.0 and atlas.end_s == 150.0 and not _only_burn()
		and p._nearest(at) < 0.0 and is_same(ink.pick(at, false), mark) and pin.call() == [true, 123.0, String.num(123.0, 4)], true)
	button(aim, MOUSE_BUTTON_LEFT, false)
	check("frame.delivery", [Engine.get_process_frames(), paints.size()] == stamp and not p._pressed
		and edges == [[true, at], [false, at]], true)
	check("frame.release", pin.call(), [false, 0.0, String.num(0.0, 4)])
	await _settle()
	check("frame.stable", ink.pick(at) == null and pin.call() == [false, 0.0, String.num(0.0, 4)], true)
	# The same blank pixel becomes a burn label when Span is committed
	# from the keyboard. Reach the field without releasing the plot.
	var span: LineEdit = atlas.console.get_node("Span")
	var prior := [true, 123.0, String.num(123.0, 4)]
	for redraw: bool in [false, true]:
		var tag := "span.drawn" if redraw else "span.immediate"
		await type_number("Span", "150")
		await type_number("Time", "123")
		move(aim)
		await _settle()
		check(tag + ".blank", atlas.span_s == 150.0 and pin.call() == prior and not _only_burn()
			and ink.pick(at) == null and p._nearest(at) < 0.0 and root.gui_get_hovered_control() == p, true)
		edges.clear()
		button(aim, MOUSE_BUTTON_LEFT, true)
		var visited := await _tab_to_span(span)
		check(tag + ".focus", span.has_focus() and not visited.is_empty() and p._pressed == MOUSE_BUTTON_LEFT
			and span.text == String.num(150.0, 4) and edges == [[true, at]], true)
		if span.has_focus():
			span.select_all()
			for code in [KEY_1, KEY_8, KEY_3]:
				_frame_key(code)
		await _settle()
		check(tag + ".typed", span.text == "183" and atlas.span_s == 150.0 and pin.call() == prior, true)
		paints.clear()
		if span.has_focus():
			_frame_key(KEY_ENTER)
		mark = _only_burn()
		check(tag + ".commit", not span.has_focus() and atlas.span_s == 183.0 and atlas.end_s == 183.0
			and mark.get("time_s") == 180.0 and pin.call() == prior and paints.is_empty(), true)
		if redraw:
			await _settle()
		check(tag + ".held", p._pressed == MOUSE_BUTTON_LEFT and not p._moved and p._nearest(at) < 0.0
			and paints.has(183.0) == redraw and is_same(ink.pick(at, false), mark if redraw else null), true)
		button(aim, MOUSE_BUTTON_LEFT, false)
		var released: Array = pin.call()
		await _settle()
		check(tag + ".cancel", [released, pin.call(), edges, p._pressed],
			[prior, prior, [[true, at], [false, at]], MOUSE_BUTTON_NONE])
	# A click can commit a pending edit too. Hold the visible caption,
	# then use Shift-wheel to return to the original chart before release.
	for redraw: bool in [false, true]:
		var tag := "restore.drawn" if redraw else "restore.immediate"
		await type_number("Span", "183")
		await type_number("Time", "123")
		await click("Span")
		if span.has_focus():
			span.select_all()
			for code in [KEY_1, KEY_5, KEY_0]:
				_frame_key(code)
		move(aim)
		await _settle()
		mark = _only_burn()
		check(tag + ".pending", span.has_focus() and span.text == "150" and atlas.span_s == 183.0
			and mark.get("time_s") == 180.0 and is_same(ink.pick(at, false), mark)
			and root.gui_get_hovered_control() == p and pin.call() == prior, true)
		edges.clear()
		button(aim, MOUSE_BUTTON_LEFT, true)
		check(tag + ".blur", not span.has_focus() and atlas.span_s == 150.0 and not _only_burn()
			and is_same(ink.pick(at, false), mark) and pin.call() == prior, true)
		await _settle()
		check(tag + ".short", ink.pick(at) == null and p._nearest(at) < 0.0 and p._pressed == MOUSE_BUTTON_LEFT, true)
		paints.clear()
		_frame_wheel(aim, MOUSE_BUTTON_WHEEL_UP)
		if redraw:
			await _settle()
		mark = _only_burn()
		check(tag + ".wide", atlas.span_s == 183.0 and mark.get("time_s") == 180.0
			and p._nearest(at) < 0.0 and paints.has(183.0) == redraw and pin.call() == prior
			and is_same(ink.pick(at, false), mark if redraw else null), true)
		button(aim, MOUSE_BUTTON_LEFT, false)
		var released: Array = pin.call()
		await _settle()
		var selected := [true, 180.0, String.num(180.0, 4)]
		check(tag + ".pin", [released, pin.call(), edges, p._pressed],
			[selected, selected, [[true, at], [false, at]], MOUSE_BUTTON_NONE])
	await type_number("Span", "183")
	await _caption_edges(box, edges, pin, prior)
	for drift: int in [3, 4]:
		var tag := "frame.fresh%d" % drift
		await type_number("Time", "123")
		move(aim)
		await _settle()
		var end: Vector2 = at + Vector2.RIGHT * drift
		mark = _only_burn()
		check(tag + ".owner", pin.call() == [true, 123.0, String.num(123.0, 4)] and _caption(mark) == box and box.has_point(end)
			and is_same(ink.pick(end, false), mark) and p._nearest(end) < 0.0, true)
		edges.clear()
		button(aim, MOUSE_BUTTON_LEFT, true)
		button(p.global_position + end, MOUSE_BUTTON_LEFT, false)
		check(tag + ".edges", not p._pressed and edges == [[true, at], [false, end]], true)
		await _settle()
		check(tag + ".pin", pin.call(), [true, 180.0, String.num(180.0, 4)] if drift == 3 else [true, 123.0, String.num(123.0, 4)])
	# A fresh click can follow Shift-wheel in the same frame. The
	# caption is still on screen and the new window includes its order.
	await type_number("Time", "123")
	move(aim)
	await _settle()
	var painted := _only_burn()
	check("new_span.caption", is_same(ink.pick(at, false), painted) and _caption(painted) == box
		and painted.get("time_s") == 180.0 and pin.call() == prior and atlas.span_s == 183.0, true)
	edges.clear()
	paints.clear()
	_frame_wheel(aim, MOUSE_BUTTON_WHEEL_UP, false)
	mark = _only_burn()
	button(aim, MOUSE_BUTTON_LEFT, true)
	check("new_span.down", atlas.span_s == 183.0 * 1.22 and mark.get("time_s") == 180.0
		and not is_same(mark, painted) and is_same(ink.pick(at, false), painted)
		and p._nearest(at) < 0.0 and pin.call() == prior and p._pressed == MOUSE_BUTTON_LEFT, true)
	button(aim, MOUSE_BUTTON_LEFT, false)
	check("new_span.edges", paints.is_empty() and not p._pressed and edges == [[true, at], [false, at]], true)
	var result: Array = pin.call()
	await _settle()
	var burn_pin := [true, 180.0, String.num(180.0, 4)]
	check("new_span.pin", [result, pin.call()], [burn_pin, burn_pin])
	# The reverse order matters too. Shrink until the caption is gone,
	# restore the previous window and click before the paint catches up.
	for redraw: bool in [false, true]:
		var tag := "blank.drawn" if redraw else "blank.immediate"
		await type_number("Span", "183")
		await type_number("Time", "123")
		await _settle()
		check(tag + ".visible", _caption(_only_burn()) == box and is_same(ink.pick(at, false), _only_burn()), true)
		await type_number("Span", "150")
		move(aim)
		await _settle()
		check(tag + ".empty", atlas.span_s == 150.0 and not _only_burn() and ink.pick(at) == null
			and root.gui_get_hovered_control() == p and pin.call() == prior and p._nearest(at) < 0.0, true)
		edges.clear()
		paints.clear()
		_frame_wheel(aim, MOUSE_BUTTON_WHEEL_UP, false)
		button(aim, MOUSE_BUTTON_LEFT, true)
		mark = _only_burn()
		check(tag + ".down", atlas.span_s == 183.0 and mark.get("time_s") == 180.0 and ink.pick(at) == null
			and paints.is_empty() and p._pressed == MOUSE_BUTTON_LEFT and p._nearest(at) < 0.0, true)
		if redraw:
			await _settle()
		check(tag + ".held", paints.has(183.0) == redraw and pin.call() == prior
			and is_same(ink.pick(at, false), mark if redraw else null) and p._nearest(at) < 0.0, true)
		button(aim, MOUSE_BUTTON_LEFT, false)
		var empty: Array = pin.call()
		await _settle()
		var now := [false, 0.0, String.num(0.0, 4)]
		check(tag + ".release", [empty, pin.call(), edges, p._pressed],
			[now, now, [[true, at], [false, at]], MOUSE_BUTTON_NONE])
	check("frame.passive", before == [actor.snapshot(), queue.snapshot()] and not queue.active() and atlas.ship == actor
		and atlas.clock_s == 0.0 and atlas.selects_body("skein") and not atlas.running and not atlas.working()
		and view == [p.basis, p._center, p.scale_px] and receipts.is_empty(), true)


# Only the same saved order at the same epoch should pin its current countdown.
func _command_press() -> void:
	for mode in ["running", "pause", "replace", "retime"]:
		await _command_case(mode)


func _command_case(mode: String) -> void:
	var tag := "command." + mode
	var playing := mode in ["running", "pause"]
	var actor := vehicle(1750000.0, 0.0)
	var queue := Queue.new()
	var epoch := 15003.0 / 100.0 if playing else 150.0
	var burn := {"epoch_s": epoch, "forward_mps": 12.0, "outward_mps": 1.0, "normal_mps": 0.0}
	var added := queue.command(actor, "add", burn)
	var order := burn.duplicate()
	order.id = "node-1"
	var draft := queue.snapshot()
	atlas.present(actor, [], 0.0, queue, false)
	await _settle()
	await click("Orbit")
	await click("ViewPlane")
	await type_number("Span", "640")
	await click("Now")
	var ready := not playing or queue.advance_to_tick(actor, 1920, 0.0)
	atlas.present(actor, [], actor.solved_epoch_s(), queue, playing)
	await _settle()
	var plot = atlas.plot
	var view := func(): return [plot.basis, plot._center.duplicate(), plot.scale_px, atlas.focus_id, atlas.target_id]
	var before: Array = view.call()
	var old := _only_burn()
	var point := _caption(old).get_center().round()
	var aim: Vector2 = plot.global_position + point
	move(aim)
	await _settle()
	check(tag + ".start", added and ready and actor.state.hz == 120 and atlas.clock_s == (16.0 if playing else 0.0)
		and atlas.running == playing and atlas.span_s == 640.0 and atlas.reading.nodes == [order]
		and queue.snapshot() == draft and plot.burn_label == "Schedule" and old.get("time_s") == epoch - atlas.clock_s
		and _caption(old).has_point(point) and plot._nearest(point) < 0.0, true)
	var ship := actor.snapshot()
	button(aim, MOUSE_BUTTON_LEFT, true)
	check(tag + ".down", root.gui_get_hovered_control() == plot and plot._pressed == MOUSE_BUTTON_LEFT
		and plot._start == point and actor.snapshot() == ship and queue.snapshot() == draft, true)
	var drawn := []
	plot._ink.draw.connect(func(): drawn.append(true), CONNECT_ONE_SHOT)
	var changed := false
	if playing:
		changed = queue.advance_to_tick(actor, 1922, 0.0)
		ship = actor.snapshot()
		atlas.present(actor, [], actor.solved_epoch_s(), queue, true)
	elif mode == "replace":
		order.id = "node-2"
		changed = queue.command(actor, "replace", {"nodes": [burn]})
	else:
		order.epoch_s = 150.01
		changed = queue.command(actor, "edit", order)
	if mode != "running":
		atlas.present(actor, [], actor.solved_epoch_s(), queue, false)
	var schedule := queue.snapshot()
	# Reconstructing the saved epoch from this countdown loses one bit.
	var clock := 1922.0 / 120.0 if playing else 0.0
	var delay: float = order.epoch_s - clock
	var current := _only_burn()
	check(tag + ".current", changed and atlas.clock_s == clock and atlas.coast.elapsed_s == clock
		and atlas.running == (mode == "running") and atlas.reading.nodes == [order] and schedule.nodes == [order]
		and (not playing or (schedule == draft and clock + delay != epoch))
		and current.get("time_s") == delay and not is_same(old, current), true)
	# Release on the old paint for a pause or retime and on the new paint otherwise.
	var repaint := mode in ["running", "replace"]
	if repaint:
		await _settle()
	check(tag + ".held", drawn.size() == int(repaint) and view.call() == before and atlas.span_s == 640.0
		and is_same(plot._ink.pick(point, false), current if repaint else old) and plot._nearest(point) < 0.0
		and plot._pressed == MOUSE_BUTTON_LEFT and not plot._moved and not atlas.pinned and atlas.cursor_s == 0.0, true)
	button(aim, MOUSE_BUTTON_LEFT, false)
	check(tag + ".release", [plot._pressed, atlas.pinned, atlas.cursor_s, atlas.console.get_node("Time").text],
		[MOUSE_BUTTON_NONE, playing, delay if playing else 0.0, "134.0133" if playing else String.num(0.0, 4)])
	if not playing:
		await click("Now")
		await _settle()
		var fresh: Vector2 = plot.global_position + _caption(current).get_center().round()
		move(fresh)
		await _settle()
		var clear: bool = not atlas.pinned and atlas.cursor_s == 0.0 \
			and is_same(plot._ink.pick(fresh - plot.global_position, false), current)
		button(fresh, MOUSE_BUTTON_LEFT, true)
		button(fresh, MOUSE_BUTTON_LEFT, false)
		check(tag + ".fresh", clear and atlas.pinned and atlas.cursor_s == delay, true)
	await _settle()
	check(tag + ".passive", atlas.ship == actor and actor.snapshot() == ship and queue.snapshot() == schedule
		and atlas.clock_s == clock and not queue.active() and view.call() == before and receipts.is_empty(), true)


# Flight 43 changes list position or gives its slot and orbit to Flight 44.
# Hold the painted name through the fleet update, on either side of a redraw.
func _peer_press() -> void:
	var actor := vehicle(3000000.0, 0.0)
	var other := _stellar_peer([0.0, 1.1e10, -2.65e10])
	var orbit := [0.0, 4.2e9, -3.04e10]
	var original := _stellar_peer(orbit.duplicate())
	var twin := _stellar_peer(orbit.duplicate())
	check("peer.twins", other != null and original != null and twin != null and original != twin \
		and original.snapshot() == twin.snapshot(), true)
	if not other or not original or not twin:
		return
	var queue := Queue.new()
	var node := {"epoch_s": 90.0, "forward_mps": 1.0, "outward_mps": 0.0, "normal_mps": 0.0}
	check("peer.draft", queue.command(actor, "add", node), true)
	var state := func(): return [actor.snapshot(), other.snapshot(), original.snapshot(), twin.snapshot(), queue.snapshot()]
	var before: Array = state.call()
	var ids := {actor: 23, other: 41, original: 43}
	atlas.present(actor, [other, original], 0.0, queue, false, ids)
	await _settle()
	for id in ["System", "ViewPlane", "Now"]:
		await click(id)
	var plot = atlas.plot
	var view := func(): return [plot.basis, plot._center, plot.scale_px, atlas.focus_id, atlas.frame_mode, atlas.span_s]
	var camera: Array = view.call().duplicate(true)
	var result := func(): return [atlas.target_peer(), atlas.console.section, atlas.console.get_node("Destination").text]
	var passive := func(): return view.call() == camera and state.call() == before and atlas.ship == actor \
		and plot._ink._overview and atlas.frame_mode == "system" and atlas.reading.nodes.size() == 1 \
		and not queue.active() and not atlas.running and not atlas.working() and atlas.clock_s == 0.0 \
		and not atlas.pinned and atlas.cursor_s == 0.0 and receipts.is_empty()
	for phase: String in ["reorder", "retire"]:
		var swap := phase == "reorder"
		var fleet := [original, other] if swap else [other, twin]
		var numbers := ids if swap else {actor: 23, other: 41, twin: 44}
		for redraw: bool in [false, true]:
			var tag := "peer." + phase + (".drawn" if redraw else ".immediate")
			atlas.present(actor, [other, original], 0.0, queue, false, ids)
			atlas.choose_target(0)
			await click("Orbit")
			await _settle()
			var box := _caption(1)
			var point := box.get_center().round()
			var aim: Vector2 = plot.global_position + point
			move(aim)
			await _settle()
			check(tag + ".name", box.has_area() and _caption(1).has_point(point) and atlas.flight_number(1) == 43 \
				and is_same(plot._ink.pick(point, false), 1) and root.gui_get_hovered_control() == plot \
				and atlas.target_peer() == other and atlas.console.section == "Orbit" and passive.call(), true)
			button(aim, MOUSE_BUTTON_LEFT, true)
			var paints := []
			plot._ink.draw.connect(func(): paints.append(true), CONNECT_ONE_SHOT)
			atlas.present(actor, fleet, 0.0, queue, false, numbers)
			if redraw:
				await _settle()
			var index := 0 if swap and redraw else 1
			check(tag + ".held", paints.has(true) == redraw and atlas.peers == fleet and atlas.target_peer() == other \
				and plot._pressed == MOUSE_BUTTON_LEFT and plot._start == point and not plot._moved \
				and _caption(index).has_point(point) and is_same(plot._ink.pick(point, false), index), true)
			button(aim, MOUSE_BUTTON_LEFT, false)
			var expected := [original, "Target", "Flight 43   /   Dart"] if swap else [other, "Orbit", "Flight 41   /   Dart"]
			var released: bool = not plot._pressed and result.call() == expected
			await _settle()
			check(tag + ".identity", released and result.call() == expected, true)
			check(tag + ".passive", passive.call(), true)
			if not swap and redraw:
				# Start the fresh click from Flight 41 even on a failing build.
				atlas.choose_target(0)
				await click("Orbit")
				await _settle()
				move(aim)
				check("peer.fresh.name", atlas.target_peer() == other and atlas.flight_number(1) == 44 \
					and _caption(1).has_point(point) and is_same(plot._ink.pick(point, false), 1), true)
				button(aim, MOUSE_BUTTON_LEFT, true)
				button(aim, MOUSE_BUTTON_LEFT, false)
				await _settle()
				check("peer.fresh.target", result.call() == [twin, "Target", "Flight 44   /   Dart"] \
					and not plot._pressed and passive.call(), true)


# The AP badge stays under the pointer while its countdown changes across a pause.
func _apsis_press() -> void:
	var actor := vehicle(1750000.0, 0.0)
	var queue := Queue.new()
	var burn := {"epoch_s": 150.0, "forward_mps": 12.0, "outward_mps": 1.0, "normal_mps": 0.0}
	check("apsis.order", queue.command(actor, "add", burn) and not queue.active(), true)
	var draft := queue.snapshot()
	atlas.present(actor, [], 0.0, queue, false)
	await _settle()
	await click("Orbit")
	await click("ViewPlane")
	await type_number("Span", "2200")
	await click("Now")
	var plot = atlas.plot
	var center: Vector2 = plot.global_position + plot.size * 0.5
	for i in 2:
		button(center, MOUSE_BUTTON_WHEEL_DOWN, true)
		button(center, MOUSE_BUTTON_WHEEL_DOWN, false)
	var reached := queue.advance_to_tick(actor, 1920, 0.0)
	atlas.present(actor, [], actor.solved_epoch_s(), queue, true)
	await _settle()
	var apsis := func() -> Dictionary:
		var marks: Array = atlas.marks.filter(func(m): return m.kind == "AP" and m.time_s > 150.0)
		return marks.front() if marks.size() == 1 else {}
	var old: Dictionary = apsis.call()
	var box := _caption(old)
	check("apsis.start", reached and actor.state.hz == 120 and atlas.clock_s == 16.0 and atlas.running
		and atlas.span_s == 2200.0 and plot.burn_label == "Schedule" and box.has_area(), true)
	if not box.has_area():
		return
	var diamond: Vector2 = plot.project(old.position_m).round()
	var point := Vector2(box.position.x + 8 if box.end.x < diamond.x else box.end.x - 8, box.get_center().y).round()
	var aim: Vector2 = plot.global_position + point
	var owns := func(mark: Dictionary): return _caption(mark).has_point(point) and is_same(plot._ink.pick(point, false), mark) \
		and plot.project(mark.position_m).round() == diamond and plot._nearest(point) < 0.0
	move(aim)
	await _settle()
	button(aim, MOUSE_BUTTON_LEFT, true)
	check("apsis.down", owns.call(old) and plot._pressed == MOUSE_BUTTON_LEFT and plot._start == point and not atlas.pinned, true)
	var paints := []
	plot._ink.draw.connect(func(): paints.append([atlas.clock_s, atlas.running]), CONNECT_ONE_SHOT)
	var advanced := queue.advance_to_tick(actor, 1922, 0.0)
	var live := actor.snapshot()
	atlas.present(actor, [], actor.solved_epoch_s(), queue, true)
	var clock := 1922.0 / 120.0
	check("apsis.tick", advanced and atlas.running and atlas.clock_s == clock and paints.is_empty(), true)
	atlas.present(actor, [], actor.solved_epoch_s(), queue, false)
	await _settle()
	var current: Dictionary = apsis.call()
	var events: Array = atlas.prediction().events.filter(func(e): return e.kind == "AP" and e.time_s > 150.0)
	var delay: float = events[0].time_s if events.size() == 1 else -1.0
	check("apsis.held", paints == [[clock, false]] and plot._pressed == MOUSE_BUTTON_LEFT and not plot._moved
		and not atlas.pinned and atlas.cursor_s == 0.0 and owns.call(current) and current.time_s == delay and delay < old.time_s, true)
	var pin := func(): return [atlas.pinned, atlas.cursor_s, atlas.delay_s(), atlas.console.get_node("Time").text,
		atlas.console.get_node("Inspection").text]
	var expected := [true, delay, delay, String.num(delay, 4), "PIN    +%dm %02ds" % [floori(delay / 60.0), floori(delay) % 60]]
	button(aim, MOUSE_BUTTON_LEFT, false)
	check("apsis.pin", pin.call(), expected)
	await click("Now")
	move(aim)
	await _settle()
	check("apsis.reset", not atlas.pinned and atlas.cursor_s == 0.0 and owns.call(apsis.call()), true)
	button(aim, MOUSE_BUTTON_LEFT, true)
	button(aim, MOUSE_BUTTON_LEFT, false)
	check("apsis.fresh", pin.call(), expected)
	check("apsis.passive", not plot._pressed and not atlas.running and atlas.clock_s == clock
		and actor.snapshot() == live and queue.snapshot() == draft and receipts.is_empty(), true)


# Both disks share a point. Skein is in front until Vela has a visible
# name. A redraw during a stationary click must not change that priority.
func _disk_press() -> void:
	const Reference = preload("res://core/astrodynamics/reference.gd")
	var library := Library.new()
	library.example("dart")
	var actor := Craft.new()
	var pose := {"environment": Reference.System.environment("orra"), "position_m": [0.0, 770000.0, 0.0],
		"velocity_mps": [0.0, 0.0, -sqrt(7.0e11 / 770000.0)]}
	check("disk.craft", actor.configure(library.bench.resolved(), pose), true)
	actor.stage()
	actor.reference = Reference.new(420.0)
	var queue := Queue.new()
	var burn := {"epoch_s": 180.0, "forward_mps": 12.0, "outward_mps": 0.0, "normal_mps": 0.0}
	check("disk.order", queue.command(actor, "add", burn) and not queue.active(), true)
	var before := [actor.snapshot(), queue.snapshot()].duplicate(true)
	atlas.present(actor, [], 420.0, queue, false)
	await _settle()
	await type_number("Span", "6400.125")
	await type_number("Time", "420.125")
	var plot = atlas.plot
	var ink = plot._ink
	var at := Vector2(450, 112)
	var rim := Vector2(883, 18)
	var aim: Vector2 = plot.global_position + at
	var fit: Vector2 = atlas.console.get_node("Fit").get_global_rect().get_center()
	var camera := func(): return [plot.basis, plot._center.duplicate(), plot.scale_px, atlas.focus_id, atlas.frame_mode]
	var shared := func(p: Vector2):
		var bodies: Array = plot.bodies.filter(func(b): return b.at.round() == p)
		return bodies.map(func(b): return b.id) == ["vela", "skein"] and bodies[1].z > bodies[0].z \
			and bodies.all(func(b): return b.inside and b.epoch_s == 840.125) \
			and ink.pick(p, false) == null and plot._nearest(p) < 0.0
	var draws := []
	ink.draw.connect(func(): draws.append(camera.call()))
	for mode: String in ["immediate", "held", "fresh"]:
		var tag := "disk." + mode
		atlas.choose_target("orra")
		await click("Orbit")
		await click("System")
		await _settle()
		var fitted: Array = camera.call()
		check(tag + ".fitted", shared.call(at) and _caption("vela").has_area() and ink.pick(at) == "vela", true)
		# Under the compass, neither name fits. Restore Fit via its button.
		drag(plot.global_position + Vector2(230, 240), rim - at, MOUSE_BUTTON_LEFT)
		await _settle()
		await process_frame
		check(tag + ".rim", camera.call() != fitted and shared.call(rim) and ink.pick(rim) == "skein"
			and not ink._hits.any(func(h): return h.key is String and h.key in ["vela", "skein"]), true)
		move(fit)
		draws.clear()
		for down in [true, false]:
			button(fit, MOUSE_BUTTON_LEFT, down)
		move(aim)
		check(tag + ".fit", draws.is_empty() and camera.call() == fitted and shared.call(at)
			and root.gui_get_hovered_control() == plot and not plot._pressed, true)
		if mode == "fresh":
			await process_frame
		var expected := "vela" if mode == "fresh" else "skein"
		button(aim, MOUSE_BUTTON_LEFT, true)
		check(tag + ".down", draws.size() == int(mode == "fresh") and is_same(ink.pick(at), expected)
			and plot._pressed == MOUSE_BUTTON_LEFT and plot._start == at and atlas.selects_body("orra"), true)
		if mode == "held":
			await process_frame
		check(tag + ".held", draws == ([] if mode == "immediate" else [fitted]) and shared.call(at)
			and _caption("vela").has_area() == (mode != "immediate")
			and plot._pressed == MOUSE_BUTTON_LEFT and not plot._moved, true)
		button(aim, MOUSE_BUTTON_LEFT, false)
		var result: String = atlas.target_id
		await _settle()
		check(tag + ".selected", [result, atlas.target_id, atlas.console.section], [expected, expected, "Target"])
		check(tag + ".passive", not plot._pressed and camera.call() == fitted and atlas.pinned and atlas.cursor_s == 420.125
			and atlas.span_s == 6400.125 and atlas.ship == actor and atlas._queue == queue and not queue.active()
			and atlas.clock_s == 420.0 and not atlas.running and [actor.snapshot(), queue.snapshot()] == before, true)


func _reversal_chart(actor, queue, initial: float) -> void:
	atlas.present(actor, [], 0.0, queue, false)
	await _settle()
	await click("Orbit")
	await click("ViewPlane")
	await type_number("Span", str(int(initial)))
	await type_number("Time", "123")
	await _settle()


func _type_span(span: LineEdit, text: String) -> void:
	span.select_all()
	for letter in text:
		for down in [true, false]:
			var key := InputEventKey.new()
			key.keycode = letter.unicode_at(0)
			key.unicode = key.keycode if down else 0
			key.pressed = down
			root.push_input(key, true)


# At 640 s, Shift-wheel down then up ends one binary64 step higher.
# Only the original caption may survive that return. Typing the same final
# value is a deliberate change, and the extra instant can expose a new burn.
func _reversal_press() -> void:
	var paints := []
	atlas.plot._ink.draw.connect(func(): paints.append(atlas.span_s))
	for mode: String in ["wheel", "edit", "endpoint", "burst", "grouped", "hidden"]:
		for redraw: bool in [false, true]:
			await _reversal_case(mode, redraw, paints)


func _reversal_case(mode: String, redraw: bool, paints: Array) -> void:
	const EDIT := "640.0000000000001"
	var hidden := mode == "hidden"
	var initial := 160.0 if hidden else 640.0
	var adjacent := initial + pow(2.0, -45.0 if hidden else -43.0)
	var tag := "reverse." + mode + (".drawn" if redraw else ".immediate")
	var typed := mode == "edit"
	var endpoint := mode == "endpoint"
	var epoch := adjacent if endpoint else 150.0
	var actor := vehicle(1750000.0, 0.0)
	var queue := Queue.new()
	var burn := {"epoch_s": epoch, "forward_mps": 12.0, "outward_mps": 1.0, "normal_mps": 0.0}
	var added := queue.command(actor, "add", burn)
	var before := [actor.snapshot(), queue.snapshot()]
	await _reversal_chart(actor, queue, initial)
	var plot = atlas.plot
	var ink = plot._ink
	var view := [plot.basis, plot._center.duplicate(), plot.scale_px, atlas.focus_id, atlas.target_id]
	var span: LineEdit = atlas.console.get_node("Span")
	var old := _only_burn()
	var point := _caption(old).get_center().round()
	if endpoint:
		var end: Dictionary = atlas.coast.at(640.0, atlas.focus_id)
		if end:
			point = plot.project(end.position_m).round()
	if typed:
		await click("Span")
		_type_span(span, EDIT)
	var aim: Vector2 = plot.global_position + point
	move(aim)
	await _settle()
	await process_frame
	var pin := func(): return [atlas.pinned, atlas.cursor_s, atlas.console.get_node("Time").text]
	var prior := [true, 123.0, String.num(123.0, 4)]
	var nearest: float = plot._nearest(point)
	var source: bool = old.get("time_s") == epoch and is_same(ink.pick(point, false), old) and nearest < 0.0
	if endpoint:
		source = old.is_empty() and ink.pick(point, false) == null and nearest > 123.0 and nearest <= 640.0
	check(tag + ".start", added and source and root.gui_get_hovered_control() == plot and atlas.span_s == initial
		and atlas.end_s == initial and pin.call() == prior and span.has_focus() == typed and (not typed or span.text == EDIT), true)
	paints.clear()
	var frame := Engine.get_process_frames()
	button(aim, MOUSE_BUTTON_LEFT, true)
	if not typed:
		_frame_wheel(aim, MOUSE_BUTTON_WHEEL_DOWN)
	check(tag + ".down", not span.has_focus() and plot._pressed == MOUSE_BUTTON_LEFT and plot._start == point
		and atlas.span_s == (adjacent if typed else initial * (1.0 / 1.22)) and paints.is_empty(), true)
	var expected_paints := []
	if hidden:
		# At 160 s the shortened forecast no longer includes this burn.
		# Draw it before the return, then try both release timings.
		await process_frame
		expected_paints.append(initial * (1.0 / 1.22))
		check(tag + ".absent", _only_burn().is_empty() and ink.pick(point, false) == null
			and paints == expected_paints and pin.call() == prior and plot._pressed == MOUSE_BUTTON_LEFT, true)
	if mode == "grouped":
		# Two down, two up. The same net change can arrive in one burst.
		_frame_wheel(aim, MOUSE_BUTTON_WHEEL_DOWN)
		var lowest: float = atlas.span_s
		_frame_wheel(aim, MOUSE_BUTTON_WHEEL_UP)
		var first_step := 640.0 * (1.0 / 1.22)
		check(tag + ".middle", [lowest, atlas.span_s, paints.is_empty(), pin.call()],
			[first_step * (1.0 / 1.22), first_step * (1.0 / 1.22) * 1.22, true, prior])
	if not typed:
		_frame_wheel(aim, MOUSE_BUTTON_WHEEL_UP)
	if mode == "burst":
		# Both returns land on the same successor of 640, with no intervening draw.
		var first: float = atlas.span_s
		_frame_wheel(aim, MOUSE_BUTTON_WHEEL_DOWN)
		var shorter: float = atlas.span_s
		_frame_wheel(aim, MOUSE_BUTTON_WHEEL_UP)
		check(tag + ".returns", [first, shorter, atlas.span_s, paints.is_empty(), pin.call()],
			[adjacent, adjacent * (1.0 / 1.22), adjacent, true, prior])
	var mark := _only_burn()
	var visible: Variant = null if hidden else old
	if redraw:
		await process_frame
		expected_paints.append(adjacent)
		visible = mark
	var owns: bool = is_same(ink.pick(point, false), visible) and plot._nearest(point) < 0.0
	if endpoint:
		owns = mark.has("position_m") and ink.pick(point, false) == null and plot._nearest(point) == epoch \
			and plot.project(mark.position_m).round() == point
	check(tag + ".held", owns and not is_same(mark, old) and mark.get("time_s") == epoch and atlas.span_s == adjacent
		and atlas.end_s == adjacent and span.text == String.num(initial, 4) and pin.call() == prior and not plot._moved
		and plot._pressed == MOUSE_BUTTON_LEFT and paints == expected_paints, true)
	button(aim, MOUSE_BUTTON_LEFT, false)
	var released: Array = pin.call()
	var timely: bool = Engine.get_process_frames() - frame == expected_paints.size() and not plot._pressed
	await _settle()
	var selected := [true, epoch, String.num(epoch, 4)]
	var expected := selected if mode in ["wheel", "burst", "grouped", "hidden"] else prior
	check(tag + ".release", [timely, released, pin.call()], [true, expected, expected])
	if endpoint:
		button(aim, MOUSE_BUTTON_LEFT, true)
		button(aim, MOUSE_BUTTON_LEFT, false)
		check(tag + ".fresh", pin.call(), selected)
	check(tag + ".passive", atlas.ship == actor and before == [actor.snapshot(), queue.snapshot()]
		and not queue.active() and not atlas.running and atlas.clock_s == 0.0 and atlas.span_s == adjacent
		and view == [plot.basis, plot._center, plot.scale_px, atlas.focus_id, atlas.target_id] and receipts.is_empty(), true)


# At 160 s, opposite half steps restore the exact span. Whole steps
# restore the display but end one binary64 step above the original.
func _diamond_press() -> void:
	var paints := []
	atlas.plot._ink.draw.connect(func(): paints.append(atlas.span_s))
	for mode: String in ["half", "replace", "whole", "resubmit"]:
		for redraw: bool in [false, true]:
			await _diamond_case(mode, redraw, paints)


func _diamond_case(mode: String, redraw: bool, paints: Array) -> void:
	var tag := "diamond." + mode + (".drawn" if redraw else ".immediate")
	var half := mode in ["half", "replace"]
	var factor := 0.5 if half else 1.0
	var short := 160.0 * pow(1.22, -factor)
	var restored := 160.0 if half else 160.0 + pow(2.0, -45.0)
	var actor := vehicle(1750000.0, 0.0)
	var queue := Queue.new()
	var burn := {"epoch_s": 150.0, "forward_mps": 12.0, "outward_mps": 1.0, "normal_mps": 0.0}
	var added := queue.command(actor, "add", burn)
	var ship := actor.snapshot()
	var draft := queue.snapshot()
	var order := burn.duplicate()
	order.id = "node-1"
	await _reversal_chart(actor, queue, 160.0)
	var plot = atlas.plot
	var ink = plot._ink
	var view := [plot.basis, plot._center.duplicate(), plot.scale_px, atlas.focus_id, atlas.target_id]
	var pin := func(): return [atlas.pinned, atlas.cursor_s, atlas.delay_s(), atlas.console.get_node("Time").text]
	var prior := [true, 123.0, 123.0, String.num(123.0, 4)]
	var selected := [true, 150.0, 150.0, String.num(150.0, 4)]
	var old := _only_burn()
	var center: Vector2 = plot.project(old.position_m) if old else Vector2.ZERO
	var at := center.round()
	var aim: Vector2 = plot.global_position + at
	var painted := func(): return ink._symbols.filter(func(s): return s[0] == center and s[1] == 5.0).size() == 1
	var bare := func(): return ink.pick(at) == null and plot._nearest(at) == 150.0 \
		and not ink._labels.any(func(box): return box.has_point(at)) \
		and not ink._symbols.any(func(s): return s != [center, 5.0] and at.distance_to(s[0]) <= s[1])
	var held := func(): return plot._pressed == MOUSE_BUTTON_LEFT and plot._start == at and not plot._moved \
		and root.gui_get_hovered_control() == plot and pin.call() == prior
	move(aim)
	await _settle()
	await process_frame
	check(tag + ".start", added and draft.nodes == [order] and atlas.reading.nodes == draft.nodes
		and old.get("time_s") == 150.0 and old.get("burn_index") == 0 and not old.has("title")
		and atlas.marks.all(func(m): return is_same(m, old) or plot.project(m.position_m).distance_to(at) > 5.0)
		and painted.call() and bare.call() and pin.call() == prior and atlas.span_s == 160.0
		and atlas.end_s == 160.0 and atlas.clock_s == 0.0 and root.gui_get_hovered_control() == plot, true)
	paints.clear()
	button(aim, MOUSE_BUTTON_LEFT, true)
	_frame_wheel(aim, MOUSE_BUTTON_WHEEL_DOWN, true, factor)
	check(tag + ".short", held.call() and paints.is_empty() and atlas.span_s == short and atlas.end_s == short
		and not atlas.marks.any(func(m): return m.kind == "BURN") and painted.call(), true)
	await process_frame
	check(tag + ".absent", paints == [short] and held.call() and not painted.call() and plot._nearest(at) != 150.0, true)
	if mode == "resubmit":
		# Enter the exact shortened value via Tab while still holding the plot.
		const SHORT_TEXT := "131.14754098360658"
		var span: LineEdit = atlas.console.get_node("Span")
		var previous = atlas.coast
		await _tab_to_span(span)
		if span.has_focus():
			_type_span(span, SHORT_TEXT)
			await _settle()
		check(tag + ".typed", span.has_focus() and span.text == SHORT_TEXT and held.call() and atlas.coast == previous, true)
		if span.has_focus():
			_frame_key(KEY_ENTER)
		check(tag + ".edit", not span.has_focus() and atlas.coast != previous and atlas.span_s == short and held.call(), true)
	paints.clear()
	var frame := Engine.get_process_frames()
	_frame_wheel(aim, MOUSE_BUTTON_WHEEL_UP, true, factor)
	var returned := _only_burn()
	check(tag + ".restored", returned == old and not is_same(returned, old) and atlas.span_s == restored
		and atlas.end_s == restored and held.call() and queue.snapshot() == draft and paints.is_empty(), true)
	if mode == "replace":
		# Keep the epoch, components and projected pixel. Only the ID changes.
		var changed := queue.command(actor, "replace", {"nodes": [burn]})
		atlas.present(actor, [], 0.0, queue, false)
		order.id = "node-2"
		draft.previous.append(draft.nodes)
		draft.nodes = [order]
		draft.next = 3
		check(tag + ".order", changed and queue.snapshot() == draft and atlas.reading.nodes == draft.nodes
			and not is_same(_only_burn(), returned), true)
	if redraw:
		await process_frame
	check(tag + ".held", held.call() and _only_burn() == old and plot._nearest(at) == 150.0
		and ink.pick(at, false) == null and painted.call() == redraw and (not redraw or bare.call())
		and paints == ([restored] if redraw else []) and atlas.span_s == restored and atlas.clock_s == 0.0, true)
	button(aim, MOUSE_BUTTON_LEFT, false)
	var released: Array = pin.call()
	var timely: bool = not plot._pressed and Engine.get_process_frames() == frame + int(redraw)
	await _settle()
	var goal := prior if mode in ["replace", "resubmit"] else selected
	check(tag + ".release", [timely, released, pin.call()], [true, goal, goal])
	await type_number("Time", "123")
	move(aim)
	await _settle()
	var ready: bool = pin.call() == prior and _only_burn() == old and bare.call() and painted.call()
	button(aim, MOUSE_BUTTON_LEFT, true)
	button(aim, MOUSE_BUTTON_LEFT, false)
	var fresh: Array = pin.call()
	await _settle()
	check(tag + ".fresh", [ready, fresh, pin.call()], [true, selected, selected])
	check(tag + ".passive", not plot._pressed and atlas.ship == actor and actor.snapshot() == ship
		and queue.snapshot() == draft and atlas.reading.nodes == draft.nodes and not queue.active()
		and not atlas.running and atlas.clock_s == 0.0 and atlas.end_s == restored
		and atlas.span_s == restored and view == [plot.basis, plot._center, plot.scale_px, atlas.focus_id, atlas.target_id], true)


# One order survives a live update. Release on the old local paint and
# on the new All worlds paint, where a planet also owns the same pixel.
func _live_diamond(stellar: bool) -> void:
	const Reference = preload("res://core/astrodynamics/reference.gd")
	var tag := "live.stellar" if stellar else "live.local"
	var actor := vehicle(1750000.0, 0.0)
	var launch := 420.0 if stellar else 0.0
	if stellar:
		actor.reference = Reference.new(launch)
	var queue := Queue.new()
	var epoch := 15003.0 / 100.0
	var burn := {"epoch_s": epoch, "forward_mps": 12.0, "outward_mps": 1.0, "normal_mps": 0.0}
	var added := queue.command(actor, "add", burn)
	var order := burn.duplicate()
	order.id = "node-1"
	var draft := queue.snapshot()
	var ready := queue.advance_to_tick(actor, 1920, 0.0)
	var ship := actor.snapshot()
	atlas.present(actor, [], actor.solved_epoch_s(), queue, true)
	await _settle()
	await click("Orbit")
	if stellar:
		await click("System")
	else:
		await click("ViewPlane")
		await type_number("Span", "640")
	await type_number("Time", "123")
	await _settle()
	var plot = atlas.plot
	var ink = plot._ink
	var view := func(): return [plot.basis, plot._center.duplicate(), plot.scale_px, atlas.focus_id,
		atlas.frame_mode, atlas.target_id, atlas.console.section]
	var before: Array = view.call()
	var span: float = atlas.span_s
	var old := _only_burn()
	var at: Vector2 = plot.project(old.position_m).round() if old else (plot.size * 0.5).round()
	var aim: Vector2 = plot.global_position + at
	var pin := func(): return [atlas.pinned, atlas.cursor_s, atlas.delay_s(), atlas.console.get_node("Time").text]
	var prior := [true, 123.0, 123.0, String.num(123.0, 4)]
	var owns := func(mark: Dictionary, painted: Dictionary):
		if not mark or not painted or mark.has("title") or mark.burn_index != 0:
			return false
		var offset: Vector2 = (plot.project(mark.position_m) - at).abs()
		return offset.x + offset.y <= 5.0 and ink._overview == stellar and ink.pick(at, false) == null \
			and ink._symbols.has([plot.project(painted.position_m), 6.0 if stellar else 5.0]) \
			and plot._nearest(at) == mark.time_s and (not stellar or (ink.diamond_time(at) == mark.time_s \
			and ink.pick(at) in ["vela", "skein"] and plot.bodies.any(func(b): return b.id == "vela" and b.at.distance_to(at) < 3.4)))
	move(aim)
	await _settle()
	await process_frame
	check(tag + ".start", added and ready and actor.state.hz == 120 and actor.state.tick == 1920
		and draft.nodes == [order] and atlas.reading.nodes == [order] and atlas.clock_s == launch + 16.0
		and atlas.running and plot.burn_label == "Schedule" and old.get("time_s") == epoch - 16.0
		and (not atlas._manual_span if stellar else span == 640.0) and pin.call() == prior, true)
	check(tag + ".owner", root.gui_get_hovered_control() == plot and owns.call(old, old), true)
	button(aim, MOUSE_BUTTON_LEFT, true)
	check(tag + ".down", plot._start == at and plot._pressed == MOUSE_BUTTON_LEFT and pin.call() == prior
		and actor.snapshot() == ship and queue.snapshot() == draft, true)
	var paints := []
	ink.draw.connect(func(): paints.append(atlas.clock_s), CONNECT_ONE_SHOT)
	var frame := Engine.get_process_frames()
	var advanced := queue.advance_to_tick(actor, 1922, 0.0)
	ship = actor.snapshot()
	atlas.present(actor, [], actor.solved_epoch_s(), queue, true)
	var age := 1922.0 / 120.0
	var delay := epoch - age
	var current := _only_burn()
	check(tag + ".tick", advanced and actor.state.tick == 1922 and atlas.clock_s == launch + age
		and atlas.coast.elapsed_s == age and atlas.coast.pending_s == 0.0 and age + delay != epoch
		and current.get("time_s") == delay and not is_same(old, current) and atlas.reading.nodes == [order]
		and (atlas.span_s != span) == stellar and atlas.running and paints.is_empty(), true)
	if stellar:
		await process_frame
	check(tag + ".held", paints == ([launch + age] if stellar else []) and view.call() == before
		and plot._pressed == MOUSE_BUTTON_LEFT and not plot._moved and pin.call() == prior
		and owns.call(current, current if stellar else old), true)
	button(aim, MOUSE_BUTTON_LEFT, false)
	var selected := [true, delay, delay, "134.0133"]
	check(tag + ".release", [Engine.get_process_frames() - frame, plot._pressed, pin.call()],
		[int(stellar), MOUSE_BUTTON_NONE, selected])
	await _settle()
	check(tag + ".settled", [pin.call(), atlas.console.get_node("Inspection").text, view.call()],
		[selected, "PIN    +2m 14s", before])
	check(tag + ".passive", atlas.running and atlas.clock_s == launch + age and atlas.ship == actor
		and actor.snapshot() == ship and queue.snapshot() == draft and not queue.active()
		and atlas.reading.nodes == [order] and receipts.is_empty(), true)


# Both sides of the painted edge can still resolve to one order.
# Also press after restoring the span while the shorter path is visible.
func _rim_press(mode: String, redraw: bool) -> void:
	var tag := "rim." + mode + (".drawn" if redraw else ".immediate")
	var path := mode == "path"
	var replace := mode == "replace"
	var actor := vehicle(1750000.0, 0.0)
	var queue := Queue.new()
	var burn := {"epoch_s": 150.0, "forward_mps": 12.0, "outward_mps": 1.0, "normal_mps": 0.0}
	var added := queue.command(actor, "add", burn)
	var order := burn.duplicate()
	order.id = "node-1"
	var ship := actor.snapshot()
	var draft := queue.snapshot()
	await _reversal_chart(actor, queue, 160.0)
	var plot = atlas.plot
	var ink = plot._ink
	var view := [plot.basis, plot._center.duplicate(), plot.scale_px, atlas.focus_id, atlas.target_id]
	var old := _only_burn()
	var center: Vector2 = plot.project(old.position_m) if old else Vector2.ZERO
	var inner := center.round() + Vector2(3, 0)
	var outer := center.round() + Vector2(6, 0)
	var start := center.round() if path else (inner if mode == "out" else outer)
	var finish := inner if mode == "in" else (center.round() if path else outer)
	var aim: Vector2 = plot.global_position + start
	var pin := func(): return [atlas.pinned, atlas.cursor_s, atlas.delay_s(), atlas.console.get_node("Time").text]
	var prior := [true, 123.0, 123.0, String.num(123.0, 4)]
	var painted := func(): return ink._symbols.count([center, 5.0]) == 1
	var owns := func(p: Vector2): return ink.pick(p) == null and plot._nearest(p) == 150.0 \
		and not ink._labels.any(func(box): return box.has_point(p)) \
		and atlas.marks.all(func(m): return m.kind == "BURN" or plot.project(m.position_m).distance_to(p) >= 12.0)
	move(aim)
	await _settle()
	await process_frame
	check(tag + ".start", added and draft.nodes == [order] and atlas.reading.nodes == draft.nodes
		and old.get("time_s") == 150.0 and not old.has("title") and painted.call() and not ink._overview
		and owns.call(start) and owns.call(finish) and pin.call() == prior and atlas.span_s == 160.0
		and (inner - center).abs().dot(Vector2.ONE) <= 5.0 and (outer - center).abs().dot(Vector2.ONE) > 5.0, true)
	var paints := []
	ink.draw.connect(func(): paints.append(atlas.span_s))
	var restored := 160.0
	if path:
		var short := 160.0 * (1.0 / 1.22)
		_frame_wheel(aim, MOUSE_BUTTON_WHEEL_DOWN, false)
		await process_frame
		check(tag + ".short", paints == [short] and atlas.end_s == short and not plot._pressed and not painted.call()
			and atlas.marks.all(func(m): return m.kind != "BURN" and plot.project(m.position_m).distance_to(start) >= 12.0)
			and atlas.rows.any(func(row): return row.role == "coast" and row.points.size() > 1 \
				and row.points.back().time_s == short and plot.project(row.points.back().position_m).distance_to(start) < 12.0)
			and ink.pick(start) == null and plot._nearest(start) == short and pin.call() == prior, true)
		paints.clear()
		_frame_wheel(aim, MOUSE_BUTTON_WHEEL_UP, false)
		restored += pow(2.0, -45.0)
	var frame := Engine.get_process_frames()
	button(aim, MOUSE_BUTTON_LEFT, true)
	check(tag + ".down", paints.is_empty() and painted.call() == (not path) and atlas.span_s == restored
		and plot._pressed == MOUSE_BUTTON_LEFT and plot._start == start and root.gui_get_hovered_control() == plot
		and pin.call() == prior and _only_burn() == old and owns.call(start), true)
	if replace:
		var changed := queue.command(actor, "replace", {"nodes": [burn]})
		atlas.present(actor, [], 0.0, queue, false)
		order.id = "node-2"
		draft.previous.append(draft.nodes)
		draft.nodes = [order]
		draft.next = 3
		check(tag + ".order", changed and not is_same(_only_burn(), old) and queue.snapshot() == draft
			and atlas.reading.nodes == [order], true)
	if redraw:
		await process_frame
	if start != finish:
		var motion := InputEventMouseMotion.new()
		motion.position = plot.global_position + finish
		motion.global_position = motion.position
		motion.relative = finish - start
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT
		root.push_input(motion, true)
	check(tag + ".held", paints == ([restored] if redraw else []) and painted.call() == (not path or redraw)
		and plot._pressed == MOUSE_BUTTON_LEFT and plot._last == finish and not plot._moved and pin.call() == prior
		and _only_burn() == old and owns.call(start) and owns.call(finish), true)
	button(plot.global_position + finish, MOUSE_BUTTON_LEFT, false)
	var released: Array = pin.call()
	var timely: bool = not plot._pressed and Engine.get_process_frames() == frame + int(redraw)
	await _settle()
	var goal := prior if path or replace else [true, 150.0, 150.0, String.num(150.0, 4)]
	check(tag + ".release", [timely, released, pin.call()], [true, goal, goal])
	check(tag + ".passive", atlas.ship == actor and actor.snapshot() == ship and queue.snapshot() == draft
		and atlas.reading.nodes == [order] and not queue.active() and not atlas.running and atlas.clock_s == 0.0
		and atlas.span_s == restored and atlas.end_s == restored and receipts.is_empty()
		and view == [plot.basis, plot._center, plot.scale_px, atlas.focus_id, atlas.target_id], true)


# A zoom about the burn keeps it under the pointer. Press before
# repaint and release after a replacement or a round trip in Span.
func _zoom_press(replace: bool) -> void:
	var tag := "zoom.replace" if replace else "zoom.restore"
	var actor := vehicle(1750000.0, 0.0)
	var queue := Queue.new()
	var burn := {"epoch_s": 150.0, "forward_mps": 12.0, "outward_mps": 1.0, "normal_mps": 0.0}
	var added := queue.command(actor, "add", burn)
	var draft := queue.snapshot()
	var ship := actor.snapshot()
	await _reversal_chart(actor, queue, 160.0)
	var plot = atlas.plot
	var old := _only_burn()
	var at: Vector2 = plot.project(old.position_m).round() if old else Vector2.ZERO
	var aim: Vector2 = plot.global_position + at
	var pin := func(): return [atlas.pinned, atlas.cursor_s, atlas.delay_s(), atlas.console.get_node("Time").text]
	var prior := [true, 123.0, 123.0, String.num(123.0, 4)]
	var held := func(): return plot._pressed == MOUSE_BUTTON_LEFT and plot._start == at and not plot._moved and pin.call() == prior
	var bare := func(eta: float):
		var mark := _only_burn()
		return mark.get("time_s") == eta and plot.project(mark.position_m).round() == at and plot._nearest(at) == eta \
			and plot._ink.pick(at) == null and plot._ink._symbols.has([plot.project(mark.position_m), 5.0])
	move(aim)
	await process_frame
	var scale: float = plot.scale_px
	var paints := []
	plot._ink.draw.connect(func(): paints.append(atlas.span_s))
	check(tag + ".start", added and draft.nodes.size() == 1 and draft.nodes[0].id == "node-1" and bare.call(150.0), true)
	for down in [true, false]:
		button(aim, MOUSE_BUTTON_WHEEL_DOWN, down)
	button(aim, MOUSE_BUTTON_LEFT, true)
	var view := func(): return [plot.basis, plot._center.duplicate(), plot.scale_px, atlas.focus_id, atlas.target_id]
	var zoom: Array = view.call()
	check(tag + ".down", paints.is_empty() and held.call() and plot.scale_px == scale * pow(1.22, -1.0)
		and plot._nearest(at) == 150.0 and root.gui_get_hovered_control() == plot, true)
	await process_frame
	check(tag + ".drawn", paints == [160.0] and held.call() and bare.call(150.0) and atlas.reading.nodes == draft.nodes, true)
	var span := 160.0 if replace else 160.0 + pow(2.0, -45.0)
	if replace:
		var revised := burn.duplicate()
		revised.epoch_s = 150.01
		var changed := queue.command(actor, "replace", {"nodes": [revised]})
		atlas.present(actor, [], 0.0, queue, false)
		draft.previous.append(draft.nodes)
		revised.id = "node-2"
		draft.nodes = [revised]
		draft.next = 3
		check(tag + ".order", changed and queue.snapshot() == draft and atlas.reading.nodes == draft.nodes, true)
	else:
		_frame_wheel(aim, MOUSE_BUTTON_WHEEL_DOWN)
		await process_frame
		check(tag + ".short", paints == [160.0, 160.0 * (1.0 / 1.22)] and held.call()
			and not atlas.marks.any(func(m): return m.kind == "BURN") and plot._nearest(at) != 150.0, true)
		_frame_wheel(aim, MOUSE_BUTTON_WHEEL_UP)
	await process_frame
	check(tag + ".held", held.call() and view.call() == zoom and bare.call(150.01 if replace else 150.0)
		and atlas.span_s == span and atlas.reading.nodes == draft.nodes
		and paints.size() == (2 if replace else 3) and paints.back() == span and not is_same(_only_burn(), old), true)
	button(aim, MOUSE_BUTTON_LEFT, false)
	var released: Array = pin.call()
	await _settle()
	var goal := prior if replace else [true, 150.0, 150.0, String.num(150.0, 4)]
	check(tag + ".release", [plot._pressed, released, pin.call()], [MOUSE_BUTTON_NONE, goal, goal])
	check(tag + ".passive", actor.snapshot() == ship and queue.snapshot() == draft and atlas.reading.nodes == draft.nodes
		and not queue.active() and atlas.ship == actor and not atlas.running and atlas.clock_s == 0.0
		and atlas.end_s == span and view.call() == zoom and receipts.is_empty(), true)
