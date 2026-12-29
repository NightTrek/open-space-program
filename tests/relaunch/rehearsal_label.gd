extends "res://tests/atlas_day.gd"
## Review a flown copy of the transfer, then schedule the same two commands.
## The ordinary planner plot treats those commands as instantaneous burns.
const Legend = preload("res://client/projection/legend.gd")


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("rehearsal." + id, actual, expected)


func _fits(label: Label, width := 359.0) -> bool:
	var font := label.get_theme_font("font")
	var px := label.get_theme_font_size("font_size")
	var ink := font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px)
	ink += label.get_theme_stylebox("normal").get_minimum_size()
	return px >= 14 and label.is_visible_in_tree() and label.get_line_count() == 1 \
		and ink.x <= minf(label.size.x, width) and ink.y <= label.size.y


func _assessment(tag: String, measured: bool, body: PackedByteArray, owner: String) -> void:
	var labels: Dictionary = planner.ui.labels
	var heading: Label = labels.assessment
	var trace: Dictionary = planner.trace
	var orbit: Dictionary = trace.orbit
	var prefix := "Engine trial" if measured else "Impulse estimate"
	check(tag + ".source", [trace.measured, planner.physical], [measured, false])
	check(tag + ".heading", heading.text.begins_with(prefix) \
		and (measured or not heading.text.to_lower().contains("trial")), true)
	check(tag + ".orbit", heading.text.contains(orbit.kind) and heading.text.contains(orbit.primary.capitalize()), true)
	check(tag + ".fit", _fits(heading), true)
	var high: String = Legend.distance(orbit.apo_m) if orbit.apo_m != null else "Open"
	check(tag + ".apsides", [labels.pe.text, labels.ap.text], [Legend.distance(orbit.peri_m), high])
	var fuel: String = labels.fuel.text
	var estimate: String = "%.2f kg" % trace.fuel_kg
	var usable: String = "%.2f kg" % planner.reading.usable_kg
	check(tag + ".fuel", fuel.find(estimate) >= 0 and fuel.find(usable) > fuel.find(estimate), true)
	check(tag + ".visible", labels.pe.is_visible_in_tree() and labels.ap.is_visible_in_tree() \
		and labels.fuel.is_visible_in_tree() and planner.warning.is_empty(), true)
	check(tag + ".time", [line.clock_s, line.active().state.tick, deck.rate, deck.busy()], [420.0, 50400, 0.0, false])
	check(tag + ".live", var_to_bytes(line.active().state) == body and line.control_owner() == owner, true)


func _review_again(tag: String, prior: String) -> void:
	await _desk("Return")
	await click("Range/Chart/System")
	_tap(PANEL + "Review")
	check(tag + ".pending", planner.busy() and planner.plot.tag == prior \
		and planner.ui.labels.assessment.text.begins_with(prior), true)
	await _wait()


func _failed_forecast(trial: Dictionary, before: Dictionary) -> void:
	# This duration exceeds the flight clock. The projector rejects it
	# before integrating. A repeat Review then has no chart to summarize.
	var labels: Dictionary = planner.ui.labels
	var failure := "The forecast interval exceeds the flight clock."
	var measured: Dictionary = planner.trace
	await text_in(_path("Horizon"), "1e18")
	await _wait()
	check("limit.warning", planner.span_s == 1.0e18 and planner.warning == failure \
		and labels.hint.text == failure and planner.solution.is_empty(), true)
	check("limit.previous", is_same(measured, planner.plot.result) and planner.plot.tag == "Previous trial" \
		and labels.assessment.text.begins_with("Previous trial"), true)
	# A partial component asks for a scheduled-only forecast. That one
	# also fails, so the retained path is still the trial, not the queue.
	await _desk("Burn")
	await text_in(_path("Normal"), ".")
	await _wait()
	check("limit.partial", planner.ui.read_edit().is_empty() and planner.proposed().is_empty() \
		and planner.warning == failure and labels.hint.text == failure, true)
	check("limit.retained", is_same(measured, planner.plot.result) and labels.assessment.text.begins_with("Previous trial") \
		and planner.plot.marker.is_empty() and planner.plot.handles.is_empty(), true)
	check("limit.component", planner.plot.tag, "Previous trial")
	await text_in(_path("Normal"), "0.0")
	await _wait()
	check("limit.repaired", not planner.has_burn_edit() and planner.warning == failure and line.snapshot() == before, true)
	await _review_again("repeat", "Previous trial")
	check("limit.review", planner.solution == trial and planner.plot.result.is_empty() \
		and planner.warning == failure and labels.hint.text == failure, true)
	check("limit.orbit", [labels.pe.text, labels.ap.text, labels.tilt.text], ["—", "—", "—"])
	check("limit.fuel", not labels.fuel.text.contains("%.2f kg" % measured.fuel_kg) \
		and labels.fuel.text.contains("%.2f kg" % planner.reading.usable_kg), true)
	check("limit.status", labels.assessment.text == "Forecast unavailable" and line.snapshot() == before, true)
	check("limit.legend", planner.plot.tag, "Forecast unavailable")
	await text_in(_path("Horizon"), "600")
	await _wait()
	await _review_again("recover", "Previous forecast")
	check("limit.recovered", planner.warning.is_empty() and planner.trace == measured \
		and planner.solution == trial and line.snapshot() == before, true)
	check("limit.current", planner.plot.tag.contains("measured burns") \
		and labels.assessment.text.begins_with("Engine trial"), true)


