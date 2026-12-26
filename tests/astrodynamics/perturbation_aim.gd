extends "res://tests/astrodynamics/perturbation.gd"
## Exercise a hypothetical correction without a command or live-flight API.
var aim: Overlay.Aiming
var original := {}
var proposals := []


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	failed = failed or not ok
	count += 1
	print("CASE ", JSON.stringify({"id": "AIM_UI." + id, "ok": ok, "actual": actual, "expected": expected}))


func run() -> void:
	app = Overlay.new()
	app.position = Vector2(0, 76)
	root.add_child(app)
	await process_frame
	check("available", app.has_node("Aim") and app.has_node("Aiming"), true)
	if not failed:
		aim = app.aiming
		aim.preview.connect(func(id, value): proposals.append([id, value]))
		await _flight()
	app.queue_free()
	await process_frame
	print("DONE ", count)
	quit(1 if failed else 0)


func _flight() -> void:
	var book := Workshop.new()
	var line := book.line
	check("rollout", book.rollout(), true)
	check("guide", line.guide(150000.0), true)
	check("orbit", line.advance_to(420.0), true)
	check("established", line.computer().status, "Orbit established")
	var before := line.snapshot()
	var craft = line.active()
	var route := WindowSolver.solve(craft.state, line.clock_s, "skein", 120000.0)
	check("route", route.ok, true)
	if not route.ok:
		return
	var orders: Array = route.nodes.duplicate(true)
	check("forecast", path.build(craft.state, line.clock_s, route.arrival_s + 2000.0, route.nodes), true)
	app.present(frames, path, home, moon, craft.state.name)
	await _settle()
	original = app.result
	check("initial.impact", original.get("status", ""), "collision")
	await _find()
	check("unchanged.range", before == line.snapshot(), true)
	check("unchanged.orders", orders == route.nodes, true)


