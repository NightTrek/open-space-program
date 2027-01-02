extends "res://tests/cruise_day.gd"
## Start with the workshop rocket. Select one timed escape, approve the
## measured command list and resume a live correction on the stellar leg.
const DESK := "Range/Atlas/Routes/"


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	failed = failed or not ok
	count += 1
	print("CASE ", JSON.stringify({"id": "VOYAGE." + id, "ok": ok, "actual": actual, "expected": expected}))


func inspect(tag: String) -> void:
	await super.inspect("parking_" + tag)


func run() -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://parking-day.json"
	root.add_child(app)
	await process_frame
	match OS.get_cmdline_user_args()[0]:
		"parking_find": await _compare()
		"parking_depart": await _escape()
		"parking_hover": await _parking_hover()
		"parking_live":
			await _course_correction()
			if not failed:
				await _after_correction()
		"parking_arrive": await _park()
		_: check("unknown_phase", false, true)
	print("DONE ", count)
	quit(1 if failed else 0)


func _compare() -> void:
	await _lift()
	if failed or not await _chart("departure") or not await _target_orra():
		return
	var before := line.snapshot()
	await click(PANEL + "Transfer")
	check("board.available", app.get_node(PANEL + "Compare").disabled, false)
	if failed:
		return
	await click(PANEL + "Compare")
	var routes = deck.get_node_or_null("Atlas/Routes")
	check("board.open", routes and routes.is_visible_in_tree(), true)
	if not routes:
		return
	var locked := true
	while routes.working():
		locked = locked and routes.get_node("Preview").disabled and routes.get_node("Grid/Cell17").disabled
		await process_frame
	check("board.unfinished", locked, true)
	check("board.valid", routes.selection != null and routes.result != null, true)
	if not routes.selection:
		print(routes.get_node("Notice").text)
		return
	check("board.min", routes.selection == routes.result.selected, true)
	check("board.fares", routes.result.attempted, 70)
	var cell: Button = routes.get_node("Grid/Cell31")
	check("board.reachable", cell.disabled, false)
	if cell.disabled:
		return
	await click(DESK + "Grid/Cell31")
	var selected = routes.selection
	check("board.choice", selected == cell.get_meta("candidate"), true)
	check("board.three", absf(selected.required_mps - selected.departure_mps - selected.correction_mps - selected.capture_mps) < 1e-5, true)
	check("board.time", selected.capture_s > selected.encounter_s and selected.encounter_s > selected.escape_s, true)
	check("board.coast", absf(selected.encounter_s - selected.escape_s - selected.duration_s) < 0.0001, true)
	check("board.budget", selected.deficit_mps, 0.0)
	check("board.passive", line.snapshot() == before, true)
	print("Departure ", selected.departure_s, ", coast ", selected.duration_s, " s. Estimate ", selected.required_mps,
		" m/s for three burns. Paths ", routes.result.candidates.size())
	await inspect("compare")
	await click(DESK + "Preview")
	check("trial.show", atlas.solution.get("ok", false), true)
	if not atlas.solution:
		print(atlas.warning)
		return
	check("trial.nodes", atlas.solution.nodes.size(), 3)
	check("trial.estimate", atlas.solution.finite, false)
	check("trial.frames", atlas.proposed.burns.map(func(b): return b.primary), ["vela", "star", "orra"])
	check("trial.exit", absf(atlas.solution.escape_s - 420.0 - selected.escape_s) < 1e-7, true)
	check("trial.entry", absf(atlas.solution.encounter_s - 420.0 - selected.encounter_s) < 1e-7, true)
	check("trial.capture", absf(atlas.solution.arrival_s - 420.0 - selected.capture_s) < 1e-7, true)
	check("trial.departure", absf(atlas.solution.nodes.front().epoch_s - 420.0 - selected.departure_s) < 1e-7, true)
	await click(PANEL + "Refine")
	while atlas.working():
		await process_frame
	var offer: Dictionary = atlas.solution.duplicate(true)
	check("trial.rehearsed", offer.get("finite", false), true)
	if not offer.get("finite", false):
		print(atlas.warning)
		return
	check("trial.scored", offer.has("capture_search"), true)
	if not offer.has("capture_search"):
		return
	var record: Dictionary = offer.capture_search
	check("trial.physical", offer.firings.size(), 3)
	check("trial.limit", offer.converged, true)
	check("trial.improvement", record.improved and record.selected_scale > 0.0, true)
	check("trial.error", offer.distance_m < record.baseline.distance_m, true)
	check("trial.inertia", offer.speed_mps <= 0.02 and offer.distance_m <= 50.0, true)
	check("trial.feedback", app.get_node(PANEL + "Refine").text, "Rehearsed")
	check("trial.control", line.snapshot() == before, true)
	print("Capture improved ", record.baseline.distance_m, " → ", offer.distance_m, " m, ", offer.speed_mps,
		" m/s, used ", offer.fuel_kg, " kg, with scale ", record.selected_scale)
	await inspect("arrival")
	await click(PANEL + "Review")
	planner = deck.get_node_or_null("Planner")
	await _wait()
	check("plan.review", planner and planner.visible and not atlas.visible, true)
	check("plan.complete", planner and planner.proposed().size() == 3, true)
	if not planner or planner.proposed().size() != 3:
		return
	check("plan.measured", planner.trace.get("measured", false), true)
	check("plan.unchanged", before == line.snapshot(), true)
	await _desk("UsePair")
	check("plan.passive", line.burns().active(), false)
	for i in 3:
		check("plan.time.%d" % i, planner.reading.nodes[i].epoch_s, offer.nodes[i].epoch_s)
	await _desk("Arm")
	check("plan.armed", line.burns().active(), true)
	var file := FileAccess.open(CRUISE, FileAccess.WRITE)
	file.store_string(JSON.stringify({"start_kg": line.active().state.fuel_kg, "cost": offer.fuel_kg,
		"end": offer.arrival_s, "pe": offer.periapsis_m, "ap": offer.apoapsis_m,
		"escape": offer.escape_s, "correction": offer.nodes[1].epoch_s, "arrival": offer.encounter_s}, "", true, true))
	file.close()
	await click("Nav/Save")


