extends "res://tests/docking_day.gd"
## Follow both comparison views through a real Plover rehearsal, replacement
## and explicit arming. All actions enter through the running sandbox.
const UI = preload("res://client/program/palette.gd")
const ARC := ROOT + "Approach/"
var desk


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	failed = failed or not ok
	count += 1
	print("CASE ", JSON.stringify({"id": "APPROACH_MENU." + id, "ok": ok, "actual": actual, "expected": expected}))


func _hover(id: String) -> bool:
	var button: Button = desk.get_node(id)
	var motion := InputEventMouseMotion.new()
	motion.position = button.get_global_rect().get_center()
	motion.global_position = motion.position
	root.push_input(motion, true)
	return root.gui_get_hovered_control() == button


func _hint(id: String, key: String, title: String, tip: String) -> void:
	var button: Button = desk.get_node(key)
	check(id, [button.text, button.get_tooltip(button.size / 2), button.accessibility_description],
		[title, tip, tip])


func _selected(key: String) -> bool:
	for id in ["Live", "Arrival"]:
		var button: Button = desk.get_node(id)
		var selected: bool = id == key
		var bar := button.get_node_or_null("Selection") as ColorRect
		var ring := button.get_theme_stylebox("focus") as StyleBoxFlat
		var face := button.get_theme_stylebox("normal") as StyleBoxFlat
		if not bar or bar.visible != selected or bar.mouse_filter != Control.MOUSE_FILTER_IGNORE \
				or not button.toggle_mode or button.button_pressed != selected \
				or button.accessibility_name != button.text + (", selected" if selected else ""):
			return false
		if bar.size.y < 2 or not button.get_global_rect().grow(-3).encloses(bar.get_global_rect()) \
				or bar.color != UI.SEA or ring.border_color != UI.FOCUS or face.bg_color == UI.PRIMARY:
			return false
	return true


func _view(key: String) -> bool:
	var pair = desk.plan.now() if key == "Live" else desk.plan.predicted()
	if not pair:
		return false
	var view: Dictionary = pair.view()
	var label: String = desk.get_node(key).text
	return desk.eye.state == view and desk.get_node("Status").text == "%s    T+%.2f s" % [label, view.elapsed_s]


func _cue(copy: String) -> bool:
	var cue := desk.get_node_or_null("Comparison") as Label
	var supply: Label = desk.get_node("Supply")
	if not cue or not cue.is_visible_in_tree() or cue.text != copy:
		return false
	for field in [supply, cue]:
		var font: Font = field.get_theme_font("font")
		var points: int = field.get_theme_font_size("font_size")
		var extent := font.get_string_size(field.text, HORIZONTAL_ALIGNMENT_LEFT, -1, points)
		if extent.x > field.size.x or extent.y > field.size.y:
			return false
	return supply.get_global_rect().end.y <= cue.get_global_rect().position.y \
		and cue.get_global_rect().end.y <= desk.get_global_rect().position.y + 233


func _editable(value: bool) -> bool:
	for key in ["Delay", "Span", "Gap"]:
		if desk.get_node(key).editable != value:
			return false
	return true


func _wait_for_plan() -> void:
	while desk.working():
		await process_frame


func _draft() -> void:
	await click("Workshop/Fly")
	deck = app.panels.Range
	line = app.session.line
	await click("Range/Flights")
	await click("Range/Report/Rehearse")
	await text_in(FORM + "Gap", "800")
	await click(FORM + "Confirm")
	await click(PILOT + "Return")
	await click("Range/Flights")
	await click("Range/Report/End")
	await click("Range/Flights")
	await click("Range/Report/Live")
	await click(FORM + "Plan")
	desk = app.get_node(ARC)
	check("open", [line.active().state.name, line.clock_s, deck.busy(), desk.is_visible_in_tree()],
		["Plover", 0.0, false, true])
	check("bounds", desk.get_global_rect(), Rect2(0, 76, 1280, 724))
	var before := line.snapshot().duplicate(true)
	await click(ARC + "Solve")
	await _wait_for_plan()
	check("predicted", _view("Arrival") and line.snapshot() == before, true)
	await click(ARC + "Use")
	var draft := line.snapshot().duplicate(true)
	var schedule := line.burns().snapshot()
	check("loaded", schedule.nodes.size() == 2 and not line.burns().active() and _editable(false), true)
	_hint("draft.action", "Solve", "New rehearsal",
		"Close the comparison and unlock the fields. Keep the chaser’s burn schedule.")
	check("draft.cue", _cue("New rehearsal keeps both burns in the draft."), true)
	check("draft.hover", _hover("Solve") and _selected("Arrival"), true)
	await click(ARC + "Live")
	check("draft.live", _selected("Live") and _view("Live"), true)
	_hint("draft.live_view", "Live", "Live", "Show the two live vehicles.")
	await press(KEY_TAB)
	check("draft.tab", desk.get_node("Arrival").has_focus() and _selected("Live"), true)
	await press(KEY_ENTER)
	check("draft.rehearsal", _view("Arrival") and _hover("Arrival") and _selected("Arrival"), true)
	_hint("draft.view", "Arrival", "Rehearsal", "Show the predicted handoff.")
	await press(KEY_ENTER)
	check("draft.reselect", _selected("Arrival") and desk.get_node("Arrival").has_focus(), true)
	await inspect("approach_draft")
	await click(ARC + "Solve")
	check("draft.preserved", line.snapshot() == draft and line.burns().snapshot() == schedule, true)
	check("draft.clear_cue", desk.has_node("Comparison") and not desk.get_node("Comparison").visible, true)
	check("draft.closed", _editable(true) and not desk.working() and not desk.plan.result
		and not desk.plan.installed and desk.get_node("Arrival").disabled, true)
	_tap(ARC + "Arrival")
	check("draft.live_only", _view("Live") and _selected("Live"), true)
	_hint("draft.unavailable", "Arrival", "Rehearsal", "Rehearse both burns to preview the handoff.")
	check("draft.warning", desk.get_node("Notice").text,
		"Loading replaces the chaser’s schedule (2 burns). Check the current plan in Burns before accepting.")