func _rejected_edit(waiting: Dictionary) -> void:
	# After adoption a rejected estimate can leave a valid older chart.
	# The controls and Δv change while the last successful plot stays put.
	var prior: Dictionary = planner.trace
	var labels: Dictionary = planner.ui.labels
	var failure := "The forecast interval exceeds the flight clock."
	await text_in(_path("Horizon"), "1e18")
	await _wait()
	check("reject.warning", planner.warning == failure and labels.hint.text == failure, true)
	check("reject.retained", is_same(planner.plot.result, prior) and not prior.measured, true)
	check("reject.summary", labels.assessment.text.begins_with("Previous forecast"), true)
	check("reject.legend", planner.plot.tag, "Previous forecast")
	await text_in(_path("Normal"), "2")
	await _wait()
	check("reject.edit", planner.editing.normal_mps == 2.0 and is_same(planner.trace, prior) \
		and labels.hint.text == failure and line.snapshot() == waiting, true)
	check("reject.previous", labels.assessment.text.begins_with("Previous forecast") \
		and planner.plot.tag == "Previous forecast" and _fits(labels.assessment), true)
	await text_in(_path("Horizon"), "600")
	await _wait()
	check("reject.current", not is_same(planner.trace, prior) and planner.warning.is_empty() \
		and labels.assessment.text.begins_with("Impulse estimate") and planner.plot.tag.begins_with("Unsaved burn"), true)