# Keep the under-power checkpoint for parking_arrive. Continue this flight
# in memory and stop midway between two ticks, as the range clock can.
func _after_correction() -> void:
	var saved := FileAccess.get_sha256(app.slot + ".workshop")
	var ship = line.active()
	var live: Dictionary = line.burns().view(ship)
	var tick: int = ship.state.tick + 600 * ship.state.hz
	var finish: float = (tick + 0.5) / ship.state.hz
	await _desk("Return")
	await _advance(String.num(finish - line.clock_s, 10))
	var orders: Dictionary = line.burns().view(ship)
	check("name.stop", absf(line.clock_s - finish) < 1e-7 and ship.state.tick == tick and ship.state.thrust_n == 0.0
		and line.active() == ship and deck.rate == 0.0 and not deck.busy(), true)
	check("name.correction", live.active_id == "node-2" and live.history.size() == 1 and live.nodes.size() == 2
		and orders.history.size() == 2 and orders.history[0] == live.history[0]
		and orders.history[1].id == "node-2" and orders.history[1].outcome == "Maneuver complete"
		and orders.armed and orders.active_id == "node-3" and orders.nodes == [live.nodes[1]], true)
	var before: Dictionary = app.session.snapshot().duplicate(true)
	if not await _chart("name"):
		return
	var commands := _track_commands()
	if not await _target_orra():
		return
	await click(PANEL + "System")
	await click(PANEL + "ViewPlane")
	await process_frame
	var plot = atlas.plot
	var camera := [plot.basis, plot.scale_px, plot.project(System.F.ZERO)]
	var epoch: float = atlas.coast.world_s
	check("name.system", atlas.primary == "star" and atlas.focus_id == "star" and atlas.frame_mode == "system"
		and atlas.solution.is_empty() and plot.burn_label == "Schedule" and atlas.console.section == "Orbit"
		and atlas.proposed.burns.size() == 1 and atlas.proposed.burns[0].id == "node-3", true)
	var at: Vector2 = plot.project(System.state("orra", epoch).position_m)
	var worlds: Array = plot.bodies.filter(func(body): return body.id == "orra")
	check("name.orra", atlas.selects_body("orra") and not atlas.pinned and atlas.cursor_s == 0.0
		and worlds.size() == 1 and worlds[0].inside and worlds[0].frame == "star"
		and worlds[0].epoch_s == epoch and worlds[0].at == at
		and epoch < line.clock_s and absf(epoch - ship.solved_epoch_s()) < 1e-7 and is_same(plot._ink.pick(at), "orra")
		and (plot.global_position + at).distance_to(Vector2(520, 573)) < 1.0, true)
	var now: Vector2 = plot.project(ship.state.position_m)
	var burns: Array = atlas.marks.filter(func(mark): return mark.kind == "BURN")
	var symbols := [[now, 14.0]]
	for burn in burns:
		symbols.append([plot.project(burn.position_m), 6.0])
	check("name.context", burns.size() == 1 and plot._ink.diamond_time(symbols[1][0]) == burns[0].time_s
		and plot._ink._leaders.any(func(link): return link[0] == now)
		and atlas.rows.any(func(path): return path.role == "coast" and path.points.size() > 1)
		and atlas.rows.any(func(path): return path.role == "plan" and path.points.size() > 1)
		and _badge("star").has_area() and _badge("vela").has_area() and _badge("BURN").has_area(), true)
	var box := _badge("orra")
	var links: Array = plot._ink._leaders.filter(func(link): return link[0] == at)
	check("name.badge", links.size() == 1 and _clear_name(box, at, links[0][1], symbols), true)
	await inspect("orra_name")
	if DisplayServer.get_name() != "headless":
		var image := root.get_texture().get_image()
		var center: Vector2 = plot.global_position + at
		check("name.reticle", [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT].all(func(dir):
			return _amber(image, Rect2i(Vector2i(center + dir * 9) - Vector2i.ONE, Vector2i(3, 3)))), true)
		check("name.ink", await _orra_ink(image, box), true)
		# Sample away from the reticle and badge border. The thin leader is translucent.
		check("name.leader", links.size() == 1 and [0.4, 0.5, 0.6, 0.8].all(func(t):
			var point: Vector2 = plot.global_position + at.lerp(links[0][1], t)
			return _amber(image, Rect2i(Vector2i(point) - Vector2i.ONE, Vector2i(3, 3)), 0.23)), true)
	check("name.pointer", await _pick_name(box), true)
	check("name.passive", deck.pages.current == atlas and atlas.selects_body("orra") and not atlas.pinned and atlas.cursor_s == 0.0
		and atlas.focus_id == "star" and atlas.frame_mode == "system" and atlas.solution.is_empty() and plot.burn_label == "Schedule"
		and camera == [plot.basis, plot.scale_px, plot.project(System.F.ZERO)] and atlas.clock_s == line.clock_s and commands.is_empty()
		and line.active() == ship and atlas.ship == ship and line.control_owner() == "burn" and app.session.snapshot() == before
		and deck.rate == 0.0 and not deck.busy() and not saved.is_empty() and FileAccess.get_sha256(app.slot + ".workshop") == saved, true)


