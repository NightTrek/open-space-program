extends SceneTree
# End-to-end flights through the same navigation, storage and controls as players.
var count := 0
var failed := false
var app

func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	failed = failed or not ok
	count += 1
	print("CASE ", JSON.stringify({"id": "PROGRAM." + id, "ok": ok, "actual": actual, "expected": expected}))


func _initialize() -> void:
	run.call_deferred()


func click(path: String) -> void:
	var b: Button = app.get_node_or_null(path)
	if not b or not b.is_visible_in_tree() or b.disabled:
		check("unavailable." + path, false, true)
		return
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = b.get_global_rect().get_center()
		event.pressed = down
		root.push_input(event, true)
		await process_frame


func type_digits(path: String, digits: String) -> void:
	var field: LineEdit = app.get_node_or_null(path)
	if not field or not field.is_visible_in_tree() or not field.editable:
		check("missing_field." + path, false, true)
		return
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.position = field.get_global_rect().get_center()
		click.pressed = down
		root.push_input(click, true)
		await process_frame
	for i in digits.length():
		for down in [true, false]:
			var event := InputEventKey.new()
			event.keycode = digits.unicode_at(i)
			event.unicode = event.keycode
			event.pressed = down
			root.push_input(event, true)
			await process_frame


func press(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = down
		root.push_input(event, true)
		await process_frame


func capture(tag: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	check("render." + tag, frame.save_png("res://reports/" + tag + ".png"), OK)
	if tag == "log":
		# A child panel used to paint over the drawn event text. Look for actual
		# letter strokes at the time and event columns, away from other controls.
		for column in [578, 779]:
			var ink := false
			for y in range(219, 255):
				for x in range(column, column + 160):
					ink = ink or frame.get_pixel(x, y).get_luminance() > 0.45
			check("visible_log_%d" % column, ink, true)


func run() -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://test-program.json"
	root.add_child(app)
	await process_frame
	var phase := OS.get_cmdline_user_args()[0]
	if phase in ["recover", "fleet"] and not FileAccess.file_exists(app.slot):
		check("missing_previous_phase", false, true)
		quit(1)
		return
	if not app.has_node("Nav/Yard"):
		check("real_scene", false, true)
		quit(1)
		return
	match phase:
		"assemble":
			await capture("program")
			await click("Nav/Yard")
			await click("Yard/NextTank")
			check("edit", app.world.draft.stages[0].tank_id != "cask", true)
			await click("Yard/Undo")
			check("undo", app.world.draft.stages[0].tank_id, "cask")
			await capture("shipyard")
			await click("Yard/Launch")
			check("launch", app.world.active().state.phase != "pad", true)
			await capture("liftoff")
			await click("Flight/Jump")
			check("orbit", app.world.active().state.phase, "orbit")
			check("positive_periapsis", app.world.active().state.periapsis_m > 0, true)
			await capture("flight")
			var frozen: float = app.world.clock_s
			await press(KEY_SPACE)
			check("resume", app.rate, 1.0)
			await press(KEY_SPACE)
			check("pause", app.rate, 0.0)
			check("no_repeat_jump", app.world.clock_s - frozen < 500.0, true)
			await click("Nav/Map")
			check("map", app.page, "Map")
			await capture("map")
			await click("Nav/Save")
			check("saved", FileAccess.file_exists(app.slot), true)
		"recover":
			await click("Nav/Restore")
			if not app.world.active():
				check("restore", "invalid fleet", "orbit")
				quit(1)
				return
			check("restore", app.world.active().state.phase, "orbit")
			var before: float = app.world.clock_s
			await click("Nav/Flight")
			await click("Flight/Return")
			await click("Flight/Jump")
			check("recovery", app.world.active().state.phase, "landed")
			check("elapsed", app.world.clock_s > before, true)
			await capture("splashdown")
			await press(KEY_W)
			await press(KEY_G)
			check("no_pod_thrust", app.world.active().state.phase, "landed")
			if not app.has_node("Nav/Log"):
				check("history", false, true)
				quit(1)
				return
			await click("Nav/Log")
			check("history", app.page, "Log")
			check("event", app.panels.Log.events[-1].event, "Landed")
			await capture("log")
			await click("Nav/Yard")
			await click("Yard/Preset1")
			await click("Yard/Launch")
			await click("Flight/Jump")
			check("second_orbit", app.world.active().state.phase, "orbit")
			check("second_design", app.world.draft.name, "Petrel")
			check("kept_first", app.world.ships.size(), 2)
			await click("Nav/Save")
		"fleet":
			await click("Nav/Restore")
			check("persisted", app.world.ships.size(), 2)
			await click("Nav/Home")
			await click("Home/Ship0")
			check("focus", app.world.active().state.phase, "landed")
			await click("Nav/Log")
			await click("Log/Copy")
			check("copied", app.world.draft.name, "Kestrel")
			check("loaded_design", app.page, "Yard")
			await click("Yard/NextTank")
			check("unmodified_flight", app.world.plans[0].stages[0].tank_id, "cask")
			await click("Nav/Home")
			await click("Home/Ship1")
			check("focus_other", app.world.active().state.phase, "orbit")
			await click("Flight/Manual")
			await click("Flight/PitchUp")
			check("manual", app.world.active().state.guided, false)
			var before: Dictionary = app.world.snapshot()
			var stream := FileAccess.open(app.slot, FileAccess.WRITE)
			stream.store_string("{")
			stream.close()
			await click("Nav/Restore")
			check("no_corruption", app.world.snapshot(), before)
	print("DONE ", count)
	quit(1 if failed else 0)
