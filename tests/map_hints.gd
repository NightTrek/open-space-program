extends "res://tests/centre_altitude.gd"
## Exercise the same map before and after liftoff, with the flight paused.
## Readback calls the real legend's drawing code offscreen.


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	count += 1
	failed = failed or not ok
	print("CASE ", JSON.stringify({"id":"MAP_HINTS." + id, "actual":actual, "expected":expected, "ok":ok}))


func _button(at: Vector2, key: MouseButton, down: bool, shift := false, twice := false) -> void:
	var event := InputEventMouseButton.new()
	event.position = chart.global_position + at
	event.global_position = event.position
	event.button_index = key
	event.pressed = down
	event.shift_pressed = shift
	event.double_click = twice
	root.push_input(event, true)


func _drag(at: Vector2, delta: Vector2, key := MOUSE_BUTTON_LEFT) -> void:
	_button(at, key, true)
	var move := InputEventMouseMotion.new()
	move.position = chart.global_position + at + delta
	move.global_position = move.position
	move.relative = delta
	root.push_input(move, true)
	_button(at + delta, key, false)


func _hints(tag: String, track: bool, future: bool) -> void:
	var ink := Readback.new()
	ink.chart = chart
	ink.position = -chart.size
	ink.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(ink)
	await process_frame
	var rows := ink.lines
	ink.free()
	var top: Array = rows.get(Vector2(282, 553), ["", 0])
	var gestures := ["Drag to pan", "Wheel to zoom", "Double-click to fit"]
	if not track:
		gestures.insert(1, "Right-drag to rotate")
	if future:
		gestures.insert(gestures.size() - 1, "Click to pin")
	var gap := "    /    " if track else "   /   "
	check(tag + ".plot", top[0], gap.join(gestures))
	var wheel: Array = rows.get(Vector2(282, 570), ["", 0])
	check(tag + ".shift", wheel[0], "Shift + wheel adjusts the forecast" if future else "")
	var lower := rows.keys().filter(func(at): return at.y == 570)
	lower.sort_custom(func(a, b): return a.x < b.x)
	var keys := []
	var font := ThemeDB.fallback_font
	var fits: bool = top[1] == 13 and font.get_string_size(top[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x <= 723
	fits = fits and 553 - font.get_ascent(13) >= 533 and 553 + font.get_descent(13) <= 570 - font.get_ascent(12)
	var end := 282.0
	for at in lower:
		var row: Array = rows[at]
		var left: float = at.x
		if at.x != 282:
			keys.append(row[0])
			left -= 21  # The stroke sits to the left of each colour key.
		fits = fits and row[1] == 12 and left >= end
		end = at.x + font.get_string_size(row[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	check(tag + ".keys", keys, ["Drag time ruler", "Coast", "In air"] if future else ["Coast", "In air"])
	check(tag + ".fit", fits and end <= chart.CLEAR.end.x and 570 + font.get_descent(12) <= chart.CLEAR.end.y, true)


func _camera_gestures(tag: String, track: bool) -> void:
	var centre: Vector2 = chart.PLOT.get_center()
	var first := Vector2(21, 13)
	var second := Vector2(-15, 20)
	_drag(centre, first)
	check(tag + ".pan", chart._pan, first)
	_drag(centre, second, MOUSE_BUTTON_RIGHT)
	check(tag + ".right", [chart._pan, chart._spin],
		[first + second, Vector2.ZERO] if track else [first, second * 0.008])
	_button(centre, MOUSE_BUTTON_WHEEL_UP, true)
	check(tag + ".zoom", chart.zoom, 1.21)
	_button(centre, MOUSE_BUTTON_LEFT, true, false, true)
	_button(centre, MOUSE_BUTTON_LEFT, false)
	check(tag + ".refit", [chart._pan, chart._spin, chart.zoom], [Vector2.ZERO, Vector2.ZERO, 1.0])


func _supported(tag: String, track: bool) -> void:
	var saved := _forecast().duplicate(true)
	check(tag + ".ground", [chart.coast.kind, chart.end_s, chart.traces[0].points.size()], ["Grounded", 0.0, 1])
	var point: Vector2 = chart.project(chart.coast.initial)
	check(tag + ".in_plot", chart.PLOT.has_point(point), true)
	_button(point, MOUSE_BUTTON_LEFT, true)
	_button(point, MOUSE_BUTTON_LEFT, false)
	check(tag + ".click", not chart.pinned and chart.probe.is_empty(), true)
	_drag(chart.SCRUB.get_center(), Vector2(178, 0))
	check(tag + ".scrub", not chart.pinned and chart.probe.is_empty(), true)
	_button(point, MOUSE_BUTTON_WHEEL_UP, true, true)
	check(tag + ".no_forecast", [chart.end_s, chart._duration, chart.zoom], [0.0, 0.0, 1.0])
	_camera_gestures(tag, track)
	_motion(Vector2(5, 640))
	await _hints(tag, track, false)
	await _map(tag + ".readout", "NOW", chart.coast.initial, "6.03 m")
	check(tag + ".live", [gauges._values[0].text, gauges._units[0].text, gauges._values[1].text], ["6.0", "m", "0.0"])
	check(tag + ".unchanged", _forecast() == saved and not chart.pinned and chart.probe.is_empty(), true)
	await capture("map_hints_" + tag)


func _flying(tag: String, track: bool) -> void:
	var saved := _forecast().duplicate(true)
	var span: float = chart.end_s
	check(tag + ".future", span > 0 and chart.coast.initial.altitude_m == line.active().state.altitude_m, true)
	_camera_gestures(tag, track)
	var path: PackedVector2Array = chart.traces[0].screen
	var point := path[path.size() >> 2]
	check(tag + ".in_plot", chart.PLOT.has_point(point), true)
	_motion(chart.global_position + point)
	var preview: Dictionary = chart.probe.duplicate(true)
	check(tag + ".hover", preview.get("time_s", 0.0) > 0 and preview == chart.coast.at(preview.time_s), true)
	_button(point, MOUSE_BUTTON_LEFT, true)
	_button(point, MOUSE_BUTTON_LEFT, false)
	_motion(Vector2(5, 640))
	check(tag + ".pin", chart.pinned and chart.probe == preview, true)
	_button(chart.PLOT.get_center(), MOUSE_BUTTON_WHEEL_DOWN, true, true)
	check(tag + ".shorter", [chart.end_s, chart.pinned, chart.zoom], [span * (1.0 / 1.21), false, 1.0])
	await click("Range/Fit")
	check(tag + ".duration_reset", chart.end_s, span)
	var fraction := 0.75 if track else 0.25
	var sample: Dictionary = chart.coast.at(span * fraction)
	_drag(chart.SCRUB.get_center(), Vector2(178 if track else -178, 0))
	_motion(Vector2(5, 640))
	check(tag + ".scrub", chart.pinned and chart.probe == sample, true)
	await _hints(tag, track, true)
	await _map(tag + ".readout", "PINNED", sample, Legend.distance(F.norm(sample.position_m) - chart.coast.radius_m))
	check(tag + ".live", [gauges._values[0].text, gauges._units[0].text, gauges._values[1].text], ["11.12", "km", "482.9"])
	check(tag + ".unchanged", _forecast() == saved and chart.probe == sample and chart.pinned, true)
	await capture("map_hints_" + tag)
	await click("Range/Fit")
	check(tag + ".release", _forecast() == saved and chart.probe.is_empty() and not chart.pinned, true)


func run() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = root.content_scale_size
		DirAccess.make_dir_recursive_absolute("res://reports")
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://map-hints.json"
	root.add_child(app)
	await process_frame
	await click("Workshop/Fly")
	line = app.session.line
	deck = app.panels.Range
	gauges = deck.get_node("Attitude")
	chart = deck.chart
	check("pad.clock", [line.active().state.name, line.active().state.phase, line.clock_s, deck.rate], ["Spire", "pad", 0.0, 0.0])
	_flight("pad.live", "6.0", "m", "0.0")
	await press(KEY_M)
	await click("Range/Fit")
	check("pad.camera", chart.camera_name(), "Inertial")
	await _supported("pad", false)
	await press(KEY_C)
	check("ground.camera", chart.camera_name(), "Ground track")
	await _supported("ground", true)
	await press(KEY_C)
	await press(KEY_M)
	check("pad.return", deck.sky.visible and not chart.visible and line.clock_s == 0, true)
	_tap("Range/Power/Guide")
	_tap("Range/Time/Speed0")
	await _advance("60")
	check("ascent.clock", [line.clock_s, line.active().state.tick, deck.rate], [60.0, 7200, 0.0])
	_flight("ascent.live", "11.12", "km", "482.9")
	await press(KEY_M)
	await click("Range/Fit")
	check("coast.camera", chart.camera_name(), "Inertial")
	await _flying("coast", false)
	await press(KEY_C)
	check("track.camera", chart.camera_name(), "Ground track")
	await _flying("track", true)
	check("ascent.paused", [line.clock_s, line.active().state.tick, deck.rate], [60.0, 7200, 0.0])
	print("DONE ", count)
	quit(1 if failed else 0)
