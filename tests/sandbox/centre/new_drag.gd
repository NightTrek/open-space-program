extends "res://tests/drafting/restore_press.gd"
## New replaces the design without leaving Assembly. An active drag belongs
## to the old design, but a failed attempt to file it must not end the drag.
const Plan = preload("res://core/drafting/plan.gd")


func _pickup(tag: String, shelf: Control, part: String) -> void:
	var row: Button
	for button in shelf.find_children("Part*", "Button", false, false):
		if button.is_visible_in_tree() and button.get("part").get("id") == part:
			row = button
			break
	check(tag + ".visible", row != null, true)
	if not row:
		return
	var point := row.get_global_rect().get_center()
	await _move(point)
	await _left(point, true)
	check(tag + ".down", [root.gui_get_hovered_control() == row, row.get("part").get("id"),
		row.is_pressed(), _held(), _drag()], [true, part, true, true, IDLE])
	await _move(point + Vector2(22, 0))
	await _move(app.panels.Workshop.studio.global_position + Vector2(70, 164))
	check(tag + ".drag", [_held(), _drag()], [true, [true, {"source": "hardware", "part_id": part}]])


func _new_drag(tag: String, tray: bool, refuse: bool) -> void:
	var scene := change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	check(tag + ".scene", scene, OK)
	if scene != OK:
		return
	await scene_changed
	app = current_scene
	app.slot = "user://new-drag-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	await process_frame
	if not tray:
		await _click("AssemblyFloor/Toolbar/Engineering")
	var shelf: Control = app.get_node("AssemblyFloor/Tools/Tray" if tray else "Workshop/Browse")
	var part := "drum" if tray else "flask"
	var undo := "AssemblyFloor/Toolbar/Undo" if tray else "Workshop/Undo"
	var bay = app.panels.Workshop
	var book = app.session.library
	var old = book.bench
	var spire: Dictionary = old.snapshot()
	if refuse:
		# Exercise the real filing failure without creating billions of revisions.
		book.next = Plan.Placement.LAST_ID
	var before: Dictionary = app.session.snapshot()
	var actions := []
	var changes := []
	app.nav.action.connect(actions.append)
	bay.inspector.changed.connect(func(): changes.append(book.bench.selected))
	await _pickup(tag, shelf, part)
	var payload := _drag()
	await _key(KEY_N, false, true)
	var bench = book.bench
	check(tag + ".new", [actions, app.page, bench != old, _held(), changes],
		[["New"], "Workshop", not refuse, true, []])
	check(tag + ".payload", _drag(), payload if refuse else IDLE)
	var wanted: Dictionary = app.session.snapshot()
	var target: Vector2 = bay.studio.get_global_rect().get_center()
	if refuse:
		check(tag + ".refused", [book.reason.is_empty(), wanted == before], [false, true])
		target = bay.studio.global_position + bay.studio.project_mount(6, "starboard")
	else:
		check(tag + ".blank", [bench.title, bench.selected, bench.snapshot().parts.size(), book.files.get(1) == spire],
			["New launcher", 0, 0, true])
		await _move(target)
		await _left(target, false)
		check(tag + ".untouched", [changes, app.session.snapshot() == wanted, bench.can_undo(), bench.can_redo(),
			bay.inspector.choice, bay.ghosts.size(), _held(), _drag()], [[], true, false, false, "", 0, false, IDLE])
		# Still exercise a fresh drag if the old release placed an unexpected part.
		if bench.can_undo():
			await _click(undo)
		changes.clear()
		# New launchers start on Capsules; a recovered drop may already show all parts.
		if tray and shelf.get_node("BrowseAll").is_visible_in_tree():
			await _click("AssemblyFloor/Tools/Tray/BrowseAll")
		await _pickup(tag + ".fresh", shelf, part)
	await _move(target)
	check(tag + ".approach", [app.session.snapshot() == wanted, _held(), changes], [true, true, []])
	await _left(target, false)
	var id := 8 if refuse else 1
	var placed: Dictionary = bench.item(id)
	check(tag + ".drop", [changes, bench.selected, placed.get("part_id"), placed.get("parent"),
		bench.snapshot().parts.size(), bench.can_undo(), _held(), _drag()],
		[[id], id, part, 6 if refuse else 0, id, true, false, IDLE])
	await _click(undo)
	check(tag + ".undo", [app.session.snapshot() == wanted, bench.can_undo(), bench.can_redo(),
		old.snapshot() == spire, _files(app.slot + ".workshop")], [true, false, true, true, [null, null]])


func run() -> void:
	for tray in [false, true]:
		var tag := "new.tray" if tray else "new.desk"
		await _new_drag(tag, tray, false)
		await _new_drag(tag + ".refusal", tray, true)
	print("DONE ", count)
	quit(1 if failed else 0)
