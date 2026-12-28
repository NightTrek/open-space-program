extends "res://tests/orbital_view.gd"
## A map redraw can run between a Restore shortcut and the next UI update.
## Read the renderer diagnostic during the transition, not just the settled UI.

class DrawLog extends Logger:
	var invalid_pin := false

	func _log_error(_function: String, _file: String, _line: int, code: String, rationale: String,
			_editor_notify: bool, _type: int, _traces: Array[ScriptBacktrace]) -> void:
		if "Vector2 cannot be normalized" in code or "Vector2 cannot be normalized" in rationale:
			invalid_pin = true


func _shortcut(key: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.ctrl_pressed = true
		event.pressed = down
		root.push_input(event, true)


func run() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = root.content_scale_size
	check("forecast_restore.scene", change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")), OK)
	await scene_changed
	await process_frame
	app = current_scene
	app.slot = "user://forecast-restore.json"
	await click("AssemblyFloor/Toolbar/Fly")
	deck = app.panels.Range
	chart = deck.chart
	wide = app.get_node("Range/Chart/OrbitalView")
	var ruler: Control = wide.get_node("Ruler")
	var pad: Dictionary = app.session.snapshot()
	_shortcut(KEY_S)
	check("forecast_restore.saved", FileAccess.file_exists(app.slot + ".workshop"), true)
	var line = app.session.line
	check("forecast_restore.orbit", line.rehearse() and line.berth("end"), true)
	app.show_page("Range")
	await process_frame
	_key(KEY_M)
	await _refresh_help()
	check("forecast_restore.live", ruler.is_visible_in_tree() and chart.end_s > 0.0, true)
	var middle := ruler.get_global_rect().get_center()
	_tap(middle)
	check("forecast_restore.pin", chart.pinned and is_equal_approx(chart.probe.time_s, chart.end_s * 0.5), true)
	if DisplayServer.get_name() != "headless":
		await _refresh_help()
		await RenderingServer.frame_post_draw
		var pin := root.get_texture().get_image().get_pixelv(Vector2i(middle))
		check("forecast_restore.amber_pin", pin.r > pin.g and pin.g > pin.b, true)
	_key(KEY_M)
	await _refresh_help()
	check("forecast_restore.exterior", deck.sky.is_visible_in_tree(), true)

	var diagnostics := DrawLog.new()
	var draws := []
	var observe := func(): draws.append(chart.end_s)
	wide.draw.connect(observe)
	OS.add_logger(diagnostics)
	_key(KEY_M)
	_shortcut(KEY_O)
	await _refresh_help()
	OS.remove_logger(diagnostics)
	wide.draw.disconnect(observe)
	check("forecast_restore.grounded", chart.coast.kind, "Grounded")
	check("forecast_restore.draw", not draws.is_empty() and draws.front() == 0.0, true)
	check("forecast_restore.finite", diagnostics.invalid_pin, false)
	check("forecast_restore.clear", wide.is_visible_in_tree() and not ruler.visible and not chart.pinned, true)
	_key(KEY_M)
	_key(KEY_M)
	await _refresh_help()
	check("forecast_restore.revisit", wide.is_visible_in_tree() and not ruler.visible and chart.probe.is_empty(), true)
	check("forecast_restore.session", app.session.snapshot() == pad, true)
	print("DONE ", count)
	quit(1 if failed else 0)