func _picture(tag: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image().get_region(Rect2i(app.get_global_rect()))
	check("png." + tag, image.save_png("res://reports/aim_" + tag + ".png"), OK)
	if tag == "preview":
		var dot: Vector2 = app.graph.position + app.graph.plane.position(app.graph.current)
		check("ink." + tag, _marker(image, dot, Overlay.UI.SEA) and _visible_text(image, "Headline"), true)
		return
	var position := aim.chart.position + aim.chart.PLOT.position
	var color := Overlay.UI.SEA
	if tag == "contact":
		position = aim.chart.position + Vector2(aim.chart.PLOT.end.x, aim.chart.NO_PASS)
		color = Overlay.UI.RED
	check("ink." + tag, _marker(image, position, color) and _visible_text(image, "Aiming/Reading"), true)
	check("effort." + tag, _visible_text(image, "Aiming/Effort") and _visible_text(image, "Aiming/Proposal"), true)


func _find() -> void:
	await click("Aim")
	check("initial.open", aim.visible and not aim.working(), true)
	check("initial.forward", aim.axis, "Forward")
	check("initial.goal", aim.get_node("Altitude").text.to_float(), 120.0)
	check("initial.preview_off", aim.get_node("Preview").disabled, true)
	await click("Aiming/Run")
	await _settle()
	var report := aim.result
	check("solution.status", report.get("status", ""), "solved")
	await _picture("solution")
	if not report.get("ok"):
		print("NOTICE ", aim.get_node("Reason").text)
		return
	var match_row: Dictionary = report.selected
	_check_match(report)
	await _navigation()
	check("solution.match", match_row.matched, true)
	check("solution.goal", absf(match_row.altitude_m - 120000.0) + match_row.uncertainty_m <= 0.1, true)
	check("solution.negative", match_row.offset_mps < -10.0 and match_row.offset_mps > -14.0, true)
	check("solution.collision", report.trials[2].status, "contact")
	check("solution.untouched", is_same(original, app.result) and not proposals, true)
	check("solution.no_component", app.get_node("Forward").text, "")
	aim.chart.grab_focus()
	await press(KEY_HOME)
	await press(KEY_DOWN)
	await press(KEY_DOWN)
	check("inspect.contact", aim.chart.current, 2)
	await _picture("contact")
	await click("Aiming/Best")
	check("inspect.selected", aim.chart.records[aim.chart.current].offset_mps, match_row.offset_mps)
	await click("Aiming/Preview")
	await _settle()
	check("preview.return", not aim.visible, true)
	check("preview.submitted", proposals, [["Forward", match_row.offset_mps]])
	check("preview.ok", app.result.get("ok", false), true)
	if not app.result.get("first_approach"):
		return
	check("preview.height", app.result.first_approach.altitude_m, match_row.altitude_m)
	check("preview.exact", app.result.points.front().velocity_mps, report.comparison.points.front().velocity_mps)
	await _picture("preview")
	var study: Dictionary = app.result
	await click("Aim")
	await _edit("Aiming/High", "-12")
	await click("Aiming/Run")
	await _settle()
	check("unbracketed.reason", aim.result.get("status", ""), "outside_bracket")
	check("unbracketed.preview_off", aim.get_node("Preview").disabled, true)
	await _picture("unbracketed")
	await click("Aiming/Back")
	check("unbracketed.return", not aim.visible and is_same(study, app.result), true)
	await _preservation()
	await _cancel_and_revoke()


func _check_match(report: Dictionary) -> void:
	var choice: Dictionary = report.selected
	check("solution.interval", report.trials[0].offset_mps == -14.0 and report.trials[1].offset_mps == -7.0, true)
	check("solution.contact_epoch", absf(report.trials[2].elapsed_s - 5003.24277) < 0.001, true)
	check("solution.body", report.trials[2].body_key, moon)
	check("solution.pass", choice.status, "pass")
	check("solution.speed", absf(choice.offset_mps + 10.3826436864935) < 1e-8, true)
	check("solution.time", absf(choice.elapsed_s - 5491.39272165) < 0.001, true)
	check("solution.uncertainty", choice.uncertainty_m > 0.0, true)
	check("solution.reported_bound", aim.get_node("Uncertainty").text, Units.length(choice.uncertainty_m))
	check("solution.residual", aim.get_node("Miss").text, Overlay.Aiming.Chart.signed_distance(choice.residual_m))
	check("solution.evaluations", report.evaluations, report.trials.size())
	check("solution.count", aim.chart.records.size(), report.evaluations)
	check("solution.effort", aim.get_node("Effort").text.begins_with(str(report.force_evaluations)), true)
	check("solution.gaps", aim.get_node("Effort").text.contains(str(report.unresolved_intervals) + " gap"), true)
	check("solution.contacts", aim.get_node("Totals").text.contains("1 contact   ·"), true)
	check("solution.selected", aim.chart.records[aim.chart.current].offset_mps, choice.offset_mps)
	check("solution.replay", report.comparison.samples, original.samples)


func _navigation() -> void:
	var plot := aim.chart
	plot.grab_focus()
	await press(KEY_HOME)
	check("nav.first", plot.current, 0)
	await press(KEY_RIGHT)
	check("nav.next", plot.current, 1)
	await press(KEY_LEFT)
	check("nav.previous", plot.current, 0)
	await press(KEY_PAGEDOWN)
	check("nav.page", plot.current > 1, true)
	await press(KEY_END)
	check("nav.last", plot.current, plot.records.size()-1)
	await click("Aiming/Previous")
	check("nav.back", plot.current, plot.records.size()-2)
	await click("Aiming/Next")
	check("nav.forward", plot.current, plot.records.size()-1)
	await _pick(plot.global_position + Vector2(plot.PLOT.end.x, plot.NO_PASS))
	check("nav.surface", plot.current, 2)
	await _pick(plot.global_position + Vector2(70, plot.ROWS+plot.ROW+10))
	check("nav.row", plot.current, 3)


func _preservation() -> void:
	var revised: Dictionary = app.result
	await click("Aim")
	await click("Aiming/Outward")
	check("axes.outward", aim.axis, "Outward")
	await click("Aiming/Normal")
	check("axes.normal", aim.axis, "Normal")
	await _edit("Aiming/Low", "0")
	await press(KEY_ENTER)
	await _settle()
	check("axes.source", aim.result.get("ok", false), true)
	if not aim.result.get("ok"):
		return
	check("axes.once", aim.result.evaluations, 1)
	check("axes.preserved", aim.result.settings.forward_mps, proposals[0][1])
	check("axes.same", aim.result.selected.altitude_m, revised.first_approach.altitude_m)
	aim.get_node("Altitude").text = "121"
	await click("Aiming/Preview")
	check("stale.goal", aim.visible and aim.get_node("Preview").disabled and aim.result.is_empty(), true)
	check("stale.study", proposals.size() == 1 and is_same(revised, app.result), true)
	await _edit("Aiming/Low", "1e-")
	await click("Aiming/Run")
	check("fields.exponent", aim.get_node("Low").has_focus() and not aim.working(), true)
	await _edit("Aiming/Low", "0")
	await _edit("Aiming/Intervals", "0")
	await click("Aiming/Run")
	check("fields.zero", aim.get_node("Intervals").has_focus() and not aim.working(), true)
	await _edit("Aiming/Intervals", "9223372036854775808")
	await click("Aiming/Run")
	check("fields.overflow", aim.get_node("Intervals").has_focus() and not aim.working(), true)
	await _edit("Aiming/Intervals", "1")
	await _edit("Aiming/Tolerance", "0")
	await click("Aiming/Run")
	await _settle()
	check("fields.tolerance", aim.result.get("status", ""), "invalid_request")
	check("fields.no_bad_preview", aim.get_node("Preview").disabled, true)
	await press(KEY_ESCAPE)
	check("fields.escape", not aim.visible and app.get_node("Aim").has_focus(), true)
	check("fields.unchanged", is_same(revised, app.result), true)
	await click("Reset")
	await _settle()
	check("fields.reset", app.result.get("status", ""), "collision")


func _cancel_and_revoke() -> void:
	var prior: Dictionary = app.result
	await click("Aim")
	aim.get_node("Run").grab_focus()
	await press(KEY_TAB)
	check("focus.skip", aim.get_node("Back").has_focus(), true)
	await press(KEY_TAB)
	check("focus.cycle", aim.get_node("Forward").has_focus(), true)
	await _edit("Aiming/Low", "0")
	await click("Aiming/Run")
	await _settle()
	check("hazard.unresolved", aim.result.get("status", ""), "unresolved")
	check("hazard.contact", aim.get_node("Reading").text, "Skein contact")
	check("hazard.unavailable", aim.get_node("Preview").disabled, true)
	await _edit("Aiming/Low", "-14")
	await _edit("Aiming/Intervals", "64")
	aim.get_node("Run").pressed.emit()
	check("cancel.active", app.working() and aim.working(), true)
	while app.working() and not aim.chart.records:
		await process_frame
	check("cancel.progress", not aim.chart.records.is_empty(), true)
	aim.get_node("Run").pressed.emit()
	check("cancel.stop", not aim.working() and aim.result.get("cancelled", false), true)
	check("cancel.retained", aim.chart.records.size() > 0 and aim.get_node("Preview").disabled, true)
	aim.get_node("Run").pressed.emit()
	await press(KEY_ESCAPE)
	check("cancel.escape", not aim.working() and aim.visible, true)
	aim.get_node("Run").pressed.emit()
	aim.get_node("High").text = "-2"
	await _settle()
	check("cancel.silent_edit", aim.result.is_empty() and not aim.working(), true)
	check("cancel.passive", is_same(prior, app.result), true)
	aim.get_node("Run").pressed.emit()
	aim.hide()
	check("cancel.hidden", not app.working() and aim.result.is_empty(), true)
	await click("Aim")
	aim.get_node("Run").pressed.emit()
	app.dismiss()
	check("cancel.dismiss", not app.visible and not aim.visible and not app.working(), true)
	app.present(frames, path, home, moon, "Spire")
	await _settle()
	check("cancel.reopen", app.result.get("status", ""), "collision")
	await click("Aim")
	check("cancel.clean", aim.result.is_empty() and aim.get_node("Preview").disabled, true)
	aim.get_node("Run").pressed.emit()
	check("cancel.shutdown", app.working(), true)
