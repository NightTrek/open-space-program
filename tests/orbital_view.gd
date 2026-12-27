extends "res://tests/program.gd"
## Exercise a real sandbox Chart with the standalone instrument area cleared.
## The deck owns all pilot commands, time and modal transitions.
const VIEW := "res://client/sandbox/orbital_view/view.gd"
var deck
var chart
var wide


func _button(at: Vector2, key: MouseButton, down: bool, twice := false, shift := false) -> void:
	var event := InputEventMouseButton.new()
	event.position = at
	event.button_index = key
	event.pressed = down
	event.double_click = twice
	event.shift_pressed = shift
	root.push_input(event, true)


func _move(at: Vector2, delta := Vector2.ZERO, mask := 0) -> void:
	var event := InputEventMouseMotion.new()
	event.position = at
	event.relative = delta
	event.button_mask = mask
	root.push_input(event, true)


func _tap(at: Vector2, twice := false) -> void:
	_button(at, MOUSE_BUTTON_LEFT, true, twice)
	_button(at, MOUSE_BUTTON_LEFT, false)


func _scroll(at: Vector2, shift := false) -> void:
	# A pressed mouse button retains GUI capture until its matching release.
	for down in [true, false]:
		_button(at, MOUSE_BUTTON_WHEEL_UP, down, false, shift)


func _drag(at: Vector2, by: Vector2, key := MOUSE_BUTTON_LEFT) -> void:
	_button(at, key, true)
	_move(at + by, by, MOUSE_BUTTON_MASK_RIGHT if key == MOUSE_BUTTON_RIGHT else MOUSE_BUTTON_MASK_LEFT)
	_button(at + by, key, false)


func _key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = down
		root.push_input(event, true)


func _point(seconds: float) -> Vector2:
	var local: Vector2 = chart.project(chart.coast.at(seconds)) - chart.PLOT.position
	return chart._plot.get_global_transform_with_canvas() * local


func _atlas_pixels(button: Button) -> void:
	# A covered button remains focusable. Check for both its bright face and
	# the dark lettering in the same frame that was archived for inspection.
	if DisplayServer.get_name() == "headless":
		return
	var frame := root.get_texture().get_image()
	var rect := Rect2i(button.get_global_rect().grow(-4.0))
	var bright := 0
	var ink := 0
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var pixel := frame.get_pixel(x, y)
			bright += int(pixel.g > 0.68 and pixel.g > pixel.r * 1.18)
			ink += int(pixel.get_luminance() < 0.12)
	check("orbital.atlas_pixels", bright > rect.get_area() / 2 and ink > 30, true)


func run() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = root.content_scale_size
		DirAccess.make_dir_recursive_absolute("res://reports")
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(app)
	var line = app.session.line
	check("orbital.rehearsal", line.rehearse(), true)
	app.show_page("Range")
	deck = app.panels.Range
	chart = deck.chart
	await process_frame
	var original: Dictionary = app.session.snapshot()
	var owner: String = line.control_owner()
	var compact: Rect2 = chart.get_node("System").get_rect()
	var small: Rect2 = chart._plot.get_global_rect()
	_key(KEY_M)
	check("orbital.map", chart.visible and not deck.sky.visible, true)
	check("orbital.detailed", small, Rect2(272, 181, 736, 341))
	var coast = chart.coast
	var chrome := []
	# Simulate the host's responsibility, not the component's. Leave report,
	# modal pages, and the real chart's own buttons with their original owners.
	if ResourceLoader.exists(VIEW):
		wide = load(VIEW).new()
		wide.mount(deck)
		wide.activate()
		check("orbital.opt_in", app.nav.visible and deck.get_node("Power").visible, true)
		app.nav.hide()
		for node in deck.get_children():
			if node is Control and node.visible and node != chart:
				chrome.append(node)
				node.hide()
	await process_frame
	var plot: Rect2 = chart._plot.get_global_rect()
	var fraction := plot.get_area() / (1280.0 * 800.0)
	print("Orbit plot ", plot, "  fraction ", fraction)
	check("orbital.wide", fraction >= 0.70 and plot.position.y >= 55.99, true)
	if wide:
		check("orbital.same_solution", coast == chart.coast, true)
		check("orbital.square_pixels", is_equal_approx(plot.size.x / 736, plot.size.y / 341), true)
		check("orbital.visible_bounds", wide.plot_rect.is_equal_approx(plot), true)
		check("orbital.inspect_only", line.control_owner(), owner)
		await _journey()
		check("orbital.pilot", line.control_owner(), owner)
		check("orbital.round_trip", app.session.snapshot() == original, true)
		wide.deactivate()
		for node in chrome:
			node.show()
		app.nav.show()
		check("orbital.restore_plot", chart._plot.get_global_rect(), small)
		check("orbital.restore_atlas", chart.get_node("System").get_rect(), compact)
		check("orbital.restore_input", chart.is_processing_input() and chart._legend.visible, true)
		chart.frame_all()
		_tap(chart.global_position + chart.SCRUB.get_center())
		check("orbital.restore_scrub", chart.pinned, true)
		_key(KEY_M)
		check("orbital.exterior", deck.sky.visible and not chart.visible, true)
		check("orbital.identical", app.session.snapshot() == original, true)
		await _pad(chrome)
	print("DONE ", count)
	quit(1 if failed else 0)


