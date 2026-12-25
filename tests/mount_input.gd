extends "res://tests/drafting_ui.gd"
## Play through the drag source, 3D connector picking and an interruptible
## placement. The event positions come from the rendered camera projection.


func _mouse(point: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	event.position = point
	event.pressed = down
	root.push_input(event, true)
	await process_frame


func _move(point: Vector2, delta: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	event.position = point
	event.relative = delta
	root.push_input(event, true)
	await process_frame


func _drag(path: String, end: Vector2, tag: String) -> void:
	var start: Vector2 = app.get_node(path).get_global_rect().get_center()
	await _mouse(start, true)
	var last := start
	for i in range(1, 6):
		var point := start.lerp(end, i * 0.2)
		await _move(point, point - last)
		last = point
	check(tag + ".dragging", root.gui_is_dragging(), true)
	await _mouse(end, false)
	check(tag + ".released", root.gui_is_dragging(), false)


func _history(key: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.ctrl_pressed = true
		event.pressed = down
		root.push_input(event, true)
		await process_frame


func run() -> void:
	app = Builder.new()
	root.add_child(app)
	await process_frame
	app.present(store)
	await process_frame
	var view = app.studio
	var original: Dictionary = store.bench.snapshot()
	var tank: int = store.bench.selected
	var at: Vector2 = view.global_position + view.project_mount(tank, "starboard")
	await _mouse(at, true)
	await _mouse(at, false)
	check("picked_socket", app.inspector.port, "starboard")
	check("host_unchanged", store.bench.snapshot() == original, true)
	await text_in("Browse/Search", "sprit")
	await _drag("Browse/Part0", at, "catalogue")
	var node: Dictionary = store.bench.item(store.bench.selected)
	check("dropped_part", node.part_id, "sprit")
	check("dropped_socket", node.port, "starboard")
	check("dropped_parent", node.parent, tank)
	await _history(KEY_Z)
	check("keyboard_undo", store.bench.snapshot() == original, true)
	await _history(KEY_Y)
	check("keyboard_redo", store.bench.item(store.bench.selected) == node, true)
	await click("Undo")
	var hull: Vector2 = view.global_position + view.project(tank)
	await _drag("Browse/Part0", hull, "hull")
	check("dropped_hull", store.bench.item(store.bench.selected).port, "surface")
	await click("Undo")
	check("hull_undo", store.bench.snapshot() == original, true)
	await click("Browse/Part0")
	await click("Inspector/Side")
	await click("Inspector/Radial")
	await text_in("Inspector/Count", "9223372036854775808")
	check("outside_int", app.get_node("Inspector/Commit").disabled, true)
	check("overflow_clean", app.ghosts.is_empty(), true)
	await text_in("Inspector/Count", "1000000000")
	check("ghost_budget", app.ghosts.size(), app.inspector.preview_slots)
	check("full_total", app.inspector.candidate.count, 1000000000)
	await click("Inspector/Commit")
	check("pattern_review", app.batch.visible, true)
	await capture("pattern_review")
	await click("Pattern/Build")
	await process_frame
	check("assembly_running", app.batch.visible and app.batch.is_processing(), true)
	await press(KEY_ESCAPE)
	check("assembly_cancelled", app.batch.visible, false)
	check("cancel_unchanged", store.bench.snapshot() == original, true)
	var amount: int = app.inspector.preview_slots + 1
	await text_in("Inspector/Count", str(amount))
	await click("Inspector/Commit")
	await click("Pattern/Build")
	while app.batch.visible and app.batch.is_processing():
		await process_frame
	check("pattern_installed", store.bench.linked(store.bench.selected).size(), amount)
	check("installed_total", store.bench.resolved().parts.size(), original.parts.size() + amount)
	await click("Undo")
	check("pattern_undo", store.bench.snapshot() == original, true)
	await click("Inspector/Stages")
	await text_in("Inspector/Order", "9223372036854775808")
	await click("Inspector/SetStage")
	check("stage_overflow", store.bench.snapshot() == original, true)
	print("DONE ", count)
	quit(1 if failed else 0)