# Only a unique named hit counts. A nearby world disk or path cannot stand in for it.
func _badge(id: String) -> Rect2:
	var box := Rect2()
	for hit in atlas.plot._ink._hits:
		var name: String = hit.key.kind if hit.key is Dictionary else str(hit.key)
		if name == id:
			if box.has_area() or atlas.plot._ink._labels.count(hit.rect) != 1 \
					or not is_same(atlas.plot._ink.pick(hit.rect.get_center(), false), hit.key):
				return Rect2()
			box = hit.rect
	return box


func _through(a: Vector2, b: Vector2, box: Rect2) -> bool:
	if box.has_point(a) or box.has_point(b):
		return true
	var corners := [box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y)]
	for i in 4:
		if Geometry2D.segment_intersects_segment(a, b, corners[i - 1], corners[i]) != null:
			return true
	return false


func _clear_name(box: Rect2, at: Vector2, tip: Vector2, symbols: Array) -> bool:
	var plot = atlas.plot
	var word := ThemeDB.fallback_font.get_string_size("Orra", HORIZONTAL_ALIGNMENT_LEFT, -1, 13)
	if box.size.x < word.x + 17 or box.size.y < word.y or not Rect2(Vector2.ZERO, plot.size).grow(-6).encloses(box):
		return false
	if not box.grow(0.5).has_point(tip) or _through(at, tip, box.grow(-0.5)) or box.grow(10).has_point(at):
		return false
	# The reserved rectangles include the frame, compass and bottom legend.
	for other in plot._ink._labels:
		if other != box and (other.grow(3).intersects(box) or _through(at, tip, other.grow(2))):
			return false
	for link in plot._ink._leaders:
		if link[0] != at and (_through(link[0], link[1], box.grow(2))
				or Geometry2D.segment_intersects_segment(at, tip, link[0], link[1]) != null):
			return false
	for body in plot.bodies:
		if body.id != "orra":
			symbols.append([body.at, maxf(10.0, body.radius)])
	for symbol in symbols:
		var p: Vector2 = symbol[0]
		if box.grow(maxf(10.0, symbol[1])).has_point(p):
			return false
		if Geometry2D.get_closest_point_to_segment(p, at, tip).distance_to(p) < symbol[1]:
			return false
	for path in atlas.rows:
		for i in range(1, path.points.size()):
			if _through(plot.project(path.points[i - 1].position_m), plot.project(path.points[i].position_m), box.grow(2)):
				return false
	return true


