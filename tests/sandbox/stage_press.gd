extends "res://tests/flight_view.gd"
## A held press belongs to the stage the player saw on mouse-down.


func _stage_state() -> Array:
	var flight = app.session.line
	return [flight.active().state.stage, flight.current().bodies.size(), flight.clock_s, deck.rate]


func _exercise(stage: Button, layout: String) -> void:
	for timing in ["batch", "drawn", "camera"]:
		var tag := "stage_press.%s.%s" % [layout, timing]
		var at := stage.get_global_rect().get_center()
		await _hover_map(at)
		await _mouse(at, true)
		check(tag + ".held", [stage.is_pressed(), _stage_state()], [true, [0, 1, 0.0, 0.0]])
		if timing == "camera":
			var away := Vector2(0, -80)
			await _move(at + away, away)
			await _move(at, -away)
			var camera: String = deck.sky.camera_name()
			await press(KEY_C)
			check(tag + ".changed", [deck.sky.camera_name() != camera, _stage_state()], [true, [0, 1, 0.0, 0.0]])
		else:
			if timing == "batch":
				_instant_key(KEY_ENTER)
			else:
				await press(KEY_ENTER)
				if DisplayServer.get_name() != "headless":
					await RenderingServer.frame_post_draw
			check(tag + ".enter", _stage_state(), [1, 1, 0.0, 0.0])
		_instant_pointer(at, false)
		check(tag + ".release", _stage_state(), [1, 1, 0.0, 0.0])
		# No cooldown: the next deliberate click can arrive in the same frame.
		_instant_click(at)
		check(tag + ".fresh", _stage_state(), [-1, 2, 0.0, 0.0])
		await _restore_pad()


func run() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	await process_frame
	app = current_scene
	app.slot = "user://stage-press-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	await click("AssemblyFloor/Toolbar/Fly")
	deck = app.panels.Range
	hud = app.get_node("FlightView")
	await _history(KEY_S)
	await _exercise(app.get_node(OUT + "Stage"), "compact")
	await press(KEY_F3)
	await _exercise(deck.get_node("Power/Stage"), "panel")
	print("DONE ", count)
	quit(1 if failed else 0)
