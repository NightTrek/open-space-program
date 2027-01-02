extends "res://tests/drafting/restore_press.gd"
## The compact floor uses tiles, not the Engineering catalogue rows.
## Restore can leave the same tile under the pointer on a different craft.
const TILE := "AssemblyFloor/Tools/Tray/Part4"
const UNDO := "AssemblyFloor/Toolbar/Undo"
const DRUM := [true, {"source": "hardware", "part_id": "drum"}]


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("tray." + id, actual, expected)


func _hold(tag: String) -> Vector2:
	var tile: Button = app.get_node(TILE)
	var center := tile.get_global_rect().get_center()
	await _move(center)
	await _left(center, true)
	check(tag + ".pressed", [root.gui_get_hovered_control() == tile, tile.get("part").get("id"),
		tile.is_pressed(), _held(), _drag()], [true, "drum", true, true, IDLE])
	return center


func _release(tag: String, start: Vector2, before: Dictionary, changes: Array, attach: bool) -> void:
	var workshop = app.panels.Workshop
	var plan = app.session.library.bench
	var spire := tag == "invalid"
	var host := 6 if spire else 2
	var port := "starboard" if spire else "dorsal"
	var shift := start + Vector2(22, 0)
	await _move(shift)
	var first := _drag()
	await _move(workshop.studio.global_position + Vector2(70, 164))
	var expected := DRUM if attach else IDLE
	check(tag + ".payload", [first, _drag()], [expected, expected])
	var mount: Vector2 = workshop.studio.project_mount(host, port)
	var target: Vector2 = workshop.studio.global_position + mount
	await _move(target)
	check(tag + ".target", [workshop.studio.get_global_rect().has_point(target),
		workshop.studio.guides.mount_at(mount).get("id"), _held(), changes, app.session.snapshot() == before],
		[true, port, true, [], true])
	await _left(target, false)
	if attach:
		var id := 8 if spire else 18
		var part: Dictionary = plan.item(id)
		check(tag + ".attached", [changes, plan.selected, part.get("part_id"), part.get("parent"),
			part.get("port"), plan.snapshot().parts.size(), plan.can_undo()], [[id], id, "drum", host, port, id, true])
	else:
		check(tag + ".untouched", [changes, app.session.snapshot() == before, plan.selected,
			plan.snapshot().parts.size(), plan.can_undo(), plan.can_redo(), workshop.inspector.choice],
			[[], true, 2, 17, false, false, ""])
	# Recover even if an unexpected drop landed, then exercise a fresh press.
	if plan.can_undo():
		await _click(UNDO)
	check(tag + ".ready", [app.session.snapshot() == before, plan.can_undo(), _held(), _drag()], [true, false, false, IDLE])


func _tray_trial(tag: String, slot: String) -> void:
	var scene := change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	check(tag + ".scene", scene, OK)
	if scene != OK:
		return
	await scene_changed
	app = current_scene
	app.slot = slot
	await process_frame
	var path := slot + ".workshop"
	var old = app.session
	var wanted: Dictionary = old.snapshot()
	var accepted := tag != "invalid"
	if accepted:
		wanted = await _save_swift(tag, path, old.library.bench.snapshot())
	else:
		var bad := FileAccess.open(path + ".bak", FileAccess.WRITE)
		bad.store_string("not a workshop")
		bad.close()
	var outgoing: Dictionary = old.snapshot()
	var files := _files(path)
	var changes := []
	var workshop = app.panels.Workshop
	workshop.inspector.changed.connect(func(): changes.append(workshop.library.bench.selected))
	var point := await _hold(tag)
	await _key(KEY_O, tag != "primary", true)
	var restored = app.session
	var notice := "Workshop restored" if tag == "primary" else "Backup restored"
	check(tag + ".loaded", [app.nav._message.text, restored != old, restored.snapshot() == wanted,
		app.get_node(TILE).get_global_rect().get_center(), _held(), _drag()],
		[notice if accepted else "No valid backup. Unchanged.", accepted, true, point, true, IDLE])
	await _release(tag, point, wanted, changes, not accepted)
	if accepted:
		changes.clear()
		var fresh := tag + ".fresh"
		point = await _hold(fresh)
		await _release(fresh, point, wanted, changes, true)
	if tag == "primary":
		# A second restore changes the workbench but not even the design name.
		var choices := []
		app.get_node("AssemblyFloor/Tools/Tray").choose.connect(choices.append)
		point = await _hold("click")
		await _key(KEY_O, false, true)
		await _left(point, false)
		check("click.quiet", [app.session != restored, choices, workshop.inspector.choice,
			workshop.ghosts.size(), _held(), _drag()], [true, [], "", 0, false, IDLE])
		if choices:
			await _key(KEY_ESCAPE)
			choices.clear()
		await _click(TILE)
		check("click.fresh", [choices, workshop.inspector.choice], [["drum"], "drum"])
		await _key(KEY_ESCAPE)
	check(tag + ".safe", [old.snapshot() == outgoing, app.session.snapshot() == wanted,
		_files(path) == files, _held(), _drag()], [true, true, true, false, IDLE])
	if accepted:
		check(tag + ".remove", DirAccess.remove_absolute(ProjectSettings.globalize_path(path)), OK)
	if tag != "primary":
		check(tag + ".remove_backup", DirAccess.remove_absolute(ProjectSettings.globalize_path(path + ".bak")), OK)


func run() -> void:
	var folder := "user://restore-tray-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var created := DirAccess.make_dir_absolute(ProjectSettings.globalize_path(folder))
	check("private", created, OK)
	if created == OK:
		for tag in ["primary", "backup", "invalid"]:
			await _tray_trial(tag, folder.path_join(tag))
		check("empty", DirAccess.remove_absolute(ProjectSettings.globalize_path(folder)), OK)
	print("DONE ", count)
	quit(1 if failed else 0)
