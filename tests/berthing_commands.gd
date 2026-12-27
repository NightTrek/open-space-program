extends "res://tests/docking_day.gd"
## Exercise the production docking strip without substituting a pair or advancing the solver directly.
const UI = preload("res://client/program/palette.gd")
const STEERING := {"Brake":"Brake", "Hold":"Hold", "Retreat":"Retreat", "Manual":"Manual", "Guide":"Guide in"}
const STRIP := ["Play", "Interval", "Advance", "Brake", "Hold", "Retreat", "StandOff", "Manual", "Guide", "Release"]
var flight
var ui
var initial_bounds := []


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("commands." + id, actual, expected)


func _key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = down
	root.push_input(event, true)


func _ink(id: String) -> String:
	return ui.buttons[id].get_theme_stylebox("normal").bg_color.to_html(false)


func _bounds() -> Array:
	var result := []
	for id in STRIP:
		result.append(ui.get_node(id).get_global_rect())
	return result


func _fits() -> bool:
	if initial_bounds != _bounds():
		return false
	for id in STRIP + ["Hint", "Event", "Mode", "Clock", "Hands"]:
		var item: Control = ui.get_node(id)
		var font := item.get_theme_font("font")
		var points := item.get_theme_font_size("font_size")
		var text: String = item.text
		if item is LineEdit and not text:
			text = item.placeholder_text
		var needed := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, points)
		if not item is Label:
			needed += item.get_theme_stylebox("normal").get_minimum_size()
		if needed.x > item.size.x or needed.y > item.size.y:
			return false
	return true


func _helped() -> bool:
	for id in STRIP + ["Gain", "Zero"]:
		var item: Control = ui.get_node(id)
		if item.accessibility_name.is_empty() or item.tooltip_text.is_empty() \
				or item.accessibility_description != item.tooltip_text:
			return false
	return ui.labels.Hint.accessibility_description == ui.labels.Hint.text


func _selection(active: String) -> bool:
	for id in STEERING:
		var b: Button = ui.buttons[id]
		if b.text.begins_with("✓ ") != (active == id) or b.disabled != (active == ""):
			return false
		var label: String = STEERING[id] + (", selected" if active == id else "")
		if b.accessibility_name != label or b.text.count("✓") != int(active == id):
			return false
	return true


func _camera() -> Array:
	var eye = flight.eye
	return [eye.mode, eye.camera.transform, eye.camera.fov, eye.pan, eye.zoom, eye.angle]


func _review(tag: String, active: String, seconds: float, hint: String, live := false) -> void:
	var before: Dictionary = app.session.snapshot().duplicate(true)
	var camera := _camera()
	var locked := active.is_empty()
	var s: Dictionary = line.berthing().view()
	var action := "Pause" if live else "Play"
	check(tag + ".pilot", [s.mode, s.locked, flight.running, deck.busy(), deck.rate, line.clock_s],
		["locked" if locked else active.to_lower(), locked, live, false, 1.0 if live else 0.0, seconds])
	check(tag + ".time", [ui.buttons.Play.text, ui.buttons.Play.accessibility_name, ui.labels.Clock.text],
		[action + "   Space", action, "T+%.2f s    /    %s" % [seconds, "Live" if live else "Paused"]])
	check(tag + ".selection", _selection(active), true)
	check(tag + ".hint", ui.labels.Hint.text, hint)
	check(tag + ".help", _helped(), true)
	check(tag + ".controls", [ui.buttons.Guide.disabled, ui.buttons.Right.disabled, ui.buttons.Zero.disabled,
		ui.buttons.Release.disabled], [locked, locked, locked, not locked])
	check(tag + ".fit", _fits(), true)
	await capture("berthing_commands_" + tag)
	check(tag + ".passive", before == app.session.snapshot() and camera == _camera()
		and flight.reading == flight.eye.state and flight.reading == s, true)


func _choose() -> void:
	var body := line.berthing().primary.snapshot()
	var receiver := line.berthing().target.snapshot()
	var camera := _camera()
	await click(PILOT + "Guide")
	await _review("guide", "Guide", 0.0, "Guide in selected. Play or Advance to approach.")
	check("guide.shortcut", ui.buttons.Guide.tooltip_text.contains("paused") and ui.buttons.Guide.tooltip_text.contains("G"), true)
	await click(PILOT + "Right")
	check("override", flight.reading.controls.right, 1.0)
	await _review("manual", "Manual", 0.0, "Manual steering. Set inputs or choose Guide in, then Play or Advance.")
	await click(PILOT + "Zero")
	check("clear", flight.reading.controls.right, 0.0)
	await text_in(PILOT + "StandOff", "bad")
	await click(PILOT + "Hold")
	check("invalid", [flight.reading.mode, ui.labels.Hint.text, ui.labels.Hint.get_theme_color("font_color")],
		["manual", "Enter a finite standoff in metres, or leave it empty for automatic spacing.", UI.SUN])
	await text_in(PILOT + "StandOff", "25.5")
	await press(KEY_ESCAPE)
	await press(KEY_H)
	check("gap", flight.reading.hold_m, 25.5)
	await _review("hold", "Hold", 0.0, "Hold selected. Target gap 25.50 m. Play or Advance to move.")
	_tap(PILOT + "Play")
	check("hold.live", ui.labels.Hint.text, "Hold active. Target gap 25.50 m.")
	_tap(PILOT + "Play")
	await click(PILOT + "Retreat")
	check("retreat", [flight.reading.mode, _selection("Retreat"), _fits(), ui.labels.Hint.text],
		["retreat", true, true, "Retreat selected. Target gap 25.50 m. Play or Advance to move."])
	await press(KEY_B)
	check("brake", [flight.reading.mode, _selection("Brake"), _fits(), ui.labels.Hint.text],
		["brake", true, true, "Brake selected. Play or Advance to match velocity."])
	await click(PILOT + "Manual")
	await press(KEY_TAB)
	check("tab", [root.gui_get_focus_owner() == ui.buttons.Guide, _selection("Manual")], [true, true])
	await press(KEY_ENTER)
	check("enter", [flight.reading.mode, line.clock_s, _selection("Guide")], ["guide", 0.0, true])
	check("before_time", body == line.berthing().primary.snapshot() and receiver == line.berthing().target.snapshot()
		and camera == _camera() and initial_bounds == _bounds(), true)


