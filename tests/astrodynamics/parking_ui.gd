extends "res://tests/astrodynamics/survey_ui.gd"
## Return from a different planet. Keep the queue, the vehicle and its
## companion outside the worker. End with a stale, cancelled search.
const Reference = preload("res://core/astrodynamics/reference.gd")
const CLOCK := 10782000.003125


func _run() -> void:
	var model := Library.new()
	model.example("dart")
	var actor := Craft.new()
	var env := Reference.System.environment("orra")
	var r: float = env.radius_m + 120000.0
	var state := {"position_m": [0.0, r, 0.0], "velocity_mps": [0.0, 0.0, -sqrt(env.mu / r)],
		"environment": env}
	assert(actor.configure(model.bench.resolved(), state))
	actor.stage()
	actor.reference = Reference.new(10782000.0)
	assert(actor.advance(0.003125))
	var queue := Queue.new()
	atlas = Atlas.new()
	atlas.position = Vector2(0, 76)
	root.add_child(atlas)
	atlas.present(actor, [actor], CLOCK, queue, false)
	await process_frame
	atlas.choose_target("vela")
	await click("Transfer")
	await type_number("Altitude", "150")
	check("park.departure", atlas.primary, "orra")
	check("park.destination", atlas.target_id, "vela")
	check("park.available", atlas.get_node("Console/Compare").disabled, false)
	if not failed:
		await _return_trip(actor, queue)
	atlas.queue_free()
	await process_frame
	print("DONE ", count)
	quit(1 if failed else 0)


func _return_trip(actor: Craft, queue: Queue) -> void:
	var original := actor.snapshot()
	var plan := queue.snapshot()
	await click("Compare")
	routes = atlas.get_node_or_null("Routes")
	check("park.open", routes != null and routes.visible, true)
	if failed:
		print(atlas.warning)
		return
	check("park.caption", routes.get_node("Route").text.begins_with("Orra  →  Vela"), true)
	check("park.context", routes.get_node("Duration").tooltip_text.contains("escape"), true)
	check("park.suggested", routes.get_node("First").text.to_float() > 0.0, true)
	check("park.duration", routes.get_node("Duration").text.to_float() > 0.0, true)
	await _choose("Search")
	check("park.cancelled", not routes.working() and not routes.result, true)
	check("park.blanked", routes.get_node("Grid/Cell17").text, "—")
	check("park.no_preview", routes.get_node("Preview").disabled, true)
	await _choose("Search")
	await _rest()
	check("park.routes", routes.result != null and routes.selection != null, true)
	if failed:
		print(routes.get_node("Notice").text)
		return
	check("park.trials", routes.result.attempted, 70)
	check("park.grid", routes.result.cells.size(), 35)
	check("park.lowest", routes.result.selected == routes.selection, true)
	check("park.fuel", routes.selection.required_mps < atlas.reading.available_mps, true)
	var correction: float = routes.selection.correction_mps
	check("park.nonzero", correction > 0.0 and correction < 0.005, true)
	check("park.correction", routes.get_node("Correction").text, "<0.01 m/s")
	check("park.precision", routes.get_node("Correction").tooltip_text.to_float(), correction, 1e-10)
	check("park.escape", routes.get_node("Escape").text, "%.3f s" % routes.selection.escape_s)
	check("park.direction", routes.get_node("Direction").text, "Prograde")
	check("park.working", routes.get_node("Counts").text.contains("70 trials"), true)
	var alternate := ""
	for item in routes.get_node("Grid").get_children():
		if item is Button and not item.disabled and item.text.contains("•"):
			alternate = "Grid/" + item.name
			break
	check("park.alternatives", alternate.is_empty(), false)
	if not alternate:
		return
	await _choose(alternate)
	var path = routes.selection
	check("park.two", routes.get_node("Alternate").disabled, false)
	await _choose("Alternate")
	check("park.opposite", routes.selection.branch != path.branch, true)
	check("park.retrograde", routes.get_node("Direction").text, "Retrograde")
	check("park.budget", routes.get_node("Balance").text.contains("short"), true)
	check("park.estimated", routes.get_node("Preview").disabled, false)
	await capture("parking_return")
	await _choose("Soonest")
	var arrival: float = routes.selection.capture_s
	check("park.first", routes.result.candidates.all(func(c): return arrival <= c.capture_s), true)
	await _choose("Cheapest")
	check("park.order", routes.selection == routes.result.selected, true)
	var chosen = routes.selection
	await _choose("Preview")
	check("park.valid", atlas.solution.get("ok", false), true)
	if not atlas.solution:
		print(atlas.warning)
		return
	check("park.command_count", atlas.solution.nodes.size(), 3)
	check("park.dates", atlas.solution.nodes[0].epoch_s < atlas.solution.escape_s \
		and atlas.solution.escape_s < atlas.solution.nodes[1].epoch_s \
		and atlas.solution.nodes[1].epoch_s < atlas.solution.encounter_s \
		and atlas.solution.encounter_s < atlas.solution.nodes[2].epoch_s, true)
	check("park.work", atlas.solution.required_mps, chosen.required_mps, 1e-8)
	check("park.aim", atlas.solution.target_altitude_m, 150000.0)
	check("park.frames", atlas.proposed.burns.map(func(b): return b.primary), ["orra", "star", "vela"])
	check("park.passive", actor.snapshot() == original and queue.snapshot() == plan, true)
	await click("Compare")
	check("park.course_field", routes.has_node("Course") and routes.get_node("Course").is_visible_in_tree(), true)
	if not routes.has_node("Course"):
		return
	check("park.middle", routes.get_node("Course").text.to_float(), 50.0)
	await _percentage("100")
	check("park.retired", not routes.working() and not routes.result, true)
	await _choose("Search")
	check("park.endpoint", not routes.working() and routes.get_node("Notice").text.contains("percentage"), true)
	await _percentage("55")
	await _choose("Search")
	await _rest()
	check("park.retimed", routes.selection != null and routes.selection.correction_fraction == 0.55, true)
	if not routes.selection:
		return
	await _choose("Preview")
	var commands: Dictionary = atlas.solution
	check("park.metadata", commands.get("correction_fraction", 0.0), 0.55)
	var expected: float = commands.escape_s + 0.55 * (commands.encounter_s - commands.escape_s)
	check("park.revised", commands.nodes[1].epoch_s, expected, 0.0001)
	check("park.untouched", actor.snapshot() == original and queue.snapshot() == plan, true)
	await click("Compare")
	# The presented epoch is part of the survey identity. Closing the
	# comparison has to revoke any progress updates already in flight.
	assert(actor.advance(1.0))
	atlas.present(actor, [actor], CLOCK + 1.0, queue, false)
	check("park.stale", not routes.visible and not routes.working() and not atlas.solution, true)
	await process_frame
	check("park.withdraw", routes.selection == null and routes.result == null and not routes.visible, true)
	check("park.unchanged", queue.snapshot() == plan, true)


func _percentage(value: String) -> void:
	var field: LineEdit = routes.get_node("Course")
	field.grab_focus()
	field.select_all()
	for letter in value:
		var event := InputEventKey.new()
		event.keycode = letter.unicode_at(0)
		event.unicode = event.keycode
		event.pressed = true
		root.push_input(event, true)
		event.pressed = false
		root.push_input(event, true)
	await process_frame
