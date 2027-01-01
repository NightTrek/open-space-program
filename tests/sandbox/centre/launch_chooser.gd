extends "res://tests/drafting_ui.gd"
## Real viewport commands on the shipping sandbox. Only the test fixtures and
## deliberate invalidation of an outstanding request reach into live data.
const SHEET := "LaunchChooser/"
const ROW := SHEET + "List/Rows/"
const SITE := "Centre/Site"
const SLOT := "user://launch-chooser.json"
const FILE := SLOT + ".workshop"
const NAME := "Tern\u2028Westbound return with extra thermometers"
const Workshop = preload("res://core/flightline/workshop.gd")


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("launch_chooser." + id, actual, expected)


func _key(code: Key, shift := false, ctrl := false) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = down
		event.shift_pressed = shift
		event.ctrl_pressed = ctrl
		root.push_input(event, true)


func _joy(code: JoyButton) -> void:
	for down in [true, false]:
		var event := InputEventJoypadButton.new()
		event.button_index = code
		event.pressed = down
		root.push_input(event, true)


func _tap(path: String) -> void:
	var button: Button = app.get_node(path)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = button.get_global_rect().get_center()
		event.pressed = down
		root.push_input(event, true)


func _disk() -> Array:
	var copies := []
	for path in [FILE, FILE + ".bak"]:
		copies.append(FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else null)
	return copies


func _freeze() -> Array:
	var session = app.session
	var book = session.library
	return [session, session.line, book, book.bench, session.snapshot().duplicate(true),
		book.files.keys(), book.bench.can_undo(), book.bench.can_redo(), _disk()]


func _open() -> void:
	_tap(SITE)
	await process_frame
	await process_frame


func _closed() -> bool:
	return app.page == "Centre" and not app.get_node("LaunchChooser").visible and app.get_node(SITE).has_focus()


func run() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = root.content_scale_size
		DirAccess.make_dir_recursive_absolute("res://reports")
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = SLOT
	root.add_child(app)
	current_scene = app
	await process_frame
	line = app.session.line
	store = app.session.library
	await text_in("Workshop/Title", "Tern")
	_key(KEY_F1)
	var launch := app.get_node_or_null(SITE) as Button
	check("site_action", launch != null and launch.is_visible_in_tree() and not launch.disabled, true)
	if launch:
		check("site_name", launch.accessibility_name.contains("Launch from Vela"), true)
		check("pending_title", store.bench.title, "Tern")
		await _browse()
		await _draft()
		await _filed()
		await _example()
	app.queue_free()
	await process_frame
	await _held_button(SITE, "hold")
	await _held_button("Centre/Horizontal", "aircraft_hold")
	await _held_button("Centre/Vertical", "vertical_hold")
	await _held_button("Centre/Back", "back_hold")
	await _real_launch()
	await _pad_exit()
	print("DONE ", count)
	quit(1 if failed else 0)


func _selected_marker(row: Button) -> bool:
	var mark := row.get_node_or_null("Selected") as Control
	var source: Label = row.get_node("Source")
	var parts: Label = row.get_node("Parts")
	if not mark or not mark.visible or mark.mouse_filter != Control.MOUSE_FILTER_IGNORE:
		return false
	var bounds := mark.get_rect()
	return bounds.size.x >= 14 and bounds.size.y >= 14 and Rect2(Vector2.ZERO, row.size).encloses(bounds) \
		and not source.get_rect().intersects(bounds) and not parts.get_rect().intersects(bounds)


# The preview tick leaves less room for the row heading. Check the
# actual font and each button state, including the unselected row.
func _row_readable(row: Button) -> bool:
	for key in ["Source", "Parts"]:
		var label: Label = row.get_node(key)
		var face := label.get_theme_font("font")
		var points := label.get_theme_font_size("font_size")
		if face.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x > label.size.x:
			return false
		var ink := label.get_theme_color("font_color").srgb_to_linear().get_luminance()
		for state in ["normal", "hover", "pressed"]:
			var plate := row.get_theme_stylebox(state) as StyleBoxFlat
			if not plate:
				return false
			var fill := plate.bg_color.srgb_to_linear().get_luminance()
			if (maxf(ink, fill) + 0.05) / (minf(ink, fill) + 0.05) < 4.5:
				return false
	return true


# A focus move alone cannot change which surface will be used.
func _destination() -> void:
	var sheet = app.get_node("LaunchChooser")
	var label: Label = sheet.get_node("World")
	var act: Button = sheet.get_node("Rollout")
	var cancel: Button = sheet.get_node("Cancel")
	var help: Label = sheet.get_node("Hint")
	var swift: Button = app.get_node(ROW + "Example_swift")
	var spire: Button = app.get_node(ROW + "Example_spire")
	var before := _freeze()
	var previous = sheet.ticket
	check("destination.pad", label.text.contains("Vela") and label.text.contains("Launch pad"), true)
	check("destination.pad_spoken", act.accessibility_name.to_lower().contains("launch pad") and
		act.accessibility_name.contains("Spire"), true)
	check("destination.help", help.text.contains("Enter") and help.text.to_lower().contains("preview") and
		help.text.contains("Roll out") and help.text.contains("paused") and help.text.contains("bench") and
		cancel.text.contains("Esc"), true)
	check("destination.fit", _fits(help) and _fits(cancel) and _fits(label), true)
	swift.grab_focus()
	await process_frame
	check("destination.focus", swift.has_focus() and _selected_marker(spire) and
		sheet.ticket == previous and label.text.contains("Launch pad"), true)
	_key(KEY_ENTER)
	await process_frame
	check("destination.runway", _selected_marker(swift) and label.text.contains("Vela") and
		label.text.contains("Runway") and not label.text.contains("Launch pad") and _fits(label), true)
	check("destination.runway_spoken", act.accessibility_name.to_lower().contains("runway") and
		act.accessibility_name.contains("Swift") and act.accessibility_description.contains(label.text), true)
	spire.grab_focus()
	_key(KEY_ENTER)
	await process_frame
	check("destination.back", label.text.contains("Launch pad") and not label.text.contains("Runway") and
		act.accessibility_name.to_lower().contains("launch pad") and _selected_marker(spire), true)
	check("destination.unchanged", app.page == "Centre" and _freeze() == before and sheet.visible, true)


