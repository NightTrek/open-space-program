extends "res://tests/program.gd"
## A catalogue drag ends when the builder hides. A clicked preview can
## survive a visit to Flight centre on the same bench.
const SHELF := "Workshop/Browse/"
const TRAY := "AssemblyFloor/Tools/Tray/"


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("hardware_drag." + id, actual, expected)


# Keep the left button down in Input across both edges of each key.
func _send(event: InputEventFromWindow) -> void:
	event.window_id = root.get_window_id()
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _tap(code: Key) -> void:
	await _key(code, false)


func _key(code: Key, shift: bool) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.shift_pressed = shift
		event.pressed = down
		_send(event)
		await process_frame


func _held() -> bool:
	return Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)


func _focus() -> String:
	var owner := root.gui_get_focus_owner()
	return str(app.get_path_to(owner)) if owner else ""


func _move(point: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = root.get_final_transform() * point
	event.global_position = event.position
	event.relative = event.position - root.get_final_transform() * root.get_mouse_position()
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if _held() else 0
	_send(event)
	await process_frame


func _left(point: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	event.pressed = down
	event.position = root.get_final_transform() * point
	event.global_position = event.position
	_send(event)


func _start(tag: String, row: Button) -> void:
	var point := row.get_global_rect().get_center()
	await _move(point)
	var hit := root.gui_get_hovered_control() == row
	_left(point, true)
	await process_frame
	check(tag + ".down", [hit, row.is_pressed(), _held()], [true, true, true])
	await _move(point + Vector2(26, 0))
	await _move(app.panels.Workshop.studio.global_position + Vector2(70, 164))
	check(tag + ".drag", [_held(), root.gui_is_dragging(), root.gui_get_drag_data()],
		[true, true, {"source": "hardware", "part_id": "flask"}])


func _preview(before: Dictionary) -> void:
	var bay = app.panels.Workshop
	await click(SHELF + "Part0")
	var pending: Dictionary = bay.inspector.candidate.duplicate(true)
	check("preview.chosen", [bay.inspector.choice, bay.ghosts.size(), root.gui_is_dragging()], ["flask", 1, false])
	await _tap(KEY_F1)
	check("preview.centre", app.page, "Centre")
	await _tap(KEY_F1)
	check("preview.back", [app.page, bay.shelf.picked, bay.inspector.candidate == pending, bay.ghosts.size()],
		["Workshop", "flask", true, 1])
	await _tap(KEY_ESCAPE)
	check("preview.dismiss", [bay.inspector.choice, bay.ghosts.size(), app.get_node(SHELF + "Part0").has_focus(),
		app.session.snapshot() == before, bay.library.bench.can_redo()], ["", 0, true, true, true])


func _release_on(tag: String, host: int, port: String, before: Dictionary, changes: Array, redo := false) -> Dictionary:
	# Move onto a real connector *after* the switch. A stationary release
	# can leave the design untouched even while the old drag survives.
	var studio = app.panels.Workshop.studio
	var bench = app.session.library.bench
	var local: Vector2 = studio.project_mount(host, port)
	var target: Vector2 = studio.global_position + local
	var inside: bool = studio.get_global_rect().has_point(target)
	check(tag + ".target", [app.page, inside, studio.guides.mount_at(local).get("id")], ["Workshop", true, port])
	if not inside:
		_left(Vector2.ZERO, false)
		return {}
	await _move(target)
	check(tag + ".approach", [_held(), changes, bench.can_undo(), bench.can_redo(), app.session.snapshot() == before],
		[true, [], false, redo, true])
	_left(target, false)
	var immediate: Dictionary = app.session.snapshot()
	await process_frame
	check(tag + ".release", [_held(), root.gui_is_dragging(), root.gui_get_drag_data(), app.session.snapshot() == immediate],
		[false, false, null, true])
	return immediate


# Tab starts traversal when a hidden button lost focus. Walk backwards from
# there, and never send Enter to an unintended owner on the flight deck.
func _navigate(tag: String, page: String) -> bool:
	var path := "Nav/" + page
	var button: Button = app.get_node(path)
	var seen := []
	while _held() and _focus() != path and _focus() not in seen:
		seen.append(_focus())
		await _key(KEY_TAB, _focus() != "")
	var ready := button.is_visible_in_tree() and not button.disabled and button.has_focus(true) and _held()
	var carrying: bool = page != "Range" or (root.gui_is_dragging() and
		root.gui_get_drag_data() == {"source": "hardware", "part_id": "flask"})
	check(tag, [_focus(), ready, carrying], [path, true, true])
	if not ready or not carrying:
		return false
	await _tap(KEY_ENTER)
	return true


func _range(row: Button, original: Dictionary, changes: Array) -> void:
	var bay = app.panels.Workshop
	var bench = bay.library.bench
	var line = app.session.line
	# With no flight, the request reaches the strip but the builder stays open.
	var actions := []
	app.nav.action.connect(actions.append, CONNECT_ONE_SHOT)
	await _start("refused", row)
	if not await _navigate("refused.to", "Range"):
		return
	check("refused.stays", [actions, app.page, line.flights.size(), row.is_visible_in_tree(),
		_held(), root.gui_is_dragging()], [["Range"], "Workshop", 0, true, true, true])
	var placed := await _release_on("refused", 6, "starboard", original, changes)
	if placed.is_empty():
		return
	var part: Dictionary = bench.item(bench.selected)
	check("refused.attached", [changes, part.get("part_id"), part.get("parent"), part.get("port"),
		placed.library.bench.parts.size(), bench.can_undo()], [[8], "flask", 6, "starboard", 8, true])
	if bench.can_undo():
		await click("Workshop/Undo")
	check("refused.undo", [app.session.snapshot() == original, bench.can_undo(), bench.can_redo()], [true, false, true])
	changes.clear()

	# Roll out that same Spire, then return via the detailed flight panel.
	await click("Workshop/Fly")
	await process_frame
	var pad: bool = app.page == "Range" and line.flights.size() == 1 and line.blueprint() == original.library.bench \
		and line.active().state.phase == "pad" and line.clock_s == 0.0 and app.panels.Range.rate == 0.0
	check("range.pad", pad, true)
	if not pad:
		return
	var before: Dictionary = app.session.snapshot().duplicate(true)
	await _tap(KEY_F3)
	await click("Nav/Workshop")
	await _start("range", row)
	if not await _navigate("range.to", "Range"):
		return
	check("range.hidden", [app.page, bay.is_visible_in_tree(), _held(), app.session.snapshot() == before,
		app.panels.Range.rate], ["Range", false, true, true, 0.0])
	check("range.cancelled", [root.gui_is_dragging(), root.gui_get_drag_data()], [false, null])
	if app.page != "Range" or not await _navigate("range.back", "Workshop"):
		return
	await process_frame
	check("range.returned", [app.page, row.is_visible_in_tree(), bay.library.bench == bench, bench.selected,
		_held(), app.session.snapshot() == before], ["Workshop", true, true, 6, true, true])
	var after := await _release_on("range", 6, "starboard", before, changes, true)
	check("range.no_edit", [changes, after == before, bench.can_undo(), bench.can_redo()], [[], true, false, true])
	check("range.safe", [line.snapshot() == before.line, line.active().state.tick, line.active().state.stage,
		line.clock_s, app.panels.Range.rate, line.burns().snapshot().nodes, FileAccess.file_exists(app.slot + ".workshop")],
		[true, 0, 0, 0.0, 0.0, [], false])


func _trial(tag: String) -> void:
	var fresh := tag == "fresh"
	var back := tag == "back"
	var scene := change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	check(tag + ".scene", scene, OK)
	if scene != OK:
		return
	await scene_changed
	await process_frame
	app = current_scene
	app.slot = "user://hardware-drag-" + tag + ".json"
	var bay = app.panels.Workshop
	var book = app.session.library
	var spire = book.bench
	var original: Dictionary = app.session.snapshot()
	var changes := []
	bay.inspector.changed.connect(func(): changes.append(book.bench.selected))
	if tag == "tray":
		await type_digits(TRAY + "Search", "flask")
	else:
		await click("AssemblyFloor/Toolbar/Engineering")
	var row: Button = app.get_node((TRAY if tag == "tray" else SHELF) + "Part0")
	check(tag + ".spire", [app.page, spire.title, spire.selected, spire.item(6).get("part_id"), original.library.bench.parts.size(),
		row.is_visible_in_tree(), _held()], ["Workshop", "Spire", 6, "cask", 7, true, false])

	if tag == "range":
		await _range(row, original, changes)
		if _held():
			_left(Vector2.ZERO, false)
		return
	if not fresh:
		await _start(tag, row)
	await _tap(KEY_F1)
	check(tag + ".centre", [app.page, _focus(), _held(), app.session.snapshot() == original],
		["Centre", "Centre/Vertical", not fresh, true])
	if not fresh:
		check(tag + ".cancelled", [root.gui_is_dragging(), root.gui_get_drag_data()], [false, null])
	if back:
		await _tap(KEY_F1)
	else:
		await _tap(KEY_TAB)
		check(tag + ".aircraft", [_focus(), _held()], ["Centre/Horizontal", not fresh])
		await _tap(KEY_ENTER)
	await process_frame
	var bench = book.bench
	var before: Dictionary = app.session.snapshot()
	var host := 6 if back else 2
	var port := "starboard" if back else "dorsal"
	if back:
		check(tag + ".returned", [bench == spire, before == original, row.has_focus()], [true, true, true])
	else:
		check(tag + ".swift", [bench.title, bench.selected, bench.item(2).get("part_id"), before.library.bench.parts.size(),
			before.library.bench.serial, book.files.get(1) == original.library.bench], ["Swift", 2, "swift_fuselage", 17, 18, true])
	if fresh:
		await _start(tag, row)

	var immediate := await _release_on(tag, host, port, before, changes)
	if immediate.is_empty():
		return
	if fresh:
		var part: Dictionary = bench.item(bench.selected)
		var built: Dictionary = immediate.library.bench
		check("fresh.attached", [changes, part.get("part_id"), part.get("parent"), part.get("port"), built.parts.size(),
			built.serial, built.parts.slice(0, 17) == before.library.bench.parts, bench.can_undo()],
			[[18], "flask", 2, "dorsal", 18, 19, true, true])
		await click("Workshop/Undo")
		check("fresh.undo", [app.session.snapshot() == before, bench.can_undo(), bench.can_redo()], [true, false, true])
		await _preview(before)
	else:
		check(tag + ".no_edit", [changes, immediate == before, bench.can_undo(), bench.can_redo(),
			bay.inspector.choice, bay.shelf.picked, bay.ghosts.size()], [[], true, false, false, "", "", 0])
	check(tag + ".safe", [app.session.line.flights.size(), app.session.line.clock_s, FileAccess.file_exists(app.slot + ".workshop")],
		[0, 0.0, false])


func run() -> void:
	for tag in ["switch", "back", "tray", "fresh", "range"]:
		await _trial(tag)
	print("DONE ", count)
	quit(1 if failed else 0)
