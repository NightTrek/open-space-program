extends "res://tests/drafting/assembly_shelf.gd"
## The review identifies one saved branch even if the search results change.


func run() -> void:
	for route in ["rapid", "delayed", "ordinary", "changed", "gone", "escape", "empty"]:
		await _review(route)
	await _early_exit("early_escape")
	await _early_exit("early_confirm")
	await _hidden_confirm(false)
	await _hidden_confirm(true)
	await _hidden_confirm(true, true)
	await _flight_centre(false)
	await _flight_centre(true)
	print("DONE ", count)
	quit(1 if failed else 0)


func _tap(control: Control) -> void:
	var point := control.get_global_rect().get_center()
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		event.pressed = down
		root.push_input(event, true)


func _focused(control: Control) -> bool:
	return control != null and control.is_visible_in_tree() and control.has_focus()


func _select_text(tag: String, empty: bool) -> LineEdit:
	var field: LineEdit = app.get_node("Search")
	_tap(field)
	await process_frame
	for ch in "QZ1":
		_key(ch.unicode_at(0), false, false, ch.unicode_at(0))
	await process_frame
	await process_frame
	_key(KEY_END)
	if empty:
		_key(KEY_LEFT)
	_key(KEY_LEFT, false, true)
	check(tag + "filter", [_focused(field), field.text, field.get_selected_text(), app.selected_id],
		[true, "QZ1", "Z" if empty else "1", 1])
	return field


func _search(tag: String, delayed: bool, empty: bool) -> void:
	var field := await _select_text(tag, empty)
	var notices := []
	field.text_changed.connect(func(text): notices.append(text))
	# Deleting a selection changes the text before LineEdit delivers text_changed.
	# Only the delayed control lets that notification run before both mouse edges.
	_key(KEY_DELETE)
	check(tag + "delete", [field.text, notices, app.selected_id], ["Q1" if empty else "QZ", [], 1])
	if delayed:
		await process_frame
	_tap(app.get_node("Remove"))
	check(tag + "timing", [notices, app.selected_id, app.get_node("Shade").visible],
		[["QZ"], 2, true] if delayed else [[], 1, true])
	await process_frame
	await process_frame
	check(tag + "reselected", [notices, app.selected_id, app.get_node("AssemblyTitle").text],
		[["Q1"], 0, "Preview"] if empty else [["QZ"], 2, "QZ2"])


func _disable_motor(tag: String) -> void:
	# Restore the same IDs, names and masses, with one disabled motor in #1.
	var before := book.assembly(1)
	var index := book.assembly_index()
	var revised := Library.new()
	revised.bench.edit(7, {"enabled": false})
	revised.capture_assembly("QZ1", 6)
	revised.example("spire")
	revised.capture_assembly("QZ2", 3)
	check(tag + "restore", book.restore(revised.snapshot()), true)
	check(tag + "payload", [book.assembly_index() == index, book.assembly(1) != before], [true, true])


func _new_shelf(tag: String, host: Node = null) -> Dictionary:
	book = Library.new()
	changes = 0
	requested = []
	check(tag + "ids", [book.capture_assembly("QZ1", 6), book.capture_assembly("QZ2", 3)], [1, 2])
	var original := book.snapshot()
	app = load(VIEW).new()
	app.position = Vector2(0, 76)
	app.changed.connect(func(): changes += 1)
	app.placement_requested.connect(func(id): requested.append(id))
	if host:
		host.add_child(app)
	else:
		root.add_child(app)
	await process_frame
	app.present(book)
	await process_frame
	return original


