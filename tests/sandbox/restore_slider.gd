extends "res://tests/mount_input.gd"
## A slider drag belongs to the workshop in which it started.
var deck
var requests := []


func _restore(backup: bool) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = KEY_O
		event.ctrl_pressed = true
		event.shift_pressed = backup
		event.pressed = down
		root.push_input(event, true)
		await process_frame


func _drag_restore(path: String, backup: bool, saved: Dictionary) -> void:
	var slider: HSlider = deck.get_node(path)
	var tag := "restore_slider." + slider.name.to_lower() + (".backup" if backup else ".current")
	var start := slider.get_global_rect().get_center() - Vector2(23, 0)
	var delta := Vector2(55, 0)
	var old = app.session
	requests.clear()
	await _mouse(start, true)
	check(tag + ".held", slider.has_focus() and requests.size() == 1
		and requests[0][0] == slider.name.to_lower(), true)
	requests.clear()
	await _restore(backup)
	check(tag + ".loaded", app.session != old and deck.session == app.session
		and app.session.snapshot() == saved and slider.has_focus(), true)
	await _move(start + delta, delta)
	check(tag + ".motion", [requests.size(), app.session.snapshot() == saved], [0, true])
	await _mouse(start + delta, false)
	check(tag + ".release", [requests.size(), app.session.snapshot() == saved, deck.rate], [0, true, 0.0])
	requests.clear()
	var prior := slider.value
	await press(KEY_RIGHT)
	check(tag + ".keyboard", is_equal_approx(slider.value, prior + slider.step) and requests.size() == 1, true)
	requests.clear()
	# Finish at a different point from both the old drag and the save.
	var fresh := Vector2(12, 0)
	await _mouse(start, true)
	await _move(start + fresh, fresh)
	await _mouse(start + fresh, false)
	check(tag + ".new_drag", requests.size() == 2 and not is_equal_approx(slider.value, prior), true)


func run() -> void:
	check("restore_slider.start", change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")), OK)
	await scene_changed
	await process_frame
	app = current_scene
	app.slot = "user://slider-restore-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	var file: String = app.slot + ".workshop"
	check("restore_slider.fresh", FileAccess.file_exists(file) or FileAccess.file_exists(file + ".bak"), false)
	if failed:
		quit(1)
		return
	await click("AssemblyFloor/Toolbar/Fly")
	deck = app.panels.Range
	if not deck.get_node("Power/Throttle").is_visible_in_tree():
		await press(KEY_F3)
	deck.get_node("Power").request.connect(func(key, value): requests.append([key, value]))
	deck.get_node("Time").request.connect(func(key, value): requests.append([key, value]))
	var throttle: HSlider = deck.get_node("Power/Throttle")
	# A failed restore leaves the original flight and its drag in place.
	var at := throttle.get_global_rect().get_center()
	await _mouse(at, true)
	var old = app.session
	await _restore(false)
	var delta := Vector2(30, 0)
	requests.clear()
	await _move(at + delta, delta)
	await _mouse(at + delta, false)
	check("restore_slider.invalid", app.session == old and requests.size() == 1 and throttle.value > 0.5, true)

	# The backup has nonzero throttle and trim. Cut only the primary throttle.
	var paths := ["Power/Throttle", "Time/Pitch", "Time/Roll", "Time/Yaw"]
	for path in paths:
		var point: Vector2 = deck.get_node(path).get_global_rect().get_center() + Vector2(20, 0)
		await _mouse(point, true)
		await _mouse(point, false)
	var backup: Dictionary = app.session.snapshot().duplicate(true)
	await _history(KEY_S)
	await press(KEY_X)
	var saved: Dictionary = app.session.snapshot().duplicate(true)
	await _history(KEY_S)
	check("restore_slider.slots", saved != backup and FileAccess.file_exists(file + ".bak"), true)
	for path in paths:
		await _drag_restore(path, false, saved)
		await _drag_restore(path, true, backup)
	for suffix in ["", ".bak"]:
		check("restore_slider.cleanup" + suffix, DirAccess.remove_absolute(ProjectSettings.globalize_path(file + suffix)), OK)
	print("DONE ", count)
	quit(1 if failed else 0)