func _refresh_help() -> void:
	# capture() may resume at frame_post_draw. process_frame fires before
	# Control._process, so wait through a complete pass before reading labels.
	await process_frame
	await process_frame


func _pad(chrome: Array) -> void:
	check("orbital.pad.rollout", app.session.rollout(), true)
	app.show_page("Range")
	_key(KEY_M)
	for node in chrome:
		node.hide()
	app.nav.hide()
	wide.activate()
	var before: Dictionary = app.session.snapshot()
	check("orbital.pad.kind", chart.coast.kind, "Grounded")
	check("orbital.pad.horizon", chart.end_s, 0.0)
	check("orbital.pad.no_ruler", wide.get_node("Ruler").visible, false)
	var help: Label = wide.get_node_or_null("ForecastHelp")
	var motion: Label = wide.get_node_or_null("MotionHelp")
	check("orbital.pad.no_hint", help != null and not help.visible, true)
	check("orbital.pad.turn", motion != null and motion.text.contains("rotate"), true)
	_drag(wide.ruler_rect.get_center(), Vector2(150, 0))
	_scroll(wide.plot_rect.get_center(), true)
	check("orbital.pad.no_future", not chart.pinned and chart.end_s == 0.0, true)
	_key(KEY_C)
	await _refresh_help()
	check("orbital.pad.track", chart.tracking and not wide.get_node("Ruler").visible, true)
	check("orbital.pad.no_turn", motion != null and not motion.text.contains("rotate"), true)
	check("orbital.pad.same", app.session.snapshot() == before, true)
	var line = app.session.line
	check("orbital.pad.guide", line.guide(150000.0), true)
	check("orbital.pad.leave", line.advance(3.0), true)
	deck.refresh()
	await _refresh_help()
	check("orbital.ascent.ruler", chart.end_s > 0.0 and wide.get_node("Ruler").visible, true)
	check("orbital.ascent.hint", help != null and help.visible and help.text.contains("pin"), true)
	var model: String = wide.get_node("Model").text
	check("orbital.ascent.cutoff", model.begins_with("If cut now") and model.contains("no thrust or drag"), true)
	wide.deactivate()


