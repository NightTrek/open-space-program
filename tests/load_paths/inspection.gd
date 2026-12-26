extends "res://tests/drafting_ui.gd"
## Walk the same stack from the assembly hall to full thrust and separation.
## Only the pilot clicks change motion. The instrument has no save record.
const DESIGN := "Workshop/LoadPaths/"
const FLIGHT := "Range/LoadPaths/"
const Loads = preload("res://core/load_paths/loads.gd")
var deck


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	failed = failed or not ok
	count += 1
	print("CASE ", JSON.stringify({"id": "STRESS." + id, "ok": ok, "actual": actual, "expected": expected}))


func run() -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://path-day.json"
	root.add_child(app)
	await process_frame
	if OS.get_cmdline_user_args().has("path_reload"):
		await _restore()
	else:
		await _design()
		if not failed:
			await _operation()
	print("DONE ", count)
	quit(1 if failed else 0)


func _mouse(point: Vector2, key: MouseButton, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = key
	event.position = point
	event.pressed = down
	root.push_input(event, true)
	await process_frame


func _pick(figure, id: int) -> void:
	var position: Vector2 = figure.camera.unproject_position(figure.rig.actors[id].position)
	var screen: Vector2 = figure.global_position + position
	await _mouse(screen, MOUSE_BUTTON_LEFT, true)
	await _mouse(screen, MOUSE_BUTTON_LEFT, false)


func _gestures(page) -> void:
	var figure = page.figure
	var camera: Camera3D = figure.camera
	var start: Vector2 = figure.get_global_rect().get_center()
	var full: float = camera.size
	await _pick(figure, 6)
	check("mouse.pick_tank", page.model.id, 6)
	await _mouse(start, MOUSE_BUTTON_WHEEL_UP, true)
	await _mouse(start, MOUSE_BUTTON_WHEEL_UP, false)
	check("mouse.zoom", camera.size < full, true)
	var last: Transform3D = camera.transform
	for action in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		await _mouse(start, action, true)
		var gesture := InputEventMouseMotion.new()
		gesture.relative = Vector2(63, 24)
		gesture.position = start + gesture.relative
		gesture.button_mask = MOUSE_BUTTON_MASK_LEFT if action == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT
		root.push_input(gesture, true)
		await process_frame
		await _mouse(gesture.position, action, false)
		if action == MOUSE_BUTTON_LEFT:
			check("mouse.orbit", camera.basis != last.basis, true)
		else:
			check("mouse.pan", camera.position != last.origin and camera.basis == last.basis, true)
		last = camera.transform
	check("mouse.no_pick_on_drag", page.model.id, 6)
	await click(DESIGN + "Front")
	var on_screen := true
	for point in figure.rig.corners:
		on_screen = on_screen and Rect2(Vector2.ZERO, figure.size).has_point(camera.unproject_position(point))
	check("mouse.fit", on_screen, true)


func _design() -> void:
	var before: Dictionary = app.session.snapshot()
	await click("Workshop/Analysis")
	check("design.open", app.has_node("Workshop/Overlay/Loads"), true)
	if failed:
		return
	await click("Workshop/Overlay/Loads")
	var page = app.get_node(DESIGN)
	check("design.selected", page.model.id, 6)
	check("design.ids", page.model.chain, [6, 5, 4, 3, 1])
	check("design.branch", page.model.report.joints.size(), 6)
	check("design.mass", page.model.report.mass_kg, 30278.0)
	check("design.blueprint", page.model.report.source, "design")
	check("design.no_thrust", page.has_node("Stage"), false)
	await click(DESIGN + "Next")
	check("design.engine", page.model.id, 7)
	check("design.route", page.model.chain, [7, 6, 5, 4, 3, 1])
	await click(DESIGN + "More")
	check("design.ancestor", page.model.cut_id(), 3)
	await click(DESIGN + "Less")
	check("design.leaf", page.model.cut_id(), 7)
	await click(DESIGN + "Split")
	check("design.spread", page.figure.separated, true)
	await inspect("load_stack")
	await _gestures(page)
	await press(KEY_ESCAPE)
	check("design.close", not page.is_visible_in_tree(), true)
	check("design.untouched", app.session.snapshot() == before, true)
	await click("Workshop/Horizontal")
	await click("Workshop/Analysis")
	await click("Workshop/Overlay/Loads")
	check("airframe.landscape", page.figure.horizontal, true)
	check("airframe.parts", page.model.report.parts.size() > 7, true)
	check("airframe.compact", page.figure.separated, false)
	await inspect("load_plane")
	await click(DESIGN + "Back")
	await click("Workshop/Vertical")
	check("rocket.same", app.session.library.bench.title, "Spire")


func _open() -> void:
	await click("Range/Measure")
	await click("Range/Report/Focus6")
	await click("Range/Report/Structure")


func _step(seconds: String) -> void:
	await text_in(FLIGHT + "Interval", seconds)
	await click(FLIGHT + "Advance")
	while deck.busy():
		await process_frame
	await process_frame


func _operation() -> void:
	await click("Workshop/Fly")
	deck = app.panels.Range
	line = app.session.line
	var before := line.snapshot()
	await _open()
	var page = app.get_node_or_null(FLIGHT)
	check("open", page != null and page.is_visible_in_tree(), true)
	if failed:
		return
	check("chosen", page.model.id, 7)
	check("off", page.model.report.source, "off")
	check("nothing_invented", page.model.joint().axial_n, null)
	await click(FLIGHT + "Watch")
	check("sampler", Loads.watching(line.active()), true)
	check("no_changes", line.snapshot() == before, true)
	check("request", page.model.report.available, false)
	await click(FLIGHT + "Full")
	await click(FLIGHT + "Stage")
	await _step("2.375")
	check("clock", line.clock_s, 2.375)
	check("powered", line.active().state.thrust_n > 0.0, true)
	check("force", page.model.report.source, "step")
	check("tick", page.model.report.sample_s, line.clock_s)
	check("loaded", page.model.joint().load_n > 1e5, true)
	check("reaction", page.model.joint().axial_n < 0.0, true)
	check("actual", page.model.joint().force_n, Loads.view(line.active()).joints.back().force_n)
	check("external.control", page.has_node("Applied"), true)
	if page.has_node("Applied"):
		var stamp := line.snapshot()
		await click(FLIGHT + "Applied")
		var table = page.get_node("Sources")
		check("external.open", table.is_visible_in_tree(), true)
		check("external.forward", table.item().force_n[1] > 4e5, true)
		await click(FLIGHT + "Sources/aero")
		check("external.drag", table.item().force_n[1] < -1.0, true)
		check("external.direction", page.figure.load_arrow().vector, table.item().force_n)
		check("external.center", page.figure.load_arrow().point, page.model.report.sample_center_m)
		await inspect("load_air")
		await click(FLIGHT + "Sources/Local")
		check("external.part", table.item() == page.model.parts[7].channels.aero, true)
		check("external.origin", page.figure.load_arrow().point, page.model.parts[7].position_m)
		await click(FLIGHT + "Sources/engine")
		check("external.motor", table.item().force_n[1] > 4e5, true)
		await click(FLIGHT + "Prev")
		check("external.tank", table.item().force_n, [0.0, 0.0, 0.0])
		await click(FLIGHT + "Next")
		await click(FLIGHT + "Applied")
		check("external.close", table.is_visible_in_tree(), false)
		check("external.detached", stamp == line.snapshot(), true)
	var old := line.snapshot()
	await click(FLIGHT + "Row2")
	check("step_cut", page.model.cut_id(), 5)
	var total: Array = page.model.joint().force_n
	await click(FLIGHT + "Share")
	check("share", page.model.mode, "share")
	check("component", page.model.joint().source_id, 7)
	check("specific", page.model.joint().force_n != total, true)
	check("route", page.model.joint().child_id, 5)
	await inspect("load_engine")
	await click(FLIGHT + "Total")
	check("sum", page.model.joint().force_n, total)
	await click(FLIGHT + "Share")
	await _pick(page.figure, 1)
	check("root.part", page.model.id, 1)
	check("root.mode", page.model.mode, "total")
	check("root.empty", page.model.joint(), {})
	check("root.unavailable", page.get_node("Share").disabled, true)
	await click(FLIGHT + "Prev")
	check("root.previous", page.model.id, 7)
	await click(FLIGHT + "Side")
	await click(FLIGHT + "Fit")
	check("frozen", old == line.snapshot(), true)
	await click(FLIGHT + "Back")
	check("leave", deck.pages.current == null and deck.sky.visible, true)
	check("continuous", Loads.watching(line.active()), true)
	await click("Nav/Save")
	check("written", FileAccess.file_exists(app.slot + ".workshop"), true)


func _restore() -> void:
	await click("Nav/Restore")
	deck = app.panels.Range
	line = app.session.line
	check("restored", app.page, "Range")
	check("clock", line.clock_s, 2.375)
	check("detached", Loads.watching(line.active()), false)
	await _open()
	var page = app.get_node(FLIGHT)
	check("no_frozen_sample", page.model.report.source, "off")
	await click(FLIGHT + "Watch")
	await _step("0.125")
	check("refresh", page.model.report.live, true)
	await click(FLIGHT + "Cut")
	await click(FLIGHT + "Stage")
	check("staged", line.pieces().size(), 2)
	check("new_part", page.model.id != 7, true)
	check("separation", page.model.report.separation.is_empty(), false)
	await click(FLIGHT + "Impulse")
	check("event", page.model.mode, "impulse")
	check("time", page.model.report.separation.sample_s, line.clock_s)
	check("reindexed", page.model.chain.has(7), false)
	await inspect("load_split")
	await _pick(page.figure, 1)
	check("separation.root", page.model.id, 1)
	check("separation.receipt", page.model.metrics()[0][0], "Release impulse")
	check("separation.order", page.model.metrics()[1][1], "Primary")
	await click(FLIGHT + "Watch")
	check("stopped", Loads.watching(line.active()), false)
	check("expired", page.model.report.source, "off")
	await click(FLIGHT + "Back")
	await click("Range/Flights")
	await click("Range/Report/Focus1")
	check("spent_stage", line.focus, 1)
	await click("Range/Measure")
	await click("Range/Report/Structure")
	check("secondary", page.model.report.separation.is_empty(), false)
	check("piece", page.model.report.parts.any(func(p): return p.id == 7), true)
	await press(KEY_ESCAPE)
	check("escape", deck.pages.current == null, true)