func _amber(image: Image, rect: Rect2i, minimum := 0.51) -> bool:
	if not rect.has_area() or not Rect2i(Vector2i.ZERO, image.get_size()).encloses(rect):
		return false
	for x in range(rect.position.x, rect.end.x):
		for y in range(rect.position.y, rect.end.y):
			var pixel := image.get_pixel(x, y)
			if pixel.r > pixel.b and pixel.get_luminance() > minimum:
				return true
	return false


# Independently rasterize the word at the same fractional pixel offset.
# Check both halves against the expected strokes, ignoring antialiased edges.
func _orra_ink(image: Image, box: Rect2) -> bool:
	if not box.has_area():
		return false
	var origin: Vector2 = atlas.plot.global_position + box.position
	var area := Rect2i(Vector2i(origin.floor()), Vector2i(box.size.ceil()))
	if not Rect2i(Vector2i.ZERO, image.get_size()).encloses(area):
		return false
	var sample := SubViewport.new()
	sample.size = area.size
	sample.transparent_bg = true
	sample.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var ink := Control.new()
	ink.size = box.size
	var baseline := origin - origin.floor() + Vector2(8, 16)
	ink.draw.connect(func(): ink.draw_string(ThemeDB.fallback_font, baseline, "Orra", HORIZONTAL_ALIGNMENT_LEFT, -1, 13))
	sample.add_child(ink)
	root.add_child(sample)
	await process_frame
	await RenderingServer.frame_post_draw
	var mask := sample.get_texture().get_image()
	sample.free()
	var strokes := [0, 0]
	for y in range(4, area.size.y - 4):
		for x in range(4, area.size.x - 4):
			var alpha := mask.get_pixel(x, y).a
			var pixel := image.get_pixelv(area.position + Vector2i(x, y))
			var amber := pixel.r > pixel.b and pixel.get_luminance() > 0.51
			if alpha >= 0.9:
				if not amber or pixel.r <= pixel.g or pixel.g <= pixel.b:
					return false
				strokes[int(x >= area.size.x * 0.5)] += 1
			elif alpha == 0.0 and amber:
				return false
	return strokes[0] > 0 and strokes[1] > 0


func _pick_name(box: Rect2) -> bool:
	if not box.has_area():
		return false
	var at := box.get_center().round()
	await _plot_pointer(at)
	if root.gui_get_hovered_control() != atlas.plot or _badge("orra") != box or not is_same(atlas.plot._ink.pick(at, false), "orra") \
			or atlas.console.section != "Orbit":
		return false
	for down in [true, false]:
		await _plot_pointer(at, MOUSE_BUTTON_LEFT, down, 1)
	return atlas.console.section == "Target"


func _track_commands() -> Array:
	var commands := []
	atlas.advance.connect(func(_delay): commands.append("advance"))
	atlas.play_requested.connect(func(_play): commands.append("play"))
	atlas.plan_requested.connect(func(_epoch, _peer): commands.append("plan"))
	atlas.proposal_requested.connect(func(_offer): commands.append("review"))
	return commands