func _fits(control: Control) -> bool:
	var face := control.get_theme_font("font")
	var points := control.get_theme_font_size("font_size")
	var copy: String = control.get("text")
	var extent := face.get_string_size(copy, HORIZONTAL_ALIGNMENT_LEFT, -1, points)
	return control.is_visible_in_tree() and extent.x <= control.size.x - 4.0 and extent.y <= control.size.y


func _browse() -> void:
	var before := _freeze()
	app.get_node(SITE).grab_focus()
	await process_frame
	await capture("launch_entry")
	_key(KEY_ENTER)
	await process_frame
	await process_frame
	var sheet = app.get_node("LaunchChooser")
	var bench: Button = app.get_node(ROW + "Bench")
	check("modal.focus", bench.has_focus(), true)
	check("modal.marked", _selected_marker(bench), true)
	check("modal.none_filed", sheet.get_node("Count").text.contains("No filed"), true)
	check("modal.examples", sheet.get_node("List/Rows").get_child_count(), 1 + Library.EXAMPLES.size())
	check("modal.bench", bench.accessibility_name.contains("Current bench") and bench.accessibility_name.contains("7 parts"), true)
	check("modal.preview", sheet.get_node("Preview").rig.actors.size(), 7)
	check("modal.site", sheet.get_node("Point").text.contains("90° true"), true)
	check("modal.reading", sheet.get_node("Stats").text.contains("Thrust") and sheet.get_node("World").text.contains("Vela"), true)
	_key(KEY_TAB, true)
	check("modal.wrap", sheet.get_node("Rollout").has_focus(), true)
	check("modal.distinct", _selected_marker(bench) and not bench.has_focus(), true)
	_key(KEY_TAB)
	check("modal.reverse", bench.has_focus(), true)
	_joy(JOY_BUTTON_DPAD_DOWN)
	_joy(JOY_BUTTON_A)
	check("modal.controller", app.get_node(ROW + "Example_dart").has_focus() and sheet.get_node("Preview").rig.actors.size() == 4, true)
	_key(KEY_TAB)
	_key(KEY_SPACE)
	check("modal.keyboard", app.get_node(ROW + "Example_spire").has_focus() and sheet.get_node("Preview").rig.actors.size() == 7, true)
	check("modal.switched", _selected_marker(app.get_node(ROW + "Example_spire")) and not _selected_marker(bench), true)
	check("modal.spoken", bench.accessibility_description, "Select for preview.")
	await _destination()
	_tap("Nav/Save")
	_tap("Centre/Back")
	_key(KEY_S, false, true)
	_key(KEY_O, false, true)
	check("modal.shield", app.page == "Centre" and sheet.visible and _freeze() == before, true)
	check("modal.focus_shield", not app.get_node("Nav/Save").has_focus() and not app.get_node("Centre/Back").has_focus(), true)
	_joy(JOY_BUTTON_B)
	check("modal.cancel", _closed(), true)
	await _open()
	_key(KEY_F1)
	check("modal.first_back", _closed() and _freeze() == before, true)
	_key(KEY_ESCAPE)
	check("modal.back", app.page, "Workshop")
	_tap("Workshop/Site")
	_tap("Workshop/Overlay/EditPad")
	var field: LineEdit = app.get_node("Workshop/Overlay/Pad/Latitude")
	field.grab_focus()
	field.text = "42.25"
	_key(KEY_F1)
	await _open()
	check("modal.committed_point", not sheet.get_node("Point").text.contains("42.25"), true)
	_tap(SHEET + "Cancel")
	_key(KEY_F1)
	check("modal.pad_draft", field.has_focus() and field.text == "42.25", true)
	_key(KEY_ESCAPE)
	_key(KEY_ESCAPE)
	check("modal.unchanged", _freeze() == before and _disk() == [null, null], true)


