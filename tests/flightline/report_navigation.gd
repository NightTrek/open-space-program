extends "res://tests/program.gd"
## Follow focus in the live report without sending keyboard events to a covered flight button.
const REPORT := "Range/Report/"
const MIX := "Mixtures/"
const LONG_NAME := "Orbital survey and recovery with a secondary payload"
var panel
var before: Dictionary
var accepted := 0


func _item(id: String) -> void:
	await click(REPORT + id)


func _owner() -> String:
	var focus := root.gui_get_focus_owner()
	if not focus:
		return "none"
	if focus == panel._history:
		return "Log"
	if panel.is_ancestor_of(focus):
		return str(panel.get_path_to(focus))
	return str(app.get_path_to(focus))


func _back() -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = KEY_TAB
		event.shift_pressed = true
		event.pressed = down
		root.push_input(event, true)
		await process_frame


func _joy(index: JoyButton) -> void:
	for down in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = index
		event.pressed = down
		root.push_input(event, true)
		await process_frame


func _walk(tag: String, expected: Array, reverse := false) -> void:
	var path := []
	for _step in expected:
		if reverse:
			await _back()
		else:
			await press(KEY_TAB)
		path.append(_owner())
	check(tag, path, expected)


func _unchanged(tag: String) -> void:
	var line = app.session.line
	check(tag, app.session.snapshot() == before and line.clock_s == 0.0
		and app.panels.Range.rate == 0.0 and app.page == "Range", true)


func _marked(id: String) -> bool:
	var button: Button = panel.get_node(id)
	var mark := button.get_node_or_null("Selected") as ColorRect
	return mark != null and mark.is_visible_in_tree() and mark.mouse_filter == Control.MOUSE_FILTER_IGNORE \
		and Rect2(Vector2.ZERO, button.size).encloses(mark.get_rect()) and button.accessibility_description.contains("Selected")


func _quiet(id: String) -> bool:
	var button: Button = panel.get_node(id)
	var face := button.get_theme_stylebox("normal") as StyleBoxFlat
	var hover := button.get_theme_stylebox("hover") as StyleBoxFlat
	var ring := button.get_theme_stylebox("focus") as StyleBoxFlat
	return face != null and face.bg_color.a == 0.0 and face.border_width_left == 0 \
		and hover != null and hover.bg_color.a > 0.0 and ring != null and ring.border_width_left >= 2


func _inventory() -> void:
	await click("Range/Measure")
	check("sensors.open", _owner(), "Loads")
	check("sensors.active", _marked("Loads") and _marked("Focus0") and not _marked("Propellants"), true)
	await _walk("sensors.start", ["Propellants", "Structure", "Focus0"])
	await _item("Loads")
	await _walk("sensors.back", ["Close", "Analyze", "Focus6"], true)
	await _item("Propellants")
	check("inventory.active", _marked("Propellants") and _marked("Focus0") and not _marked("Loads"), true)
	check("inventory.quiet", ["Loads", "Propellants", "Focus0", "Focus1", "Close"].all(_quiet), true)
	check("inventory.single", not panel.get_node("PageUp").visible and not panel.get_node("PageDown").visible, true)
	await _walk("inventory.loop", ["Focus0", "Focus1", "Focus2", MIX+"Vacuum", "Close", "Loads", "Propellants"])
	await _item("Focus2")
	check("motor.header", panel.has_node(MIX+"FeedCard") and _marked("Focus2") and not _marked("Focus0"), true)
	await _walk("motor.loop", ["Close", "Loads", "Propellants", "Focus0"])
	await _item("Focus0")
	await _item(MIX+"Vacuum")
	check("stages.open", _owner(), MIX+"Stores")
	var total: String = panel.get_node("Focus0").text
	var back: String = panel.get_node(MIX+"Stores").text
	check("stages.scope", total.contains("25700.00") and back.contains("All stores") and not total.contains("All stores"), true)
	await _walk("stages.next", [MIX+"StageFuels", "Close"])
	await _walk("stages.previous", [MIX+"StageFuels", MIX+"Stores", "Focus2"], true)
	await _item(MIX+"StageFuels")
	check("stages.detail", panel.has_node(MIX+"Budget/Breakdown") and _owner() == MIX+"StageFuels", true)
	await capture("report_stage")
	await _item(MIX+"Stores")
	check("inventory.return", _owner(), MIX+"Vacuum")
	await _walk("inventory.reverse", ["Focus2", "Focus1", "Focus0", "Propellants", "Loads", "Close"], true)
	await _item("Focus1")
	await _walk("motor.next", ["Focus2", "Close", "Loads"])
	await press(KEY_ESCAPE)
	check("sensors.escape", not panel.visible and _owner() == "Range/Measure", true)
	_unchanged("sensors.unchanged")