func _replace() -> void:
	var before := line.snapshot().duplicate(true)
	var schedule := line.burns().snapshot()
	await text_in(ARC + "Span", "-2")
	await click(ARC + "Solve")
	check("refused", desk.get_node("Notice").text, "Enter a positive flight time in seconds.")
	await text_in(ARC + "Span", "210")
	# Inspect and stop the worker before the main thread can collect a result.
	_tap(ARC + "Solve")
	check("working", desk.working() and _hover("Arrival") and desk.get_node("Arrival").disabled, true)
	check("working.live", _selected("Live") and _view("Live"), true)
	_hint("working.view", "Arrival", "Rehearsal", "The predicted handoff is unavailable during calculation.")
	_hint("working.action", "Solve", "Stop rehearsal", "Stop the calculation. Keep all live flights and scheduled burns unchanged.")
	_tap(ARC + "Solve")
	check("stopping", desk.get_node("Solve").disabled and desk.get_node("Notice").text == "Stopping rehearsal…", true)
	await _wait_for_plan()
	check("cancelled", line.snapshot() == before and not desk.plan.result and _view("Live"), true)
	_hint("ready", "Solve", "Rehearse", "Test both burns on independent copies of the two ships.")
	await click(ARC + "Solve")
	await _wait_for_plan()
	check("replace.review", _view("Arrival") and _selected("Arrival") and line.snapshot() == before, true)
	check("replace.available", not desk.get_node("Use").disabled and _hover("Use"), true)
	_hint("replace.action", "Use", "Replace schedule", "Replace the chaser’s schedule with these two burns as an unarmed draft.")
	await inspect("approach_replace")
	await click(ARC + "Use")
	var replacement := line.burns().snapshot()
	check("replace.draft", replacement.nodes.size() == 2 and replacement.nodes != schedule.nodes
		and replacement.previous.back() == schedule.nodes and not line.burns().active(), true)
	await press(KEY_TAB)
	check("arm.tab", desk.get_node("Arm").has_focus() and not desk.get_node("Arm").disabled, true)
	await press(KEY_ENTER)
	check("arm.explicit", line.burns().active() and line.burns().snapshot().nodes == replacement.nodes, true)


func _armed() -> void:
	var armed := line.snapshot().duplicate(true)
	var schedule := line.burns().snapshot()
	check("armed.live", _view("Live") and _selected("Live") and line.clock_s == 0.0, true)
	check("armed.cue", _cue("New rehearsal leaves scheduled burns armed."), true)
	await click(ARC + "Live")
	await press(KEY_TAB)
	check("armed.focus", _hover("Live") and desk.get_node("Arrival").has_focus() and _selected("Live"), true)
	await inspect("approach_armed")
	# Exercise the busy controls in a single frame, before any range tick.
	_tap(ARC + "Fly")
	check("busy", deck.busy() and desk.get_node("Solve").disabled and _hover("Fly"), true)
	_hint("busy.action", "Fly", "Pause", "Pause the range clock for all flights. Keep the burn schedule.")
	check("busy.hover", _hover("Arrival") and _selected("Live"), true)
	_hint("busy.view", "Arrival", "Rehearsal", "Show the predicted handoff without pausing the range.")
	_tap(ARC + "Arrival")
	check("busy.preview", deck.busy() and _view("Arrival") and _selected("Arrival"), true)
	_tap(ARC + "Fly")
	check("paused", not deck.busy() and deck.rate == 0.0 and _view("Arrival") and line.snapshot() == armed, true)
	_hint("paused.resume", "Fly", "Advance to handoff", "Advance all flights to the predicted handoff after cutoff.")
	_hint("paused.view", "Arrival", "Rehearsal", "Show the predicted handoff.")
	await click(ARC + "Solve")
	check("armed.preserved", line.snapshot() == armed and line.burns().snapshot() == schedule
		and line.burns().active(), true)
	check("armed.closed", not desk.working() and not desk.plan.result and _editable(true)
		and desk.get_node("Fly").disabled and _view("Live") and _selected("Live"), true)


func run() -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://approach-menu.json"
	root.add_child(app)
	await process_frame
	await _draft()
	await _replace()
	await _armed()
	print("DONE ", count)
	quit(1 if failed else 0)