func _same_title() -> void:
	# The original example and the edited bench differ in only one stage.
	# Keep the bench selected as the highlighted row scrolls out of view.
	var stock := Library.new().bench.snapshot()
	store.bench.select(stock.selected)
	await text_in("Workshop/Title", "Spire")
	_key(KEY_F1)
	var copy := store.bench.snapshot()
	check("titles.stage", copy.parts[3].stage != stock.parts[3].stage, true)
	copy.parts[3].stage = stock.parts[3].stage
	check("titles.same", copy == stock, true)
	var before := _freeze()
	await _open()
	var sheet = app.get_node("LaunchChooser")
	var list: ScrollContainer = sheet.get_node("List")
	var bench: Button = app.get_node(ROW + "Bench")
	var example: Button = app.get_node(ROW + "Example_spire")
	var source: Label = sheet.get_node("Source")
	var title: Label = sheet.get_node("Design")
	var act: Button = sheet.get_node("Rollout")
	example.grab_focus()
	await process_frame
	act.grab_focus()
	check("titles.scrolled", act.has_focus() and not list.get_global_rect().intersects(bench.get_global_rect()), true)
	check("titles.fixed", source.is_visible_in_tree() and not list.is_ancestor_of(source) and
		not source.get_global_rect().intersects(title.get_global_rect()) and
		not source.get_global_rect().intersects(sheet.get_node("Parts").get_global_rect()), true)
	check("titles.bench", source.text.contains("Current bench") and act.accessibility_name.contains("Current bench")
		and title.text == "Spire", true)
	await capture("launch_same_title")
	example.grab_focus()
	_key(KEY_ENTER)
	check("titles.example", source.text == "Example" and act.accessibility_name.contains("Example")
		and title.text == "Spire", true)
	_key(KEY_ESCAPE)
	_key(KEY_F1)
	check("titles.unchanged", app.page == "Workshop" and before == _freeze(), true)


func _draft() -> void:
	_tap("Workshop/SaveDesign")
	check("draft.first_file", store.current, 1)
	var saved: int = store.bench.selected
	check("draft.inspect", store.bench.select(5 if saved != 5 else 6), true)
	var inspected := _freeze()
	_key(KEY_F1)
	await _open()
	var chooser = app.get_node("LaunchChooser")
	check("draft.inspected_source", chooser.get_node("Source").text, "Current bench")
	check("draft.inspected_voice", app.get_node(ROW + "Bench").accessibility_name.contains("Edited"), false)
	var preview = chooser._choices
	_key(KEY_ESCAPE)
	_key(KEY_F1)
	check("draft.inspect_kept", _freeze() == inspected, true)
	store.bench.select(saved)
	check("draft.revalidate", preview.resolve(app.session, 0).is_empty(), true)
	check("draft.stages", store.bench.edit(4, {"stage": 2}), true)
	_key(KEY_F1)
	await _open()
	check("draft.stage_alone", chooser.get_node("Source").text.contains("Edited"), true)
	_key(KEY_ESCAPE)
	_key(KEY_F1)
	for i in 6:
		store.file(true)
	await _same_title()
	check("draft.disabled", store.bench.edit(2, {"enabled": false}), true)
	store.bench.rename_design(NAME)
	store.bench.edit(3, {"fill": 0.75})
	store.bench.rename_design("Discarded change")
	store.bench.undo()
	app.panels.Workshop.rebuilt()
	await text_in("Workshop/Browse/Search", "sprit")
	_tap("Workshop/Browse/Part0")
	check("draft.pending", app.panels.Workshop.shelf.picked, "sprit")
	var design := store.bench.snapshot()
	_tap("Nav/Save")
	_tap("Nav/Save")
	var disk := _disk()
	check("draft.checkpoints", disk[0] != null and disk[1] != null, true)
	_key(KEY_F1)
	var before := _freeze()
	await _open()
	var sheet = app.get_node("LaunchChooser")
	var current: Button = app.get_node(ROW + "Bench")
	check("draft.edited", current.accessibility_name.contains("Edited") and current.has_focus(), true)
	check("draft.edited_readable", _row_readable(current) and _selected_marker(current), true)
	check("draft.single_line", current.accessibility_name.contains(NAME.replace("\u2028", " ")), true)
	check("draft.only_installed", sheet.get_node("Preview").rig.actors.size() == design.parts.size(), true)
	check("draft.same_name", app.get_node(ROW + "Filed1").accessibility_name != app.get_node(ROW + "Filed7").accessibility_name, true)
	check("draft.sources", sheet.get_node("List/Rows").get_child_count(), 12)
	await capture("launch_chooser")
	var first_request = sheet.ticket
	_tap(ROW + "Filed7")
	check("draft.filed_readable", _row_readable(app.get_node(ROW + "Filed7")), true)
	check("draft.deselected_readable", _row_readable(current) and not _selected_marker(current), true)
	check("draft.select_only", _freeze() == before and app.page == "Centre", true)
	sheet.rollout_requested.emit(first_request)
	check("draft.late_selection", _freeze() == before and sheet.get_node("Status").text.contains("selection"), true)
	_key(KEY_ESCAPE)
	check("draft.cancel", _closed() and _freeze() == before, true)
	_key(KEY_F1)
	check("draft.placement", app.panels.Workshop.shelf.picked, "sprit")
	check("draft.undo", store.bench.undo() and store.bench.snapshot() != design, true)
	check("draft.redo", store.bench.redo() and store.bench.snapshot() == design and store.bench.can_redo(), true)
	_key(KEY_F1)
	await _open()
	sheet.rollout_requested.emit(first_request)
	check("draft.late_open", _freeze() == before and app.page == "Centre", true)
	store.bench.rename_design("Changed after opening")
	_reject("draft.changed", "changed")
	store.bench.undo()
	_key(KEY_ESCAPE)
	await _open()
	var snapshot := store.snapshot()
	var ticket = sheet.ticket
	sheet.get_node("Rollout").grab_focus()
	_key(KEY_ENTER)
	check("draft.launch", app.page == "Range" and line.flights.size() == 1, true)
	check("draft.blueprint", line.blueprint() == design and line.current().events[0].kind == "On pad", true)
	check("draft.enabled_data", not line.blueprint().parts[1].enabled and line.blueprint().parts[3].stage == 2, true)
	check("draft.manual", line.control_owner() == "manual" and line.current().events.size() == 1 and line.active().state.tick == 0, true)
	check("draft.library", store.snapshot() == snapshot and _disk() == disk, true)
	sheet.rollout_requested.emit(ticket)
	check("draft.once", line.flights.size(), 1)
	check("draft.pause", app.panels.Range.rate == 0.0 and app.panels.Range.sky.visible, true)


