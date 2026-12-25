extends SceneTree
## Exercise the same 3D geometry used by the assembly studios and open flight.

const Catalog = preload("res://core/parts/catalog.gd")
const Assets = preload("res://client/studios/assets.gd")
const Studio = preload("res://client/studios/view.gd")
var checks := 0
var failures := 0
var view
var picked := 0
var socket := []
var anchor := {}


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	checks += 1
	failures += int(not ok)
	print("CASE ", JSON.stringify({"id": "STUDIO." + id, "ok": ok, "actual": actual, "expected": expected,
		"tolerance": 0.0}))


func geometry() -> void:
	var assets := Assets.new()
	var missing := []
	var malformed := []
	var seen := {}
	var vertices := 0
	for part in Catalog.all().values():
		var model := assets.make(part)
		if not model or not model.mesh or not model.material_override:
			missing.append(part.id)
			continue
		var bounds := model.mesh.get_aabb()
		var count: int = model.mesh.surface_get_array_len(0)
		vertices += count
		if not bounds.get_center().is_zero_approx() or not bounds.size.is_equal_approx(part.size_m) or count < 60:
			malformed.append(part.id)
		seen[part.shape] = true
		model.free()
	check("catalog.coverage", missing, [])
	check("catalog.extents", malformed, [])
	check("catalog.families", seen.has("engine") and seen.has("fin") and seen.has("gear"), true)
	print("STUDIO assets ", Catalog.all().size(), " families ", seen.size(), " vertices ", vertices)
	var first := assets.make(Catalog.get_part("swift_engine"))
	var second := assets.make(Catalog.get_part("swift_engine"))
	check("catalog.cache", first != second and first.mesh == second.mesh, true)
	first.free()
	second.free()


func piece(id: int, code: String, parent: int, pos: Vector3, basis := Basis.IDENTITY) -> Dictionary:
	return {"id": id, "part_id": code, "parent": parent, "transform": Transform3D(basis, pos),
		"fill": 1.0, "enabled": true, "stage": 0}


func rocket() -> Dictionary:
	var items := []
	var y := 0.0
	for code in ["towline", "cask", "scarf_160_320", "split_160", "kite", "quay_long", "pod", "veil_400"]:
		var id := items.size() + 1
		var length: float = Catalog.get_part(code).length_m
		items.append(piece(id, code, id - 1, Vector3.UP * (y + 0.5 * length)))
		y += length
	for side in [1.0, -1.0]:
		items.append(piece(items.size() + 1, "dory", 2, Vector3(2.24 * side, 3.86, 0.0)))
	return {"name": "Tern", "bay": "vertical", "parts": items}


func swift() -> Dictionary:
	var items := [piece(1, "swift_fuselage", 0, Vector3.ZERO),
		piece(2, "swift_cockpit", 1, Vector3.UP * 3.25),
		piece(3, "swift_engine", 1, Vector3.DOWN * 3.0),
		piece(4, "swift_fin", 3, Vector3(0, -2.94, 1.59)),
		piece(5, "swift_gear", 2, Vector3(0, 2.4, -1.25))]
	for side in [1, -1]:
		var start := items.size() + 1
		var angle := Basis.IDENTITY if side == 1 else Basis(Vector3.UP, PI)
		items.append(piece(start, "swift_wing", 1, Vector3(side * 3.76, 0.0, -0.07), angle))
		items.append(piece(start + 1, "swift_tail", 3, Vector3(side * 1.96, -3.1, 0.15), angle))
		items.append(piece(start + 2, "swift_flap", start, Vector3(side * 2.02, -1.71, -0.1), angle))
		items.append(piece(start + 3, "swift_aileron", start, Vector3(side * 4.65, -1.73, -0.1), angle))
		items.append(piece(start + 4, "swift_intake", 1, Vector3(side * 0.94, 0.93, -0.16)))
		items.append(piece(start + 5, "swift_gear", start, Vector3(side * 2.35, -0.65, -1.25)))
	return {"name": "Swift", "bay": "horizontal", "parts": items}


func _initialize() -> void:
	run.call_deferred()


func button(point: Vector2, key: MouseButton, down: bool, twice := false) -> void:
	var mouse := InputEventMouseButton.new()
	mouse.position = view.global_position + point
	mouse.button_index = key
	mouse.pressed = down
	mouse.double_click = twice
	root.push_input(mouse, true)


func click(point: Vector2, key := MOUSE_BUTTON_LEFT, twice := false) -> void:
	button(point, key, true, twice)
	button(point, key, false)
	await process_frame


