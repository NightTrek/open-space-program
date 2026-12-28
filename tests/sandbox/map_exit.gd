extends "res://tests/mount_input.gd"
## The map, planner and Atlas share a real range. A covered page must
## never remain above a flight that can still accept Stage or Play.
var deck
var chart
var view
var atlas: Button


func _flight(tag: String) -> void:
	check(tag + ".start", change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")), OK)
	await scene_changed
	await process_frame
	app = current_scene
	app.slot = "user://map-exit-%d" % OS.get_process_id()
	await click("AssemblyFloor/Toolbar/Fly")
	deck = app.panels.Range
	chart = deck.chart
	view = chart.get_node("OrbitalView")
	atlas = chart.get_node("System")
	await press(KEY_Z)
	await press(KEY_ENTER)
	deck.advance(2.0)
	while deck.busy():
		await process_frame
	await press(KEY_X)
	await press(KEY_M)
	await process_frame
	var state: Dictionary = app.session.line.active().state
	check(tag + ".flight", [view.is_visible_in_tree(), state.stage, state.elapsed_s, deck.rate], [true, 1, 2.0, 0.0])


func _pin() -> void:
	var point: Vector2 = view.get_node("Ruler").get_global_rect().get_center()
	await _mouse(point, true)
	await _mouse(point, false)
	await process_frame


func _hold(button: Button, tag: String) -> Vector2:
	var at := button.get_global_rect().get_center()
	var hover := InputEventMouseMotion.new()
	hover.position = at
	root.push_input(hover, true)
	await process_frame
	await _mouse(at, true)
	check(tag + ".held", [chart.pinned, button.is_hovered(), button.is_pressed()], [true, true, true])
	return at


func _key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = down
		root.push_input(event, true)


func _showing(id: String) -> bool:
	var page: Control = deck.get_node_or_null(id)
	return page and page.is_visible_in_tree()


func _camera() -> Array:
	return [deck.sky.camera_name(), chart.tracking, chart.zoom, chart._pan, chart.pinned, chart.probe.duplicate(true)]


func _leave(button: Button, key: Key, panel := false, running := false, first := false) -> void:
	var tag := "exit." + ("panel." if panel else "map.") + String(button.name) + "." + OS.get_keycode_string(key)
	if running:
		tag += ".live"
	if first:
		tag += ".first"
	await _pin()
	if panel:
		await press(KEY_F3)
	var before: Dictionary = app.session.snapshot()
	var camera := _camera()
	var calls := [0]
	var record := func(): calls[0] += 1
	button.pressed.connect(record)
	var at := await _hold(button, tag)
	# Keep both clock edges in this input batch to compare exactly the
	# same solver tick, including on a slow rendered frame.
	if running:
		_key(KEY_SPACE)
		check(tag + ".running", deck.rate, 1.0)
	_key(key)
	var desk = deck.pages.current
	check(tag + ".key", [calls[0], app.page, String(desk.name) if desk else "-", _showing("Atlas"),
		_showing("Planner"), deck.rate], [0, "Centre" if key == KEY_F1 else "Range", "Planner" if key == KEY_N else "-",
		false, key == KEY_N, 1.0 if running else 0.0])
	if running and deck.rate > 0:
		_key(KEY_SPACE)
	await process_frame
	await _mouse(at, false)
	button.pressed.disconnect(record)
	check(tag + ".up", [calls[0], _showing("Atlas"), _camera() == camera], [0, false, true])
	check(tag + ".layout", [view.is_visible_in_tree(), chart.is_visible_in_tree(), deck.sky.is_visible_in_tree()],
		[key == KEY_F3 and panel, key == KEY_F3, key == KEY_M])
	if app.page == "Centre":
		await press(KEY_F1)
	if deck.pages.current:
		await press(KEY_ESCAPE)
	if not chart.visible:
		await press(KEY_M)
	if not view.active:
		await press(KEY_F3)
	await process_frame
	check(tag + ".return", [view.is_visible_in_tree(), deck.pages.current == null, _showing("Atlas"),
		_showing("Planner"), _camera() == camera], [true, true, false, false, true])
	check(tag + ".safe", [before == app.session.snapshot(), deck.rate, deck.busy()], [true, 0.0, false])


func _release(button: Button, panel := false) -> void:
	var tag := "exit.release." + ("panel." if panel else "map.") + String(button.name)
	await _pin()
	if panel:
		await press(KEY_F3)
	var before: Dictionary = app.session.snapshot()
	var camera := _camera()
	var calls := [0]
	var record := func(): calls[0] += 1
	button.pressed.connect(record)
	var at := await _hold(button, tag + ".cancel")
	var delta := Vector2(0, 60)
	await _move(at + delta, delta)
	await _mouse(at + delta, false)
	check(tag + ".cancelled", [calls[0], _camera() == camera, deck.pages.current == null], [0, true, true])
	await _hold(button, tag + ".confirm")
	await _move(at + delta, delta)
	await _move(at, -delta)
	await _mouse(at, false)
	button.pressed.disconnect(record)
	check(tag + ".once", [calls[0], chart.tracking, chart.pinned, _showing("Atlas")],
		[1, button.name == "Frame", button == atlas, button == atlas])
	if deck.pages.current:
		await press(KEY_ESCAPE)
	if chart.tracking:
		await press(KEY_C)
	if panel:
		await press(KEY_F3)
	check(tag + ".safe", [before == app.session.snapshot(), deck.rate, deck.busy()], [true, 0.0, false])


func run() -> void:
	await _flight("exit")
	var frame: Button = view.get_node("Frame")
	var fit: Button = view.get_node("Fit")
	for button in [frame, fit, atlas]:
		await _release(button)
	await _release(atlas, true)
	await _leave(atlas, KEY_M, false, true)
	for button in [frame, fit, atlas]:
		for key in [KEY_M, KEY_F3, KEY_F1, KEY_N]:
			if button == atlas:
				await _leave(atlas, key, true)
			await _leave(button, key)
	# First visit. Neither page exists while the application hides the range.
	await _flight("exit.first")
	check("exit.first.fresh", not app.has_node("Centre") and not deck.has_node("Atlas"), true)
	await _leave(atlas, KEY_F1, false, false, true)
	print("DONE ", count)
	quit(1 if failed else 0)
