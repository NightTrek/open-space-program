extends "res://tests/sandbox/centre/hardware_drag.gd"
## A successful load can replace the bench without hiding Assembly.
## A failed load must leave the player's original drag usable.
const Record = preload("res://client/storage/local_record.gd")


func _shortcut(code: Key, backup := false) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		event.ctrl_pressed = not OS.has_feature("macos")
		event.meta_pressed = OS.has_feature("macos")
		event.shift_pressed = backup
		_send(event)
		await process_frame


func _click_button(path: String) -> bool:
	var button: Button = app.get_node(path)
	if not button.is_visible_in_tree() or button.disabled or _held():
		return false
	var point := button.get_global_rect().get_center()
	await _move(point)
	for down in [true, false]:
		_left(point, down)
		await process_frame
	return true


func _switch(tag: String, aircraft: bool) -> void:
	await _tap(KEY_F1)
	await _key(KEY_TAB, not aircraft)
	var target := "Centre/Horizontal" if aircraft else "Centre/Vertical"
	check(tag, [app.page, _focus()], ["Centre", target])
	if app.page == "Centre" and _focus() == target:
		await _tap(KEY_ENTER)


func _files(path: String) -> Array:
	var pair := []
	for file in [path, path + ".bak"]:
		pair.append(FileAccess.get_file_as_bytes(file) if FileAccess.file_exists(file) else null)
	return pair


func _save_swift(tag: String, path: String, spire: Dictionary, backup: bool) -> Dictionary:
	await _switch(tag + ".aircraft", true)
	var swift: Dictionary = app.session.snapshot()
	var bench = app.session.library.bench
	check(tag + ".swift", [app.page, bench.title, bench.selected, bench.item(2).get("part_id"),
		swift.library.bench.parts.size(), swift.library.bench.serial, app.session.library.files.get(1) == spire],
		["Workshop", "Swift", 2, "swift_fuselage", 17, 18, true])
	await _shortcut(KEY_S)
	var first := _files(path)
	check(tag + ".save", [Record.read(path) == swift, first[1] == null], [true, true])
	await _switch(tag + ".vertical", false)
	var current: Dictionary = app.session.snapshot()
	check(tag + ".return", [app.page, current.library.bench == spire, app.session.library.current], ["Workshop", true, 1])
	if backup:
		await _shortcut(KEY_S)
		check(tag + ".rotation", [Record.read(path) == current, _files(path)[1] == first[0]], [true, true])
	return swift


func _place(tag: String, before: Dictionary, changes: Array, swift: bool, redo := false) -> void:
	var bench = app.session.library.bench
	var host := 2 if swift else 6
	var port := "dorsal" if swift else "starboard"
	var id := 18 if swift else 8
	var after := await _release_on(tag, host, port, before, changes, redo)
	if after.is_empty():
		return
	var part: Dictionary = bench.item(id)
	var built: Dictionary = after.library.bench
	check(tag + ".attached", [changes, bench.selected, part.get("part_id"), part.get("parent"), part.get("port"),
		built.parts.size(), built.serial, built.parts.slice(0, id - 1) == before.library.bench.parts, bench.can_undo()],
		[[id], id, "flask", host, port, id, id + 1, true, true])
	var clicked := await _click_button("Workshop/Undo")
	check(tag + ".undo", [clicked, app.session.snapshot() == before, bench.can_undo(), bench.can_redo()],
		[true, true, false, true])


func _restore_drag(tag: String, slot: String) -> void:
	var scene := change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	check(tag + ".scene", scene, OK)
	if scene != OK:
		return
	await scene_changed
	app = current_scene
	app.slot = slot
	await process_frame
	var bay = app.panels.Workshop
	var old = app.session
	var spire: Dictionary = old.library.bench.snapshot()
	var path := slot + ".workshop"
	var opened := await _click_button("AssemblyFloor/Toolbar/Engineering")
	var row: Button = app.get_node(SHELF + "Part0")
	check(tag + ".spire", [opened, row.is_visible_in_tree(), spire.name, spire.selected, spire.parts.size(),
		old.library.bench.item(6).get("part_id"), _files(path) == [null, null]], [true, true, "Spire", 6, 7, "cask", true])

	var accepted := tag != "missing"
	var backup := tag == "backup"
	var wanted: Dictionary = old.snapshot()
	if accepted:
		wanted = await _save_swift(tag, path, spire, backup)
	var files := _files(path)
	var outgoing: Dictionary = old.snapshot()
	var actions := []
	app.nav.action.connect(actions.append)
	var changes := []
	bay.inspector.changed.connect(func(): changes.append(bay.library.bench.selected))
	await _start(tag, row)
	await _shortcut(KEY_O, backup)
	var restored = app.session
	var bench = restored.library.bench
	var receipt := "Backup restored" if backup else "Workshop restored"
	if not accepted:
		receipt = "No valid save. Try Load backup."
	check(tag + ".loaded", [actions, app.page, app.nav._message.text, restored != old, bay.library == restored.library,
		restored.snapshot() == wanted, _held(), changes],
		[["Backup" if backup else "Restore"], "Workshop", receipt, accepted, true, true, true, []])
	check(tag + ".drag_live", [root.gui_is_dragging(), root.gui_get_drag_data()],
		[not accepted, null if accepted else {"source":"hardware", "part_id":"flask"}])
	if accepted:
		var after := await _release_on(tag, 2, "dorsal", wanted, changes)
		check(tag + ".no_edit", [changes, after == wanted, bench.selected, bench.snapshot().parts.size(),
			bench.can_undo(), bench.can_redo(), bay.inspector.choice, bay.shelf.picked, bay.ghosts.size()],
			[[], true, 2, 17, false, false, "", "", 0])
		# Preserve a failed release above and still exercise a new press on this Swift.
		var undo: bool = bench.can_undo()
		if undo:
			await _click_button("Workshop/Undo")
		check(tag + ".ready", [restored.snapshot() == wanted, bench.can_undo(), bench.can_redo()], [true, false, undo])
		changes.clear()
		await _start(tag + ".fresh", row)
		await _place(tag + ".fresh", wanted, changes, true, undo)
	else:
		await _place(tag, wanted, changes, false)
	check(tag + ".safe", [app.page, app.session == restored, old.snapshot() == outgoing, _held(),
		root.gui_is_dragging(), restored.line.flights.size(), restored.line.clock_s, _files(path) == files],
		["Workshop", true, true, false, false, 0, 0.0, true])
	if accepted:
		check(tag + ".remove", DirAccess.remove_absolute(ProjectSettings.globalize_path(path)), OK)
	if backup:
		check(tag + ".remove_backup", DirAccess.remove_absolute(ProjectSettings.globalize_path(path + ".bak")), OK)


func run() -> void:
	var folder := "user://restore-drag-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var created := DirAccess.make_dir_absolute(ProjectSettings.globalize_path(folder))
	check("restore.private", created, OK)
	if created == OK:
		for tag: String in ["primary", "backup", "missing"]:
			await _restore_drag(tag, folder.path_join(tag))
		check("restore.empty", DirAccess.remove_absolute(ProjectSettings.globalize_path(folder)), OK)
	print("DONE ", count)
	quit(1 if failed else 0)
