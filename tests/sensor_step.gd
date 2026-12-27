extends "res://tests/load_paths/inspection.gd"
## Follow one live Spire instrument through invalid input and the first retry.
const ISSUE := "Enter 0 or more seconds"
const HELP := "Enter a finite number of seconds, 0 or more."
var panel
var field: LineEdit
var button: Button
var requested := []


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	count += 1
	failed = failed or not ok
	print("CASE ", JSON.stringify({"id": "SENSOR_STEP." + id, "actual": actual, "expected": expected, "ok": ok}))


# Dispatch both edges before the next physics callback, even while playing.
func _tap(id: String) -> void:
	var target: Control = panel.get_node(id)
	for down in [true, false]:
		var mouse := InputEventMouseButton.new()
		mouse.button_index = MOUSE_BUTTON_LEFT
		mouse.pressed = down
		mouse.position = target.get_global_rect().get_center()
		mouse.global_position = mouse.position
		root.push_input(mouse, true)


func _key(code: Key, glyph := 0, select := false) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.unicode = glyph
		event.ctrl_pressed = select and not OS.has_feature("macos")
		event.meta_pressed = select and OS.has_feature("macos")
		event.pressed = down
		root.push_input(event, true)


func _edit(value: String) -> void:
	_tap("Interval")
	_key(KEY_A, 0, true)
	if value.is_empty():
		_key(KEY_BACKSPACE)
	for ch in value:
		_key(ch.to_upper().unicode_at(0), ch.unicode_at(0))


func _wait_for_step() -> void:
	while deck.busy():
		await process_frame
	await process_frame


func _warning() -> Label:
	for child in panel.get_children():
		if child is Label and child.is_visible_in_tree() and (child.text == ISSUE or child.text.contains("finite")):
			return child
	return null


func _fits(label: Label) -> bool:
	var size_px := label.get_theme_font_size("font_size")
	var ink := label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px)
	return ink.x <= label.size.x and ink.y <= label.size.y and Rect2(14, 610, 1252, 100).encloses(label.get_rect())


func _rejected(tag: String, note: String) -> void:
	var warning := _warning()
	check(tag + ".message", warning.text if warning else "", ISSUE)
	check(tag + ".accessible", [field.accessibility_name, field.accessibility_description, button.accessibility_description],
		["Step in seconds", HELP, HELP])
	check(tag + ".note", panel._notice.text, note)
	check(tag + ".fit", warning != null and warning != panel._notice and _fits(warning) and _fits(panel._notice)
		and not warning.get_rect().intersects(panel._notice.get_rect()) and warning.get_rect().end.y <= field.position.y
		and warning.focus_mode == Control.FOCUS_NONE and warning.mouse_filter == Control.MOUSE_FILTER_IGNORE, true)


func _cleared(tag: String) -> void:
	check(tag + ".clear", _warning() == null, true)
	check(tag + ".description", [field.accessibility_name, field.accessibility_description, button.accessibility_description],
		["Step in seconds", "", ""])


func _live() -> void:
	await click(FLIGHT + "Watch")
	await click(FLIGHT + "Full")
	await click(FLIGHT + "Stage")
	_edit("0.25")
	_tap("Advance")
	await _wait_for_step()
	check("start", [requested, line.clock_s, line.active().state.tick], [[0.25], 0.25, 30])
	check("recording", Loads.watching(line.active()) and panel.model.report.available and panel.model.report.live, true)
	var note: String = panel._notice.text
	_edit("-0.5")
	await physics_frame
	_tap("Play")
	var before := line.snapshot()
	_tap("Advance")
	check("live.rejected", _warning() != null, true)
	check("live.instant", line.snapshot() == before and requested == [0.25] and deck.rate == 1.0 and not deck.busy(), true)
	for i in 3:
		var last: float = panel.model.report.sample_s
		await physics_frame
		var tag := "live.sample%d" % (i + 1)
		var current := Loads.view(line.active())
		check(tag + ".new", current.sample_s > last and current.live and panel.model.report.sample_s == current.sample_s, true)
		check(tag + ".visible", _warning() != null, true)
		check(tag + ".detail", panel.model.id == 7 and panel.model.joint().force_n == current.joints.back().force_n, true)
		check(tag + ".running", [field.text, requested, deck.rate, deck.busy()], ["-0.5", [0.25], 1.0, false])
	_key(KEY_SPACE)
	check("live.pause", [line.active().state.tick, deck.rate, deck.busy()], [36, 0.0, false])
	_rejected("live", note)
	# Resume at this exact sample for the native frame. No solver tick elapses
	# between pressing Play and drawing the controls in this process frame.
	await process_frame
	_tap("Play")
	var stamp := line.snapshot()
	check("live.resume", [panel.get_node("Play").text, deck.rate], ["Pause", 1.0])
	await capture("sensor_live")
	_key(KEY_SPACE)
	check("live.same_sample", line.snapshot() == stamp and deck.rate == 0.0, true)


