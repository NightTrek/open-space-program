extends "res://tests/cruise_day.gd"
## Keep the event chosen in a long forecast visible across plot resampling.
## All changes to the flight and inspection cursor go through viewport input.
const BURNS := ["Depart", "Correct", "Capture"]
const PRIMARY := ["vela", "star", "orra"]
var picker: OptionButton
var times := []
var rows := []
var choices := []
var commands := []
var flight: Dictionary
var schedule: Dictionary
var owner: String
var offer: Dictionary
var inventory: Array


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("selection." + id, actual, expected)


func _type(code: int, select_all := false) -> void:
	for down in [true, false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.pressed = down
		key.ctrl_pressed = select_all and not OS.has_feature("macos")
		key.meta_pressed = select_all and OS.has_feature("macos")
		key.unicode = code if down and not select_all else 0
		root.push_input(key, true)


func _replace(tag: String, path: String, digits: String) -> bool:
	var field: LineEdit = app.get_node(path)
	await type_digits(path, "")
	check(tag + ".field", root.gui_get_focus_owner() == field, true)
	if not field.has_focus():
		return false
	_type(KEY_A, true)
	await process_frame
	for i in digits.length():
		_type(digits.unicode_at(i))
	check(tag + ".typed", field.text, digits)
	return field.text == digits


func _passive(tag: String) -> void:
	check(tag + ".clock", [line.clock_s, line.active().state.tick, deck.rate, deck.busy()], [420.0, 50400, 0.0, false])
	check(tag + ".flight", line.control_owner() == owner and app.session.snapshot() == flight, true)
	check(tag + ".schedule", not line.burns().active() and line.burns().snapshot() == schedule, true)
	check(tag + ".commands", commands, [])


func _parking() -> void:
	check("scene", change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")), OK)
	if failed:
		return
	await scene_changed
	await process_frame
	app = current_scene
	await click("AssemblyFloor/Toolbar/Fly")
	deck = app.panels.Range
	line = app.session.line
	await press(KEY_F3)
	await process_frame
	check("panel", deck.get_node("Power/Guide").is_visible_in_tree() and deck.get_node("Time/Speed0").is_visible_in_tree(), true)
	if failed:
		return
	_tap("Range/Power/Guide")
	_tap("Range/Time/Speed0")
	check("guide", line.computer().active() and line.clock_s == 0.0 and deck.rate == 0.0, true)
	if failed or not await _replace("launch", "Range/Time/Interval", "420"):
		return
	await click("Range/Time/Jump")
	await _wait()
	owner = line.control_owner()
	schedule = line.burns().snapshot().duplicate(true)
	flight = app.session.snapshot().duplicate(true)
	check("orbit", [line.active().state.name, line.computer().status, "%.2f" % (line.active().state.altitude_m / 1000.0)],
		["Spire", "Orbit established", "150.00"])
	check("empty", line.focus == 0 and schedule.nodes.is_empty(), true)
	_passive("parking")


func _inventory() -> Array:
	var marks: Array = atlas.marks.map(func(m): return [m.kind, m.get("title"), m.get("destination"), m.time_s])
	var labels := []
	for i in picker.item_count:
		labels.append(picker.get_item_text(i))
	return [marks, labels]


func _find_orra() -> void:
	if not await _chart("entry"):
		return
	await click(PANEL + "Transfer")
	if not await _target_orra():
		return
	picker = atlas.console.get_node("Events")
	picker.item_selected.connect(func(i): choices.append(i))
	atlas.play_requested.connect(func(_on): commands.append("play"))
	atlas.advance.connect(func(_time): commands.append("advance"))
	atlas.plan_requested.connect(func(_epoch, _peer): commands.append("plan"))
	atlas.proposal_requested.connect(func(_proposal): commands.append("review"))
	check("fresh", atlas.solution.is_empty() and not atlas.pinned and atlas.console.get_node("Altitude").text == "120"
		and atlas.console.get_node("Earliest").text == "0", true)
	await click(PANEL + "Find")
	offer = atlas.solution.duplicate(true)
	check("solution", offer.get("ok", false) and offer.destination == "orra" and not offer.finite and offer.nodes.size() == 3, true)
	if failed:
		return
	for event in atlas.proposed.events:
		if event.kind == "BURN":
			times.append(event.time_s)
	for i in atlas.marks.size():
		if atlas.marks[i].kind == "BURN":
			rows.append(i + 1) # Row zero is the prompt.
	inventory = _inventory()
	check("forecast", times.size() == 3 and times[0] < times[1] and times[1] < times[2]
		and atlas.proposed.burns.map(func(b): return b.primary) == PRIMARY, true)
	check("order", rows.map(func(row): return atlas.marks[row - 1].get("title")), BURNS)
	check("delays", rows.map(func(row): return atlas.marks[row - 1].time_s), times)
	check("count", picker.item_count, atlas.marks.size() + 1)
	check("prompt", picker.get_item_text(0), "Inspect event   /   %d" % atlas.marks.size())
	check("arrival", atlas.pinned and atlas.cursor_s == offer.arrival_s - 420.0 and choices.is_empty(), true)


func _reading(tag: String, t: float, primary: String, pinned := true) -> void:
	var label: Label = atlas.console.get_node("Inspection")
	var text := "PIN    +%.2f d" % (t / 86400.0) if pinned else "NOW    +0.0 s"
	check(tag + ".pin", [atlas.pinned, atlas.cursor_s, atlas.orbit_snapshot().get("primary")], [pinned, t, primary])
	check(tag + ".reading", label.is_visible_in_tree() and label.text == text
		and atlas.console.get_node("Time").text == String.num(t, 4), true)
	check(tag + ".proposal", deck.pages.current == atlas and atlas.target_id == "orra" and atlas.solution == offer
		and atlas.frame_mode == "transfer" and atlas.focus_id == "star" and atlas.warning.is_empty()
		and atlas.console.section == "Transfer" and not atlas.running and not atlas.working(), true)
	check(tag + ".list", picker == atlas.console.get_node("Events") and picker.is_visible_in_tree()
		and not picker.disabled and _inventory() == inventory, true)
	_passive(tag)


func _caption(i: int) -> String:
	return "%s   ·   +%.2f d" % [BURNS[i], times[i] / 86400.0]


func _selection(tag: String, i: int) -> void:
	_reading(tag, times[i], PRIMARY[i])
	check(tag + ".selected", picker.selected, rows[i])
	check(tag + ".caption", picker.text, _caption(i))


func _choose(i: int) -> bool:
	var tag: String = BURNS[i].to_lower()
	var seen := []
	while not picker.has_focus(true) and root.gui_get_focus_owner() not in seen:
		seen.append(root.gui_get_focus_owner())
		await press(KEY_TAB)
	check(tag + ".reachable", picker.has_focus(true), true)
	if not picker.has_focus(true):
		return false
	var menu := picker.get_popup()
	await press(KEY_ENTER)
	await process_frame
	check(tag + ".open", menu.visible and menu.item_count == picker.item_count, true)
	if not menu.visible:
		return false
	for step in menu.item_count + 1:
		var at := menu.get_focused_item()
		if at == rows[i]:
			break
		await press(KEY_UP if at > rows[i] else KEY_DOWN)
	var ready: bool = menu.visible and menu.get_focused_item() == rows[i] and menu.get_item_text(rows[i]) == _caption(i)
	check(tag + ".highlight", ready, true)
	if not ready:
		return false
	await press(KEY_ENTER)
	await process_frame
	await process_frame
	check(tag + ".once", choices, rows.slice(0, i + 1))
	check(tag + ".focus", not menu.visible and picker.has_focus(true) and root.gui_get_focus_owner() == picker, true)
	_selection(tag, i)
	await inspect("atlas_pick_" + tag)
	# A lost caption is the regression. Keep exercising the other choices.
	return not menu.visible


func _pointer() -> void:
	# Select a different event on the chart, without using the popup.
	var mark: Dictionary = atlas.marks[rows[1] - 1]
	var center: Vector2 = atlas.plot.project(mark.position_m)
	for down in [true, false]:
		var mouse := InputEventMouseButton.new()
		mouse.button_index = MOUSE_BUTTON_LEFT
		mouse.position = atlas.plot.global_position + center.round()
		mouse.pressed = down
		root.push_input(mouse, true)
	await process_frame
	_reading("pointer", times[1], PRIMARY[1])
	var matching: Array = atlas.marks.filter(func(m): return m.time_s == times[1])
	check("pointer.current", _neutral() or (matching.size() == 1
		and picker.selected == rows[1] and picker.text == _caption(1)), true)


func _neutral() -> bool:
	return picker.selected == 0 and picker.text == "Inspect event   /   %d" % atlas.marks.size()


func _open_with_mouse(delay: float) -> void:
	# A tall popup over the button can turn the opening release into a
	# choice. Check the actual hit areas without relying on frame timing.
	var face := Rect2i(picker.get_global_rect())
	var menu := picker.get_popup()
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = face.get_center()
		event.pressed = down
		root.push_input(event, true)
		if down:
			var box := Rect2i(menu.position, menu.size)
			check("open.shown", menu.visible and menu.item_count == inventory[1].size(), true)
			check("open.inside", box.has_area() and Rect2i(root.get_visible_rect()).encloses(box), true)
			check("open.clear", box.intersects(face), false)
		await process_frame
	check("open.release", menu.visible and _neutral(), true)
	check("open.no_choice", choices, rows)
	if menu.visible:
		await press(KEY_ESCAPE)
		await process_frame
	check("open.cancel", not menu.visible and _neutral() and choices == rows, true)
	_reading("open", delay, "orra")


func _journey() -> void:
	await _parking()
	if failed:
		return
	await _find_orra()
	if failed:
		return
	if not await _choose(0):
		return
	await press(KEY_F)
	_selection("fit", 0)
	await press(KEY_ESCAPE)
	check("map", not deck.pages.current and not atlas.visible and deck.chart.is_visible_in_tree(), true)
	_passive("map")
	if not await _chart("return"):
		return
	_selection("reopened", 0)
	await _pointer()
	await click(PANEL + "Now")
	check("pointer.reset", _neutral() and not atlas.pinned, true)
	if not await _choose(1):
		return
	await click(PANEL + "Now")
	_reading("now", 0.0, "vela", false)
	check("now.prompt", _neutral(), true)
	if not await _choose(2):
		return
	# A free delay can look identical to Capture when displayed in days.
	var nearby := floorf(times[2]) + 10.0
	check("between.distinct", nearby < atlas.end_s and not atlas.marks.any(func(m): return m.time_s == nearby)
		and "%.2f" % (nearby / 86400.0) == "%.2f" % (times[2] / 86400.0), true)
	if not await _replace("between", PANEL + "Time", str(int(nearby))):
		return
	await press(KEY_ENTER)
	await process_frame
	_reading("between", nearby, "orra")
	check("between.prompt", _neutral(), true)
	check("signals", choices, rows)
	await _open_with_mouse(nearby)


func run() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = root.content_scale_size
	await _journey()
	print("DONE ", count)
	quit(1 if failed else 0)
