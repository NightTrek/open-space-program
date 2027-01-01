extends "res://tests/astrodynamics/atlas_selection.gd"
## Fit an adopted transfer after the temporary proposal has gone.
var requests := []


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("arrival." + id, actual, expected)


func _inside(position_m: Array) -> bool:
	return Rect2(Vector2.ZERO, atlas.plot.size).has_point(atlas.plot.project(position_m))


func _home() -> Array:
	return [atlas.frame_mode, atlas.focus_id, _inside(atlas.coast.at(0.0, atlas.focus_id).position_m)]


func _dismiss(tag: String, earliest: String) -> bool:
	if not await _replace(tag, PANEL + "Earliest", earliest):
		return false
	await press(KEY_ENTER)
	var cleared: bool = not atlas.solution and atlas.frame_mode == "transfer" and atlas.focus_id == "star" \
		and atlas.selects_body("orra") and line.burns().snapshot() == schedule and app.session.snapshot() == flight
	check(tag + ".cleared", cleared, true)
	return cleared


func _adopt() -> void:
	await click(PANEL + "Review")
	planner = deck.get_node_or_null("Planner")
	await _wait()
	check("review", planner and planner.is_visible_in_tree() and planner.solution == offer
		and planner.ui.buttons.UsePair.text == "Use 3 burns" and commands == ["review"], true)
	if failed:
		return
	var ship: Dictionary = line.active().snapshot()
	planner.command_requested.connect(func(action, _args): requests.append(action))
	await _desk("UsePair")
	var expected: Array = offer.nodes.duplicate(true)
	for i in expected.size():
		expected[i].id = "node-%d" % (i + 1)
	schedule = line.burns().snapshot().duplicate(true)
	flight = app.session.snapshot().duplicate(true)
	check("adopted", requests == ["replace"] and schedule.nodes == expected and schedule.status == "Draft"
		and not line.burns().active() and line.active().snapshot() == ship, true)
	await press(KEY_ESCAPE)
	if failed or not await _chart("return"):
		return
	check("schedule", atlas.plot.burn_label == "Schedule" and not atlas.solution and atlas.reading.nodes == expected
		and atlas.proposed.burns.map(func(b): return b.primary) == PRIMARY, true)


func _select_burn(tag: String, i: int) -> bool:
	await click(PANEL + "Now")
	var row := -1
	for j in atlas.marks.size():
		var mark: Dictionary = atlas.marks[j]
		if mark.kind == "BURN" and mark.burn_index == i and mark.time_s == times[i]:
			row = j + 1 # The first row is the prompt.
	var caption := "Burn %d   ·   +%.2f d" % [i + 1, times[i] / 86400.0]
	var ready: bool = row > 0 and _neutral() and picker.get_item_text(row) == caption
	check(tag + ".event", ready, true)
	if not ready:
		return false
	var prior := choices.duplicate()
	await click(PANEL + "Events")
	var menu := picker.get_popup()
	for step in menu.item_count + 1:
		var at := menu.get_focused_item()
		if not menu.visible or at == row:
			break
		await press(KEY_UP if at > row else KEY_DOWN)
	var highlighted: bool = menu.visible and menu.get_focused_item() == row and choices == prior
	check(tag + ".highlight", highlighted, true)
	if not highlighted:
		return false
	await press(KEY_ENTER)
	await process_frame
	await process_frame
	var selected: bool = not menu.visible and choices == prior + [row] and picker.text == caption \
		and atlas.pinned and atlas.cursor_s == times[i] and atlas.orbit_snapshot().get("primary") == PRIMARY[i]
	check(tag + ".selected", selected, true)
	return selected