# Reopen the same departure in a new process. Leave it intact for parking_live.
func _parking_hover() -> void:
	var inputs := [app.slot, app.slot + ".workshop", CRUISE]
	var saved := inputs.map(func(path): return FileAccess.get_sha256(path))
	if not await _restore("hover"):
		return
	var ship = line.active()
	var before: Dictionary = app.session.snapshot().duplicate(true)
	var orders: Dictionary = line.burns().snapshot().duplicate(true)
	check("hover.departure", ship.state.name == "Spire" and line.clock_s == ceilf(_numbers().escape + 3600.0)
		and line.control_owner() == "burn" and orders.nodes.size() == 2, true)
	if not await _chart("hover"):
		return
	var commands := _track_commands()
	if not await _target_orra():
		return
	await click(PANEL + "Target")
	await _hold_across_fit()
	var plot = atlas.plot
	var clear := Vector2(106, 88)
	var scale := await _hover_pose(clear)
	var context := _hover_context()
	check("hover.view", atlas.primary == "star" and atlas.focus_id == "star" and atlas.frame_mode == "system"
		and plot._ink._overview and not plot._ink._distant and plot.burn_label == "Schedule"
		and plot.project(System.F.ZERO) == plot.size * 0.5 and absf(plot.scale_px / scale * 1.22 * 1.22 - 1.0) < 1e-10
		and plot._nearest(clear) < 0.0 and _hover_state("orra", 0.0, false), true)

	# Exiting the name onto the exposed path must still preview the route.
	var box := _badge("vela")
	await _zoom_over_name(box)
	await click(PANEL + "Now")
	await _hover_pose(clear)
	check("hover.reset", _hover_state("orra", 0.0, false) and _hover_context() == context
		and _badge("vela") == box, true)

	# The route crosses the lower edge of Vela's name. Aim just outside it.
	var point := box.end.round() + Vector2(-7, 2)
	check("hover.edge", box.has_area() and not box.has_point(point) and box.grow(2.5).has_point(point)
		and plot._ink.pick(point) == null and not plot._ink._labels.any(func(r): return r.has_point(point))
		and not atlas.marks.any(func(m): return plot.project(m.position_m).distance_to(point) < 12.0), true)
	var delay: float = plot._nearest(point)
	await _plot_pointer(box.get_center().round())
	await _plot_pointer(point)
	check("hover.path", delay > 0.0 and plot._ink.pick(point) == null and root.gui_get_hovered_control() == plot
		and _hover_state("orra", delay, false), true)
	await _plot_pointer(clear)
	check("hover.clear", _hover_state("orra", 0.0, false) and _badge("vela") == box, true)
	await _plot_pointer(point)
	for down in [true, false]:
		await _plot_pointer(point, MOUSE_BUTTON_LEFT, down)
	check("hover.path_pin", _hover_state("orra", delay, true) and _hover_context() == context, true)
	await click(PANEL + "Now")
	await _choose_vela("hover.now", 0.0, false, context)

	for mode in ["preview", "pin"]:
		var tag: String = "hover." + mode
		await click(PANEL + "Now")
		var picker: OptionButton = app.get_node(PANEL + "Destination")
		await click(PANEL + "Destination")
		var menu := picker.get_popup()
		var opened := menu.visible
		if opened:
			for i in menu.item_count:
				var index := menu.get_focused_item()
				if index >= 0 and is_same(picker.get_item_metadata(index), "orra"):
					break
				await press(KEY_DOWN)
			await press(KEY_ENTER)
		var marks: Array = atlas.marks.filter(func(m): return m.kind == "BURN" and m.burn_index == 0)
		var aim: Vector2 = plot.project(marks[0].position_m).round() if marks.size() == 1 else clear
		var eta: float = marks[0].time_s if marks.size() == 1 else -1.0
		check(tag + ".correction", opened and not menu.visible and _hover_state("orra", 0.0, false) and eta > 0.0
			and absf(atlas.coast.elapsed_s + eta - _numbers().correction) < 1e-5
			and plot._ink.diamond_time(aim) == eta and plot._ink.pick(aim, false) == null, true)
		await _plot_pointer(aim)
		check(tag + ".seed", root.gui_get_hovered_control() == plot and _hover_state("orra", eta, false), true)
		if mode == "pin" and eta > 0.0:
			for down in [true, false]:
				await _plot_pointer(aim, MOUSE_BUTTON_LEFT, down)
		await _choose_vela(tag, eta, mode == "pin", context)

	await click(PANEL + "Now")
	check("hover.passive", deck.pages.current == atlas and _hover_state("vela", 0.0, false)
		and _hover_context() == context and commands.is_empty()
		and app.session.line == line and atlas.ship == ship and line.active() == ship and line.control_owner() == "burn"
		and atlas.clock_s == line.clock_s and app.session.snapshot() == before and line.burns().snapshot() == orders
		and deck.rate == 0.0 and not deck.busy(), true)
	check("hover.inputs", not saved.has("") and inputs.map(func(path): return FileAccess.get_sha256(path)) == saved, true)


func _hover_pose(clear: Vector2) -> float:
	for id in ["System", "ViewPlane"]:
		await click(PANEL + id)
	var plot = atlas.plot
	var scale: float = plot.scale_px
	for tick in 2:
		for down in [true, false]:
			await _plot_pointer(plot.size * 0.5, MOUSE_BUTTON_WHEEL_DOWN, down)
	await _plot_pointer(clear)
	return scale


# Zoom five steps about a point that places the correction diamond
# under the old Vela label. Move there before the first new draw.
func _zoom_over_name(box: Rect2) -> void:
	var plot = atlas.plot
	var pivot := Vector2(506, 55)
	var aim := box.get_center().round()
	await _plot_pointer(pivot)
	var named := is_same(plot._ink.pick(aim, false), "vela")
	var drawn := []
	plot._ink.draw.connect(func(): drawn.append(true), CONNECT_ONE_SHOT)
	for down in [true, false]:
		await _plot_pointer(pivot, MOUSE_BUTTON_WHEEL_DOWN, down, 0, 5.0)
	var correction: float = plot._ink.diamond_time(aim)
	check("hover.zoom", named and _hover_state("orra", 0.0, false) and correction > 0.0
		and absf(atlas.coast.elapsed_s + correction - _numbers().correction) < 1e-5, true)
	await _plot_pointer(aim, MOUSE_BUTTON_NONE, false, 0)
	check("hover.fresh", drawn.is_empty() and _hover_state("orra", correction, false), true)
	await process_frame
	await process_frame
	check("hover.redrawn", drawn == [true] and plot._ink.pick(aim, false) == null
		and plot._ink.diamond_time(aim) == correction and _hover_state("orra", correction, false), true)


