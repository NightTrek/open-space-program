extends "res://tests/program.gd"
## Restore can replace the bench while the same catalogue button still
## shows the same part. Hold still until the replacement has finished.
const Record = preload("res://client/storage/local_record.gd")
const IDLE := [false, null]
const FLASK := [true, {"source": "hardware", "part_id": "flask"}]
var moves := []


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("restore_press." + id, actual, expected)


func _send(event: InputEventFromWindow) -> void:
	event.window_id = root.get_window_id()
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await process_frame


func _key(code: Key, shift := false, shortcut := false) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		event.shift_pressed = shift
		event.ctrl_pressed = shortcut and not OS.has_feature("macos")
		event.meta_pressed = shortcut and OS.has_feature("macos")
		await _send(event)


func _held() -> bool:
	return Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)


func _drag() -> Array:
	return [root.gui_is_dragging(), root.gui_get_drag_data()]


func _observe(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask == MOUSE_BUTTON_MASK_LEFT:
		moves.append(event.position)


func _move(point: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = root.get_final_transform() * point
	event.global_position = event.position
	event.relative = event.position - root.get_final_transform() * root.get_mouse_position()
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if _held() else 0
	await _send(event)


func _left(point: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	event.pressed = down
	event.position = root.get_final_transform() * point
	event.global_position = event.position
	await _send(event)


func _click(path: String) -> void:
	var point: Vector2 = app.get_node(path).get_global_rect().get_center()
	await _move(point)
	await _left(point, true)
	await _left(point, false)


func _files(path: String) -> Array:
	var copies := []
	for file in [path, path + ".bak"]:
		copies.append(FileAccess.get_file_as_bytes(file) if FileAccess.file_exists(file) else null)
	return copies


func _switch(tag: String, aircraft: bool) -> void:
	await _key(KEY_F1)
	await _key(KEY_TAB, not aircraft)
	var target := "Centre/Horizontal" if aircraft else "Centre/Vertical"
	check(tag, [app.page, root.gui_get_focus_owner() == app.get_node(target)], ["Centre", true])
	await _key(KEY_ENTER)


func _save_swift(tag: String, path: String, spire: Dictionary) -> Dictionary:
	await _switch(tag + ".aircraft", true)
	var swift: Dictionary = app.session.snapshot()
	var plan: Dictionary = swift.library.bench
	await _key(KEY_S, false, true)
	var first := _files(path)
	check(tag + ".save", [plan.name, plan.selected, plan.parts.size(), plan.serial, Record.read(path) == swift, first[1] == null],
		["Swift", 2, 17, 18, true, true])
	await _switch(tag + ".vertical", false)
	check(tag + ".return", [app.page, app.session.library.bench.snapshot() == spire], ["Workshop", true])
	if tag == "backup":
		# Rotate Swift into the backup and leave a different primary.
		await _key(KEY_S, false, true)
		check("backup.rotation", [Record.read(path) == app.session.snapshot(), _files(path)[1] == first[0]], [true, true])
	return swift


func _start(tag: String, row: Button) -> Vector2:
	var point := row.get_global_rect().get_center()
	await _move(point)
	var hit := root.gui_get_hovered_control() == row
	moves.clear()
	await _left(point, true)
	check(tag + ".down", [hit, row.get("part").get("id"), row.is_pressed(), _held(), moves, _drag()],
		[true, "towline" if tag == "swap" else "flask", true, true, [], IDLE])
	return point


func _drop(tag: String, start: Vector2, before: Dictionary, changes: Array, attach: bool) -> void:
	var bay = app.panels.Workshop
	var bench = bay.library.bench
	var host := 6 if tag == "missing" else 2
	var port := "starboard" if tag == "missing" else "dorsal"
	var shift := start + Vector2(26, 0)
	var inside: Vector2 = bay.studio.global_position + Vector2(70, 164)
	await _move(shift)
	var first := _drag()
	await _move(inside)
	var expected := FLASK if attach else IDLE
	check(tag + ".payload", [first, _drag()], [expected, expected])
	var local: Vector2 = bay.studio.project_mount(host, port)
	var target: Vector2 = bay.studio.global_position + local
	await _move(target)
	var transform := root.get_final_transform()
	check(tag + ".target", [bay.studio.get_global_rect().has_point(target), bay.studio.guides.mount_at(local).get("id"),
		moves, _held(), changes, app.session.snapshot() == before],
		[true, port, [transform * shift, transform * inside, transform * target], true, [], true])
	await _left(target, false)
	check(tag + ".release", [_held(), _drag()], [false, IDLE])
	if attach:
		var id := 8 if host == 6 else 18
		var part: Dictionary = bench.item(id)
		var built: Dictionary = bench.snapshot()
		check(tag + ".attached", [changes, bench.selected, part.get("part_id"), part.get("parent"), part.get("port"),
			built.parts.size(), built.serial, built.parts.slice(0, id - 1) == before.library.bench.parts, bench.can_undo()],
			[[id], id, "flask", host, port, id, id + 1, true, true])
	else:
		check(tag + ".no_edit", [changes, app.session.snapshot() == before, bench.selected, bench.snapshot().parts.size(),
			bench.can_undo(), bench.can_redo(), bay.shelf.picked, bay.inspector.choice, bay.ghosts.size()],
			[[], true, 2, 17, false, false, "", "", 0])
	# Record any unintended placement before recovering for a fresh press.
	var undo: bool = bench.can_undo()
	if undo:
		await _click("Workshop/Undo")
	check(tag + (".undo" if attach else ".ready"), [app.session.snapshot() == before, bench.can_undo(), bench.can_redo()],
		[true, false, attach or undo])


func _trial(tag: String, slot: String) -> void:
	var scene := change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	check(tag + ".scene", scene, OK)
	if scene != OK:
		return
	await scene_changed
	app = current_scene
	app.slot = slot
	await process_frame
	await _click("AssemblyFloor/Toolbar/Engineering")
	var bay = app.panels.Workshop
	var row: Button = bay.shelf.get_node("Part0")
	var old = app.session
	var spire: Dictionary = old.library.bench.snapshot()
	var path := slot + ".workshop"
	check(tag + ".spire", [row.is_visible_in_tree(), spire.name, spire.selected, spire.parts.size(), _files(path) == [null, null]],
		[true, "Spire", 6, 7, true])
	var accepted := tag != "missing"
	var wanted: Dictionary = old.snapshot()
	if accepted:
		wanted = await _save_swift(tag, path, spire)
	if tag == "swap":
		await _click("Workshop/Browse/Next")
	var outgoing: Dictionary = old.snapshot()
	var files := _files(path)
	var actions := []
	var choices := []
	var changes := []
	app.nav.action.connect(actions.append)
	bay.shelf.choose.connect(choices.append)
	bay.inspector.changed.connect(func(): changes.append(bay.library.bench.selected))
	var point := await _start(tag, row)
	await _key(KEY_O, tag == "backup", true)
	var restored = app.session
	if not accepted:
		check("missing.refused", app.nav._message.text, "No valid save. Try Load backup.")
	check(tag + ".loaded", [actions, app.page, restored != old, bay.library == restored.library,
		restored.snapshot() == wanted, changes, choices],
		[["Backup" if tag == "backup" else "Restore"], "Workshop", accepted, true, true, [], []])
	check(tag + ".stationary", [row == bay.shelf.get_node("Part0"), row.is_visible_in_tree(), row.get("part").get("id"),
		row.get_global_rect().get_center(), moves, _held(), _drag()], [true, true, "flask", point, [], true, IDLE])
	if tag == "click":
		await _left(point, false)
		check("click.no_preview", [choices, bay.shelf.picked, bay.inspector.choice, bay.ghosts.size(), changes, _held(), _drag()],
			[[], "", "", 0, [], false, IDLE])
		if bay.shelf.picked:
			await _key(KEY_ESCAPE)
		choices.clear()
		await _click("Workshop/Browse/Part0")
		check("click.fresh", [choices, bay.shelf.picked, bay.inspector.choice], [["flask"], "flask", "flask"])
		await _key(KEY_ESCAPE)
	else:
		await _drop(tag, point, wanted, changes, not accepted)
		if accepted:
			changes.clear()
			var fresh := tag + ".fresh"
			point = await _start(fresh, row)
			await _drop(fresh, point, wanted, changes, true)
	check(tag + ".safe", [old.snapshot() == outgoing, app.session == restored, restored.snapshot() == wanted,
		restored.line.flights.size(), restored.line.clock_s, _held(), _drag(), _files(path) == files],
		[true, true, true, 0, 0.0, false, IDLE, true])
	if accepted:
		check(tag + ".remove", DirAccess.remove_absolute(ProjectSettings.globalize_path(path)), OK)
	if tag == "backup":
		check("backup.remove_previous", DirAccess.remove_absolute(ProjectSettings.globalize_path(path + ".bak")), OK)


func run() -> void:
	check("phase", Array(OS.get_cmdline_user_args()), ["restore_press"])
	var folder := "user://restore-press-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var created := DirAccess.make_dir_absolute(ProjectSettings.globalize_path(folder))
	check("private", created, OK)
	if created == OK:
		root.window_input.connect(_observe)
		for tag in ["primary", "backup", "click", "swap", "missing"]:
			await _trial(tag, folder.path_join(tag))
		root.window_input.disconnect(_observe)
		check("empty", DirAccess.remove_absolute(ProjectSettings.globalize_path(folder)), OK)
	print("DONE ", count)
	quit(1 if failed else 0)
