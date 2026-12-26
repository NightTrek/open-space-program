extends "res://tests/astrodynamics/orbital_atlas.gd"
## Real atlas controls on a pitched orbital state. The search is detached
## and the only result adopted by this desk is an unarmed proposal.
var routes


func _run() -> void:
	var actor := vehicle(1750000.0, -0.12)
	var queue := Queue.new()
	atlas = Atlas.new()
	atlas.position = Vector2(0, 76)
	root.add_child(atlas)
	atlas.proposal_requested.connect(func(offer): receipts.append(offer))
	atlas.back.connect(func(): receipts.append("back"))
	assert(actor.advance(0.003125))
	var now := 10782000.003125
	atlas.present(actor, [actor], now, queue, false)
	await process_frame
	await click("Transfer")
	check("compare.button", atlas.has_node("Console/Compare"), true)
	if not failed:
		await _open(actor, queue, now)
	atlas.queue_free()
	await process_frame
	print("DONE ", count)
	quit(1 if failed else 0)


func _choose(id: String) -> void:
	var node = routes.get_node_or_null(id)
	if not node or not node.is_visible_in_tree() or node.disabled:
		check("compare.unavailable." + id, false, true)
		return
	var p: Vector2 = node.get_global_rect().get_center()
	button(p, MOUSE_BUTTON_LEFT, true)
	button(p, MOUSE_BUTTON_LEFT, false)
	await process_frame


func _rest() -> void:
	while routes.working():
		await process_frame
	await process_frame


