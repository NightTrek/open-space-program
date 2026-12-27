extends "res://tests/program.gd"
## Exercise the production workshop, its live miniature and a separate tall
## plan. Test the rendered triangles without adding physics pick surfaces.
const Plan = preload("res://core/drafting/plan.gd")
var studio


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	count += 1
	failed = failed or not ok
	print("CASE ", JSON.stringify({"id": "HALL." + id, "actual": actual, "expected": expected, "ok": ok}))


func _crosses(node: Node3D, start: Vector3, finish: Vector3) -> bool:
	if not node.visible:
		return false
	if node is MeshInstance3D and node.mesh:
		var a := node.to_local(start)
		var b := node.to_local(finish)
		if node.get_aabb().intersects_segment(a, b) != null:
			var faces: PackedVector3Array = node.mesh.get_faces()
			for i in range(0, faces.size(), 3):
				if Geometry3D.segment_intersects_triangle(a, b, faces[i], faces[i + 1], faces[i + 2]) != null:
					return true
	for child in node.get_children():
		if child is Node3D and _crosses(child, start, finish):
			return true
	return false


func _passage(shell: Node3D) -> bool:
	for x in [-3.5, 0.25, 3.5]:
		for y in [0.25, 7.25, 13.25]:
			if _crosses(shell, shell.to_global(Vector3(x, y, -14.5)), shell.to_global(Vector3(x, y, -18.5))):
				return false
	return true


func _apron(shell: Node3D) -> bool:
	for z in [-20.0, -36.0]:
		var a := shell.to_global(Vector3(0.51, 0, z))
		var b := shell.to_global(Vector3(0.51, -1.5, z))
		if not _crosses(shell, a, b):
			return false
	return true


