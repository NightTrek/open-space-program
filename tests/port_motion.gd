extends "res://tests/docking_day.gd"
## Read the actual HUD and console through a guided capture and release.
const Glass = preload("res://client/berthing/glass.gd")
const Console = preload("res://client/berthing/console.gd")
const UI = preload("res://client/program/palette.gd")
const STILL := ["0.000 m", "0.000 m", "0.000 m/s", "0.000 m/s"]


# Run the production draw calls offscreen. Record the text and ink passed to the font.
class Readout:
	extends "res://client/berthing/glass.gd"
	var samples := []
	var closures := []
	var captions := []

	func _draw() -> void:
		closures.clear()
		captions.clear()
		if samples.is_empty():
			super._draw()
		else:
			for state in samples:
				_readings(state)

	func _word(_at: Vector2, text: String, ink := LIGHT, _points := 14, _align := 0) -> void:
		if text.ends_with(" m/s"):
			closures.append([text, ink.to_html()])
		elif text.begins_with("Chaser") or text.begins_with("Target"):
			captions.append(text)


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("motion." + id, actual, expected)


func _readout(eye, samples := []) -> Readout:
	var probe := Readout.new()
	probe.eye = eye
	probe.samples = samples
	probe.size = eye.size
	probe.position = -probe.size
	probe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(probe)
	await process_frame
	return probe


func _sides(ui) -> Array:
	var labels: Dictionary = ui.labels
	return [labels.Value0.text, labels.Value1.text, labels.Detail0.text, labels.Detail1.text]


func _motion(s: Dictionary) -> Array:
	return [s.closure_mps, s.right_m, s.up_m, s.right_mps, s.up_mps]


func _observe(tag: String, flight, closure: String, ink: Color, sides: Array) -> void:
	var before: Dictionary = app.session.snapshot().duplicate(true)
	var reading: Dictionary = flight.reading.duplicate(true)
	var locked := tag == "locked"
	var probe := await _readout(flight.eye)
	check(tag + ".closure", probe.closures, [[closure + " m/s", ink.to_html()]])
	check(tag + ".sides", _sides(flight.ui), sides)
	var ports := ["Chaser port 2", "Target port 2"]
	check(tag + ".captions", probe.captions, [" → ".join(ports)] if locked else ports)
	probe.free()
	check(tag + ".controls", [flight.ui.buttons.Guide.disabled, flight.ui.buttons.Right.disabled,
		flight.ui.buttons.Release.disabled], [locked, locked, not locked])
	await capture("port_motion_" + tag)
	if DisplayServer.get_name() != "headless":
		var frame := root.get_texture().get_image()
		var foreground := 0
		for x in range(718, 889):
			for y in range(179, 207):
				foreground += int(frame.get_pixel(x, y).to_rgba32() == ink.to_rgba32())
		check(tag + ".paint", frame.get_size() == Vector2i(1280, 800) and foreground > 100, true)
	check(tag + ".motion", _motion(line.berthing().view()), _motion(reading))
	check(tag + ".passive", reading == flight.reading and reading == flight.eye.state
		and before == app.session.snapshot() and deck.rate == 0.0 and not deck.busy(), true)


func _boundaries(eye, initial: Dictionary) -> void:
	# Supply copies to an isolated console and the real HUD renderer. Never edit a pilot's state.
	var before: Dictionary = app.session.snapshot().duplicate(true)
	# A second flight view would create an unused 3D world. Mount just the console.
	var copy := Console.new()
	var unexpected := func(_a = null, _b = null): push_error("The sample console issued a command")
	copy.panel = {
		"eye": {"mode": 0, "reset": unexpected}, "running": false, "warning": "",
		"leave": unexpected, "camera": unexpected, "pick_ports": unexpected, "touch": unexpected,
		"issue": unexpected, "play": unexpected, "step": unexpected
	}
	copy.hide()
	root.add_child(copy)
	var rows := [
		["negative", -0.0005001, "-0.001", UI.SUN],
		["small_negative", -0.0004999, "0.000", Glass.LIGHT],
		["negative_zero", -0.0, "0.000", Glass.LIGHT],
		["zero", 0.0, "0.000", Glass.LIGHT],
		["small_positive", 0.0004999, "0.000", Glass.LIGHT],
		["positive", 0.0005001, "+0.001", UI.SEA]
	]
	var samples := []
	for row in rows:
		var s := initial.duplicate(true)
		for field in ["closure_mps", "right_m", "up_m", "right_mps", "up_mps"]:
			s[field] = row[1]
		s.brake_distance_m = null
		samples.append(s)
	var originals := samples.duplicate(true)
	var probe := await _readout(eye, samples)
	check("edge.count", probe.closures.size(), rows.size())
	for i in rows.size():
		var tag: String = "edge." + rows[i][0]
		var distance: String = rows[i][2] + " m"
		var speed := distance + "/s"
		check(tag + ".closure", probe.closures[i] if i < probe.closures.size() else [], [speed, rows[i][3].to_html()])
		copy.panel.reading = samples[i]
		copy.refresh()
		check(tag + ".sides", _sides(copy), [distance, distance, speed, speed])
		if rows[i][0] == "small_positive":
			check("raw_brake", copy.labels.Hint.text,
				"The ideal stopping distance exceeds the gap. Brake or retreat now.")
	check("edge.passive", originals == samples and before == app.session.snapshot(), true)
	probe.free()
	copy.free()


func run() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = root.content_scale_size
		DirAccess.make_dir_recursive_absolute("res://reports")
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://port-motion.json"
	root.add_child(app)
	await process_frame
	await click("Workshop/Fly")
	line = app.session.line
	deck = app.panels.Range
	await click("Range/Flights")
	await click("Range/Report/Rehearse")
	await click(FORM + "Confirm")
	var flight = app.get_node(ROOT + "Flight")
	check("pair", [flight.reading.primary_name, flight.reading.target_name, line.berth_ids(),
		line.clock_s, flight.reading.locked, flight.camera_name()], ["Plover", "Beacon House", [2, 3], 0.0, false, "Exterior"])
	await _observe("open", flight, "+0.080", UI.SEA, ["+1.600 m", "-0.800 m", "-0.025 m/s", "+0.015 m/s"])
	var initial: Dictionary = flight.reading.duplicate(true)
	await press(KEY_G)
	check("guide", line.berthing().view().mode, "guide")
	await _step("18")
	check("joint", [line.clock_s, flight.reading.locked, flight.reading.gap_m < 0.0], [18.0, true, true])
	await _observe("locked", flight, "0.000", Glass.LIGHT, STILL)
	await click(PILOT + "Release")
	check("separate", [line.clock_s, flight.reading.locked, flight.reading.closure_mps < 0.0], [18.0, false, true])
	await _observe("released", flight, "-0.198", UI.SUN, STILL)
	await _boundaries(flight.eye, initial)
	await click(PILOT + "Right")
	check("steer", line.berthing().view().controls.right, 1.0)
	await click(PILOT + "Zero")
	check("clear", [line.berthing().view().controls.right, line.clock_s], [0.0, 18.0])
	print("DONE ", count)
	quit(1 if failed else 0)
