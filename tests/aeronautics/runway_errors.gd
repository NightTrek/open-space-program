extends "res://tests/drafting_ui.gd"
## Real sandbox edits on a paused aircraft. The range retains the live pilot.
const AIR := "Range/Aircraft/"
const UI = preload("res://client/program/palette.gd")
const SPEED := "Cruise speed   ·   Enter finite values above 0 m/s."
const LOCKED := "Cruise course   ·   Choose Cruise to edit. Enter a finite angle in degrees."
var page
var deck
var actions := []


func _open(swift: bool) -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://runway-errors.json"
	root.add_child(app)
	await process_frame
	if swift:
		await click("Workshop/Horizontal")
	await click("Workshop/Fly")
	await press(KEY_R)
	line = app.session.line
	deck = app.panels.Range
	page = app.get_node(AIR)
	actions.clear()
	page.command_requested.connect(func(action, args): actions.append([action, args]))
	page.advance.connect(func(seconds): actions.append(["advance", seconds]))
	page.play_requested.connect(func(on): actions.append(["play", on]))


func _flight() -> Array:
	return [line.snapshot(), line.aircraft().snapshot(), line.control_owner(), line.clock_s,
		deck.rate, deck.busy(), actions].duplicate(true)


func _values() -> Array:
	var values := []
	for key in page.FIELDS:
		values.append(page.get_node(key).text)
	return values


func _fits(node: Control) -> bool:
	var rect := node.get_global_rect()
	var room := rect.size
	if node is Button:
		room -= node.get_theme_stylebox("normal").get_minimum_size()
	var ink := node.get_theme_font("font").get_string_size(node.text, HORIZONTAL_ALIGNMENT_LEFT,
		-1, node.get_theme_font_size("font_size"))
	return root.get_visible_rect().encloses(rect) and ink.x <= room.x and ink.y <= room.y


func _marked(key: String) -> bool:
	var field: LineEdit = page.get_node(key)
	var hint: Label = page.get_node("Hint")
	var mark: Label = page.get_node("Invalid")
	var button: Button = page.get_node("Repair")
	var title: String = page.FIELDS[key][0]
	return mark.is_visible_in_tree() and mark.text == "!" and mark.position.y == field.position.y \
		and mark.get_global_rect().end.x <= 30 and _fits(mark) and _fits(hint) and _fits(button) \
		and button.is_visible_in_tree() and not button.disabled and not page.get_node("NextNote").visible \
		and button.get_global_rect() == Rect2(1134, 750, 115, 27) and hint.get_global_rect().end.x < 1134 \
		and hint.text.begins_with(title) and hint.tooltip_text == hint.text \
		and field.accessibility_name == "%s (%s)" % [title, page.FIELDS[key][2]] \
		and field.accessibility_description == hint.text and field.tooltip_text == hint.text \
		and button.accessibility_name.contains(title) and button.accessibility_description == hint.text \
		and button.tooltip_text.contains(title)


func _clear() -> bool:
	if page.get_node("Invalid").visible or page.get_node("Repair").visible:
		return false
	for key in page.FIELDS:
		var field: LineEdit = page.get_node(key)
		if field.accessibility_description != page.FIELDS[key][3] or field.tooltip_text != page.FIELDS[key][3]:
			return false
	return true


func _frame(tag: String, key: String) -> void:
	var focus: Control = page.get_node(key)
	var ring := focus.get_theme_stylebox("focus") as StyleBoxFlat
	check(tag + ".focus", focus.has_focus() and ring.border_width_top >= 2 and ring.border_color == UI.FOCUS, true)
	await capture(tag)
	if DisplayServer.get_name() != "headless":
		var image := root.get_texture().get_image()
		var rect := Rect2i(focus.get_global_rect())
		var stroke := image.get_pixel(rect.get_center().x, rect.position.y + 1)
		check(tag + ".native", image.get_size() == Vector2i(1280, 800) and stroke.to_html(false) == UI.FOCUS.to_html(false), true)


