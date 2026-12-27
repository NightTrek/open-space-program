extends "res://tests/burn_day.gd"
## Read the real Spire instruments and point at the coast without running its clock.
const Footprint = preload("res://core/descent/footprint.gd")
const F = preload("res://core/rigid/frame.gd")
const Legend = preload("res://client/projection/legend.gd")
const Instruments = preload("res://client/flightline/instruments.gd")
var gauges
var chart


# Reuse the map's actual draw routine on the same coast. Collect the strings
# offscreen, leaving the real legend and the full-window captures untouched.
class Readback extends Legend:
	var lines := {}

	func _text(at: Vector2, value: String, size_px: int, _color: Color, _width := -1.0, _right := false) -> void:
		lines[at] = [value, size_px]


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	count += 1
	failed = failed or not ok
	print("CASE ", JSON.stringify({"id":"CENTRE_ALTITUDE." + id, "actual":actual, "expected":expected, "ok":ok}))


func _motion(at: Vector2) -> void:
	var mouse := InputEventMouseMotion.new()
	mouse.position = at
	mouse.global_position = at
	root.push_input(mouse, true)


func _heading(y: float) -> Label:
	for label in gauges.get_children():
		if label is Label and label.position == Vector2(15, y):
			return label
	return null


func _fits(label: Label) -> bool:
	var font := label.get_theme_font("font")
	var px := label.get_theme_font_size("font_size")
	var extent := font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px)
	return label.is_visible_in_tree() and gauges.get_global_rect().encloses(label.get_global_rect()) \
		and extent.x <= label.size.x and extent.y <= label.size.y


func _flight(tag: String, altitude: String, unit: String, speed: String) -> void:
	var state: Dictionary = line.active().state
	var height: float = F.norm(state.position_m) - state.environment.radius_m
	check(tag + ".radius", state.altitude_m, height)
	var title := _heading(238)
	var velocity := _heading(296)
	check(tag + ".height", [gauges._values[0].text, gauges._units[0].text], [altitude, unit])
	check(tag + ".title", title.text, "Centre altitude")
	check(tag + ".speed", [velocity.text, gauges._values[1].text, gauges._units[1].text], ["Inertial speed", speed, "m/s"])
	check(tag + ".fit", ([title, velocity] + gauges._values + gauges._units).all(_fits), true)
	# The theme's minimum height expands the requested 20 px to 23 px.
	check(tag + ".geometry", title.get_global_rect(), Rect2(29, 371, 147, 23))


func _help() -> void:
	var label := _heading(238)
	var before := root.gui_get_focus_owner()
	_motion(label.get_global_rect().get_center())
	check("help.hit", root.gui_get_hovered_control() == label, true)
	var hint := label.get_tooltip(label.size / 2)
	check("help.meaning", hint.contains("centre of mass") and hint.contains("reference sphere"), true)
	check("help.accessible", not hint.is_empty() and label.accessibility_description == hint, true)
	check("help.passive", before != null and root.gui_get_focus_owner() == before and label.focus_mode == Control.FOCUS_NONE, true)
	_motion(Vector2(5, 640))


func _map(tag: String, mode: String, sample: Dictionary, height: String) -> void:
	var legend = chart._legend
	check(tag + ".shown", legend.is_visible_in_tree() and legend.chart == chart and not deck.sky.visible, true)
	check(tag + ".unfocused", legend.focus_mode == Control.FOCUS_NONE and legend.mouse_filter == Control.MOUSE_FILTER_IGNORE, true)
	var ink := Readback.new()
	ink.chart = chart
	ink.position = -chart.size
	ink.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(ink)
	await process_frame
	var rows := ink.lines
	ink.free()
	var expected := [[mode, Legend.delay(sample.time_s)], ["CENTRE ALTITUDE", height],
		["INERTIAL SPEED", "%.1f m/s" % F.norm(sample.velocity_mps)]]
	var fits := true
	var columns := [286, 426, 583, 766]
	for i in 3:
		var x: int = columns[i]
		var heading: Array = rows.get(Vector2(x,470), ["",0])
		var number: Array = rows.get(Vector2(x,495), ["",0])
		check(tag + "." + ["time", "altitude", "speed"][i], [heading[0], number[0]], expected[i])
		fits = fits and heading[1] == 12 and number[1] == 17
		for line_item in [heading, number]:
			var extent := ThemeDB.fallback_font.get_string_size(line_item[0], HORIZONTAL_ALIGNMENT_LEFT, -1, line_item[1])
			fits = fits and extent.x < columns[i+1] - x and extent.y <= 25
	check(tag + ".fit", fits, true)


