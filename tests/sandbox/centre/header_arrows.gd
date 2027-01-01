extends "res://tests/sandbox/centre/input.gd"
## Exercise the two adjacent header buttons through the production focus path.
const SITE := PAGE + "Site"
const BACK := PAGE + "Back"
const VERTICAL := PAGE + "Vertical"
const AIRCRAFT := PAGE + "Horizontal"
const RESUME := PAGE + "Resume"
const BEARING := PAGE + "Bearing"
var requests := 0


func _previous() -> void:
	await _key(KEY_TAB, true, true)
	await _key(KEY_TAB, false, true)


func _tabs(id: String, order: Array) -> void:
	var forward := [_focus()]
	var reverse := []
	for i in order.size():
		await press(KEY_TAB)
		forward.append(_focus())
	check(id + ".tab", forward, order + [order[0]])
	for i in order.size():
		await _previous()
		reverse.push_front(_focus())
	check(id + ".shift_tab", reverse, order)


func _header(id: String, live: bool) -> void:
	for pad in [false, true]:
		var route := id + (".pad" if pad else ".key")
		if live:
			for i in 3:
				await press(KEY_TAB)
		else:
			await _previous()
		var start := _focus()
		if pad:
			await _joy(JOY_BUTTON_DPAD_RIGHT)
		else:
			await press(KEY_RIGHT)
		check(route + ".right", [start, _focus()], [SITE, BACK])

		# Re-enter from the bay or deck so a bad Right cannot mask a bad Left.
		await press(KEY_F1)
		await press(KEY_F1)
		await press(KEY_TAB)
		await press(KEY_TAB)
		start = _focus()
		if pad:
			await _joy(JOY_BUTTON_DPAD_LEFT)
		else:
			await press(KEY_LEFT)
		check(route + ".left", [start, _focus()], [BACK, SITE])
		await press(KEY_F1)
		await press(KEY_F1)


func _empty() -> void:
	var before: Dictionary = app.session.snapshot().duplicate(true)
	await press(KEY_F1)
	check("header.fresh", [app.page, _focus()], ["Centre", VERTICAL])
	app.panels.Centre.launch_requested.connect(func(): requests += 1)
	check("header.disabled", [app.get_node(RESUME).disabled, app.get_node(BEARING).disabled], [true, true])
	await _header("header.empty", false)
	await _tabs("header.empty", [VERTICAL, AIRCRAFT, BACK, SITE])
	await press(KEY_RIGHT)
	check("header.bay.right", _focus(), AIRCRAFT)
	await _joy(JOY_BUTTON_DPAD_LEFT)
	check("header.bay.left", _focus(), VERTICAL)
	await _previous()
	await press(KEY_UP)
	check("header.empty.up", _focus(), BACK)
	await press(KEY_UP)
	check("header.empty.exit_up", _focus(), AIRCRAFT)
	await press(KEY_DOWN)
	await press(KEY_DOWN)
	check("header.empty.down", _focus(), SITE)
	await press(KEY_DOWN)
	check("header.empty.exit_down", _focus(), VERTICAL)
	check("header.empty.browse", [app.page, requests, line.flights.size()], ["Centre", 0, 0])
	check("header.empty.unchanged", app.session.snapshot() == before, true)


func _rollout() -> void:
	await _previous()
	check("header.launch.focus", _focus(), SITE)
	await press(KEY_ENTER)
	check("header.launch.preview", [_focus(), requests, line.flights.size()], ["LaunchChooser/List/Rows/Bench", 1, 0])
	await _previous()
	check("header.launch.ready", [_focus(), line.flights.size()], ["LaunchChooser/Rollout", 0])
	await press(KEY_SPACE)
	await process_frame
	check("header.launch.once", [app.page, line.flights.size()], ["Range", 1])


func _occupied() -> void:
	var before: Dictionary = app.session.snapshot().duplicate(true)
	await press(KEY_F1)
	check("header.live.entry", _focus(), RESUME)
	check("header.enabled", [app.get_node(RESUME).disabled, app.get_node(BEARING).disabled], [false, false])
	await _header("header.live", true)
	await _tabs("header.live", [RESUME, BEARING, BACK, SITE, VERTICAL, AIRCRAFT, ROW])
	await press(KEY_LEFT)
	check("header.actions.left", _focus(), BEARING)
	await _joy(JOY_BUTTON_DPAD_RIGHT)
	check("header.actions.right", _focus(), RESUME)
	await _joy(JOY_BUTTON_DPAD_DOWN)
	await _joy(JOY_BUTTON_DPAD_DOWN)
	check("header.live.back", _focus(), BACK)
	await _joy(JOY_BUTTON_DPAD_UP)
	check("header.live.exit_up", _focus(), BEARING)
	for i in 3:
		await _joy(JOY_BUTTON_DPAD_DOWN)
	check("header.live.exit_down", _focus(), VERTICAL)
	check("header.live.browse", [app.page, requests, line.flights.size()], ["Centre", 1, 1])
	check("header.live.paused", [app.panels.Range.rate, line.active().state.tick, line.active().state.stage], [0.0, 0, 0])
	check("header.live.unchanged", app.session.snapshot() == before, true)


func run() -> void:
	var path: String = ProjectSettings.get_setting("application/run/main_scene")
	check("header.scene", change_scene_to_file(path), OK)
	await scene_changed
	await process_frame
	app = current_scene
	app.slot = "user://header-arrows.json"
	line = app.session.line
	check("header.boot", [app.page, line.flights.size()], ["Workshop", 0])
	await _empty()
	await _rollout()
	if app.page == "Range" and line.flights.size() == 1:
		await _occupied()
	app.queue_free()
	await process_frame
	print("DONE ", count)
	quit(1 if failed else 0)