func _count() -> void:
	accepted += 1


func _pad() -> void:
	await click("Range/Measure")
	await _item("Propellants")
	await _item("Focus0")
	await _joy(JOY_BUTTON_DPAD_DOWN)
	check("pad.down", _owner(), "Focus1")
	await _item("Focus0")
	await _item(MIX+"Vacuum")
	var stores: Button = panel.get_node(MIX+"Stores")
	stores.pressed.connect(_count)
	await _joy(JOY_BUTTON_A)
	check("pad.back", [accepted, _owner()], [1, MIX+"Vacuum"])
	# Let both paths run even if a platform has no raw A mapping yet.
	if panel.has_node(MIX+"Stores"):
		await _item(MIX+"Stores")
	var vacuum: Button = panel.get_node(MIX+"Vacuum")
	vacuum.pressed.connect(_count)
	await _joy(JOY_BUTTON_A)
	check("pad.open", [accepted, _owner()], [2, MIX+"Stores"])
	if panel.has_node(MIX+"Vacuum"):
		await _item(MIX+"Vacuum")
	await _joy(JOY_BUTTON_DPAD_DOWN)
	check("pad.details", _owner(), MIX+"StageFuels")
	var action: Button = panel.get_node(MIX+"StageFuels")
	action.pressed.connect(_count)
	await _joy(JOY_BUTTON_A)
	check("pad.once", [accepted, panel.has_node(MIX+"Budget/Breakdown"), action.text.contains("Stage 1")],
		[3, true, true])
	await _joy(JOY_BUTTON_DPAD_UP)
	check("pad.up", _owner(), MIX+"Stores")
	await _item("Close")
	check("pad.close", not panel.visible and _owner() == "Range/Measure", true)
	_unchanged("pad.unchanged")


func _history() -> void:
	await click("Range/Flights")
	check("history.open", _owner(), "Focus0")
	check("history.active", _marked("Focus0") and panel._history.selection_enabled, true)
	var text: String = panel._history.text
	await _walk("history.log", ["Log"])
	check("history.read", panel._history.has_focus() and not text.is_empty(), true)
	await _walk("history.actions", ["Duplicate", "Retire", "Close", "Rehearse", "Live", "Focus0"])
	check("history.log_preserved", panel._history.text, text)
	await _item("Retire")
	check("history.confirm", panel.visible and panel._confirmation and _owner() == "Retire"
		and panel.get_node("Retire").text == "Confirm retirement", true)
	await press(KEY_ESCAPE)
	check("history.escape", not panel.visible and _owner() == "Range/Flights", true)
	_unchanged("history.unchanged")


func _mapped() -> void:
	# Repeat a view change with an explicit project mapping. Only the
	# native handler may accept an already mapped controller button.
	var accept := InputEventJoypadButton.new()
	accept.button_index = JOY_BUTTON_A
	var added := not InputMap.action_has_event("ui_accept", accept)
	if added:
		InputMap.action_add_event("ui_accept", accept)
	await click("Range/Measure")
	await _item("Propellants")
	await _item("Focus0")
	await _back()
	check("mapped.tab", _owner(), "Propellants")
	var visits := accepted
	panel.get_node("Propellants").pressed.connect(_count)
	await _joy(JOY_BUTTON_A)
	check("mapped.once", [accepted - visits, _owner()], [1, "Propellants"])
	panel.get_node("Propellants").pressed.disconnect(_count)
	if added:
		InputMap.action_erase_event("ui_accept", accept)
	await press(KEY_ESCAPE)
	_unchanged("mapped.unchanged")