func _hover_context() -> Array:
	var plot = atlas.plot
	return [plot.basis, plot.scale_px, plot.project(System.F.ZERO), atlas.focus_id, atlas.frame_mode,
		atlas.span_s, atlas.end_s, line.clock_s, atlas.clock_s, line.active(), line.control_owner()]


func _plot_pointer(p: Vector2, button := MOUSE_BUTTON_NONE, down := false, frames := 2, factor := 1.0) -> void:
	var event: InputEventMouse = InputEventMouseMotion.new()
	if button != MOUSE_BUTTON_NONE:
		var edge := InputEventMouseButton.new()
		edge.button_index = button
		edge.pressed = down
		edge.factor = factor
		edge.button_mask = MOUSE_BUTTON_MASK_LEFT if down and button == MOUSE_BUTTON_LEFT else 0
		event = edge
	event.position = atlas.plot.global_position + p
	event.global_position = event.position
	root.push_input(event, true)
	for i in frames:
		await process_frame


func _hover_state(id: String, eta: float, locked: bool) -> bool:
	const Titles = preload("res://client/projection/legend.gd")
	var picker: OptionButton = app.get_node(PANEL + "Destination")
	var time: LineEdit = app.get_node(PANEL + "Time")
	var readout: Label = app.get_node(PANEL + "Inspection")
	var mode := "PIN" if locked else ("PREVIEW" if eta > 0.0 else "NOW")
	return atlas.console.section == "Target" and atlas.selects_body(id) and picker.is_visible_in_tree() \
		and picker.selected >= 0 and is_same(picker.get_item_metadata(picker.selected), id) \
		and atlas.cursor_s == eta and atlas.pinned == locked and time.is_visible_in_tree() and time.text == String.num(eta, 4) \
		and readout.is_visible_in_tree() and readout.text == mode + "    " + Titles.delay(eta)


func _choose_vela(tag: String, eta: float, locked: bool, context: Array) -> void:
	var plot = atlas.plot
	var box := _badge("vela")
	var p := box.get_center().round()
	var at: Vector2 = plot.project(System.state("vela", atlas.coast.world_s + eta, "star").position_m)
	var word := ThemeDB.fallback_font.get_string_size("Vela", HORIZONTAL_ALIGNMENT_LEFT, -1, 13)
	var owns := func(): return _badge("vela") == box and box.has_point(p) and is_same(plot._ink.pick(p, false), "vela")
	check(tag + ".aim", owns.call() and box.size == Vector2(word.x + 17, 23)
		and _hover_state("orra", eta, locked) and maxf(0.0, plot._nearest(p)) != eta
		and plot._ink._leaders.any(func(link): return link[0] == at and box.grow(0.5).has_point(link[1])), true)
	# Never re-aim after hover. A moving caption leaves the same pixel over the route.
	await _plot_pointer(p)
	check(tag + ".motion", root.gui_get_hovered_control() == plot and not plot._pressed and owns.call()
		and _hover_state("orra", eta, locked) and _hover_context() == context, true)
	if tag == "hover.now":
		await _vela_frame("vela_hover", box, false)
	if box.has_area():
		await _plot_pointer(p, MOUSE_BUTTON_LEFT, true)
	check(tag + ".down", plot._pressed == MOUSE_BUTTON_LEFT and plot._start == p and not plot._moved
		and owns.call() and _hover_state("orra", eta, locked) and _hover_context() == context, true)
	if box.has_area():
		await _plot_pointer(p, MOUSE_BUTTON_LEFT, false)
	check(tag + ".up", not plot._pressed and _hover_state("vela", eta, locked) and _hover_context() == context, true)
	if tag == "hover.now":
		await _vela_frame("vela_target", _badge("vela"), true)


