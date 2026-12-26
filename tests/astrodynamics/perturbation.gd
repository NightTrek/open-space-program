extends "res://tests/program.gd"
## Real Atlas input events on an isolated forecast from a flown vehicle.
const Overlay = preload("res://client/atlas/perturbation.gd")
const Workshop = preload("res://core/flightline/workshop.gd")
const WindowSolver = preload("res://core/astrodynamics/window.gd")
const Forecast = WindowSolver.Forecast
const Frames = Overlay.Frames
const Units = Overlay.Units
var frames := Frames.vela()
var home := frames.key("vela")
var moon := frames.key("skein")
var path := Forecast.new()
var closed := 0


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	failed = failed or not ok
	count += 1
	print("CASE ", JSON.stringify({"id": "GRAVITY_UI." + id, "ok": ok, "actual": actual, "expected": expected}))



func _close() -> void:
	closed += 1
	app.dismiss()


func _settle() -> void:
	while app.working():
		await process_frame
	await process_frame


func _picture(tag: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image().get_region(Rect2i(app.get_global_rect()))
	check("png." + tag, image.save_png("res://reports/perturbation_" + tag + ".png"), OK)
	if tag in ["bodies", "accuracy"]:
		var id := "Settings/Position" if tag == "accuracy" else "Settings/Sources/Rows/Body1"
		check("ink." + tag, _visible_text(image, id) and _visible_text(image, "Settings/Title"), true)
		return
	var pixel: Vector2i = Vector2i(app.graph.position + app.graph.plane.position(app.graph.current))
	var marker := image.get_pixelv(pixel)
	check("ink." + tag, marker.to_html(false) == Overlay.UI.SEA.to_html(false) and _visible_text(image, "Headline"), true)
	if tag in ["collision", "flyby"]:
		for key in ["forecast", "two_body"]:
			var center: Vector2 = app.graph.position + app.graph.plane.position(app.graph.current, key)
			check("ink." + tag + "." + key, _marker(image, center, Overlay.Graph.INK[key]), true)


func _marker(image: Image, center: Vector2, color: Color) -> bool:
	# Rasterized edges can be blended into the dark plot. Look for an
	# opaque stroke in the actual marker footprint around the observation.
	for y in range(int(center.y)-6, int(center.y)+7):
		for x in range(int(center.x)-6, int(center.x)+7):
			var delta := image.get_pixel(x, y) - color
			if absf(delta.r) + absf(delta.g) + absf(delta.b) < 0.06:
				return true
	return false


func _visible_text(image: Image, id: String) -> bool:
	var box: Rect2 = app.get_node(id).get_global_rect()
	box.position -= app.global_position
	for y in range(int(box.position.y)+5, int(box.end.y)-5):
		for x in range(int(box.position.x)+10, int(box.end.x)-10):
			if image.get_pixel(x, y).get_luminance() > 0.4:
				return true
	return false


func _contact() -> void:
	await _settle()
	var report: Dictionary = app.result
	check("impact.partial", report.get("status", ""), "collision")
	if not report.get("contact"):
		print("NOTICE ", app.get_node("Notice").text)
		return
	check("impact.start", report.start_s, path.legs[1].start_s)
	check("impact.duration", absf(report.contact.elapsed_s - 5003.24277) < 0.001, true)
	check("impact.body", report.contact.body_key, moon)
	check("impact.selected", report.points[app.graph.current] == report.contact.point, true)
	for key in Overlay.Graph.PlotPlane.CHANNELS:
		check("impact.visible." + key, app.graph.plane.position(app.graph.current, key) != null, true)
	check("impact.headline", app.get_node("Headline").text, "Contact at +5003.243 s")
	await _picture("collision")


func _flyby() -> void:
	await type_digits("Forward", "-10")
	check("pass.edit", app.get_node("Forward").text, "-10")
	check("pass.invalidated", app.result.is_empty(), true)
	await click("Run")
	await _settle()
	var report: Dictionary = app.result
	check("pass.ok", report.get("ok", false), true)
	if not report.get("closest"):
		print("NOTICE ", app.get_node("Notice").text)
		return
	check("pass.body", report.closest.body_key, moon)
	check("pass.range", absf(report.closest.altitude_m - 112416.839) < 0.05, true)
	check("pass.time", absf(report.closest.elapsed_s - 5482.74069) < 0.001, true)
	check("pass.headline", app.get_node("Headline").text, "112.417 km altitude")
	await _picture("flyby")
	await _measurements()
	await _bodies()
	await _accuracy()


func _units() -> void:
	check("scale.tiny", Units.velocity(1.28337221813e-12), "1.28e-12 m/s")
	check("scale.large", Units.length(1.421e18), "1.42e18 m")
	check("scale.nonzero", Units.length(9.9999e-299).contains("e-298"), true)
	check("scale.zero", Units.seconds(0), "0 s")
	check("scale.missing", Units.length(null), "—")
	check("scale.incomplete", is_nan(Overlay.Settings.read_number("1E+", 0.0)), true)
	check("scale.underflow", is_nan(Overlay.Settings.read_number("1e-350", 0.0)), true)
	check("scale.overflow", is_nan(Overlay.Settings.read_number("1.9e308", 0.0)), true)
	check("scale.huge", is_nan(Overlay.Settings.read_number("1e99999999999999999999", 0.0)), true)
	check("scale.zero_exponent", Overlay.Settings.read_number("0e+99999999", 1.0), 0.0)
	check("scale.coefficient", Overlay.Settings.read_number("0.1e+309", 0.0) == 1e308, true)
	check("scale.signed", Overlay.Settings.read_number("-.9e-4", 0.0), -0.00009)


func run() -> void:
	_units()
	var book := Workshop.new()
	var line := book.line
	check("rollout", book.rollout(), true)
	check("guide", line.guide(150000.0), true)
	check("orbit", line.advance_to(420.0), true)
	check("established", line.computer().status, "Orbit established")
	var before := line.snapshot()
	var craft = line.active()
	var route := WindowSolver.solve(craft.state, line.clock_s, "skein", 120000.0)
	check("proposal", route.ok, true)
	if route.ok:
		check("forecast", path.build(craft.state, line.clock_s, route.arrival_s + 2000.0, route.nodes), true)
		app = Overlay.new()
		app.position = Vector2(0, 76)
		app.closed.connect(_close)
		root.add_child(app)
		await process_frame
		app.present(frames, path, home, moon, craft.state.name)
		check("working", app.working(), true)
		await _contact()
		await _flyby()
		await _lifecycle()
		await _snapshot(craft, line.clock_s)
		check("live", line.snapshot() == before, true)
		app.queue_free()
		await process_frame
	print("DONE ", count)
	quit(1 if failed else 0)


func _edit(id: String, text: String) -> void:
	var item: LineEdit = app.get_node(id)
	item.grab_focus()
	item.edit()
	item.select_all()
	for ch in text:
		for down in [true, false]:
			var event := InputEventKey.new()
			event.pressed = down
			event.keycode = ch.unicode_at(0)
			event.unicode = ch.unicode_at(0)
			root.push_input(event, true)
	await process_frame


func _pick(p: Vector2) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = p
		event.pressed = down
		root.push_input(event, true)
	await process_frame


func _measurements() -> void:
	var report: Dictionary = app.result
	var graph: Overlay.Graph = app.graph
	var event: Dictionary = report.closest.point
	var metric := graph.plane
	var dot = metric.position(graph.current)
	check("plot.presence", dot != null, true)
	if dot == null:
		return
	check("plot.range", absf(dot.distance_to(metric.origin)*metric.scale_m - report.closest.distance_m) < 0.1, true)
	check("plot.radius", absf(metric.radius_px * metric.scale_m - report.target_radius_m) < 0.001, true)
	check("plot.primary", app.get_node("KeplerHeight").text, Units.length(event.two_body.altitude_m))
	check("plot.forecast", app.get_node("ForecastSpeed").text, Units.velocity(event.forecast.relative_speed_mps))
	check("plot.speed", app.get_node("CombinedSpeed").text, Units.velocity(event.relative_speed_mps))
	check("plot.separation", app.get_node("Separation").text, "Δr   " + Units.length(event.separation_m))
	check("plot.velocity", app.get_node("Velocity").text, "Δv   " + Units.velocity(event.speed_difference_mps))
	check("plot.estimate", app.get_node("PositionError").text, Units.length(report.max_estimate_m))
	check("plot.velocity_estimate", app.get_node("VelocityError").text, Units.velocity(report.max_estimate_mps))
	check("plot.bracket", app.get_node("Bracket").text, Units.seconds(report.closest.bracket_s))
	check("plot.bounds", app.get_node("Motion").text, "Available")
	await click("Reference")
	check("plot.compare_position", app.get_node("Separation").text, "Δr   " + Units.length(event.forecast_separation_m))
	check("plot.compare_velocity", app.get_node("Velocity").text, "Δv   " + Units.velocity(event.forecast_velocity_difference_mps))
	await click("Previous")
	check("plot.previous", graph.current, graph.event_index-1)
	await click("Next")
	check("plot.next", graph.current, graph.event_index)
	graph.grab_focus()
	await press(KEY_LEFT)
	check("plot.left", graph.current, graph.event_index-1)
	await press(KEY_RIGHT)
	check("plot.right", graph.current, graph.event_index)
	await press(KEY_HOME)
	check("plot.home", graph.current, 0)
	check("plot.origin_time", app.get_node("Elapsed").text, "+0 s")
	await press(KEY_END)
	check("plot.end", graph.current, report.points.size()-1)
	check("plot.end_speed", app.get_node("CombinedSpeed").text, Units.velocity(report.points.back().relative_speed_mps))
	await click("Event")
	check("plot.return", report.points[graph.current] == event, true)
	var notice: String = app.get_node("Notice").text
	await click("NextNote")
	check("plot.notice", notice != app.get_node("Notice").text, true)
	await click("PreviousNote")
	check("plot.back_note", app.get_node("Notice").text, notice)
	await click("Height")
	check("plot.mode", graph.mode, "Height")
	check("plot.time_origin", graph.plane.position(0).x, graph.plane.bounds.position.x)
	check("plot.time_end", graph.plane.position(report.points.size()-1).x, graph.plane.bounds.end.x)
	await _pick(graph.global_position + graph.plane.position(0))
	check("plot.click", graph.current, 0)
	await _picture("height")
	await click("Path")
	check("plot.full", graph.mode, "Path")
	var visible := true
	for i in report.points.size():
		for channel in Overlay.Graph.PlotPlane.CHANNELS:
			visible = visible and graph.plane.position(i, channel) != null
	check("plot.coverage", visible, true)
	await click("Event")
	await _picture("path")
	await click("Encounter")
	check("plot.fit", graph.mode, "Encounter")


func _body(id: String) -> CheckBox:
	for box in app.get_node("Settings/Sources/Rows").get_children():
		if box.get_meta("body_id") == id:
			return box
	return null


func _bodies() -> void:
	var published: Dictionary = app.result
	await click("Bodies")
	check("sources.visible", app.settings.visible, true)
	check("sources.primary", _body("vela").disabled and _body("vela").button_pressed, true)
	check("sources.target", _body("skein").disabled and _body("skein").button_pressed, true)
	check("sources.sibling", not _body("orra").disabled and not _body("orra").button_pressed, true)
	check("sources.count", app.get_node("Settings/Sources/Rows").get_child_count(), 4)
	await click("Settings/Sources/Rows/" + _body("orra").name)
	check("sources.selected", _body("orra").button_pressed, true)
	await _picture("bodies")
	await press(KEY_ESCAPE)
	check("sources.cancelled", not app.settings.visible and is_same(published, app.result), true)
	check("sources.focus", app.get_node("Bodies").has_focus(), true)
	await _edit("Start", "0")
	await _edit("Duration", "20")
	await _edit("Outward", "2")
	await _edit("Normal", "-3")
	await click("Bodies")
	check("sources.untouched", _body("orra").button_pressed, false)
	await click("Settings/Sources/Rows/" + _body("orra").name)
	await click("Settings/Apply")
	await _settle()
	check("sources.applied", app.result.get("ok", false), true)
	if not app.result.get("ok"):
		return
	check("sources.perturbing", app.result.perturber_keys, [frames.key("orra"), moon])
	check("sources.omitted", app.result.omitted_keys, [frames.root()])
	check("sources.start", app.result.start_s, 0.0)
	check("sources.span", app.result.duration_s, 20.0)
	var dv: Array = app.result.adjustment_mps
	for key in ["forward", "outward", "normal"]:
		var entered: float = app.get_node(key.capitalize()).text.to_float()
		check("sources.axis." + key, absf(Frames.F.dot(dv, app.result.axes[key]) - entered) < 1e-10, true)


func _accuracy() -> void:
	var previous: Dictionary = app.result
	await click("Accuracy")
	check("accuracy.entry", app.get_node("Settings/Samples").has_focus(), true)
	await press(KEY_TAB)
	check("accuracy.next", app.get_node("Settings/Bracket").has_focus(), true)
	app.get_node("Settings/Apply").grab_focus()
	await press(KEY_TAB)
	check("accuracy.trap", app.get_node("Settings/Samples").has_focus(), true)
	await _picture("accuracy")
	await _edit("Settings/Samples", "3.5")
	await click("Settings/Apply")
	check("accuracy.whole", app.settings.visible and app.get_node("Settings/Samples").has_focus(), true)
	await _edit("Settings/Samples", "9223372036854775808")
	await click("Settings/Apply")
	check("accuracy.overflow", app.settings.visible and app.get_node("Settings/Samples").has_focus(), true)
	await _edit("Settings/Samples", "2")
	await _edit("Settings/Bracket", "0")
	await click("Settings/Apply")
	check("accuracy.positive", app.settings.visible and app.get_node("Settings/Bracket").has_focus(), true)
	check("accuracy.kept", is_same(previous, app.result), true)
	await _edit("Settings/Bracket", "1e-4")
	await _edit("Settings/Position", "0.001")
	await _edit("Settings/Velocity", "0.000001")
	await click("Settings/Apply")
	await _settle()
	check("accuracy.applied", app.result.get("ok", false), true)
	if not app.result.get("ok"):
		return
	check("accuracy.samples", app.result.samples, 2)
	check("accuracy.bracket", app.result.time_tolerance_s, 1e-4)
	check("accuracy.position", app.result.position_tolerance_m, 0.001)
	check("accuracy.velocity", app.result.velocity_tolerance_mps, 1e-6)
	await _edit("Duration", "-5")
	await press(KEY_ENTER)
	await _settle()
	check("validate.negative", app.result.get("status", ""), "invalid")
	check("validate.empty", app.graph.plane == null and app.get_node("Event").disabled, true)
	await _edit("Duration", "-")
	check("validate.incomplete_input", app.get_node("Duration").text, "-")
	await click("Run")
	check("validate.incomplete", app.get_node("Notice").text, "Enter a finite number in Duration.")
	await _edit("Duration", "1e-")
	await click("Run")
	check("validate.exponent", app.get_node("Notice").text, "Enter a finite number in Duration.")
	await _edit("Start", str(path.end_s+1.0))
	await _edit("Duration", "5")
	await click("Run")
	await _settle()
	check("validate.beyond", app.result.get("status", ""), "unavailable")
	check("validate.primary", app.get_node("Bodies").disabled, true)
	await _edit("Start", str(path.legs[2].start_s + 0.1))
	await click("Bodies")
	check("validate.transfer", _body("skein").disabled and not _body("vela").disabled, true)
	await click("Settings/Apply")
	await _settle()
	check("validate.after_entry", app.result.get("primary_key", {}), moon)
	check("validate.alone", app.result.get("perturber_keys", []), [frames.key("orra")])
	await click("Reset")
	await _settle()
	check("reset.status", app.result.get("status", ""), "collision")
	check("reset.exact", app.result.get("start_s"), path.legs[1].start_s)
	check("reset.samples", app.result.get("samples"), 129)
	check("reset.gravity", app.result.get("perturber_keys"), [moon])
	check("reset.forward", app.get_node("Forward").text, "")


func _lifecycle() -> void:
	# Two activations during a single UI frame leave no timing dependence
	# on how long an individual solve or render takes on the test host.
	app.get_node("Run").pressed.emit()
	check("job.in_flight", app.working() and app.get_node("Run").text == "Cancel", true)
	app.get_node("Run").pressed.emit()
	check("job.cancelled", not app.working() and app.result.is_empty(), true)
	await process_frame
	check("job.discard", app.result.is_empty() and not app.graph.plane, true)
	app.get_node("Run").pressed.emit()
	app.get_node("Normal").text = "1.25"
	await _settle()
	check("job.silent_edit", app.result.is_empty(), true)
	app.present(frames, path, home, moon, "Spire")
	app.get_node("Normal").text_changed.emit("1")
	check("job.input", not app.working() and app.result.is_empty(), true)
	app.present(frames, path, home, moon, "Spire")
	app.hide()
	check("job.hidden", not app.working() and app.result.is_empty(), true)
	app.present(frames, path, home, moon, "Spire")
	app.dismiss()
	check("job.dismissed", not app.visible and not app.working() and app.result.is_empty(), true)
	app.present(frames, path, home, moon, "Spire")
	app.present(frames, path, home, home, "Spire")
	await _settle()
	check("job.replaced", app.result.get("target_key", {}), home)
	check("job.primary", app.result.get("perturber_keys", ["missing"]), [])
	check("job.analytic", app.get_node("Quality").text.contains("ANALYTIC"), true)
	await click("Back")
	check("job.back", closed == 1 and not app.visible, true)
	app.present(frames, path, home, {}, "Spire")
	check("job.bad_key", not app.working() and app.get_node("Run").disabled, true)
	app.present(frames, Forecast.new(), home, moon, "Spire")
	check("job.unsolved", not app.working() and app.get_node("Reset").disabled, true)
	app.present(frames, path, home, moon, "Spire")
	await press(KEY_TAB)
	check("job.focus", app.get_node("Start").has_focus(), true)
	await press(KEY_ESCAPE)
	check("job.unfocus", app.visible and not app.get_node("Start").has_focus(), true)
	await press(KEY_ESCAPE)
	check("job.escape", closed == 2 and not app.visible and app.result.is_empty(), true)


func _snapshot(craft, clock_s: float) -> void:
	var start: float = path.legs[1].start_s
	var target := moon.duplicate()
	app.present(frames, path, home, target, craft.state.name)
	target.body_id = "orra"
	check("job.rebuild", path.build(craft.state, clock_s, 1.0), true)
	await _settle()
	check("job.frozen_epoch", app.result.get("start_s"), start)
	check("job.frozen_target", app.result.get("target_key"), moon)
	check("job.frozen_impact", app.result.get("status", ""), "collision")
	await _edit("Duration", "0")
	await click("Run")
	await _settle()
	check("job.instant", app.result.get("points", []).size(), 1)
	check("job.no_span", not app.cursor.editable and app.get_node("Next").disabled, true)
	app.present(frames, path, home, moon, craft.state.name)
	check("job.free_running", app.working(), true)