func _speed() -> void:
	var before := _flight()
	await click(AIR + "Cruise")
	await text_in(AIR + "Heading", "135")
	await text_in(AIR + "Bank", "-28")
	await text_in(AIR + "Airspeed", "bad")
	await click(AIR + "Approach")
	await click(AIR + "Telemetry/Details")
	check("errors.speed", page.get_node("Hint").text, SPEED)
	check("errors.speed.mark", _marked("Airspeed") and page.get_node("Repair").text == "Edit field", true)
	# A mouse click can give the button focus without the keyboard ring.
	# Switch to keyboard navigation and verify the return to the same disclosure.
	var toggle: Button = page.get_node("Telemetry/Details")
	check("errors.details.pointer", toggle.has_focus() and toggle.button_pressed, true)
	await press(KEY_TAB)
	check("errors.details.next", page.get_node("Play").has_focus(true), true)
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = KEY_TAB
		event.shift_pressed = true
		event.pressed = down
		root.push_input(event, true)
		await process_frame
	check("errors.details.back", toggle.has_focus(true) and toggle.button_pressed
		and _marked("Airspeed") and _flight() == before, true)
	await _frame("runway_error_speed", "Telemetry/Details")
	await click(AIR + "Engage")
	check("errors.reject", _flight() == before and page.selected == "approach", true)
	check("errors.typed", _values(), ["150", "bad", "135", "-28", "48", "3.2"])
	await click(AIR + "Repair")
	var field: LineEdit = page.get_node("Airspeed")
	check("errors.pointer", field.has_focus() and field.get_selected_text() == "bad"
		and page.selected == "approach" and _flight() == before, true)


func _tab_to(button: Button) -> void:
	var seen := []
	while not button.has_focus() and not seen.has(root.gui_get_focus_owner()):
		seen.append(root.gui_get_focus_owner())
		for down in [true, false]:
			var event := InputEventKey.new()
			event.keycode = KEY_TAB
			event.pressed = down
			root.push_input(event, true)
	await process_frame


func _course() -> void:
	var before := _flight()
	await text_in(AIR + "Airspeed", "65")
	await click(AIR + "Cruise")
	await text_in(AIR + "Heading", "bad")
	await click(AIR + "Circuit")
	check("errors.circuit", page.get_node("Hint").text, LOCKED)
	await click(AIR + "Approach")
	check("errors.approach", page.get_node("Hint").text, LOCKED)
	await click(AIR + "Engage")
	var heading: LineEdit = page.get_node("Heading")
	check("errors.lock", not heading.editable and heading.text == "bad" and _flight() == before, true)
	var button: Button = page.get_node("Repair")
	await _tab_to(button)
	page.sync_flight()
	check("errors.unlock", _marked("Heading") and button.text == "Open Cruise" and page.selected == "approach", true)
	await _frame("runway_error_locked", "Repair")
	await press(KEY_ENTER)
	check("errors.edit", page.selected == "cruise" and heading.editable and heading.has_focus()
		and heading.get_selected_text() == "bad" and _marked("Heading")
		and not page.get_node("Hint").text.contains("Choose Cruise"), true)
	# Type into the actual focused editor without grabbing focus or selecting the text in the test.
	for digit in "135":
		for down in [true, false]:
			var event := InputEventKey.new()
			event.keycode = digit.unicode_at(0)
			event.unicode = event.keycode
			event.pressed = down
			root.push_input(event, true)
		await process_frame
		check("errors.focus." + digit, heading.has_focus(), true)
	check("errors.recovered", _clear() and page.get_node("Hint").text.contains("No engine lit"), true)
	check("errors.preserved", _values(), ["150", "65", "135", "-28", "48", "3.2"])
	check("errors.no_commands", _flight() == before, true)
	await _frame("runway_error_recovered", "Heading")


func _put(key: String, text: String) -> void:
	var field: LineEdit = page.get_node(key)
	field.text = text
	field.text_changed.emit(text)