func _reject(id: String, reason: String) -> void:
	var state := _freeze()
	_tap(SHEET + "Rollout")
	var sheet = app.get_node("LaunchChooser")
	check(id, _freeze() == state and app.page == "Centre" and sheet.is_visible_in_tree() \
		and sheet.get_node("Status").text.contains(reason), true)


func _pick_flight(index: int) -> void:
	var fleet: Control = app.get_node("Centre/Fleet")
	var first: Button = fleet.get_node("Rows/Piece0")
	var second: Button = fleet.get_node("Rows/Piece1")
	print("Fleet before layout ", first.get_global_rect(), " ", second.get_global_rect())
	# A centre visit creates new controls. Wait for the normal container
	# pass, then verify the actual pointer targets before clicking a row.
	await process_frame
	await process_frame
	var top := first.get_global_rect()
	var bottom := second.get_global_rect()
	var area := fleet.get_global_rect()
	print("Fleet after layout ", top, " ", bottom)
	check("file.targets%d" % index, first.is_visible_in_tree() and second.is_visible_in_tree() and
		top.has_area() and bottom.has_area() and area.encloses(top) and area.encloses(bottom) and
		top.end.y <= bottom.position.y, true)
	_tap("Centre/Fleet/Rows/Piece%d" % index)


func _filed() -> void:
	check("file.time", line.advance(0.03125), true)
	var deck = app.panels.Range
	var sky = deck.sky
	_key(KEY_C)
	check("camera.first_side", sky.camera_name() == "Broadside" and not sky.visor.visible, true)
	_key(KEY_C)
	check("camera.first_pilot", sky.camera_name() == "Pilot" and sky.visor.is_visible_in_tree() and sky.visor.bezel.visible, true)
	_key(KEY_M)
	check("file.previous_map", app.panels.Range.chart.is_visible_in_tree(), true)
	check("camera.under_map", sky.camera_name() == "Pilot" and not sky.visor.is_visible_in_tree(), true)
	_key(KEY_F1)
	await _open()
	var sheet = app.get_node("LaunchChooser")
	var item: Button = app.get_node(ROW + "Filed1")
	item.grab_focus()
	await process_frame
	check("file.reveal", sheet.get_node("List").get_global_rect().encloses(item.get_global_rect()), true)
	_tap(ROW + "Filed1")
	var ticket = sheet.ticket
	var chosen: Dictionary = store.files[1]
	store.files.erase(1)
	_reject("file.removed", "changed")
	store.files[1] = store.files[7].duplicate(true)
	_reject("file.replaced", "changed")
	# Invalidate identity and contents independently. An equal copy at the
	# same ID is a new revision. An edit can also preserve the dictionary.
	store.files[1] = chosen.duplicate(true)
	_reject("file.identical_replacement", "changed")
	store.files[1] = chosen
	var saved_stage: int = chosen.parts[3].stage
	chosen.parts[3].stage = store.files[7].parts[3].stage
	check("file.fixture", chosen.parts[3].stage != saved_stage, true)
	_reject("file.in_place", "changed")
	chosen.parts[3].stage = saved_stage
	# The same file can move in the recency list without changing identity.
	check("file.reordered", store.files.keys().back(), 1)
	var original = app.session
	var replacement := Workshop.new()
	check("file.replacement", replacement.restore(original.snapshot()), true)
	app.session = replacement
	_reject("file.new_session", "session")
	app.session = original
	var serial := line.serial
	line.serial = 0x7fffffffffffffff
	_reject("file.failure", "launch counter")
	check("file.real_reason", sheet.get_node("Status").text, line.reason)
	line.serial = serial
	var point := {"lat_rad": 0.4, "lon_rad": -0.3, "azimuth_rad": 0.2}
	check("file.place", original.place_pad(original.launch_site().key, point), true)
	_reject("file.changed_point", "launch point")
	check("camera.rejected", sky.camera_name() == "Pilot" and deck.chart.visible, true)
	_key(KEY_ESCAPE)
	check("camera.cancelled", sky.camera_name() == "Pilot" and deck.chart.visible, true)
	await _open()
	check("file.site", original.select_site(original.sites()[1].key), true)
	_reject("file.changed_site", "launch point")
	_key(KEY_ESCAPE)
	check("file.custom_pad", original.place_pad(original.launch_site().key, point), true)
	await _open()
	sheet.rollout_requested.emit(ticket)
	check("file.expired", app.page == "Centre" and line.flights.size() == 1, true)
	var before := store.snapshot()
	var disk := _disk()
	var first = line.current()
	var recorded: Dictionary = line.snapshot().flights[0].duplicate(true)
	var clock := line.clock_s
	var origin: Dictionary = original.launch_site()
	item = app.get_node(ROW + "Filed1")
	item.grab_focus()
	_key(KEY_ENTER)
	check("file.identity", sheet.get_node("Rollout").accessibility_name.contains("Filed 01"), true)
	check("file.source", sheet.get_node("Source").text, "Filed 01")
	check("file.world", sheet.get_node("World").text.contains(origin.label), true)
	_tap(SHEET + "Rollout")
	check("file.selected", app.page == "Range" and line.selected == 1 and line.focus == 0, true)
	check("file.exact", line.blueprint() == chosen and line.blueprint() != store.files[7], true)
	check("file.epoch", line.current().epoch_s == clock and line.clock_s == clock and line.active().state.tick == 0, true)
	check("file.location", line.current().origin == origin.key and line.current().pad == origin.pad, true)
	check("file.exterior", app.panels.Range.sky.is_visible_in_tree() and not app.panels.Range.chart.visible and app.panels.Range.rate == 0.0, true)
	check("camera.exterior", sky.camera_name(), "Chase")
	check("camera.visor_off", not sky.visor.visible and not sky.visor.bezel.visible, true)
	check("camera.caption", deck.get_node("Camera").text, sky.camera_name())
	check("file.fleet", line.flights.size() == 2 and line.flights[0] == first and line.snapshot().flights[0] == recorded, true)
	check("file.library", store.snapshot() == before and _disk() == disk, true)
	_key(KEY_F1)
	check("file.immediate", app.get_node("Centre/Resume").has_focus() and
		app.get_node("Centre/Chosen").text.begins_with("Flight 02"), true)
	_key(KEY_TAB, true)
	_key(KEY_ENTER)
	check("file.keyboard", app.get_node("Centre/Fleet/Rows/Piece1").has_focus() and line.selected == 1, true)
	await _pick_flight(0)
	var selection: String = app.get_node("Centre/Chosen").text
	check("file.preview_old", selection.begins_with("Flight 01") and line.selected == 1, true)
	await _open()
	_tap(SHEET + "Cancel")
	check("file.return_selection", _closed() and app.get_node("Centre/Chosen").text == selection and line.selected == 1, true)
	_tap("Centre/Resume")
	check("file.resume_old", line.current() == first, true)
	_key(KEY_F1)
	await _pick_flight(1)
	check("file.preview_new", app.get_node("Centre/Chosen").text.begins_with("Flight 02") and line.current() == first, true)
	_tap("Centre/Resume")
	check("file.resume_new", line.blueprint() == chosen, true)