func drag(point: Vector2, by: Vector2, key := MOUSE_BUTTON_LEFT, shift := false) -> void:
	button(point,key,true)
	var mouse := InputEventMouseMotion.new()
	mouse.position = view.global_position + point + by
	mouse.relative = by
	mouse.shift_pressed = shift
	mouse.button_mask = MOUSE_BUTTON_MASK_LEFT if key == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT
	root.push_input(mouse,true)
	button(point+by,key,false)
	await process_frame


func capture(tag: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute("res://reports")
	var rect := Rect2i(view.get_global_rect())
	var crop := frame.get_region(rect)
	check("capture." + tag, crop.save_png("res://reports/studios_" + tag + ".png"), OK)
	var light := 0
	var dark := 0
	var painted := 0
	for x in range(rect.size.x / 5, rect.size.x * 4 / 5, 3):
		for y in range(rect.size.y / 5, rect.size.y * 4 / 5, 3):
			var c := crop.get_pixel(x,y)
			light += int(c.get_luminance() > 0.59)
			dark += int(c.get_luminance() < 0.34)
			painted += int(c.r > 0.52 and c.g < 0.83*c.r and c.b < 0.67*c.r)
	check("contrast." + tag, light > 16 and dark > 16, true)
	check("detail." + tag, painted > 4, true)


func visible_parts() -> bool:
	var viewport := Rect2(Vector2.ZERO,view.size).grow(-2)
	for id in view.rig.actors:
		if not viewport.has_point(view.project(id)):
			return false
	return true


func launch_tower() -> void:
	var plan := rocket()
	var original := plan.duplicate(true)
	var opts := {"mounts":true, "linked":[9,10]}
	view.present(plan, 2, [], opts)
	await process_frame
	check("tower.count", view.rig.actors.size(), plan.parts.size())
	check("tower.upright", view.project(8).y < view.project(2).y, true)
	check("tower.framed", visible_parts(), true)
	check("tower.links", view.rig.actors[9].material_override == view.rig.actors[10].material_override, true)
	check("tower.highlights", view.rig.actors[9].material_override != view.rig.actors[3].material_override, true)
	check("tower.sockets", view.guides.mounts.size(), Catalog.get_part("cask").mounts.size())
	await capture("tower")
	var at: Vector2 = view.project_mount(2, "starboard")
	await click(at)
	check("pick.mount", socket, [2, "starboard"])
	await click(view.project(7))
	check("pick.pod", picked, 7)
	var old := picked
	view.present(plan, 7, [], {"surface":true})
	await click(view.project(2))
	check("pick.surface", anchor.get("id"), 2)
	check("pick.no_select", picked, old)
	if not anchor.is_empty():
		var normal: Vector3 = anchor.normal
		var point: Vector3 = anchor.point
		check("pick.normal", normal.is_normalized() and normal.dot(point) > 0, true)
		check("pick.local", view.rig.actors[2].get_aabb().grow(0.001).has_point(point), true)
	var ghost := piece(11,"dory",2,Vector3(0,4.35,2.38))
	view.present(plan, 2, [ghost], opts)
	check("preview.ghost", view.rig.ghosts.size(), 1)
	var preview_mesh: Mesh = view.rig.ghosts[0].mesh
	check("preview.reuse", preview_mesh == view.rig.actors[9].mesh, true)
	var first: Vector3 = view.rig.ghosts[0].position
	ghost.transform.origin.x += 0.71
	view.present(plan, 2, [ghost], opts)
	check("preview.move", view.rig.ghosts[0].position.distance_to(first) > 0.7, true)
	check("preview.live", view.rig.ghosts[0].mesh == preview_mesh, true)
	await capture("preview")
	view.present(plan, 1, [], {"exploded":0.84})
	check("preview.clear", view.rig.ghosts.is_empty(), true)
	check("preview.gap", view.rig.actors[2].position.distance_to(view.rig.actors[1].position)
		> plan.parts[1].transform.origin.distance_to(plan.parts[0].transform.origin)+0.8, true)
	check("preview.pure", plan == original, true)
	var eye: Transform3D = view.camera.transform
	await drag(Vector2(366,284), Vector2(63,-18))
	check("camera.rotate", eye.basis != view.camera.basis, true)
	check("camera.drag_intent", picked, old)
	eye = view.camera.transform
	await drag(Vector2(284,257), Vector2(32,-61), MOUSE_BUTTON_RIGHT)
	check("camera.pan", view.camera.position.distance_to(eye.origin)>0.1 and view.camera.basis==eye.basis, true)
	eye = view.camera.transform
	await drag(Vector2(284,257), Vector2(-60,12), MOUSE_BUTTON_LEFT, true)
	check("camera.turn", view.camera.position.distance_to(eye.origin)<0.0001 and view.camera.basis!=eye.basis, true)
	await click(Vector2(380,281), MOUSE_BUTTON_LEFT, true)
	check("camera.home", view._pan.is_zero_approx(), true)
	var distance: float = view.camera.position.distance_to(view._target)
	await click(Vector2(380,281), MOUSE_BUTTON_WHEEL_UP)
	check("camera.dolly", view.camera.position.distance_to(view._target)<distance, true)
	view.present(plan,1,[],{"isolate":1})
	view.focus_part(1)
	view.orbit(47,-52)
	check("camera.isolate", not view.rig.actors[2].visible and view.rig.actors[1].visible, true)
	await capture("engine")
	var stack := {"name":"Hatch test","bay":"vertical","parts":[piece(1,"drum",0,Vector3.ZERO),
		piece(2,"keel_160",1, Vector3.UP*2.7)]}
	view.present(stack, 2)
	view.frame_all()
	var up := Vector2.ZERO
	for axis in view.guides.axes:
		if axis.index == 1 and axis.signum == 1:
			up = axis.pixel
	await click(up)
	check("camera.compass", view.camera.basis.z.dot(Vector3.UP)>0.999, true)
	await click(view.project(2))
	check("pick.bore", picked, 1)


func air_shop() -> void:
	var aircraft := swift()
	view.present(aircraft, 1, [], {"mounts":true})
	view.size = Vector2(1152,704)
	view.position = Vector2(64,48)
	await process_frame
	check("air.rotation", view.rig.basis_hall.y.is_equal_approx(Vector3.FORWARD), true)
	check("air.nose", view.rig.actors[2].global_position.z < view.rig.actors[3].global_position.z, true)
	check("air.brace", view.rig.actors[11].has_node("Braces"), true)
	check("air.framed", visible_parts(), true)
	check("air.other_room", not view._rooms.vertical[0].visible and view._rooms.horizontal[0].visible, true)
	check("air.resize", view.camera.get_viewport().size, Vector2i(1152,704))
	await capture("runway")
	await click(view.project(6))
	check("air.wing", picked, 6)
	var wing: Node3D = view.rig.actors[6]
	view.present(aircraft,6)
	check("air.reuse", wing == view.rig.actors[6], true)
	var side: Vector2 = view.project(6)
	await drag(Vector2(389,345), Vector2(376,-16))
	check("air.orbit", side.distance_to(view.project(6))>125, true)
	await capture("tail")
	view.axis_view(2, 1)
	check("air.overhead", view.camera.basis.z.dot(Vector3.UP)>0.999, true)
	check("air.cutaway", not view.room.roof.visible, true)
	check("air.plan", visible_parts(), true)
	await capture("overhead")
	view.present({"bay":"vertical","name":"Blank","parts":[]},0)
	check("blank.empty", view.rig.actors.is_empty() and view.rig.ghosts.is_empty(),true)
	check("blank.fit", view.camera.transform.is_finite(), true)
	check("blank.unknown", view.hit_test(view.size*0.5).is_empty(), true)
	var root_ghost := piece(1,"icefield_long",0,Vector3.ZERO)
	view.present({"bay":"vertical","name":"Blank","parts":[]},0,[root_ghost])
	var actor: MeshInstance3D = view.rig.ghosts[0]
	var envelope := actor.global_transform * actor.get_aabb()
	check("blank.preview_floor", absf(envelope.position.y)<0.001, true)
	var ends_visible := true
	for i in 8:
		var p := envelope.get_endpoint(i)
		if view.camera.is_position_behind(p) or not Rect2(Vector2.ZERO,view.size).has_point(view.camera.unproject_position(p)):
			ends_visible = false
	check("blank.preview_fit", ends_visible, true)


func run() -> void:
	geometry()
	view = Studio.new()
	view.size = Vector2(610,600)
	view.position = Vector2(328,100)
	view.selected_part.connect(func(id): picked = id)
	view.selected_mount.connect(func(id,key): socket = [id,key])
	view.selected_surface.connect(func(id,p,n): anchor = {"id":id,"point":p,"normal":n})
	root.add_child(view)
	await launch_tower()
	await air_shop()
	print("DONE ", checks)
	quit(1 if failures else 0)