func _transfer_labels() -> void:
	var before: Dictionary = line.snapshot().duplicate(true)
	var body := var_to_bytes(line.active().state)
	await click(PANEL + "Transfer")
	await click(PANEL + "Find")
	check("window", atlas.solution.get("ok", false) and not atlas.solution.finite \
		and atlas.solution.destination == "skein", true)
	await click(PANEL + "Refine")
	while atlas.working():
		await process_frame
	var trial: Dictionary = atlas.solution.duplicate(true)
	check("finite", trial.get("finite", false) and trial.nodes.size() == 2 and trial.firings.size() == 2, true)
	if not trial.get("finite", false) or trial.nodes.size() != 2:
		print(atlas.warning)
		return
	await click(PANEL + "Review")
	planner = deck.get_node_or_null("Planner")
	check("opened", planner and planner.is_visible_in_tree() and not atlas.visible, true)
	if not planner:
		return
	await _wait()
	check("review.proposal", planner.solution == trial and planner.ui.current == "Target", true)
	check("review.result", [planner.trace.orbit.primary, planner.trace.fuel_kg], ["skein", trial.fuel_kg])
	check("review.passive", line.snapshot() == before and not line.burns().active(), true)
	_assessment("review", true, body, "manual")
	var use: Button = planner.ui.buttons.UsePair
	check("review.choice", use.is_visible_in_tree() and not use.disabled and use.text == "Use both burns", true)
	check("review.instant", use.tooltip_text.to_lower().contains("instant"), true)
	check("review.undo", use.tooltip_text.contains("Undo"), true)
	check("review.access", use.accessibility_description == use.tooltip_text, true)
	var hint: Label = planner.ui.labels.hint
	check("review.switch", hint.text.contains("2 burns") and hint.text.contains("instant") \
		and hint.text.contains("Undo") and hint.tooltip_text == hint.text and _fits(hint, 819.0), true)
	check("review.restore", hint.text.contains("Undo restores") and use.tooltip_text.contains("Undo restores"), true)
	check("review.scope", hint.text.contains("Undo restores the previous schedule") \
		and use.tooltip_text.contains("Undo restores the previous schedule"), true)
	await inspect("rehearsal_review")
	await _failed_forecast(trial, before)

	# Only Use may assign permanent IDs. Neither Use nor Arm spends fuel.
	var expected: Array = trial.nodes.duplicate(true)
	for i in expected.size():
		expected[i].id = "node-" + str(i + 1)
	# Play can overtake the deferred plot. Pause again in the same input
	# batch so all three transitions are tested on the exact same tick.
	var measured: Dictionary = planner.trace
	var summary: Label = planner.ui.labels.assessment
	var frame := Engine.get_process_frames()
	_tap(_path("UsePair"))
	check("use.previous", planner.busy() and planner.solution.is_empty() and is_same(measured, planner.trace) \
		and summary.text.begins_with("Previous trial"), true)
	check("use.legend", planner.plot.tag, "Previous trial")
	_tap(_path("Play"))
	check("play.frozen", planner.running and deck.rate == 1.0 and is_same(measured, planner.trace) \
		and summary.text.begins_with("Frozen trial") and summary.text.contains("Skein"), true)
	check("play.legend", planner.plot.tag.contains("paths frozen at T+420.0 s"), true)
	_tap(_path("Play"))
	check("pause.pending", Engine.get_process_frames() == frame and not planner.running and deck.rate == 0.0 \
		and is_same(measured, planner.trace) and summary.text.begins_with("Previous trial"), true)
	check("pause.legend", planner.plot.tag, "Previous trial")
	await _wait()
	var draft: Dictionary = line.burns().snapshot()
	check("use.commands", draft.nodes == expected, true)
	check("use.draft", draft.run.is_empty() and draft.next == 3 and draft.history.is_empty() \
		and draft.previous == [[]] and planner.solution.is_empty() and planner.ui.current == "Burn", true)
	var arm: Button = planner.ui.buttons.Arm
	check("use.consent", not arm.disabled and arm.is_visible_in_tree() and arm.text == "Arm schedule", true)
	var impulse: Dictionary = line.burns().estimate(line.active(), planner.span_s)
	check("use.estimate", planner.trace == impulse, true)
	check("use.fresh", planner.plot.tag.begins_with("Impulsive estimate") \
		and is_same(planner.trace, planner.plot.result), true)
	_assessment("use", false, body, "manual")
	await inspect("rehearsal_use")

	await _desk("Arm")
	var armed: Dictionary = line.burns().snapshot()
	check("arm.stable", armed.nodes == expected and armed.next == draft.next \
		and armed.previous == draft.previous and armed.history == draft.history, true)
	check("arm.waiting", armed.run.get("phase") == "waiting" and armed.run.id == expected.front().id \
		and armed.run.tick == line.active().state.tick and arm.text == "Disarm", true)
	check("arm.estimate", planner.trace == impulse, true)
	_assessment("arm", false, body, "burn")
	await inspect("rehearsal_arm")

	# An unsent field edit changes the forecast alone, even while waiting.
	var waiting: Dictionary = line.snapshot().duplicate(true)
	await text_in(_path("Normal"), "1")
	await _wait()
	check("edit.preview", planner.dirty and planner.editing.normal_mps == 1.0 and planner.trace != impulse, true)
	_assessment("edit", false, body, "burn")
	await _rejected_edit(waiting)
	await text_in(_path("Normal"), ".")
	await _wait()
	check("edit.warning", planner.warning == planner.INVALID_BURN \
		and planner.ui.labels.hint.text == planner.warning, true)
	check("edit.protected", line.snapshot() == waiting and line.control_owner() == "burn", true)


func run() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = root.content_scale_size
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://rehearsal-label.json"
	root.add_child(app)
	await process_frame
	await click("Workshop/Fly")
	deck = app.panels.Range
	line = app.session.line
	_tap("Range/Power/Guide")
	_tap("Range/Time/Speed0")
	await _advance("420")
	check("parking", [line.active().state.name, line.computer().status, line.clock_s], \
		["Spire", "Orbit established", 420.0])
	if await _chart("entry"):
		await _transfer_labels()
	print("DONE ", count)
	quit(1 if failed else 0)