func _example() -> void:
	_key(KEY_C)
	check("camera.second_side", app.panels.Range.sky.camera_name(), "Broadside")
	_tap("Nav/Workshop")
	_tap("Nav/New")
	check("example.blank", store.bench.selected, 0)
	_tap("Workshop/Site")
	_tap("Workshop/Overlay/Site2")
	_key(KEY_F1)
	var old_file: Dictionary = store.files[7]
	store.files[7] = old_file.duplicate(true)
	store.files[7].parts[0].part_id = "missing_hardware"
	var state := _freeze()
	await _open()
	var sheet = app.get_node("LaunchChooser")
	var rollout: Button = sheet.get_node("Rollout")
	check("example.blank_selected", app.get_node(ROW + "Bench").has_focus() and rollout.disabled, true)
	check("destination.none", sheet.get_node("World").text.contains("Launch point") and not rollout.accessibility_name.to_lower().contains("runway"), true)
	check("example.blank_reason", not sheet.get_node("Preview").visible and sheet.get_node("Status").text.contains("hardware"), true)
	var row: Button = app.get_node(ROW + "Bench")
	check("example.blank_spoken", row.accessibility_description.contains("unavailable") and
		row.accessibility_description.contains(sheet.get_node("Status").text), true)
	_key(KEY_ENTER)
	_key(KEY_TAB, true)
	check("example.skip_disabled", sheet.get_node("Cancel").has_focus() and _freeze() == state, true)
	app.get_node(ROW + "Filed7").grab_focus()
	_key(KEY_ENTER)
	check("example.damaged", rollout.disabled and not sheet.get_node("Preview").visible and _freeze() == state, true)
	var broken: Button = app.get_node(ROW + "Filed7")
	var reason: String = sheet.get_node("Status").text
	check("example.broken_spoken", not reason.is_empty() and broken.accessibility_description.contains(reason), true)
	var old_ticket = sheet.ticket
	var example: Button = app.get_node(ROW + "Example_swift")
	example.grab_focus()
	_joy(JOY_BUTTON_A)
	await process_frame
	check("example.selected", example.has_focus() and rollout.accessibility_name.contains("Swift") and not rollout.disabled, true)
	check("destination.orra", sheet.get_node("World").text.contains("Runway") and rollout.accessibility_name.to_lower().contains("runway"), true)
	check("example.aircraft", sheet.get_node("Preview").rig.actors.size(), 17)
	var warning: String = sheet.get_node("Status").text
	check("example.orra", app.session.launch_site().key.body_id == "orra" and sheet.get_node("World").text.contains("Orra"), true)
	check("example.pressure", sheet.get_node("Conditions").text.contains("Pressure 0 Pa") and
		sheet.get_node("Stats").text.contains("Thrust / weight 0.00"), true)
	check("example.warning", warning.contains("#3 cannot run here.") and not rollout.disabled, true)
	check("example.assistive", rollout.accessibility_description.contains(warning)
		and rollout.accessibility_description.contains("Pressure 0 Pa"), true)
	check("example.unchanged", _freeze() == state, true)
	check("example.warn_row", example.accessibility_description.contains(warning) and _selected_marker(example), true)
	await capture("launch_aircraft")
	var current = sheet.ticket
	sheet.rollout_requested.emit(old_ticket)
	check("example.outdated", sheet.visible and sheet.ticket == current and _freeze() == state, true)
	check("example.warn_still", sheet.get_node("Status").text.contains("selection") and
		sheet.get_node("Status").text.contains(warning) and rollout.accessibility_description.contains(warning), true)
	store.files[7] = old_file
	var chosen := Library.new()
	chosen.example("swift")
	var world: Dictionary = app.session.launch_site()
	var bench := store.snapshot()
	var disk := _disk()
	rollout.grab_focus()
	_joy(JOY_BUTTON_A)
	check("example.rollout", app.page == "Range" and line.flights.size() == 3 and line.blueprint() == chosen.bench.snapshot(), true)
	check("example.runway", line.current().events.size() == 1 and line.current().events[0].kind == "On runway" and line.active().state.phase == "runway", true)
	var sky = app.panels.Range.sky
	check("camera.keep_side", sky.camera_name() == "Broadside" and sky.is_visible_in_tree() and not sky.visor.visible, true)
	check("example.site", line.current().origin == world.key and line.current().pad == world.pad, true)
	check("example.no_write", store.snapshot() == bench and _disk() == disk, true)
	var before: Dictionary = app.session.snapshot().duplicate(true)
	_tap("Nav/Save")
	check("restore.saved", _disk() != disk, true)
	_tap("Nav/Restore")
	check("restore.new_session", app.session.line != line and app.page == "Range", true)
	check("restore.snapshot", before == app.session.snapshot(), true)
	check("restore.exterior", app.panels.Range.sky.is_visible_in_tree() and app.panels.Range.rate == 0.0, true)
	_key(KEY_F1)
	_tap("Centre/Horizontal")
	_key(KEY_F1)
	check("return.aircraft", app.get_node("Centre/Resume").has_focus() and app.session.library.bench.bay == "horizontal", true)
	await _open()
	_key(KEY_ESCAPE)
	check("return.focus", _closed(), true)