func _pages() -> void:
	await click("Nav/Workshop")
	await click("Nav/New")
	var plan = app.session.library.bench
	var parts := ["pod", "drum", "drum", "drum", "drum", "drum", "drum", "drum", "drum", "kite"]
	for id in parts:
		if not plan.place(id, plan.selected, "bottom"):
			check("pages.place", plan.reason, "")
			return
	plan.rename_design(LONG_NAME)
	app.panels.Workshop.rebuilt()
	await process_frame
	await click("Workshop/Fly")
	check("pages.launch", app.page, "Range")
	before = app.session.snapshot().duplicate(true)
	await click("Range/Measure")
	check("pages.count", panel._choices.size(), parts.size())
	check("pages.first", panel.get_node("PageUp").disabled and not panel.get_node("PageDown").disabled, true)
	await _item("Focus7")
	await _walk("pages.skip_first", ["PageDown", "Analyze"])
	await _item("PageDown")
	check("pages.next", [panel._page, _owner()], [8, "Focus0"])
	check("pages.reuse", not panel.get_node("Focus2").visible and not _marked("Focus0")
		and not panel.get_node("PageUp").disabled and panel.get_node("PageDown").disabled, true)
	await _item("Focus1")
	check("pages.last", panel._focus == 9 and _marked("Focus1") and panel.get_node("Focus1").text.contains("Kite"), true)
	await capture("report_last")
	await _walk("pages.skip_last", ["PageUp", "Analyze", "Close"])
	await _item("PageUp")
	check("pages.previous", [panel._page, _owner()], [0, "Focus0"])
	check("pages.preserve", panel._focus == 9 and not _marked("Focus1"), true)
	await _item("Close")
	_unchanged("pages.unchanged")


func _header() -> void:
	# A pointer click in the always visible header moves focus outside the
	# report. Navigation must not visit the flight controls behind it.
	var path: String = app.slot + ".workshop"
	await click("Range/Measure")
	await click("Nav/Save")
	check("header.write", panel.visible and FileAccess.file_exists(path), true)
	await press(KEY_TAB)
	check("header.forward", _owner(), "Loads")
	await click("Nav/Range")
	await _back()
	check("header.reverse", _owner(), "Close")
	await click("Nav/Range")
	await _joy(JOY_BUTTON_DPAD_DOWN)
	check("header.down", _owner(), "Loads")
	await click("Nav/Range")
	await press(KEY_ESCAPE)
	check("header.escape", not panel.visible and _owner() == "Range/Measure", true)
	_unchanged("header.unchanged")
	check("header.cleanup", DirAccess.remove_absolute(ProjectSettings.globalize_path(path)), OK)


func _long_row() -> void:
	await click("Range/Flights")
	var button: Button = panel.get_node("Focus1")
	var rail := button.get_node("Selected") as ColorRect
	var font := button.get_theme_font("font")
	var width := font.get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		button.get_theme_font_size("font_size")).x
	check("long.fixture", button.has_focus() and _marked("Focus1") and width > button.size.x, true)
	check("long.identity", button.text.contains("Primary") and button.text.find("Primary") < button.text.find(LONG_NAME), true)
	check("long.label", button.text.contains(LONG_NAME) and button.tooltip_text == button.text
		and button.accessibility_name == button.text and button.clip_text, true)
	var clear := true
	for state in ["normal", "hover", "pressed"]:
		var face := button.get_theme_stylebox(state)
		clear = clear and face.get_content_margin(SIDE_LEFT) > rail.get_rect().end.x
	check("long.rail", clear, true)
	await capture("report_history")
	await press(KEY_ESCAPE)
	_unchanged("long.unchanged")


func run() -> void:
	app = preload("res://client/sandbox/main.tscn").instantiate()
	app.slot = "user://report-navigation-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	root.add_child(app)
	await process_frame
	await click("Workshop/Fly")
	panel = app.get_node("Range/Report")
	before = app.session.snapshot().duplicate(true)
	await _inventory()
	await _pad()
	await _history()
	await _mapped()
	await _pages()
	check("slot", FileAccess.file_exists(app.slot + ".workshop"), false)
	await _header()
	await _long_row()
	app.queue_free()
	await process_frame
	print("DONE ", count)
	quit(1 if failed else 0)