func _refit(tag: String, i: int, key: bool) -> void:
	var plot = atlas.plot
	var choice := [picker.text, picker.get_selected_metadata(), choices.duplicate()]
	var scale_before: float = plot.scale_px
	for down in [true, false]:
		var wheel := InputEventMouseButton.new()
		wheel.position = plot.get_global_rect().get_center()
		wheel.button_index = MOUSE_BUTTON_WHEEL_UP
		wheel.pressed = down
		root.push_input(wheel, true)
	await process_frame
	var zoomed: float = plot.scale_px
	check(tag + ".zoom", zoomed > scale_before, true)
	if key:
		await press(KEY_F)
	else:
		await click(PANEL + "Fit")
	check(tag + ".reset", plot.scale_px != zoomed, true)
	var sample: Dictionary = atlas.prediction().at(atlas.cursor_s, atlas.focus_id)
	check(tag + ".pin", atlas.pinned and atlas.cursor_s == times[i] and sample.get("primary") == PRIMARY[i]
		and sample.get("epoch_s") == schedule.nodes[i].epoch_s and picker.selected > 0
		and [picker.text, picker.get_selected_metadata(), choices] == choice, true)
	check(tag + ".safe", atlas.selects_body("orra") and not atlas.solution and atlas.plot.burn_label == "Schedule"
		and deck.pages.current == atlas and line.clock_s == 420.0 and line.active().state.tick == 50400
		and deck.rate == 0.0 and not deck.busy() and line.control_owner() == owner and not line.burns().active()
		and app.session.snapshot() == flight and line.burns().snapshot() == schedule and atlas.reading.nodes == schedule.nodes
		and commands == ["review"] and requests == ["replace"], true)
	var inside: bool = not sample.is_empty() and _inside(sample.position_m)
	if tag == "local":
		check("local.home", _home(), ["local", "vela", true])
	elif i == 0:
		# Departure is still at Vela. It can fit even in a local view.
		check("departure.visible", inside, true)
	else:
		var world: bool = plot.bodies.any(func(body): return (body.id == PRIMARY[i] and body.inside
			and body.frame == "star" and body.epoch_s == schedule.nodes[i].epoch_s))
		check(tag + ".visible", [atlas.frame_mode, atlas.focus_id, inside, world], ["transfer", "star", true, true])


func _journey() -> void:
	await _parking()
	if failed:
		return
	await _find_orra()
	if failed or not await _dismiss("dismiss", "1"):
		return
	await click(PANEL + "Fit")
	check("dismiss.home", _home(), ["local", "vela", true])
	_passive("dismiss")
	if failed or not await _replace("restore", PANEL + "Earliest", "0"):
		return
	await press(KEY_ENTER)
	await click(PANEL + "Find")
	check("restored", atlas.solution == offer, true)
	if failed:
		return
	await _adopt()
	if failed:
		return
	for tag in ["key", "button", "correction", "departure", "local"]:
		# A bad refit leaves the camera at Vela. Reopen the transfer view
		# through Find and dismiss only the overlay to isolate each sample.
		if tag in ["button", "correction"]:
			await click(PANEL + "Find")
			check(tag + ".proposal", atlas.solution.get("destination") == "orra", true)
			if not await _dismiss(tag, "1" if tag == "button" else "0"):
				return
		var i: int = {"departure": 0, "correction": 1}.get(tag, 2)
		if not await _select_burn(tag, i):
			return
		if tag == "local":
			await click(PANEL + "System")
			var previous: String = atlas.frame_mode
			await click(PANEL + "Local")
			check("local.chosen", [previous, _home()], ["system", ["local", "vela", true]])
		elif i > 0:
			var pin: Dictionary = atlas.prediction().at(times[i], atlas.focus_id)
			check(tag + ".start", atlas.frame_mode == "transfer" and atlas.focus_id == "star"
				and not pin.is_empty() and _inside(pin.position_m), true)
		await _refit(tag, i, tag in ["key", "correction", "local"])
	await _short_approach()


func _short_approach() -> void:
	# Return from Local orbit without replacing the three scheduled orders.
	await click(PANEL + "Find")
	check("approach.proposal", atlas.solution == offer, true)
	if not await _dismiss("approach", "1"):
		return
	# The last whole second before capture is already inside Orra's gravity.
	var span := floori(times[2])
	if not await _replace("approach.span", PANEL + "Span", str(span)):
		return
	await press(KEY_ENTER)
	var field: LineEdit = atlas.console.get_node("Span")
	check("approach.span.applied", [atlas.span_s, atlas.proposed.end_s, field.text, field.has_focus()],
		[float(span), float(span), str(span) + ".0", false])
	var events: Array = atlas.proposed.events
	var burns := events.filter(func(e): return e.kind == "BURN")
	check("approach.burns", burns.map(func(e): return [e.index, e.primary, e.time_s]),
		[[0, "vela", times[0]], [1, "star", times[1]]])
	var crossings := events.filter(func(e): return e.time_s > times[1] and e.kind in ["ESCAPE", "ENCOUNTER"])
	check("approach.encounter", crossings.size() == 1 and crossings[0].kind == "ENCOUNTER"
		and crossings[0].primary == "star" and crossings[0].destination == "orra"
		and crossings[0].time_s < span and atlas.proposed.at(span).get("primary") == "orra", true)
	if not await _select_burn("approach", 1):
		return
	var pin: Dictionary = atlas.prediction().at(times[1], atlas.focus_id)
	check("approach.start", atlas.frame_mode == "transfer" and atlas.focus_id == "star"
		and not pin.is_empty() and _inside(pin.position_m), true)
	await _refit("approach", 1, false)
	check("approach.span.kept", atlas.span_s == span and atlas.proposed.end_s == span
		and span < times[2] and times[2] < span + 1
		and atlas.proposed.elapsed_s + times[2] == schedule.nodes[2].epoch_s, true)