func _rules() -> void:
	var before := _flight()
	var rows := [
		["Altitude", "", "metres"], ["Heading", "1e309", "degrees"], ["Bank", "bad", "degrees"],
		["Airspeed", "0", "above 0 m/s"], ["Airspeed", "-1", "above 0 m/s"],
		["ApproachSpeed", "0", "above 0 m/s"], ["ApproachSpeed", "-1", "above 0 m/s"],
		["Slope", "0", "above 0° and below 90°"], ["Slope", "90", "above 0° and below 90°"],
		["Slope", "-1", "above 0° and below 90°"], ["Slope", "91", "above 0° and below 90°"]]
	for i in rows.size():
		var row: Array = rows[i]
		var value: String = page.get_node(row[0]).text
		_put(row[0], row[1])
		check("errors.range." + str(i), _marked(row[0]) and page.get_node("Hint").text.contains(row[2]), true)
		_put(row[0], value)
	_put("Bank", "bad")
	_put("Airspeed", "0")
	check("errors.first", _marked("Airspeed"), true)
	_put("Airspeed", " 65.5 ")
	check("errors.second", _marked("Bank") and page.get_node("Airspeed").text == " 65.5 ", true)
	_put("Bank", "0")
	_put("Heading", "421")
	_put("Altitude", "-2")
	_put("ApproachSpeed", "48.125")
	_put("Slope", "89.5")
	var trial: Dictionary = page.reading.trial
	check("errors.accept", [trial.bank_deg, trial.heading_deg, trial.altitude_m, trial.airspeed_mps,
		trial.approach_mps, trial.slope_deg], [0.0, 421.0, -2.0, 65.5, 48.125, 89.5])
	check("errors.rules", _clear() and _flight() == before, true)


func _priority() -> void:
	var before := _flight()
	_put("Slope", "90")
	await text_in(AIR + "Interval", "-1")
	await press(KEY_ENTER)
	check("errors.interval", _clear() and page.get_node("Hint").text.contains("nonnegative flight time"), true)
	page.sync_flight("A different aircraft is selected. Review its settings before engaging.")
	check("errors.owner", _clear() and page.get_node("Hint").text.begins_with("A different aircraft"), true)
	page.sync_flight()
	check("errors.retry", _marked("Slope"), true)
	page.present(line.active(), null)
	_put("Bank", "bad")
	check("errors.detached", _clear() and page.get_node("Hint").text.contains("separated hardware"), true)
	page.present(line.active(), line.aircraft(), false, "", {"lat_rad":0.0, "lon_rad":0.0, "azimuth_rad":INF})
	check("errors.strip", _clear() and page.get_node("Engage").disabled
		and page.get_node("Hint").text.contains("No runway position"), true)
	page.sync_flight()
	check("errors.restored", _clear() and _flight() == before, true)


func _active() -> void:
	await click(AIR + "Stage")
	await click(AIR + "Cruise")
	await text_in(AIR + "Airspeed", "30")
	check("errors.advisory", _clear() and page.get_node("Hint").text.contains("trim")
		and not page.reading.trim.converged, true)
	await click(AIR + "Engage")
	check("errors.allowed", line.aircraft().mode == "cruise" and line.aircraft().snapshot().options.airspeed_mps == 30, true)
	var before := _flight()
	var strip: Dictionary = line.aircraft().snapshot().options.runway
	await text_in(AIR + "Bank", "bad")
	await press(KEY_ENTER)
	check("errors.enter", _flight() == before and _marked("Bank"), true)
	await click(AIR + "Engage")
	check("errors.apply", _flight() == before and page.get_node("Engage").text == "Apply cruise", true)
	await text_in(AIR + "Bank", "-28.125")
	check("errors.repair", _flight() == before and _clear(), true)
	await press(KEY_ENTER)
	var current: Dictionary = line.aircraft().snapshot().options
	check("errors.once", actions.size() == 3 and actions.back()[0] == "engage"
		and current.bank_deg == -28.125 and current.runway == strip and line.clock_s == 0.0, true)


func _warnings() -> void:
	var before := _flight()
	var warnings: Array = page.reading.warnings
	_put("Slope", "0")
	check("errors.pager", warnings.size() == 6 and _marked("Slope"), true)
	_put("Slope", "3.2")
	var seen := []
	for i in warnings.size():
		seen.append(page.get_node("Hint").text)
		await click(AIR + "NextNote")
	check("errors.warnings", _clear() and seen == warnings and page.get_node("NextNote").has_focus()
		and _flight() == before, true)


func run() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = root.content_scale_size
	await _open(true)
	await _speed()
	await _course()
	_rules()
	await _priority()
	await _active()
	app.queue_free()
	await process_frame
	await _open(false)
	await _warnings()
	app.queue_free()
	await process_frame
	print("DONE ", count)
	quit(1 if failed else 0)
