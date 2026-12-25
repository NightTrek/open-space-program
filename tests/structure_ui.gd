extends "res://tests/program.gd"
## Real application journey. Select a socket, drag a ghost, edit linked
## fittings, break symmetry, verify undo, then reload the craft and fly.

const Yard = preload("res://core/yard/yard.gd")
const Assembly = preload("res://core/structures/assembly.gd")
var bay
var dock


func pointer(at: Vector2, down: bool) -> void:
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.position = at
	mouse.pressed = down
	root.push_input(mouse, true)


func tap(at: Vector2) -> void:
	pointer(at, true)
	pointer(at, false)
	await process_frame


func drag(at: Vector2, shift: Vector2) -> void:
	pointer(at, true)
	var event := InputEventMouseMotion.new()
	event.position = at + shift
	event.relative = shift
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(event, true)
	pointer(event.position, false)
	await process_frame


func select_control(id: String) -> void:
	var button: Button = dock.get_node_or_null(id)
	if not button or not button.is_visible_in_tree() or button.disabled:
		check("kit.unavailable." + id, false, true)
		return
	await tap(button.get_global_rect().get_center())


func enter(id: String, copy: String) -> void:
	var field: LineEdit = dock.get_node(id)
	await tap(field.get_global_rect().get_center())
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = KEY_A
		event.ctrl_pressed = true
		event.pressed = down
		root.push_input(event, true)
	for i in copy.length():
		for down in [true, false]:
			var event := InputEventKey.new()
			event.keycode = copy.unicode_at(i)
			event.unicode = event.keycode
			event.pressed = down
			root.push_input(event, true)
	await press(KEY_ENTER)


# Compare both sides of the launch stack away from text and control rings.
# Only a pair actually drawn at the predicted socket positions should pass.
func inspect_pair() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var before := Image.load_from_file("res://reports/structure_preview.png")
	var after := Image.load_from_file("res://reports/structure_pair.png")
	for index in 2:
		var part: Dictionary = bay.layout.hardware[index]
		var point: Vector2 = bay.camera.unproject_position(Vector3(part.x_m, part.y_m, part.z_m))
		var pixel := Vector2i(point + bay.global_position)
		var green := 0.0
		var steel := 0.0
		for i in range(-10, 11):
			for j in range(19, 34):
				var color := before.get_pixel(pixel.x + i, pixel.y - j)
				var fitted := after.get_pixel(pixel.x + i, pixel.y - j)
				green += color.g - color.r
				steel += fitted.g - fitted.r
		check("render.structure_fitting_%d" % index, green - steel > 0.15 * 21 * 15, true)


func mirrored() -> void:
	await click("Yard/Bay/Mounts")
	check("kit.open", bay.expanded and bay.fitting, true)
	await select_control("sprit")
	await select_control("mirror")
	check("kit.preview", dock.ghosts.size(), 2)
	check("kit.mirror_count", dock.get_node("Count").text, "2")
	check("kit.no_changes", app.world.draft.schema, "yard/1")
	await tap(bay.global_position + dock.socket_marks.middle)
	check("kit.socket", dock.socket, "middle")
	await drag(bay.global_position + dock.ghost_point(), Vector2(24, -23))
	check("kit.drag", absf(dock.ghosts[0].axial_offset_m) > 0.1, true)
	await enter("Angle", "90")
	await enter("Outset", "0.12")
	await enter("Slide", "0.0")
	check("kit.angle", is_equal_approx(dock.ghosts[0].angle_rad, PI / 2.0), true)
	check("kit.outset", is_equal_approx(dock.ghosts[0].stand_off_m, 0.12), true)
	await capture("structure_preview")
	await select_control("Apply")
	var stage: Dictionary = app.world.draft.stages[0]
	check("kit.install", stage.attachments.size(), 2)
	check("kit.balanced", Assembly.review(app.world.draft).stages[0].torque_nm < 0.000001, true)
	check("kit.integrated", is_equal_approx(bay.layout.wet_kg, Yard.stats(app.world.draft).wet_kg), true)
	await capture("structure_pair")
	inspect_pair()
	await select_control("CutOff")
	check("kit.burnout", dock.get_node("ReviewValue0").text, "10880.0 kg")
	check("kit.burnout_pure", app.world.draft.stages[0].fuel_kg, 23000)
	await select_control("Ignition")
	check("kit.ignition", dock.get_node("ReviewValue0").text, "33880.0 kg")
	await select_control("sprit")
	check("kit.noop", dock.ghosts.is_empty() and dock.get_node("Apply").disabled, true)
	await select_control("manta")
	check("kit.linked_preview", dock.ghosts.size(), 2)
	check("kit.no_commit", app.world.draft.stages[0].attachments[1].part_id, "sprit")
	await select_control("Apply")
	check("kit.changed", app.world.draft.stages[0].attachments[1].part_id, "manta")
	await select_control("Undo")
	check("kit.undo", app.world.draft.stages[0].attachments[0].part_id, "sprit")
	await select_control("Redo")
	check("kit.redo", app.world.draft.stages[0].attachments[0].part_id, "manta")
	await select_control("Undo")
	await click("Nav/Save")
	check("kit.save", FileAccess.file_exists(app.slot), true)


