extends "res://tests/drafting_ui.gd"
## Real viewport input on the shipping sandbox. Inspect the active workshop
## and flight controls without invoking navigation or simulation methods.
const ENTRY := "Nav/Centre"
const PAGE := "Centre/"
const ROW := PAGE + "Fleet/Rows/Piece0"
const NEXT := PAGE + "Fleet/Rows/Piece1"
var entry: Button


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("centre_input." + id, actual, expected)


func _key(code: Key, down: bool, shift := false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = down
	event.shift_pressed = shift
	root.push_input(event, true)
	await process_frame


func _joy(code: JoyButton) -> void:
	for down in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = code
		event.pressed = down
		root.push_input(event, true)
		await process_frame


func _focus() -> String:
	var owner := root.gui_get_focus_owner()
	return str(app.get_path_to(owner)) if owner else ""


func _layout() -> void:
	var content: Rect2 = app.get_global_rect()
	content.position.y = app.nav.get_global_rect().end.y
	content.size.y -= content.position.y
	var taken: Array[Rect2] = []
	for item in [["Vertical", "Vertical bay"], ["Horizontal", "Aircraft bay"],
			["Back", "Back"], ["Resume", "Resume"], ["Bearing", "Open bearing"], ["Site", "Launch from"]]:
		var button := app.get_node_or_null(PAGE + item[0]) as Button
		var id: String = "layout." + item[0]
		check(id + ".visible", button != null and button.is_visible_in_tree(), true)
		if not button:
			continue
		var area := button.get_global_rect()
		check(id + ".inside", area.has_area() and content.encloses(area), true)
		check(id + ".clear", taken.all(func(other): return not other.intersects(area)), true)
		check(id + ".name", button.accessibility_name.begins_with(item[1]), true)
		taken.append(area)


func run() -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://centre-input.json"
	root.add_child(app)
	await process_frame
	line = app.session.line
	check("boot.assembly", app.page, "Workshop")
	check("boot.empty", line.flights.is_empty(), true)
	check("boot.no_save", FileAccess.file_exists(app.slot + ".workshop"), false)
	entry = app.get_node_or_null(ENTRY) as Button
	check("boot.entry", entry != null and entry.is_visible_in_tree() and not entry.disabled, true)
	if not failed:
		check("boot.nav", app.nav.get_global_rect().encloses(entry.get_global_rect()), true)
		check("boot.name", entry.accessibility_name.begins_with("Flight centre"), true)
		await _assembly()
	if not failed:
		await _flight()
	app.queue_free()
	await process_frame
	print("DONE ", count)
	quit(1 if failed else 0)


func _assembly() -> void:
	var session = app.session
	var book = session.library
	var files: int = book.files.size()
	await text_in("Workshop/Title", "Gannet")
	await press(KEY_F1)
	check("open.shortcut", app.page, "Centre")
	if app.page != "Centre":
		return
	check("open.hidden", app.panels.Workshop.is_visible_in_tree(), false)
	check("open.edit", book.bench.title, "Gannet")
	check("open.unfiled", book.dirty() and book.files.size() == files, true)
	var draft: Dictionary = session.snapshot().duplicate(true)
	_layout()
	if failed:
		return
	check("empty.resume", app.get_node(PAGE + "Resume").disabled, true)
	check("empty.bearing", app.get_node(PAGE + "Bearing").disabled, true)
	check("empty.default", _focus(), PAGE + "Vertical")
	await press(KEY_TAB)
	check("empty.tab", _focus(), PAGE + "Horizontal")
	await _key(KEY_TAB, true, true)
	await _key(KEY_TAB, false, true)
	check("empty.reverse", _focus(), PAGE + "Vertical")
	await press(KEY_RIGHT)
	check("empty.right", _focus(), PAGE + "Horizontal")
	await press(KEY_TAB)
	check("empty.skip", _focus(), PAGE + "Back")
	await press(KEY_TAB)
	check("empty.launch", _focus(), PAGE + "Site")
	await press(KEY_TAB)
	check("empty.wrap", _focus(), PAGE + "Vertical")
	await click("Nav/Restore")
	check("empty.restore", app.session == session and app.page == "Centre", true)
	await press(KEY_F1)
	check("empty.toggle", app.page, "Workshop")
	await click(ENTRY)
	check("empty.click", app.page, "Centre")
	await _joy(JOY_BUTTON_B)
	check("empty.cancel", app.page, "Workshop")
	check("empty.browse", app.session.snapshot() == draft, true)
	check("empty.no_autosave", FileAccess.file_exists(app.slot + ".workshop"), false)
	await press(KEY_F1)
	await _joy(JOY_BUTTON_DPAD_RIGHT)
	check("bay.pad", _focus(), PAGE + "Horizontal")
	await _joy(JOY_BUTTON_A)
	check("bay.activate", app.page, "Workshop")
	check("bay.aircraft", book.bench.bay, "horizontal")
	await press(KEY_F1)
	check("bay.default", _focus(), PAGE + "Horizontal")
	await press(KEY_ESCAPE)
	check("bay.cancel", app.page, "Workshop")


func _nav_workshop() -> void:
	# All focused strip actions must beat the deck's Stage and Run shortcuts.
	for binding in [[KEY_ENTER, "enter"], [KEY_SPACE, "space"]]:
		var before: Dictionary = app.session.snapshot().duplicate(true)
		app.get_node("Nav/Workshop").grab_focus()
		await press(binding[0])
		check("nav.workshop_" + binding[1], app.page == "Workshop" and
				app.panels.Range.rate == 0.0 and app.session.snapshot() == before, true)
		await click("Nav/Range")


func _fleet_text() -> Dictionary:
	var words := {}
	for id in ["Count", "Chosen", "Details", "Reading"]:
		words[id] = app.get_node(PAGE + id).text
	return words


func _flight() -> void:
	# Keep a real empty checkpoint for returning from a nonempty fleet.
	var resume: Button = app.get_node(PAGE + "Resume")
	var bearing: Button = app.get_node(PAGE + "Bearing")
	var no_vehicle := [resume.accessibility_name, bearing.accessibility_name]
	var empty_fleet := _fleet_text()
	await click("Nav/Save")
	var path: String = app.slot + ".workshop"
	var saved := FileAccess.get_file_as_bytes(path)
	check("flight.saved", not saved.is_empty(), true)
	await click("Workshop/Fly")
	check("flight.rollout", app.page, "Range")
	if app.page != "Range":
		return
	await _nav_workshop()
	await _bearing()
	if failed:
		return
	await _live()
	await _preview()
	check("fleet.save_kept", FileAccess.get_file_as_bytes(path) == saved, true)
	check("fleet.no_backup", FileAccess.file_exists(path + ".bak"), false)
	await click("Nav/Restore")
	await press(KEY_F1)
	check("restored.empty", app.page == "Centre" and app.session.line.flights.is_empty(), true)
	check("restored.text", _fleet_text(), empty_fleet)
	check("restored.rows", app.get_node_or_null(ROW) == null and app.get_node(PAGE + "FirstFlight").is_visible_in_tree(), true)
	resume = app.get_node(PAGE + "Resume")
	bearing = app.get_node(PAGE + "Bearing")
	check("restored.disabled", resume.disabled and bearing.disabled, true)
	check("restored.resume", resume.accessibility_name, no_vehicle[0])
	check("restored.bearing", bearing.accessibility_name, no_vehicle[1])


func _bearing() -> void:
	var deck = app.panels.Range
	var frozen: Dictionary = app.session.snapshot().duplicate(true)
	# Enter stages and Space starts time when the flight desk owns input.
	entry.grab_focus()
	await press(KEY_ENTER)
	check("flight.enter", app.page, "Centre")
	check("flight.unstaged", app.session.snapshot() == frozen, true)
	if app.page != "Centre":
		return
	check("flight.default", _focus(), PAGE + "Resume")
	check("flight.resume", app.get_node(PAGE + "Resume").disabled, false)
	check("flight.bearing", app.get_node(PAGE + "Bearing").disabled, false)
	await _key(KEY_TAB, true, true)
	await _key(KEY_TAB, false, true)
	check("flight.row", _focus(), ROW)
	var fleet: Control = app.get_node(PAGE + "Fleet")
	var row := app.get_node_or_null(ROW) as Button
	check("flight.row_name", row != null and row.accessibility_name.contains("Swift"), true)
	check("flight.row_inside", row != null and fleet.get_global_rect().encloses(row.get_global_rect()), true)
	await press(KEY_ESCAPE)
	check("flight.cancel", app.page, "Range")
	entry.grab_focus()
	await press(KEY_SPACE)
	check("flight.space", app.page, "Centre")
	check("flight.paused", deck.rate == 0.0 and not deck.busy(), true)
	check("flight.frozen", app.session.snapshot() == frozen, true)
	await press(KEY_TAB)
	check("flight.tab", _focus(), PAGE + "Bearing")
	await _joy(JOY_BUTTON_A)
	var pilot = app.get_node_or_null("Range/Oriel")
	check("flight.pilot", app.page == "Range" and pilot != null and pilot.is_visible_in_tree(), true)
	check("flight.read_only", app.session.snapshot() == frozen, true)
	if not pilot:
		return
	await press(KEY_ESCAPE)


func _live() -> void:
	var deck = app.panels.Range
	await _key(KEY_W, true)
	check("live.pitch", line.active().state.controls.pitch, 1.0)
	await click("Range/Time/Speed1")
	check("live.running", deck.rate, 1.0)
	await press(KEY_F1)
	check("live.shortcut", app.page, "Centre")
	check("live.paused", deck.rate == 0.0 and not deck.busy(), true)
	check("live.released", line.active().state.controls.pitch, 0.0)
	var frozen: Dictionary = app.session.snapshot().duplicate(true)
	await _key(KEY_W, false)
	await press(KEY_Z)
	await press(KEY_G)
	await _joy(JOY_BUTTON_A)
	check("live.resume", app.page, "Range")
	check("live.no_leak", app.session.snapshot() == frozen, true)
	await click("Nav/Workshop")
	await press(KEY_F1)
	check("return.focus", _focus(), PAGE + "Resume")
	await click(PAGE + "Back")
	check("return.workshop", app.page, "Workshop")


func _preview() -> void:
	# A second physical aircraft makes a mistaken preview focus change observable.
	var first := line.current().id
	await click("Workshop/Fly")
	check("fleet.second", line.flights.size() == 2 and line.current().id != first, true)
	var frozen: Dictionary = app.session.snapshot().duplicate(true)
	await click(ENTRY)
	await _key(KEY_TAB, true, true)
	await _key(KEY_TAB, false, true)
	check("fleet.last", _focus(), NEXT)
	var other := app.get_node_or_null(NEXT) as Button
	var row := app.get_node_or_null(ROW) as Button
	check("fleet.distinct", row != null and other != null and not other.accessibility_name.is_empty()
			and row.accessibility_name != other.accessibility_name, true)
	await click(ROW)
	check("fleet.preview", app.page == "Centre" and frozen == app.session.snapshot(), true)
	await press(KEY_TAB)
	check("fleet.after_row", _focus(), NEXT)
	await click(PAGE + "Resume")
	check("fleet.chosen", app.page == "Range" and line.current().id == first, true)
