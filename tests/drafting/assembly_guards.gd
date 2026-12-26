extends "res://tests/drafting/assembly_fit.gd"
## Exercise the same inspector and popup events as a placement in the bay.
const Joints = preload("res://core/drafting/joints.gd")


func _session() -> void:
	booster = store.capture_assembly("Fuel stage", 6)
	var original := store.bench.snapshot()
	await _modal()
	check("guard.original", store.bench.snapshot() == original, true)
	await _surface_again()
	await _many()


func _wheel(button: MouseButton, spot: Vector2) -> void:
	for down in [true, false]:
		var move := InputEventMouseButton.new()
		move.button_index = button
		move.pressed = down
		move.position = spot
		root.push_input(move, true)
	await process_frame


func _modal() -> void:
	var launches := []
	app.rollout.connect(func(design): launches.append(design))
	var position: Vector2 = app.get_node("Browse/Part2").get_global_rect().get_center()
	await _wheel(MOUSE_BUTTON_WHEEL_DOWN, position)
	check("guard.catalogue", app.shelf.start > 0, true)
	await _wheel(MOUSE_BUTTON_WHEEL_UP, position)
	check("guard.top", app.shelf.start, 0)
	await click("Files")
	var dialog: Control = app.get_node("Overlay")
	check("guard.drawer", dialog.visible, true)
	await _wheel(MOUSE_BUTTON_WHEEL_DOWN, position)
	check("guard.modal_wheel", app.shelf.start, 0)
	var focus: Control = root.gui_get_focus_owner()
	check("guard.enter", focus != null and dialog.is_ancestor_of(focus), true)
	var visited := {}
	var local := true
	for i in dialog.get_child_count() + 1:
		await press(KEY_TAB)
		focus = root.gui_get_focus_owner()
		if not focus or not dialog.is_ancestor_of(focus):
			local = false
			if focus == app.get_node("Fly"):
				await press(KEY_ENTER)
				break
		elif visited.has(focus):
			break
		else:
			visited[focus] = true
	check("guard.focus", local, true)
	check("guard.reachable", visited.has(dialog.get_node("Assemblies")), true)
	check("guard.no_rollout", launches.is_empty(), true)
	await press(KEY_ESCAPE)
	check("guard.close", not dialog.visible, true)
	check("guard.return_focus", root.gui_get_focus_owner() == app.get_node("Files"), true)
	for i in 12:
		store.capture_assembly("Fuel stage %d" % i, 6)
	await click("Files")
	await click("Overlay/Assemblies")
	var collection = app.get_node("Assemblies/Collection")
	var first: Vector2 = collection.get_node("Row0").get_global_rect().get_center()
	check("guard.overlap", app.shelf.get_global_rect().has_point(first), true)
	await _wheel(MOUSE_BUTTON_WHEEL_DOWN, first)
	check("guard.drawer_wheel", collection.first > 0, true)
	check("guard.no_bleed", app.shelf.start, 0)
	await press(KEY_ESCAPE)


func _hit(id: int) -> Dictionary:
	var spot: Vector2 = app.studio.project(id)
	var hit: Dictionary = app.studio.hit_test(spot)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = spot + app.studio.global_position
		event.pressed = down
		root.push_input(event, true)
		await process_frame
	return hit


func _surface_again() -> void:
	check("guard.pick", inspector.set_assembly(store, booster), true)
	await click("Inspector/Surface")
	var old := await _hit(6)
	check("guard.first", old.get("id"), 6)
	check("guard.old", inspector.point.is_equal_approx(old.point), true)
	await _pick("Socket", "bottom", "guard.bottom")
	check("guard.socket", inspector.port, "bottom")
	await _pick("Socket", "surface", "guard.surface")
	check("guard.new_hit_required", inspector.pick_surface and not inspector.candidate.ok, true)
	check("guard.cleared", app.ghosts.is_empty() and inspector.get_node("Commit").disabled, true)
	var current := await _hit(1)
	check("guard.second", current.get("id"), 1)
	check("guard.distinct", current.point.distance_to(old.point) > 0.1, true)
	check("guard.new_position", inspector.point.is_equal_approx(current.point), true)
	check("guard.new_normal", inspector.normal.is_equal_approx(current.normal), true)
	check("guard.new_host", store.bench.selected, 1)
	check("guard.preview", inspector.candidate.ok and app.ghosts.size() == 2, true)
	if not inspector.candidate.ok:
		return
	var root_id: int = app.ghosts[0].id
	await click("Inspector/Commit")
	var placed := store.bench.item(root_id)
	check("guard.parent", placed.parent, 1)
	var host: Transform3D = store.bench.item(1).transform
	var mate := Joints.socket(placed.part_id, placed.mate)
	var point: Vector3 = placed.transform * mate.position
	var normal: Vector3 = placed.transform.basis * mate.normal
	check("guard.anchor", point.distance_to(host * current.point) < 0.00001, true)
	check("guard.opposed", normal.dot(host.basis * current.normal) < -0.99999, true)
	await click("Undo")


func _many() -> void:
	# A complex assembly should never be duplicated once for every
	# label slot just to preview a ring. Keep each sampled copy whole.
	store.blank("vertical")
	store.bench.place("pod")
	var repetitions: int = inspector.preview_slots * 2
	check("guard.make", store.attach_assembly(booster, 1, "starboard",
		{"symmetry": "radial", "count": repetitions}), true)
	var body := store.capture_assembly("Array", 1)
	var members := 1 + 2 * repetitions
	store.blank("vertical")
	store.bench.place("pod")
	var initial := store.bench.snapshot()
	app.present(store)
	check("guard.arm", inspector.set_assembly(store, body), true)
	await click("Inspector/Side")
	await click("Inspector/Radial")
	await text_in("Inspector/Count", "100")
	check("guard.whole", inspector.candidate.samples, 1)
	check("guard.meshes", app.studio.rig.ghosts.size(), members)
	check("guard.total", inspector.candidate.count, 100 * members)
	check("guard.all", inspector.get_node("Help").text.contains("Showing 1 of 100"), true)
	var redraws := []
	inspector.preview_changed.connect(func(): redraws.append(true))
	await click("Inspector/Commit")
	check("guard.no_redraw", redraws.is_empty(), true)
	check("guard.units", app.batch.get_node("Summary").text.begins_with(
		"The preview shows %d of %d parts." % [members, 100 * members]), true)
	check("guard.cancel_focus", root.gui_get_focus_owner() == app.batch.get_node("Cancel"), true)
	await press(KEY_TAB)
	check("guard.next", root.gui_get_focus_owner() == app.batch.get_node("Build"), true)
	await press(KEY_TAB)
	check("guard.loop", root.gui_get_focus_owner() == app.batch.get_node("Cancel"), true)
	await press(KEY_ESCAPE)
	check("guard.abandon", not app.batch.visible and store.bench.snapshot() == initial, true)
	check("guard.resume", inspector.assembly_id, body)
	await click("Inspector/Commit")
	check("guard.retry", app.batch.visible and redraws.is_empty(), true)
	await click("Pattern/Cancel")
	await press(KEY_ESCAPE)
	check("guard.drop", inspector.assembly_id == 0 and app.ghosts.is_empty(), true)
	check("guard.no_publish", store.bench.snapshot() == initial, true)