# Send the real window both edges so the mouse stays held across F1.
func _window_event(event: InputEvent) -> void:
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await process_frame


func _window_f1() -> void:
	for down in [true, false]:
		var key := InputEventKey.new()
		key.window_id = root.get_window_id()
		key.keycode = KEY_F1
		key.physical_keycode = KEY_F1
		key.pressed = down
		await _window_event(key)
	await process_frame


func _left_edge(point: Vector2, down: bool) -> void:
	var mouse := InputEventMouseButton.new()
	mouse.window_id = root.get_window_id()
	mouse.position = point
	mouse.global_position = point
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	mouse.pressed = down
	await _window_event(mouse)


# Hiding the centre can drop the button's pointer grab before mouse-up.
# Returning must not open a chooser or change the active design.
func _held_button(control: String, tag: String) -> void:
	var path: String = ProjectSettings.get_setting("application/run/main_scene")
	check(tag + ".scene", change_scene_to_file(path), OK)
	await scene_changed
	await process_frame
	app = current_scene
	app.slot = SLOT
	line = app.session.line
	var before := _freeze()
	var choosing := func() -> bool:
		var sheet := app.get_node_or_null("LaunchChooser") as Control
		return sheet != null and sheet.is_visible_in_tree()
	check(tag + ".fresh", [app.page, line.flights.size(), choosing.call()], ["Workshop", 0, false])
	await _window_f1()
	var requests := []
	var centre = app.panels.Centre
	centre.launch_requested.connect(func(): requests.append("launch"))
	centre.bay_requested.connect(func(bay): requests.append(bay))
	centre.return_requested.connect(func(): requests.append("back"))
	var button: Button = app.get_node(control)
	var activations := []
	button.pressed.connect(func(): activations.append(true))
	var area := button.get_global_rect()
	var aim := area.get_center()
	if control in ["Centre/Horizontal", "Centre/Vertical"]:
		# Stay on the button margin, clear of its miniature and caption.
		aim.y = area.end.y - 7
	var point := root.get_final_transform() * aim
	var motion := InputEventMouseMotion.new()
	motion.window_id = root.get_window_id()
	motion.position = point
	motion.global_position = point
	motion.relative = point - root.get_final_transform() * root.get_mouse_position()
	await _window_event(motion)
	await _left_edge(point, true)
	check(tag + ".down", root.gui_get_hovered_control() == button and button.is_pressed() and requests.is_empty()
		and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and not choosing.call(), true)
	await _window_f1()
	var opened: bool = choosing.call()
	var sent := requests.size()
	var unchanged := _freeze() == before
	check(tag + ".returned", app.page == "Workshop" and app.panels.Workshop.is_visible_in_tree()
		and not app.panels.Centre.is_visible_in_tree() and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT), true)
	await _left_edge(point, false)
	await process_frame
	check(tag + ".chooser", [opened, choosing.call()], [false, false])
	check(tag + ".request", [sent, requests.size()], [0, 0])
	check(tag + ".activation", activations, [])
	check(tag + ".unchanged", unchanged and app.page == "Workshop" and line.flights.is_empty() and _freeze() == before
		and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and not Input.is_key_pressed(KEY_F1), true)
	app.queue_free()
	await process_frame