# Look inside both halves of the lettering, clear of the border and leader.
func _vela_frame(tag: String, box: Rect2, selected: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await inspect(tag)
	var image := root.get_texture().get_image()
	var origin: Vector2 = atlas.plot.global_position + box.position
	var strokes := [0, 0]
	for y in range(ceili(origin.y + 4), floori(origin.y + 18)):
		for x in range(ceili(origin.x + 7), floori(origin.x + box.size.x - 7)):
			var pixel := image.get_pixel(x, y)
			if pixel.get_luminance() > 0.45 and (pixel.r > pixel.b if selected else pixel.b > pixel.r):
				strokes[int(x >= origin.x + box.size.x * 0.5)] += 1
	check("hover." + tag + ".ink", image.get_size() == Vector2i(1280, 800) and strokes[0] >= 4 and strokes[1] >= 4, true)


func _hold_across_fit() -> void:
	await click(PANEL + "System")
	await process_frame
	var plot = atlas.plot
	var ink = plot._ink
	var forecast = atlas.prediction()
	var orders: Dictionary = line.burns().view(line.active()).duplicate(true)
	var times: Array = forecast.events.filter(func(e): return e.kind == "BURN").map(func(e): return e.time_s)
	check("hold.schedule", root.get_visible_rect().size == Vector2(1280, 800) and atlas.frame_mode == "system"
		and atlas.focus_id == "star" and forecast == atlas.proposed and plot.burn_label == "Schedule"
		and orders.armed and orders.active_id == "node-2" and orders.nodes.size() == 2 and forecast.pending_s == 0.0
		and forecast.burns.map(func(b): return b.id) == ["node-2", "node-3"] and times.size() == 2
		and [0, 1].all(func(i): return absf(forecast.elapsed_s + times[i] - orders.nodes[i].epoch_s) < 1e-7), true)
	if times.size() != 2:
		return
	var fitted := _hover_context()
	var start: Vector2 = Vector2(804, 353) - plot.global_position
	var delta := Vector2(-220, -55)
	var aim: Vector2 = Vector2(294, 479) - plot.global_position
	var diamond := func(i: int):
		var marks: Array = atlas.marks.filter(func(m): return m.kind == "BURN" and m.burn_index == i)
		return marks.size() == 1 and marks[0].time_s == times[i] and plot.project(marks[0].position_m).round() == aim \
			and ink.diamond_time(aim) == times[i] and ink.pick(aim, false) == null
	for waited in [false, true]:
		var tag := "hold.drawn." if waited else "hold.immediate."
		check(tag + "start", _hover_context() == fitted and _hover_state("orra", 0.0, false) and diamond.call(1), true)
		await _pan_plot(start, delta)
		check(tag + "pan", not plot._pressed and plot.project(System.F.ZERO).round() == fitted[2] + delta
			and _hover_state("orra", 0.0, false) and diamond.call(0), true)
		await _plot_pointer(aim)
		var edges := []
		var record := func(e: InputEvent):
			if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
				edges.append([e.position, e.pressed])
		plot.gui_input.connect(record)
		await _plot_pointer(aim, MOUSE_BUTTON_LEFT, true)
		check(tag + "down", root.gui_get_hovered_control() == plot and plot._pressed == MOUSE_BUTTON_LEFT
			and plot._start == aim and not plot._moved and diamond.call(0) and _hover_state("orra", times[0], false)
			and app.get_node(PANEL + "Inspection").text == "PREVIEW    +49.11 d", true)
		var draws := []
		ink.draw.connect(func(): draws.append(_hover_context()), CONNECT_ONE_SHOT)
		_fit_plot_now()
		if waited:
			await process_frame
			await process_frame
		check(tag + "fit", draws == ([fitted] if waited else []) and _hover_context() == fitted
			and edges == [[aim, true]] and diamond.call(1) and _hover_state("orra", times[0], false), true)
		await _plot_pointer(aim, MOUSE_BUTTON_LEFT, false, 0)
		plot.gui_input.disconnect(record)
		var released := [atlas.cursor_s, atlas.pinned]
		await process_frame
		await process_frame
		check(tag + "release", edges == [[aim, true], [aim, false]] and not plot._pressed
			and draws == [fitted] and _hover_context() == fitted, true)
		check(tag + "cancel", [released, _hover_state("orra", times[0], false)], [[times[0], false], true])
		# Reset even after a wrong pin so a fresh press has to earn its own selection.
		await click(PANEL + "Now")
		check(tag + "reset", _hover_state("orra", 0.0, false) and diamond.call(1), true)
		await _plot_pointer(aim)
		check(tag + "preview", _hover_state("orra", times[1], false) and diamond.call(1), true)
		for down in [true, false]:
			await _plot_pointer(aim, MOUSE_BUTTON_LEFT, down)
		check(tag + "capture", _hover_state("orra", times[1], true) and atlas.delay_s() == times[1]
			and app.get_node(PANEL + "Inspection").text == "PIN    +99.86 d", true)
		await click(PANEL + "Now")
		check(tag + "restored", _hover_state("orra", 0.0, false) and _hover_context() == fitted
			and atlas.prediction() == forecast and atlas.reading == orders and line.burns().view(line.active()) == orders, true)

	# Reproject before mouse-down. Fit replaces the correction diamond with
	# capture at the same pixel. Zoom about that pixel keeps the correction.
	var center := func(i: int) -> Vector2:
		for mark: Dictionary in atlas.marks:
			if mark.kind == "BURN" and not mark.has("title") and mark.burn_index == i and mark.time_s == times[i]:
				return plot.project(mark.position_m)
		return Vector2.INF
	var painted := func(at: Vector2): return ink._overview and ink._symbols.has([at, 6.0])
	for zoom: bool in [false, true]:
		var index := 0 if zoom else 1
		for waited: bool in [false, true]:
			var tag := "preclick.%s.%s." % ["zoom" if zoom else "fit", "drawn" if waited else "immediate"]
			await _pan_plot(start, delta)
			await _plot_pointer(aim)
			var old: Vector2 = center.call(0)
			check(tag + "preview", not plot._pressed and root.gui_get_hovered_control() == plot
				and orders.nodes.map(func(n): return n.id) == ["node-2", "node-3"] and atlas.reading == orders
				and plot.project(System.F.ZERO).round() == fitted[2] + delta and diamond.call(0)
				and painted.call(old) and _hover_state("orra", times[0], false), true)

			var draws := []
			var edges := []
			var record := func(e: InputEvent):
				if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
					edges.append([e.position, e.pressed, int(e.button_mask)])
			plot.gui_input.connect(record)
			ink.draw.connect(func(): draws.append(_hover_context()), CONNECT_ONE_SHOT)
			if zoom:
				for down in [true, false]:
					await _plot_pointer(aim, MOUSE_BUTTON_WHEEL_DOWN, down, 0)
			else:
				_fit_plot_now()
			var context := _hover_context()
			var live: Vector2 = center.call(index)
			var changed: bool = plot.scale_px == fitted[1] * pow(1.22, -1.0) if zoom else context == fitted
			await _plot_pointer(aim, MOUSE_BUTTON_LEFT, true, 0)
			check(tag + "down", changed and draws.is_empty() and edges == [[aim, true, 1]]
				and plot._pressed == MOUSE_BUTTON_LEFT and plot._start == aim and not plot._moved
				and painted.call(old) and diamond.call(index) and _hover_state("orra", times[0], false), true)
			if waited:
				await process_frame
				await process_frame
			check(tag + "held", draws == ([context] if waited else []) and painted.call(live if waited else old)
				and _hover_context() == context and diamond.call(index) and plot._pressed == MOUSE_BUTTON_LEFT
				and plot._last == aim and not plot._moved and _hover_state("orra", times[0], false), true)
			await _plot_pointer(aim, MOUSE_BUTTON_LEFT, false, 0)
			plot.gui_input.disconnect(record)
			var released := [atlas.cursor_s, atlas.pinned]
			var timely := draws.size() == int(waited)
			await process_frame
			await process_frame
			check(tag + "release", timely and edges == [[aim, true, 1], [aim, false, 0]] and not plot._pressed
				and not plot._moved and draws == [context] and _hover_context() == context and painted.call(live), true)
			check(tag + "selection", [released, _hover_state("orra", times[0], zoom)], [[times[0], zoom], true])

			# A fresh press on the newly painted order must work even after cancellation.
			await click(PANEL + "Now")
			await _plot_pointer(aim)
			check(tag + "fresh_preview", diamond.call(index) and painted.call(live)
				and _hover_state("orra", times[index], false), true)
			for down in [true, false]:
				await _plot_pointer(aim, MOUSE_BUTTON_LEFT, down)
			check(tag + "fresh", _hover_state("orra", times[index], true) and atlas.delay_s() == times[index]
				and _hover_context() == context, true)
			await click(PANEL + "Now")
			_fit_plot_now()
			await process_frame
			await process_frame
			check(tag + "restored", _hover_context() == fitted and _hover_state("orra", 0.0, false) and diamond.call(1)
				and atlas.prediction() == forecast and atlas.reading == orders and line.burns().view(line.active()) == orders, true)


func _pan_plot(start: Vector2, delta: Vector2) -> void:
	await _plot_pointer(start)
	await _plot_pointer(start, MOUSE_BUTTON_LEFT, true)
	var drag := InputEventMouseMotion.new()
	drag.position = atlas.plot.global_position + start + delta
	drag.global_position = drag.position
	drag.relative = delta
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(drag, true)
	await _plot_pointer(start + delta, MOUSE_BUTTON_LEFT, false)


func _fit_plot_now() -> void:
	for down in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_F
		key.pressed = down
		root.push_input(key, true)