func _time() -> void:
	await text_in(PILOT + "Interval", "1")
	await press(KEY_ENTER)
	while deck.busy():
		await process_frame
	check("one_second", line.clock_s == 1.0 and flight.reading.gap_m < 40.0 and flight.reading.used_kg > 0.0, true)
	# Sample both visible states at the very same epoch. Let a real Play run
	# across physics frames below, after the repeatable contact and release.
	await process_frame
	_tap(PILOT + "Play")
	await _review("playing", "Guide", 1.0, "Guide in active. Steer manually to take control.", true)
	check("live.help", not ui.buttons.Guide.tooltip_text.contains("paused") and ui.buttons.Play.tooltip_text.contains("Pause"), true)
	_key(KEY_SPACE, true)
	_key(KEY_SPACE, false)
	await _review("paused", "Guide", 1.0, "Guide in selected. Play or Advance to approach.")
	await text_in(PILOT + "Interval", "17")
	_tap(PILOT + "Advance")
	check("advance", [line.clock_s, deck.rate, deck.busy(), flight.running, ui.labels.Hint.text],
		[1.0, 0.0, true, true, "Guide in active. Steer manually to take control."])
	while deck.busy():
		await process_frame
	await process_frame


func _joint() -> void:
	var s: Dictionary = line.berthing().view()
	await _review("locked", "", 18.0, "Locked    /    %.2f N·s impulse    ·    %.3f J dissipated    ·    Release to separate." % [
		s.impulse_ns, s.dissipated_j])
	check("locked.release_help", ui.buttons.Release.tooltip_text.contains("now") and _ink("Release") != _ink("Play"), true)
	var frozen: Dictionary = app.session.snapshot()
	await press(KEY_G)
	await press(KEY_D)
	check("locked.keys", app.session.snapshot() == frozen, true)
	await click(PILOT + "Release")
	check("separate", [flight.reading.status, flight.reading.closure_mps < 0.0, line.berth_ids()], ["Released", true, [2,3]])
	await _review("released", "Manual", 18.0, "Past the receiving face. Retreat to a positive gap or guide around for another approach.")
	check("warning", ui.labels.Hint.get_theme_color("font_color"), UI.SUN)
	await press(KEY_SPACE)
	await physics_frame
	await process_frame
	check("progress", line.clock_s > 18.0 and deck.rate == 1.0 and flight.running, true)
	await press(KEY_G)
	_key(KEY_D, true)
	check("takeover", [flight.reading.mode, flight.reading.controls.right, _selection("Manual")], ["manual", 1.0, true])
	_key(KEY_D, false)
	_tap(PILOT + "Play")
	var stopped := line.clock_s
	await physics_frame
	await process_frame
	check("pause", line.clock_s == stopped and deck.rate == 0.0 and flight.reading.controls.right == 0.0 and not flight.running, true)


func _safety() -> void:
	await click(PILOT + "Return")
	await click("Range/Flights")
	await click("Range/Report/End")
	await click("Range/Flights")
	await click("Range/Report/Rehearse")
	await click(FORM + "Jets")
	await click(FORM + "Confirm")
	await press(KEY_G)
	check("cold.pair", [line.berth_ids(), flight.reading.jet_count, flight.reading.mode], [[4,5], 0, "guide"])
	var warning := "No active jets. Use Flights to activate fitted jets or change the chaser."
	check("cold.paused", [ui.labels.Hint.text, ui.labels.Hint.get_theme_color("font_color")], [warning, UI.SUN])
	_tap(PILOT + "Play")
	check("cold.running", [flight.running, ui.labels.Hint.text, ui.labels.Hint.accessibility_description], [true, warning, warning])
	_tap(PILOT + "Play")


func run() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = root.content_scale_size
		DirAccess.make_dir_recursive_absolute("res://reports")
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://berthing-commands.json"
	root.add_child(app)
	await process_frame
	await click("Workshop/Fly")
	deck = app.panels.Range
	line = app.session.line
	await click("Range/Flights")
	await click("Range/Report/Rehearse")
	await click(FORM + "Confirm")
	flight = app.get_node(ROOT + "Flight")
	ui = flight.ui
	initial_bounds = _bounds()
	check("pair", [flight.reading.primary_name, flight.reading.target_name, line.berth_ids(), flight.camera_name()],
		["Plover", "Beacon House", [2,3], "Exterior"])
	check("primary", [_ink("Play"), _ink("Guide")], [UI.PRIMARY.to_html(false), UI.EDGE.to_html(false)])
	check("groups", [initial_bounds[3].position.x - initial_bounds[2].end.x,
		initial_bounds[9].position.x - initial_bounds[8].end.x], [22.0,22.0])
	await _review("ready", "Manual", 0.0, "Manual steering. Set inputs or choose Guide in, then Play or Advance.")
	await _choose()
	await _time()
	await _joint()
	await _safety()
	print("DONE ", count)
	quit(1 if failed else 0)