func _paused() -> void:
	await click(FLIGHT + "Applied")
	var note: String = panel._notice.text
	check("sources", note.begins_with("Arrow shows force direction") and _warning() != null, true)
	var before := line.snapshot()
	var sample: Dictionary = panel.model.report.duplicate(true)
	_edit("1e999")
	_tap("Advance")
	await process_frame
	check("paused.overflow", field.text == "1e999" and field.text.is_valid_float() and not is_finite(field.text.to_float()), true)
	check("paused.rejected", requested == [0.25] and not deck.busy() and deck.rate == 0.0, true)
	_rejected("paused", note)
	await capture("sensor_paused")
	_edit(" +1.25e-1 ")
	await process_frame
	check("paused.corrected", field.has_focus() and field.text == " +1.25e-1 ", true)
	_cleared("paused")
	check("paused.unchanged", panel._notice.text == note and sample == panel.model.report and before == line.snapshot(), true)
	await press(KEY_ENTER)
	check("enter.release", not field.has_focus() and requested == [0.25], true)
	_tap("Interval")
	await press(KEY_TAB)
	check("tab.advance", button.has_focus(), true)
	var expected := line.clock_s + 0.125
	await press(KEY_ENTER)
	await _wait_for_step()
	check("retry.once", requested, [0.25, 0.125])
	check("retry.clock", [line.clock_s, line.active().state.tick, deck.rate], [expected, 51, 0.0])
	check("retry.recording", Loads.watching(line.active()) and panel.model.report.sample_s == Loads.view(line.active()).sample_s, true)
	_cleared("retry")
	await capture("sensor_retry")
	await click(FLIGHT + "Applied")


func _pending() -> void:
	var expected := line.clock_s + 0.125
	_edit(".125")
	_tap("Advance")
	var before := line.snapshot()
	_edit("-2")
	_tap("Advance")
	check("pending.goal", [requested, deck._goal, deck.busy()], [[0.25, 0.125, 0.125], expected, true])
	check("pending.rejected", line.snapshot() == before and field.text == "-2" and _warning() != null, true)
	await _wait_for_step()
	check("pending.finished", [line.clock_s, line.active().state.tick, deck.rate], [expected, 66, 0.0])
	check("pending.feedback", _warning() != null, true)
	for text in ["", "bad", "NaN", "-inf"]:
		_edit(text)
		_tap("Advance")
		check("invalid." + ("empty" if text.is_empty() else text), field.text == text and _warning() != null
			and requested.size() == 3 and not deck.busy() and deck.rate == 0.0 and line.clock_s == expected, true)
	_edit("-0")
	_tap("Advance")
	await _wait_for_step()
	check("zero", [line.clock_s, line.active().state.tick, requested], [expected, 66, [0.25, 0.125, 0.125, 0.0]])
	_cleared("zero")
	# A large finite entry still reaches the deck. Cancel before a tick.
	_edit("1e100")
	_tap("Advance")
	check("large", deck.busy() and deck._goal == 1e100 and requested.size() == 5 and requested.back() == 1e100, true)
	_tap("Play")
	check("cancel", not deck.busy() and deck.rate == 0.0 and line.clock_s == expected, true)


func _return_to_flight() -> void:
	_edit("-3")
	_tap("Advance")
	_tap("Interval")
	await press(KEY_ESCAPE)
	check("escape.field", not field.has_focus() and panel.is_visible_in_tree() and _warning() != null, true)
	await press(KEY_ESCAPE)
	check("escape.page", deck.pages.current == null and deck.sky.visible and Loads.watching(line.active()), true)
	await _open()
	check("reopen", deck.pages.current == panel and field.text == "-3" and _warning() != null, true)
	await click(FLIGHT + "Cut")
	await click(FLIGHT + "Stage")
	check("stage.finished", line.active().state.stage, -1)
	await click(FLIGHT + "Stage")
	check("stage.refused", panel._notice.text, "No remaining stage actions.")
	_tap("Advance")
	_rejected("stage", "No remaining stage actions.")
	_edit("0")
	await process_frame
	_cleared("stage")
	check("stage.unchanged", panel._notice.text == "No remaining stage actions." and requested.size() == 5, true)


func run() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = root.content_scale_size
		DirAccess.make_dir_recursive_absolute("res://reports")
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://sensor-step.json"
	root.add_child(app)
	await process_frame
	await click("Workshop/Fly")
	deck = app.panels.Range
	line = app.session.line
	await _open()
	panel = deck.pages.current
	field = panel.get_node("Interval")
	button = panel.get_node("Advance")
	panel.advance.connect(func(seconds): requested.append(seconds))
	check("open", [panel.model.id, panel.model.report.source, field.text, deck.rate], [7, "off", "1", 0.0])
	await _live()
	await _paused()
	await _pending()
	await _return_to_flight()
	print("DONE ", count)
	quit(1 if failed else 0)