func _pad() -> void:
	var ship = line.active()
	var state: Dictionary = ship.state
	check("support", [state.name, state.tick, state.phase, state.environment.radius_m], ["Spire", 0, "pad", 1600000.0])
	check("hull", "%.6f m" % absf(Footprint.gap(ship, state, state.attitude_q)), "0.000000 m")
	check("centre", "%.6f m" % state.altitude_m, "6.034858 m")
	var saved: Dictionary = app.session.snapshot().duplicate(true)
	await click("Range/Fit")
	_flight("pad", "6.0", "m", "0.0")
	_help()
	await capture("centre_pad")
	await press(KEY_M)
	check("grounded", [chart.coast.kind, chart.probe.is_empty(), chart.coast.initial.altitude_m], ["Grounded", true, state.altitude_m])
	await _map("ground", "NOW", chart.coast.initial, "6.03 m")
	await capture("centre_ground")
	await press(KEY_M)
	check("pad.passive", app.session.snapshot() == saved and deck.sky.visible and not chart.visible, true)


func _forecast() -> Array:
	return [app.session.snapshot(), chart.coast, chart.coast.initial, chart.coast.events, chart.end_s, chart.traces,
		chart.markers, chart.zoom, chart.camera_name(), root.gui_get_focus_owner()]


func _climb() -> void:
	_tap("Range/Power/Guide")
	_tap("Range/Time/Speed0")
	await _advance("60")
	check("climb.stop", [line.clock_s, line.active().state.tick, deck.rate], [60.0, 7200, 0.0])
	_flight("climb", "11.12", "km", "482.9")
	await press(KEY_M)
	await click("Range/Fit")
	_motion(Vector2(5, 640))
	var now: Dictionary = chart.coast.initial
	check("coast", [now.altitude_m, now.time_s, chart.probe.is_empty()], [line.active().state.altitude_m, 0.0, true])
	var before := _forecast().duplicate(true)
	check("focus", root.gui_get_focus_owner() == deck.get_node("Fit"), true)
	await _map("now", "NOW", now, "11.12 km")
	await capture("centre_now")
	var centre: Vector2 = chart.global_position + chart.SCRUB.get_center()
	_motion(centre)
	var sample: Dictionary = chart.coast.at(chart.end_s * 0.5)
	var height: float = F.norm(sample.position_m) - chart.coast.radius_m
	var formatted := "%.2f km" % (height / 1000.0)
	check("midpoint", [Legend.delay(sample.time_s), formatted, "%.1f m/s" % F.norm(sample.velocity_mps)],
		["+54.2 s", "18.96 km", "298.4 m/s"])
	check("ruler", chart.probe == sample and height != now.altitude_m and height >= 1000.0 and not chart.pinned, true)
	await _map("preview", "PREVIEW", sample, formatted)
	check("preview.passive", _forecast() == before, true)
	for down in [true, false]:
		var tap := InputEventMouseButton.new()
		tap.position = centre
		tap.button_index = MOUSE_BUTTON_LEFT
		tap.pressed = down
		root.push_input(tap, true)
	_motion(Vector2(5, 640))
	check("locked", chart.pinned and chart.probe == sample, true)
	await _map("pin", "PINNED", sample, formatted)
	check("pin.live", [gauges._values[0].text, gauges._units[0].text], ["11.12", "km"])
	check("pin.passive", _forecast() == before, true)
	await capture("centre_pinned")
	await click("Range/Fit")
	check("reset", not chart.pinned and chart.probe.is_empty() and _forecast() == before, true)


func _units() -> void:
	# Exact display boundaries on a detached readout. No flight command or
	# picture uses these values.
	var mirror := Instruments.new()
	mirror.position = Vector2(-300, -600)
	root.add_child(mirror)
	var craft := {"state": line.active().state.duplicate(true)}
	var display := []
	for height in [9999.0, 9999.5]:
		craft.state.altitude_m = height
		mirror.present(craft)
		display.append([mirror._values[0].text, mirror._units[0].text])
	mirror.free()
	check("units.flight", display, [["9999.0", "m"], ["10.00", "km"]])
	var labels := []
	for metres in [0.25, 999.99, 1000.0, 1.25e6, 1.25e10]:
		labels.append(Legend.distance(metres))
	check("units.map", labels, ["25.0 cm", "999.99 m", "1.00 km", "1.25 Mm", "1.25e10 m"])
	check("units.fit", labels.all(func(text):
		return ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x < 583 - 426), true)


func run() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = root.content_scale_size
		DirAccess.make_dir_recursive_absolute("res://reports")
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://centre-altitude.json"
	root.add_child(app)
	await process_frame
	await click("Workshop/Fly")
	line = app.session.line
	deck = app.panels.Range
	gauges = deck.get_node("Attitude")
	chart = deck.chart
	await _pad()
	_units()
	await _climb()
	print("DONE ", count)
	quit(1 if failed else 0)