func _review(route: String) -> void:
	var tag := "removal." + route + "."
	var original := await _new_shelf(tag)
	var remove: Button = app.get_node("Remove")
	var confirm: Button = app.get_node("Confirm")
	var review: Label = app.get_node("ReviewName")
	var shade: Control = app.get_node("Shade")
	if route == "ordinary":
		_tap(app.get_node("Collection/Row1"))
		_tap(remove)
	else:
		await _search(tag, route == "delayed", route == "empty")

	var asked := 2 if route == "delayed" else 1
	var prompt := "#%d   QZ%d" % [asked, asked]
	var other := 3 - asked
	var untouched := book.assembly(other)
	check(tag + "review", [shade.visible, review.is_visible_in_tree(), review.text, _focused(app.get_node("Cancel"))],
		[true, true, prompt, true])
	check(tag + "pending", [book.snapshot() == original, changes, requested], [true, 0, []])
	if route == "changed":
		_disable_motor(tag)
	elif route == "gone":
		check(tag + "disappeared", book.remove_assembly(asked), true)
	var pending := book.snapshot()
	await press(KEY_TAB)
	check(tag + "confirm", [_focused(confirm), review.text, confirm.accessibility_description],
		[true, prompt, "Remove %s from the collection only." % prompt])
	await press(KEY_ESCAPE if route in ["escape", "empty"] else KEY_ENTER)
	check(tag + "returned", [app.visible, shade.visible], [true, false])
	check(tag + "unreviewed", book.assembly(other) == untouched, true)
	if route in ["escape", "empty", "changed", "gone"]:
		check(tag + "preserved", book.snapshot() == pending, true)
		check(tag + "quiet", [changes, requested], [0, []])
		if route == "empty":
			await _resume_search(tag, remove)
		elif route == "escape":
			check(tag + "focus", _focused(remove), true)
			var kept := book.assembly(1)
			_tap(remove)
			check(tag + "fresh", [review.is_visible_in_tree(), review.text, _focused(app.get_node("Cancel"))],
				[true, "#2   QZ2", true])
			_tap(confirm)
			check(tag + "new_target", [book.assembly(1) == kept, book.assembly(2).is_empty(), changes], [true, true, 1])
		else:
			check(tag + "warning", app.get_node("Status").text, "The collection changed. Select an assembly again.")
	else:
		check(tag + "remaining", book.assembly_index().map(func(row): return row.id), [other])
		check(tag + "receipt", app.get_node("Status").text, "Assembly #%d removed from the collection." % asked)
		check(tag + "signal", changes, 1)
	check(tag + "workshop", [book.bench.snapshot() == original.bench, requested], [true, []])
	app.queue_free()
	await process_frame


func _resume_search(tag: String, remove: Button) -> void:
	# No result remains, so the button used to open the dialog is hidden.
	var search: LineEdit = app.get_node("Search")
	check(tag + "focus", [_focused(search), remove.is_visible_in_tree()], [true, false])
	_key(KEY_A, true)
	for ch in "QZ2":
		_key(ch.unicode_at(0), false, false, ch.unicode_at(0))
	await process_frame
	await process_frame
	check(tag + "typing", [search.text, app.selected_id, _focused(search)], ["QZ2", 2, true])


func _early_exit(route: String) -> void:
	var tag := "removal." + route + "."
	var cancel := route == "early_escape"
	var original := await _new_shelf(tag)
	var other := book.assembly(2)
	var field := await _select_text(tag, cancel)
	var remove: Button = app.get_node("Remove")
	var confirm: Button = app.get_node("Confirm")
	var notices := []
	var actions := []
	field.text_changed.connect(func(text): notices.append(text))
	remove.pressed.connect(func(): actions.append("Remove"))
	confirm.pressed.connect(func(): actions.append("Confirm"))

	# Finish the review before the pending search reaches the shelf.
	var frame := Engine.get_process_frames()
	_key(KEY_DELETE)
	_tap(remove)
	check(tag + "review", [field.text, app.get_node("ReviewName").text, _focused(app.get_node("Cancel"))],
		["Q1" if cancel else "QZ", "#1   QZ1", true])
	if cancel:
		_key(KEY_ESCAPE)
	else:
		_key(KEY_TAB)
		check(tag + "tab", _focused(confirm), true)
		_key(KEY_ENTER)
		check(tag + "receipt", app.get_node("Status").text, "Assembly #1 removed from the collection.")
	check(tag + "batch", [Engine.get_process_frames() - frame, notices, app.visible, app.get_node("Shade").visible, actions],
		[0, [], true, false, ["Remove"] if cancel else ["Remove", "Confirm"]])
	await process_frame
	await process_frame
	check(tag + "filtered", [notices, app.selected_id], [["Q1"], 0] if cancel else [["QZ"], 2])
	if cancel:
		await _resume_search(tag, remove)
		check(tag + "preserved", book.snapshot() == original, true)
	else:
		check(tag + "settled", app.get_node("Status").text, "Assembly #1 removed from the collection.")
		check(tag + "remaining", [book.assembly(1).is_empty(), book.assembly(2) == other], [true, true])
	check(tag + "workshop", [changes, requested, book.bench.snapshot() == original.bench], [0 if cancel else 1, [], true])
	app.queue_free()
	await process_frame


func _pointer_event(event: InputEventMouse, parsed: bool) -> void:
	if parsed:
		event.window_id = root.get_window_id()
		event.position = root.get_final_transform() * event.position
		event.global_position = event.position
		Input.parse_input_event(event)
		Input.flush_buffered_events()
	else:
		root.push_input(event, true)


