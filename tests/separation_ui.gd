extends SceneTree
## Drive the full separation page with real input and the fleet command API.

const Yard = preload("res://core/yard/yard.gd")
const Fleet = preload("res://core/program/fleet.gd")
const Desk = preload("res://client/separation/panel.gd")
var world := Fleet.new()
var checks := 0
var failures := 0
var panel
var back := false


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	checks += 1
	failures += int(not ok)
	print("CASE ", JSON.stringify({"id": "RELEASE." + id, "ok": ok, "actual": actual, "expected": expected,
		"tolerance": 0.0}))


func _initialize() -> void:
	run.call_deferred()


func _command(key: String, value: float) -> void:
	if not world.command(key, value):
		check("rejected." + key, false, true)
	panel.present(world.active())


func _advance(seconds: float) -> void:
	world.advance(seconds)
	panel.present(world.active())


func tap(at: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	for down in [true, false]:
		var mouse := InputEventMouseButton.new()
		mouse.button_index = button
		mouse.position = at
		mouse.pressed = down
		root.push_input(mouse, true)
	await process_frame


func click(key: String) -> void:
	var b: Button = panel.get_node_or_null(key)
	if not b or not b.is_visible_in_tree() or b.disabled:
		check("unavailable." + key, false, true)
		return
	await tap(b.get_global_rect().get_center())


func capture(id: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute("res://reports")
	check("capture." + id, frame.save_png("res://reports/separation_" + id + ".png"), OK)
	var bright := 0
	var dark := 0
	var warm := 0
	for x in range(365, 900, 3):
		for y in range(163, 598, 3):
			var c := frame.get_pixel(x, y)
			bright += int(c.get_luminance() > 0.61)
			dark += int(c.get_luminance() < 0.34)
			warm += int(c.r > 0.55 and c.g < 0.73 * c.r and c.b < 0.58 * c.r)
	check("light." + id, bright > 20 and dark > 20, true)
	check("warm." + id, warm > 4, true)


func run() -> void:
	var yard := Yard.new()
	yard.mount({"part_id": "sprit", "socket": "lower", "symmetry": "mirror", "stand_off_m": 0.21})
	world.draft = yard.draft.duplicate(true)
	check("assemble", world.add(world.draft), true)
	panel = Desk.new()
	root.add_child(panel)
	panel.command_requested.connect(_command)
	panel.advance.connect(_advance)
	panel.flight.connect(func(): back = true)
	panel.present(world.active())
	await process_frame
	var view = panel.art
	check("geometry", view.rig.kits.size(), 2)
	check("nozzles", view.rig.jets.size(), 5 + 1)
	await capture("deck")
	world.command("launch")
	_advance(8.0)
	check("jets", view.rig.jets.filter(func(j): return j.node.is_visible_in_tree()).size(), 5)
	await capture("climb")
	_advance(72.0)
	await tap(panel.point(2))
	check("pick", panel.selected_id, 2)
	await click("Linked")
	await click("Queue")
	check("queued", world.active().state.release_queue.size(), 1)
	check("pure", world.active().state.fragments.size(), 0)
	await capture("armed")
	await click("Fire")
	check("pair", world.active().state.fragments.size(), 2)
	check("camera", panel.tracking, false)
	check("queue_done", world.active().state.release_queue.is_empty(), true)
	await click("Advance1")
	var left: Node3D = view.rig.kits[2].node
	var right: Node3D = view.rig.kits[1].node
	check("diverging", right.global_position.distance_to(left.global_position) > 8.0, true)
	for id in [1, 2]:
		check("framed.%d" % id, Rect2(300, 127, 650, 540).has_point(panel.point(id)), true)
	check("unpowered", view.rig.jets.filter(func(j): return j.node.is_visible_in_tree()).size(), 3)
	await capture("split")
	await click("Track")
	check("follow", view.tracker.id, 1)
	var before: Vector3 = view.camera.position
	await tap(Vector2(640, 345), MOUSE_BUTTON_WHEEL_UP)
	check("zoom", view.camera.position.length() < before.length(), true)
	await click("NextFragment")
	check("cycle", view.tracker.id, 2)
	await click("Canopy")
	check("cut", world.active().state.fragments[1].armed, false)
	await click("Canopy")
	check("armed", world.active().state.fragments[1].armed, true)
	await click("Advance300")
	check("descent", world.active().state.fragments[1].phase, "descent")
	check("canopy", view.tracker._canopy.is_visible_in_tree(), true)
	await capture("canopy")
	var copy := Fleet.new()
	check("resume", copy.restore(JSON.parse_string(JSON.stringify(world.snapshot(), "", true, true))), true)
	world = copy
	panel.present(world.active())
	await click("Advance1000")
	check("touchdown", world.active().state.fragments[0].phase, "landed")
	check("safe", world.active().state.fragments[1].phase, "landed")
	check("retained", world.active().state.phase, "orbit")
	if not panel.tracking:
		await click("Track")
	await capture("ocean")
	await click("Track")
	check("return", view.tracker.id, 0)
	check("upper", view.stages[1].is_visible_in_tree(), true)
	await click("Flight")
	check("back", back, true)
	print("DONE ", checks)
	quit(1 if failures else 0)