# Start exactly as a player does. The optional standalone layouts check
# current_scene while mounting, before the earlier embedded fixture sets it.
func _real_launch() -> void:
	var path: String = ProjectSettings.get_setting("application/run/main_scene")
	check("boot.result", change_scene_to_file(path), OK)
	await scene_changed
	await process_frame
	app = current_scene
	app.slot = SLOT
	store = app.session.library
	line = app.session.line
	var saved := _disk()
	check("boot.fresh", [app.page, line.flights.size(), store.files.size()], ["Workshop", 0, 0])
	_key(KEY_F1)
	_key(KEY_TAB, true)
	check("boot.launch", app.get_node(SITE).has_focus(), true)
	_key(KEY_ENTER)
	await process_frame
	check("boot.preview", app.get_node(ROW + "Bench").has_focus() and line.flights.is_empty(), true)
	_key(KEY_TAB, true)
	check("boot.ready", app.get_node(SHEET + "Rollout").has_focus(), true)
	_key(KEY_SPACE)
	await process_frame
	await process_frame
	check("boot.first", app.page == "Range" and line.flights.size() == 1, true)
	var deck = app.panels.Range
	var sky = deck.sky
	check("boot.pad", [sky.is_visible_in_tree(), sky.camera_name(), deck.rate, line.active().state.stage,
		line.active().state.tick, line.current().events.size()], [true, "Chase", 0.0, 0, 0, 1])
	check("boot.no_owner", root.gui_get_focus_owner() == null, true)
	var recorded: Dictionary = line.snapshot().flights[0].duplicate(true)
	_key(KEY_C)
	_key(KEY_C)
	_key(KEY_M)
	await process_frame
	check("boot.pilot_map", deck.chart.is_visible_in_tree() and sky.camera_name() == "Pilot", true)
	_key(KEY_F1)
	await _open()
	_key(KEY_ESCAPE)
	check("boot.cancel", _closed(), true)
	_key(KEY_F1)
	await process_frame
	await process_frame
	check("boot.return", deck.chart.is_visible_in_tree() and sky.camera_name() == "Pilot" and deck.rate == 0.0, true)
	await capture("launch_map_return")
	_key(KEY_M)
	await process_frame
	check("boot.visor", sky.visor.is_visible_in_tree(), true)
	_key(KEY_M)
	_key(KEY_F1)
	for i in 3:
		_key(KEY_TAB)
	check("boot.second", app.get_node(SITE).has_focus(), true)
	_key(KEY_ENTER)
	await process_frame
	for i in 3:
		_key(KEY_TAB)
	check("boot.swift", app.get_node(ROW + "Example_swift").has_focus(), true)
	_key(KEY_ENTER)
	for i in 3:
		_key(KEY_TAB)
	check("boot.confirm", app.get_node(SHEET + "Rollout").has_focus() and line.flights.size() == 1, true)
	_key(KEY_ENTER)
	await process_frame
	await process_frame
	check("boot.runway", [app.page, line.flights.size(), line.active().state.phase, line.active().state.tick,
		line.current().events.size(), line.current().events[0].kind], ["Range", 2, "runway", 0, 1, "On runway"])
	check("boot.exterior", [sky.is_visible_in_tree(), sky.camera_name(), sky.visor.visible, deck.chart.visible],
		[true, "Chase", false, false])
	await capture("launch_runway")
	_key(KEY_Z)
	await process_frame
	# Use the visible camera control in both the original desk and the
	# standalone layout, where the map previously placed its Cut command.
	var camera := "FlightView/Top/Camera" if app.has_node("FlightView") else "Range/Camera"
	check("boot.visible", app.get_node(camera).is_visible_in_tree(), true)
	var stage: int = line.active().state.stage
	_tap(camera)
	await process_frame
	check("boot.broadside", [sky.camera_name(), line.active().state.controls.throttle], ["Broadside", 1.0])
	check("boot.still", [deck.rate, line.clock_s, line.active().state.stage, line.current().events.size()], [0.0, 0.0, stage, 1])
	check("boot.fleet", recorded == line.snapshot().flights[0] and saved == _disk(), true)
	_key(KEY_F1)
	await _modified_accept("ctrl", KEY_SPACE, &"ctrl_pressed")
	await _modified_accept("alt", KEY_ENTER, &"alt_pressed")
	await _modified_accept("meta", KEY_KP_ENTER, &"meta_pressed")
	await _modified_accept("shift", KEY_SPACE, &"shift_pressed")
	app.queue_free()
	await process_frame


func _modified_accept(id: String, key: Key, modifier: StringName) -> void:
	await _open()
	_key(KEY_TAB, true)
	var sheet = app.get_node("LaunchChooser")
	var act: Button = sheet.get_node("Rollout")
	var ticket = sheet.ticket
	var before := _freeze()
	check("guard.ready." + id, act.has_focus() and not act.disabled and ticket != null, true)
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.set(modifier, true)
		event.pressed = down
		root.push_input(event, true)
	await process_frame
	check("guard.modal." + id, app.page == "Centre" and sheet.visible and act.has_focus() and sheet.ticket == ticket, true)
	check("guard.same." + id, _freeze() == before, true)
	# Return to Centre between cases even on the original failing build.
	if app.page == "Range":
		_key(KEY_F1)
	else:
		_key(KEY_ESCAPE)
	await process_frame