func _journey() -> void:
	var atlas: Button = chart.get_node("System")
	var frame: Button = wide.get_node("Frame")
	var fit: Button = wide.get_node("Fit")
	check("orbital.atlas_layer", atlas.get_index() > wide.get_index(), true)
	var areas: Array[Rect2] = [wide.plot_rect, wide.ruler_rect]
	for button in [frame, fit, atlas]:
		var rect: Rect2 = button.get_global_rect()
		check("orbital.separate." + button.name, areas.all(func(other): return not rect.intersects(other)), true)
		check("orbital.enabled." + button.name, button.is_visible_in_tree() and not button.disabled, true)
		areas.append(rect)
	check("orbital.model", wide.get_node("Model").text.contains("Gravity only"), true)
	check("orbital.frame", frame.text.contains("Inertial"), true)
	check("orbital.current", not chart.pinned and chart.probe.is_empty(), true)
	await capture("orbital_view")
	_atlas_pixels(atlas)
	var span: float = chart.end_s
	var when := span * 0.22
	var start := _point(when)
	_move(start)
	check("orbital.hover", not chart.probe.is_empty() and absf(chart.probe.time_s - when) < 1.0, true)
	_tap(start)
	check("orbital.pin", chart.pinned and absf(chart.probe.time_s - when) < 1.0, true)
	_scroll(start)
	check("orbital.one_zoom", is_equal_approx(chart.zoom, 1.21), true)
	check("orbital.anchor", start.distance_to(_point(when)) < 0.05, true)
	var delta := Vector2(26, 15)
	_drag(start, delta)
	check("orbital.pan", (_point(when) - start).distance_to(delta) < 0.05, true)
	var before := _point(when)
	_drag(wide.plot_rect.get_center(), Vector2(-130, 92), MOUSE_BUTTON_RIGHT)
	check("orbital.turn", before.distance_to(_point(when)) > 3.0, true)
	_tap(wide.plot_rect.get_center(), true)
	check("orbital.fit", not chart.pinned and _point(when).distance_to(start) < 0.05, true)
	var ruler: Rect2 = wide.ruler_rect
	var quarter := ruler.get_center() - Vector2(ruler.size.x * 0.25, 0)
	_drag(quarter, Vector2(ruler.size.x * 0.5, 0))
	check("orbital.scrub", chart.pinned and absf(chart.probe.time_s - span * 0.75) < 0.02, true)
	await process_frame
	await capture("orbital_pin")
	var locked: Dictionary = chart.probe.duplicate(true)
	_tap(Vector2(395, 675))
	_scroll(atlas.get_global_rect().get_center())
	check("orbital.outside", chart.probe == locked and chart.zoom == 1.0, true)
	_key(KEY_M)
	check("orbital.out", not wide.is_visible_in_tree() and deck.sky.visible, true)
	_key(KEY_M)
	check("orbital.return", wide.is_visible_in_tree() and chart.probe == locked, true)
	deck.get_node("Flights").pressed.emit()
	check("orbital.report", deck.get_node("Report").visible, true)
	_scroll(start)
	_tap(quarter)
	check("orbital.shield", chart.zoom == 1.0 and chart.probe == locked, true)
	_key(KEY_ESCAPE)
	_scroll(start)
	check("orbital.after_report", is_equal_approx(chart.zoom, 1.21), true)
	_tap(fit.get_global_rect().get_center())
	check("orbital.fit_button", not chart.pinned and chart.zoom == 1.0, true)
	_tap(frame.get_global_rect().get_center())
	check("orbital.ground", chart.tracking and chart.probe.is_empty(), true)
	_key(KEY_C)
	check("orbital.camera", not chart.tracking, true)
	_scroll(start, true)
	check("orbital.forecast", is_equal_approx(chart.end_s, span * 1.21) and chart.zoom == 1.0, true)
	_tap(quarter)
	var selected: Dictionary = chart.probe.duplicate(true)
	atlas.grab_focus()
	_key(KEY_ENTER)
	check("orbital.atlas", deck.pages.current != null and not chart.visible, true)
	_key(KEY_ESCAPE)
	check("orbital.back", chart.visible and chart.probe == selected and deck.pages.current == null, true)
	var children: int = chart.get_child_count()
	var orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	for i in 3:
		wide.deactivate()
		wide.activate()
	check("orbital.children", chart.get_child_count(), children)
	check("orbital.orphans", Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT), orphans)
	check("orbital.selection", chart.probe == selected and chart.pinned, true)
	_scroll(start)
	check("orbital.single_listener", is_equal_approx(chart.zoom, 1.21), true)