func _confirm_edge(point: Vector2, down: bool, parsed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.global_position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	event.pressed = down
	_pointer_event(event, parsed)


func _hidden_confirm(bay: bool, immediate := false) -> void:
	var tag := "removal.bay." if bay else "removal.hidden."
	if immediate:
		tag = "removal.interrupt."
	var page: Control
	if bay:
		page = Control.new()
		root.add_child(page)
		page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var original := await _new_shelf(tag, page)
	var confirm: Button = app.get_node("Confirm")
	var shade: Control = app.get_node("Shade")
	var activations := []
	confirm.pressed.connect(func(): activations.append("confirm"))
	_tap(app.get_node("Collection/Row0"))
	_tap(app.get_node("Remove"))
	await process_frame
	if immediate:
		await press(KEY_TAB)
	check(tag + "review", [shade.is_visible_in_tree(), app.get_node("ReviewName").text], [true, "#2   QZ2"])

	# Flight centre hides the workshop while the pointer is still down.
	# The viewport sends an internal release when the button loses the grab.
	var point := confirm.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	motion.relative = point - root.get_mouse_position()
	_pointer_event(motion, bay)
	_confirm_edge(point, true, bay)
	if not immediate:
		await process_frame
	check(tag + "armed", [confirm.is_pressed(), activations, changes, book.snapshot() == original], [true, [], 0, true])
	var host: Control = page if bay else app
	host.hide()
	check(tag + "hidden", [confirm.is_pressed(), activations, changes, book.snapshot() == original], [false, [], 0, true])
	host.show()
	await process_frame
	check(tag + "returned", [shade.is_visible_in_tree(), confirm.disabled, activations], [true, false, []])
	_confirm_edge(point, false, bay)
	await process_frame
	check(tag + "released", [activations, changes, requested, book.snapshot() == original], [[], 0, [], true])

	_tap(confirm)
	check(tag + "fresh", [shade.visible, activations, changes, requested], [false, ["confirm"], 1, []])
	check(tag + "remaining", [book.assembly(1).get("name"), book.assembly(2), book.bench.snapshot() == original.bench],
		["QZ1", {}, true])
	host.queue_free()
	await process_frame


func _flight_centre(desktop: bool) -> void:
	var tag := "removal.desktop." if desktop else "removal.centre."
	var scene: String = ProjectSettings.get_setting("application/run/main_scene")
	if desktop:
		var opened := change_scene_to_file(scene)
		check(tag + "scene", opened, OK)
		if opened != OK:
			return
		await scene_changed
		app = current_scene
	else:
		app = load(scene).instantiate()
		root.add_child(app)
	app.slot = "user://assembly-removal.json"
	await process_frame
	if desktop:
		check(tag + "floor", app.get_node("AssemblyFloor").is_visible_in_tree(), true)
	book = app.session.library
	check(tag + "ids", [book.capture_assembly("QZ1", 6), book.capture_assembly("QZ2", 3)], [1, 2])
	await press(KEY_F2)
	if desktop:
		check(tag + "engineering", app.get_node("Workshop/SaveDesign").is_visible_in_tree(), true)
	await click("Workshop/Files")
	await click("Workshop/Overlay/Assemblies")
	var sheet: Control = app.get_node("Workshop/Assemblies")
	var confirm: Button = sheet.get_node("Confirm")
	var review: Label = sheet.get_node("ReviewName")
	var activations := []
	confirm.pressed.connect(func(): activations.append("confirm"))
	changes = 0
	sheet.changed.connect(func(): changes += 1)
	await click("Workshop/Assemblies/Collection/Row0")
	await click("Workshop/Assemblies/Remove")
	await press(KEY_TAB)
	var original: Dictionary = app.session.snapshot()
	check(tag + "review", [_focused(confirm), review.text], [true, "#2   QZ2"])

	var point := confirm.get_global_rect().get_center().round()
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.relative = point - root.get_mouse_position()
	_pointer_event(motion, true)
	_confirm_edge(point, true, true)
	await process_frame
	check(tag + "armed", [confirm.is_pressed(), Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT), changes], [true, true, 0])
	await press(KEY_F1)
	check(tag + "away", [app.page, sheet.is_visible_in_tree(), Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)],
		["Centre", false, true])
	check(tag + "preserved", [activations, changes, app.session.snapshot() == original], [[], 0, true])
	await press(KEY_F1)
	check(tag + "returned", [app.page, _focused(confirm), review.is_visible_in_tree(), confirm.disabled],
		["Workshop", true, true, false])
	_confirm_edge(point, false, true)
	await process_frame
	check(tag + "released", [activations, changes, app.session.snapshot() == original], [[], 0, true])
	var prior_count := activations.size()
	var prior_changes := changes
	await press(KEY_ENTER)
	check(tag + "fresh", [activations, changes, review.is_visible_in_tree(), activations.size() - prior_count, changes - prior_changes],
		[["confirm"], 1, false, 1, 1])
	check(tag + "remaining", [book.assembly(1).get("name"), book.assembly(2), app.session.line.snapshot() == original.line],
		["QZ1", {}, true])
	app.queue_free()
	await process_frame