func individual() -> void:
	var part: Dictionary = bay.layout.hardware[1]
	var point: Vector2 = bay.camera.unproject_position(Vector3(part.x_m, part.y_m, part.z_m))
	await tap(bay.global_position + point)
	check("kit.pick", dock.selected_id, part.id)
	await select_control("Unlink")
	check("kit.free", app.world.draft.stages[0].attachments[1].link, 0)
	await select_control("weight")
	await enter("Slide", "-0.35")
	await select_control("Apply")
	var children: Array = app.world.draft.stages[0].attachments
	check("kit.only_one", [children[0].part_id, children[1].part_id], ["sprit", "weight"])
	check("kit.shift", is_equal_approx(children[1].axial_offset_m, -0.35), true)
	check("kit.torque", bay.layout.review.stages[0].torque_nm > 0.0, true)
	await capture("structure_asymmetric")
	await select_control("Clone")
	check("kit.copy", dock.ghosts.size() == 1 and dock.ghosts[0].part_id == "weight", true)
	await select_control("New")
	check("kit.single_count", dock.get_node("Count").text, "1")
	await select_control("radio")
	await select_control("radial")
	await select_control("upper")
	await enter("Count", "0")
	check("kit.invalid_count", dock.ghosts.is_empty() and dock.get_node("Apply").disabled, true)
	check("kit.nothing_created", app.world.draft.stages[0].attachments.size(), 2)
	await enter("Count", "5")
	check("kit.ring_preview", dock.ghosts.size(), 5)
	await select_control("Apply")
	check("kit.ring", app.world.draft.stages[0].attachments.size(), 7)
	await capture("structure_ring")
	await select_control("Remove")
	check("kit.remove_linked", app.world.draft.stages[0].attachments.size(), 2)
	await select_control("Undo")
	check("kit.restore_linked", app.world.draft.stages[0].attachments.size(), 7)


func launch() -> void:
	await click("Nav/Restore")
	await click("Nav/Yard")
	check("kit.read", app.world.draft.stages[0].attachments.size(), 2)
	check("kit.geometry", bay.layout.hardware.size(), 2)
	await capture("structure_yard")
	var part: Dictionary = bay.layout.hardware[0]
	var point: Vector2 = bay.camera.unproject_position(Vector3(part.x_m, part.y_m, part.z_m))
	await tap(bay.global_position + point)
	check("kit.compact_pick", dock.selected_id == part.id and bay.fitting, true)
	await select_control("upper")
	check("kit.edit_reloaded_pair", dock.ghosts.size(), 2)
	await click("Yard/Bay/Expand")
	check("kit.dismissed", app.world.draft.stages[0].attachments[0].socket, "middle")
	check("kit.exit", not bay.expanded and not bay.fitting, true)
	await click("Yard/Launch")
	check("kit.launch", app.world.active() != null and app.page == "Flight", true)
	if not app.world.active():
		return
	await click("Flight/Jump")
	var state: Dictionary = app.world.active().state
	check("kit.orbit", state.phase, "orbit")
	check("kit.release", is_equal_approx(state.dropped_kg, 3480.0), true)
	check("kit.manifest", app.world.design().stages[0].attachments.size(), 2)


func run() -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://test-structures.json"
	root.add_child(app)
	await process_frame
	await click("Nav/Yard")
	bay = app.get_node("Yard/Bay")
	if not bay.has_node("Mounts"):
		check("kit.control", false, true)
		quit(1)
		return
	dock = bay.get_node("Fittings")
	await mirrored()
	await individual()
	await launch()
	print("DONE ", count)
	quit(1 if failed else 0)