# F1 leaves the launch point editor open. The chooser can only fly the
# applied point. Cancel preserves the draft, while rollout closes the editor.
func _pad_exit() -> void:
	var scene: String = ProjectSettings.get_setting("application/run/main_scene")
	check("point.scene", change_scene_to_file(scene), OK)
	await scene_changed
	await process_frame
	app = current_scene
	app.slot = SLOT
	store = app.session.library
	line = app.session.line
	var before := _freeze()
	var applied: Dictionary = app.session.launch_site().pad.duplicate()
	await click("AssemblyFloor/Toolbar/Site")
	await click("Workshop/Overlay/EditPad")
	await text_in("Workshop/Overlay/Pad/Latitude", "42.25")
	_key(KEY_F1)
	await _open()
	var sheet = app.get_node("LaunchChooser")
	var hint: Label = sheet.get_node("EditHint")
	var act: Button = sheet.get_node("Rollout")
	var bench: Button = app.get_node(ROW + "Bench")
	var warning := "Roll out discards any unapplied launch point edits."
	check("point.hint", hint.text == warning and _fits(hint), true)
	check("point.announced", bench.accessibility_description.contains(warning)
		and act.accessibility_description.contains(warning), true)
	check("point.display", not sheet.get_node("Point").text.contains("42.25") and _freeze() == before, true)
	await capture("launch_pad_warning")
	var old = sheet.ticket
	_tap(ROW + "Example_spire")
	sheet.rollout_requested.emit(old)
	check("point.rejected", line.flights.is_empty() and sheet.get_node("Status").text.contains("selection changed")
		and act.accessibility_description.contains(warning) and hint.text == warning, true)
	_key(KEY_ESCAPE)
	_key(KEY_F1)
	var field: LineEdit = app.get_node("Workshop/Overlay/Pad/Latitude")
	check("point.cancel", field.has_focus() and field.text == "42.25" and _freeze() == before, true)
	_key(KEY_F1)
	await _open()
	_tap(SHEET + "Rollout")
	await process_frame
	await process_frame
	check("point.applied", app.page == "Range" and line.flights.size() == 1 and line.current().pad == applied, true)
	_key(KEY_F1)
	await _open()
	check("point.clear", not hint.text.contains("discards") and not act.accessibility_description.contains(warning)
		and not app.get_node(ROW + "Bench").accessibility_description.contains(warning), true)
	_key(KEY_ESCAPE)
	_key(KEY_F1)
	await click("Nav/Workshop")
	await process_frame
	await click("AssemblyFloor/Toolbar/Site")
	await click("Workshop/Overlay/EditPad")
	check("point.return", app.get_node("Workshop/Overlay/Pad/Latitude").text == "0"
		and app.session.launch_site().pad == applied and line.flights.size() == 1, true)
	await _fleet_holds()
	app.queue_free()
	await process_frame


# Spire is still on the pad. Roll out Swift so previewing Flight 01
# is distinct from switching the active flight.
func _fleet_holds() -> void:
	await _window_f1()
	await _open()
	_tap(ROW + "Example_swift")
	await process_frame
	_tap(SHEET + "Rollout")
	await process_frame
	await process_frame
	check("fleet_hold.rollout", app.page == "Range" and line.flights.size() == 2 and line.selected == 1
		and line.active().state.name == "Swift" and line.clock_s == 0.0, true)
	if app.page != "Range" or line.flights.size() != 2:
		return
	var before := _freeze()
	var centre = app.panels.Centre
	var chosen: Label = centre.get_node("Chosen")
	var row := "Fleet/Rows/Piece0"
	var requests := []
	centre.destination_requested.connect(func(instrument): requests.append("bearing" if instrument else "resume"))
	centre.resume_requested.connect(func(scope, _instrument): requests.append(scope.flight_id))
	await _window_f1()
	for control: String in [row, "Resume", "Bearing"]:
		var tag := "fleet_hold." + ("row" if control == row else control.to_lower())
		var button: Button = centre.get_node(control)
		var expected := "Flight 02" if control == row else "Flight 01"
		requests.clear()
		button.pressed.connect(requests.append.bind("pressed"))
		var point := root.get_final_transform() * button.get_global_rect().get_center()
		var motion := InputEventMouseMotion.new()
		motion.window_id = root.get_window_id()
		motion.position = point
		motion.global_position = point
		motion.relative = point - root.get_final_transform() * root.get_mouse_position()
		await _window_event(motion)
		await _left_edge(point, true)
		check(tag + ".down", button.is_pressed() and root.gui_get_hovered_control() == button
			and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and chosen.text.begins_with(expected)
			and requests.is_empty() and _freeze() == before, true)
		await _window_f1()
		check(tag + ".hidden", app.page == "Range" and not centre.is_visible_in_tree()
			and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and chosen.text.begins_with(expected)
			and _freeze() == before, true)

		# Return before mouse-up. The rows are rebuilt on every visit.
		await _window_f1()
		var reopened: bool = centre.get_node("Resume").has_focus() and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
		await _left_edge(point, false)
		await process_frame
		check(tag + ".activation", requests.duplicate(), [])
		check(tag + ".released", reopened and app.page == "Centre" and chosen.text.begins_with("Flight 02")
			and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and _freeze() == before, true)

		# Deliberately preview Spire again. Resume and Bearing now target
		# the other flight, while Swift remains active and paused.
		var picks := []
		centre.get_node(row).pressed.connect(picks.append.bind(true))
		_tap("Centre/" + row)
		await process_frame
		check(tag + ".fresh", picks == [true] and chosen.text.begins_with("Flight 01")
			and line.selected == 1 and app.panels.Range.rate == 0.0 and _freeze() == before, true)