func _open(actor: Craft, queue: Queue, now: float) -> void:
	var original := actor.snapshot()
	var plan := queue.snapshot()
	await click("Compare")
	routes = atlas.get_node_or_null("Routes")
	check("compare.open", routes != null and routes.visible, true)
	if failed:
		return
	check("compare.isolated", not atlas.plot.visible and not atlas.console.visible, true)
	await _rest()
	check("compare.options", routes.result != null and routes.result.candidates.size() > 1, true)
	if failed:
		print(routes.get_node("Notice").text)
		return
	check("compare.cost", routes.selection == routes.result.selected, true)
	var lowest: float = routes.selection.required_mps
	var soonest := INF
	for path in routes.result.candidates:
		soonest = minf(soonest, path.capture_s)
	check("compare.available", not routes.get_node("Preview").disabled, true)
	check("compare.display", routes.get_node("Cost").text, "%.2f m/s" % lowest)
	check("compare.routes", routes.get_node("Grid").get_child_count() >= 35, true)
	await capture("routes")
	var first_path = routes.selection
	check("compare.directions", routes.get_node("Alternate").disabled, false)
	await _choose("Alternate")
	check("compare.other", routes.selection != first_path and routes.selection.branch != first_path.branch, true)
	check("compare.same_departure", routes.selection.departure_s, first_path.departure_s)
	check("compare.same_duration", routes.selection.duration_s, first_path.duration_s)
	check("compare.excess", routes.get_node("Balance").text.contains("short"), true)
	check("compare.preview_only", routes.get_node("Preview").disabled, false)
	await _choose("Alternate")
	check("compare.reversible", routes.selection == first_path, true)
	await _choose("Soonest")
	check("compare.quick", routes.selection.capture_s, soonest)
	await _choose("Cheapest")
	check("compare.cheap", routes.selection.required_mps, lowest)
	var previous = routes.selection
	for cell in routes.get_node("Grid").get_children():
		if cell is Button and not cell.disabled and cell.get_meta("candidate", null) != previous:
			await _choose("Grid/" + cell.name)
			break
	check("compare.pick", routes.selection != previous, true)
	var selected = routes.selection
	if selected:
		check("compare.measured", routes.get_node("Cost").text, "%.2f m/s" % selected.required_mps)
		check("compare.date", routes.get_node("Departure").text, "%.3f s" % selected.departure_s)
	await _choose("Zoom")
	await _rest()
	check("compare.zoom", routes.selection != null and routes.selection.required_mps <= selected.required_mps + 1e-6, true)
	check("compare.time", actor.snapshot() == original and queue.snapshot() == plan, true)
	await _choose("Cheapest")
	var requested = routes.selection
	await _choose("Preview")
	check("compare.back", not routes.visible and atlas.plot.visible and atlas.console.visible, true)
	check("compare.show", atlas.solution.get("ok", false), true)
	if failed:
		print(atlas.warning)
		return
	check("compare.replay", atlas.solution.required_mps, requested.required_mps, 1e-7)
	check("compare.draft", queue.snapshot() == plan, true)
	check("compare.id", atlas.solution.destination, "skein")
	check("compare.route", atlas.proposed.legs.back().primary, "skein")
	check("compare.pinned", atlas.pinned and atlas.cursor_s > 0.0, true)
	await capture("route_projection")
	await click("Review")
	check("compare.review", receipts.size(), 1)
	check("compare.schedule", receipts[0].nodes.size(), 2)
	check("compare.passive", actor.snapshot() == original and queue.snapshot() == plan, true)
	var published: Dictionary = atlas.solution.duplicate(true)
	await click("Compare")
	press(KEY_ESCAPE)
	await process_frame
	check("compare.cancel", not routes.visible and atlas.solution == published, true)
	check("compare.no_close", receipts.size(), 1)
	await click("Compare")
	await _rest()
	await _choose("Search")
	# A live tick arriving here invalidates an already completed search too.
	assert(actor.advance(1.0))
	atlas.present(actor, [actor], now + 1.0, queue, false)
	check("compare.revoke", not routes.visible and not atlas.solution, true)
	await process_frame
	check("compare.no_late", not atlas.solution and not routes.visible, true)
	atlas.choose_target("orra")
	check("compare.sibling", atlas.get_node("Console/Compare").disabled, false)
	atlas.choose_target("star")
	check("compare.parent", atlas.get_node("Console/Compare").disabled, true)
	atlas.choose_target("skein")
	await click("Compare")
	await _rest()
	var edit: LineEdit = routes.get_node("Step")
	edit.grab_focus()
	edit.select_all()
	for ch in "-1":
		var e := InputEventKey.new()
		e.pressed = true
		e.keycode = ch.unicode_at(0)
		e.unicode = ch.unicode_at(0)
		root.push_input(e, true)
	await process_frame
	check("compare.edited", routes.selection == null and routes.get_node("Preview").disabled, true)
	await _choose("Search")
	check("compare.input", routes.get_node("Notice").text.contains("positive"), true)
	await _choose("Back")
	check("compare.clean", not routes.visible and not atlas.solution and queue.snapshot() == plan, true)
	# A dismissed tab can drop its survey before a worker even starts.
	# Repeated open/close in one draw cycle must leave no active search.
	var open := true
	for i in 12:
		atlas.compare(120000.0, float(i))
		open = open and routes.visible and routes.working()
		press(KEY_ESCAPE)
		open = open and not routes.visible and not routes.working()
	check("compare.repeat", open, true)
	await process_frame
	check("compare.not_installed", not atlas.solution and queue.snapshot() == plan, true)
	# Keep the operator's minimum wait through a left-edge refinement.
	await type_number("Earliest", "3580")
	await click("Compare")
	await _rest()
	var edge: Button = routes.get_node("Grid/Cell14")
	check("compare.edge", edge.disabled, false)
	if not edge.disabled:
		await _choose("Grid/Cell14")
		var chosen: float = routes.selection.departure_s
		await _choose("Zoom")
		await _rest()
		var first: float = routes.get_node("First").text.to_float()
		print("Refinement ", chosen, " -> ", first)
		check("compare.minimum_wait", first >= 3580.0, true)
		check("compare.included", routes.result.candidates.any(func(p): return absf(p.departure_s - chosen) < 1e-8), true)
	await _choose("Back")