func _mouse(point: Vector2, key: MouseButton, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = key
	event.position = studio.global_position + point
	event.pressed = down
	root.push_input(event, true)


func _drag(delta: Vector2, key := MOUSE_BUTTON_LEFT) -> void:
	var start: Vector2 = studio.size / 3
	_mouse(start, key, true)
	var motion := InputEventMouseMotion.new()
	motion.position = studio.global_position + start + delta
	motion.relative = delta
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT if key == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT
	root.push_input(motion, true)
	_mouse(start + delta, key, false)
	await process_frame


func _opening() -> void:
	var shell: Node3D = studio.room.shell
	var env: Environment = studio.camera.environment
	check("passage", _passage(shell), true)
	check("apron", _apron(shell), true)
	check("sky", env.background_mode == Environment.BG_SKY and env.sky != null, true)
	for side in [-1, 1]:
		var inner := shell.to_global(Vector3(side * 14, 7.5, -14.5))
		var outer := shell.to_global(Vector3(side * 14, 7.5, -18.5))
		check("jamb." + str(side), _crosses(shell, inner, outer), true)
	check("guides", not studio.guides.mounts.is_empty() and studio.guides.axes.size() == 6, true)
	check("turntable", studio.room.pad.visible and studio.room.deck.visible and studio.room.crane.visible, true)
	await capture("hall_spire")
	await click("Nav/Centre")
	var thumb = app.get_node("Centre/Vertical").model
	check("thumbnail", thumb.is_visible_in_tree() and thumb.rig.actors.size() == 7, true)
	check("thumbnail.passage", _passage(thumb.room.shell), true)
	check("thumbnail.independent", thumb != studio and thumb.room != studio.room and not thumb.guides.visible, true)
	await capture("hall_thumbnail")
	await click("Centre/Vertical")
	check("return", app.page, "Workshop")
	await click("Workshop/Files")
	check("library", app.get_node("Workshop/Overlay").is_visible_in_tree(), true)
	await click("Workshop/Overlay/Close")


func _inspect() -> void:
	var eye: Transform3D = studio.camera.transform
	var point: Vector2 = studio.project(6)
	await _drag(Vector2(77, 19))
	check("orbit", studio.camera.basis != eye.basis and studio.project(6) != point, true)
	check("angle.pick", studio.hit_test(studio.project(6)).get("id"), 6)
	await capture("hall_angle")
	var turned: Transform3D = studio.camera.transform
	await _drag(Vector2(32, -13), MOUSE_BUTTON_RIGHT)
	check("pan", studio.camera.position != turned.origin and studio.camera.basis == turned.basis, true)
	var distance: float = studio.camera.position.distance_to(studio.rig.bounds.get_center())
	_mouse(point, MOUSE_BUTTON_WHEEL_UP, true)
	_mouse(point, MOUSE_BUTTON_WHEEL_UP, false)
	check("zoom", studio.camera.position.distance_to(studio.rig.bounds.get_center()) < distance, true)
	await click("Workshop/Frame")
	check("fit", studio.camera.transform == eye and studio.project(6) == point, true)
	var room = studio.room
	studio.axis_view(2, -1)
	check("rear", not room.walls[0].visible and room.walls[2].visible and not room.crane.visible, true)
	check("rear.apron", _apron(room.shell), false)
	check("rear.pick", studio.hit_test(studio.project(6)).get("id"), 6)
	studio.axis_view(1, -1)
	studio.zoom(0.5)
	check("below", not room.pad.visible and not room.deck.visible and not room.equipment.visible, true)
	check("below.apron", _apron(room.shell), false)
	studio.axis_view(1, 1)
	studio.zoom(0.5)
	check("above", not room.roof.visible and room.deck.visible and room.pad.visible, true)
	await click("Workshop/Frame")
	check("restored", room.walls[0].visible and room.roof.visible and room.crane.visible and room.equipment.visible, true)
	check("restored.apron", _apron(room.shell), true)


func _variants() -> void:
	var saved: Dictionary = app.session.library.bench.resolved()
	var environment: Environment = studio.camera.environment
	var pod: Vector2 = studio.project(1)
	_mouse(pod, MOUSE_BUTTON_LEFT, true)
	_mouse(pod, MOUSE_BUTTON_LEFT, false)
	await process_frame
	check("select", app.session.library.bench.selected, 1)
	check("unaltered", saved.parts == app.session.library.bench.resolved().parts, true)
	await click("Workshop/Horizontal")
	check("aircraft", studio.room == studio._rooms.horizontal[0] and studio.rig.actors.size() == 17, true)
	check("separate", not studio._rooms.vertical[0].visible and studio.camera.environment != environment, true)
	await capture("hall_aircraft")
	await click("Workshop/Vertical")
	check("vertical", studio.room.visible and studio.camera.environment == environment, true)
	await click("Nav/New")
	check("empty", studio.rig.actors.is_empty() and app.get_node("Workshop/Fly").disabled, true)
	check("empty.passage", _passage(studio.room.shell) and _apron(studio.room.shell), true)
	check("empty.pick", studio.hit_test(studio.size / 2), {})
	await capture("hall_empty")

	# Feed a separate, physically connected plan to the same read-only view.
	var bench: Dictionary = app.session.snapshot()
	var tower := Plan.new()
	tower.new_design("vertical", "Tank test")
	tower.place("pod")
	for i in 10:
		tower.place("drum", tower.selected)
	tower.place("kite", tower.selected)
	studio.present(tower.resolved(), tower.selected)
	studio.frame_all()
	check("tower", studio.rig.actors.size() == 12 and studio.room.shell.scale.y > 1.0, true)
	check("tower.passage", _passage(studio.room.shell) and _apron(studio.room.shell), true)
	var frame := Rect2(Vector2.ZERO, studio.size)
	check("tower.fit", studio.rig.actors.keys().all(func(id): return frame.has_point(studio.project(id))), true)
	check("tower.detached", app.session.snapshot() == bench, true)


func run() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = root.content_scale_size
		DirAccess.make_dir_recursive_absolute("res://reports")
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://hall-daylight.json"
	root.add_child(app)
	await process_frame
	studio = app.panels.Workshop.studio
	var initial: Dictionary = app.session.snapshot()
	check("start", [app.page, app.session.library.bench.title, studio.rig.actors.size()], ["Workshop", "Spire", 7])
	await _opening()
	await _inspect()
	check("browse", app.session.snapshot() == initial, true)
	await _variants()
	print("DONE ", count)
	quit(1 if failed else 0)
