extends "res://tests/burn_day.gd"
## Keyboard and pointer coverage through the actual range, independent of
## a transfer. Surveying and editing fields must never fire a live engine.
const ROOT := "Range/Descent/"
var panel


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	failed = failed or not ok
	count += 1
	print("CASE ", JSON.stringify({"id": "DESCENT_DAY." + id, "ok": ok, "actual": actual, "expected": expected}))


func open_page(tag: String) -> bool:
	await press(KEY_L)
	panel = deck.get_node_or_null("Descent")
	check(tag + ".visible", panel != null and panel.is_visible_in_tree(), true)
	return panel != null and panel.is_visible_in_tree()


func key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = down
	root.push_input(event, true)


func mark(site: Vector2, button: MouseButton) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = button
		event.position = site
		event.pressed = down
		root.push_input(event, true)
		await process_frame


func _controls() -> void:
	await click("Workshop/Fly")
	deck = app.panels.Range
	line = app.session.line
	var before := line.snapshot()
	if not await open_page("controls"):
		return
	check("controls.bounds", panel.get_global_rect() == Rect2(0, 76, 1280, 724), true)
	check("controls.hidden", not deck.sky.visible and not deck.chart.visible, true)
	check("controls.paused", deck.rate == 0.0 and not deck.busy(), true)
	check("controls.parked", panel.reading.status, "grounded")
	check("controls.air", panel.reading.atmosphere, true)
	var chart: Control = panel.get_node("Survey")
	var centre: Vector2 = chart.get_global_rect().get_center()
	await mark(centre + Vector2(90, -70), MOUSE_BUTTON_LEFT)
	check("controls.north", panel.reading.site.lat_rad > 0.0, true)
	check("controls.east", panel.reading.site.lon_rad > 0.0, true)
	var selected: Dictionary = panel.reading.site
	var scale_m: float = chart.plane.metres_per_pixel
	await mark(centre, MOUSE_BUTTON_WHEEL_UP)
	check("controls.zoom", chart.plane.metres_per_pixel < scale_m, true)
	await click(ROOT + "Fit")
	await click(ROOT + "Track")
	check("controls.remember", panel.reading.site, selected)
	await text_in(ROOT + "Latitude", "91")
	await click(ROOT + "Set")
	check("controls.refused", panel.reading.site, selected)
	check("controls.latitude_issue", panel.issue.contains("latitude"), true)
	await text_in(ROOT + "Latitude", "0.001")
	await text_in(ROOT + "Longitude", "-0.012")
	await press(KEY_Z)
	check("controls.focus", before == line.snapshot(), true)
	await press(KEY_ESCAPE)
	await click(ROOT + "Set")
	check("controls.west", absf(rad_to_deg(panel.reading.site.lon_rad)+0.012) < 1e-10, true)
	await inspect("descent_pad")
	await click(ROOT + "Clear")
	check("controls.clear", panel.reading.site, {})
	await click(ROOT + "Here")
	check("controls.here", panel.reading.target.distance_m, 0.0)
	check("controls.readonly", before == line.snapshot(), true)
	await text_in(ROOT + "Throttle", "32.5")
	await click(ROOT + "Apply")
	check("controls.demand", line.active().state.controls.throttle, 0.325)
	await press(KEY_X)
	check("controls.cut", line.active().state.controls.throttle, 0.0)
	await press(KEY_Z)
	check("controls.full", line.active().state.controls.throttle, 1.0)
	await click(ROOT + "Cut")
	await click(ROOT + "Gear")
	check("controls.stow", line.active().state.controls.gear, 0.0)
	await press(KEY_G)
	check("controls.deploy", line.active().state.controls.gear, 1.0)
	key(KEY_W, true)
	check("controls.pitch", line.active().state.controls.pitch, 1.0)
	key(KEY_S, true)
	check("controls.both", line.active().state.controls.pitch, 0.0)
	key(KEY_W, false)
	check("controls.opposite", line.active().state.controls.pitch, -1.0)
	await press(KEY_L)
	check("controls.exit", panel.visible, false)
	check("controls.neutral", line.active().state.controls.pitch, 0.0)
	check("controls.restored", deck.sky.visible, true)
	if not await open_page("return"):
		return
	await text_in(ROOT + "Interval", "0.25")
	await click(ROOT + "Advance")
	await _wait()
	check("controls.advance", line.clock_s, 0.25)
	await click(ROOT + "Play")
	check("controls.running", deck.rate, 1.0)
	await press(KEY_SPACE)
	check("controls.stop", deck.rate, 0.0)
	await press(KEY_ESCAPE)
	check("controls.returned", deck.sky.visible and not panel.visible, true)


func run() -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://descent-input.json"
	root.add_child(app)
	await process_frame
	await _controls()
	print("DONE ", count)
	quit(1 if failed else 0)
