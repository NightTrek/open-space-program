extends "res://tests/mount_input.gd"
## Exercise the same scene, buttons, focus and filtered catalog as a player.


func _clear_area(tag: String) -> void:
	var scene: Rect2 = app.studio.get_rect()
	var clear := Rect2(Vector2.ZERO, app.size).encloses(scene)
	for node in app.get_children():
		if node is Control and node.visible and node != app.studio and not node is Panel:
			clear = clear and not scene.intersects(node.get_rect())
	check(tag + ".clear", clear, true)
	check(tag + ".room", scene.size.y > 475 and scene.size.x >= 595, true)
	var compact: bool = app.inspector.size.y <= 144
	check(tag + ".docked", scene.end.x == (app.size.x if compact else app.inspector.position.x), true)


func _quiet(button: Button) -> bool:
	var face := button.get_theme_stylebox("normal") as StyleBoxFlat
	var hover := button.get_theme_stylebox("hover") as StyleBoxFlat
	var ring := button.get_theme_stylebox("focus") as StyleBoxFlat
	return face.shadow_size == 0 and face.border_width_top == 0 and face.bg_color != hover.bg_color \
		and ring.border_width_left >= 2


func run() -> void:
	app = Builder.new()
	app.rollout.connect(func(blueprint): line.launch(blueprint))
	root.add_child(app)
	await process_frame
	app.present(store)
	await process_frame
	var before: Dictionary = store.snapshot()
	_clear_area("initial")
	check("layout.part_actions", not app.get_node("Browse/Details").visible and
		not app.get_node("Browse/Pin").visible and app.get_node("Browse/Sets").visible, true)
	check("layout.secondary", ["Vertical", "Horizontal", "Frame", "Focus", "Axes", "Mounts", "Spread",
		"Undo", "Redo", "Resume"].all(func(id): return _quiet(app.get_node(id))), true)
	check("layout.rows", app.shelf._rows.all(func(row): return _quiet(row)), true)
	check("layout.row_access", app.shelf._rows.all(func(row): return row.accessibility_name.contains(row.part.name)), true)
	await capture("layout_hangar")
	app.get_node("Frame").grab_focus()
	await press(KEY_ENTER)
	await click("Axes")
	check("layout.axes_off", app.studio.options.axes, false)
	await click("Axes")
	check("layout.axes_on", app.studio.options.axes, true)
	await click("Analysis")
	check("layout.estimates", app.popup.visible and app.popup.mode == "Analysis", true)
	await press(KEY_ESCAPE)
	check("layout.analysis_focus", root.gui_get_focus_owner() == app.get_node("Analysis"), true)
	await click("Browse/Sets")
	await press(KEY_ESCAPE)
	check("layout.sets_focus", root.gui_get_focus_owner() == app.get_node("Browse/Sets"), true)
	check("layout.unchanged", store.snapshot() == before, true)
	await text_in("Browse/Search", "sprit")
	var row: Button = app.get_node("Browse/Part0")
	row.grab_focus()
	await press(KEY_ENTER)
	check("layout.choose", app.shelf.picked, "sprit")
	check("layout.inspect", app.get_node("Browse/Details").is_visible_in_tree() and
		app.get_node("Browse/Pin").is_visible_in_tree(), true)
	_clear_area("placement")
	await capture("layout_selection")
	await click("Browse/Details")
	check("layout.specs", app.popup.visible and app.popup.mode == "Details", true)
	await click("Overlay/Close")
	check("layout.specs_focus", root.gui_get_focus_owner() == app.get_node("Browse/Details"), true)
	# Escape dismisses the ordinary placement preview, leaving the search
	# and the selected host intact. Pick a socket through the resized camera.
	app.get_node("Inspector/Attach").grab_focus()
	await press(KEY_ESCAPE)
	check("layout.cancel", app.inspector.choice.is_empty() and app.shelf.picked.is_empty()
		and app.ghosts.is_empty() and not row.chosen, true)
	check("layout.focus", root.gui_get_focus_owner() == row, true)
	check("layout.search", app.get_node("Browse/Search").text, "sprit")
	_clear_area("cancelled")
	var target: Vector2 = app.studio.project_mount(store.bench.selected, "starboard")
	check("layout.project", Rect2(Vector2.ZERO, app.studio.size).has_point(target), true)
	await _click_scene(target)
	check("layout.pick", app.inspector.port, "starboard")
	await _cancel_surface(false)
	await _cancel_surface(true)
	check("layout.preserve", store.snapshot() == before, true)
	await _cancel_mirror()
	await _matching_parts()
	await click("Horizontal")
	check("layout.aircraft", store.bench.bay, "horizontal")
	_clear_area("aircraft")
	await click("Fly")
	check("layout.launch", line.flights.size(), 1)
	print("DONE ", count)
	quit(1 if failed else 0)


func _click_scene(target: Vector2) -> void:
	for down in [true, false]:
		await _mouse(app.studio.global_position + target, down)


func _cancel_surface(hit: bool) -> void:
	var tag := "surface_hit" if hit else "surface_start"
	await click("Browse/Part0")
	await click("Inspector/Surface")
	if hit:
		await _click_scene(app.studio.project(store.bench.selected))
	check(tag + ".requested", app.inspector.port == "surface" and app.inspector.pick_surface, true)
	check(tag + ".normal", app.inspector.normal != Vector3.ZERO, hit)
	await press(KEY_ESCAPE)
	check(tag + ".cancel", not app.inspector.pick_surface and app.inspector.port != "surface"
		and app.inspector.normal == Vector3.ZERO and app.inspector.point == Vector3.ZERO, true)
	await click("Browse/Part0")
	check(tag + ".next", not app.inspector.choice.is_empty() and app.inspector.port != "surface"
		and not app.inspector.pick_surface, true)
	await press(KEY_ESCAPE)


func _cancel_mirror() -> void:
	var original: Dictionary = store.bench.snapshot()
	var count: int = store.bench.resolved().parts.size()
	await click("Browse/Part0")
	await click("Inspector/Side")
	await click("Inspector/Mirror")
	check("mirror.pair", app.ghosts.size(), 2)
	await press(KEY_ESCAPE)
	check("mirror.reset", app.inspector.symmetry, "single")
	var socket: Vector2 = app.studio.project_mount(store.bench.selected, "starboard")
	await _drag("Browse/Part0", app.studio.global_position + socket, "mirror")
	check("mirror.one", store.bench.resolved().parts.size(), count + 1)
	await click("Undo")
	check("mirror.undo", store.bench.snapshot() == original, true)


func _matching_parts() -> void:
	await text_in("Browse/Search", "drum")
	await click("Browse/Part0")
	await click("Inspector/Surface")
	await click("Inspector/Radial")
	await click("Browse/Details")
	await click("Overlay/Matching")
	check("matching.filter", app.inspector.choice.is_empty() and not app.shelf.results.is_empty(), true)
	check("matching.reset", not app.studio.options.surface and app.inspector.port != "surface"
		and app.inspector.symmetry == "single", true)
	check("matching.focus", root.gui_get_focus_owner() == app.get_node("Browse/Search"), true)
