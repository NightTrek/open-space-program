extends SceneTree

const Yard = preload("res://core/yard/yard.gd")
var failures := 0
var count := 0
const View = preload("res://client/yard/yard.gd")
var view: Control
var launches := []
var revisions := []


func check(id: String, actual: Variant, expected: Variant, tolerance := 0.0) -> void:
	var ok: bool = absf(actual - expected) <= tolerance if tolerance > 0 else actual == expected
	if not ok:
		failures += 1
	count += 1
	print("CASE ", JSON.stringify({"id": "YARD." + id, "ok": ok, "expected": expected,
		"actual": actual, "tolerance": tolerance}))


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var draft: Dictionary = Yard.default_design()
	var stats: Dictionary = Yard.stats(draft)
	check("default.wet", stats.wet_kg, 30400)
	check("default.dv", stats.delta_v_mps, 8580.418889265355, 1e-8)
	check("default.twr", stats.twr, 1.6842105263157894, 1e-10)
	check("default.dry", stats.dry_kg, 4700)
	check("default.fuel", stats.fuel_kg, 25700)
	check("default.ignition2", stats.stages[1].ignition_kg, 7400)
	check("default.burnout1", stats.stages[0].burnout_kg, 10400)
	check("default.burn1", stats.stages[0].burn_s, 400.0 / 3.0, 1e-10)
	check("default.burn2", stats.stages[1].burn_s, 190)
	check("default.staging", stats.stages[1].delta_v_mps, 5147.98112201784, 1e-8)
	var petrel := Yard.stats(Yard.preset(1))
	check("alternative.wet", petrel.wet_kg, 32800)
	check("alternative.dv", petrel.delta_v_mps, 8938.900009498, 1e-8)
	check("alternative.twr", petrel.twr, 1.5609756097561, 1e-10)
	check("alternative.third", petrel.stages[2].burnout_kg, 1500)
	blueprints(draft)
	await editor()
	print("DONE ", count)
	quit(1 if failures else 0)


func blueprints(draft: Dictionary) -> void:
	var model := Yard.new()
	var copy: Dictionary = JSON.parse_string(JSON.stringify(draft))
	check("restore.valid", model.load_design(copy), true)
	copy.stages[0].fuel_kg += 1
	check("restore.no_alias", model.draft.stages[0].fuel_kg, 20000)
	check("restore.stale_mass", model.load_design(copy), false)
	check("restore.preserved", model.draft.stages[0].fuel_kg, 20000)
	check("restore.future", Yard.valid(draft.merged({"schema": "yard/2"}, true)), false)
	check("restore.no_parts", Yard.valid(draft.merged({"stages": null}, true)), false)
	check("restore.no_mass", Yard.valid(draft.merged({"payload_kg": null}, true)), false)
	check("restore.unrecognized", Yard.valid(draft.merged({"cargo_id": "unobtainium"}, true)), false)
	for key in ["engine_id", "tank_id", "area_m2", "exhaust_mps", "thrust_n", "serial"]:
		var bad := draft.duplicate(true)
		bad.stages[0].erase(key)
		check("restore.missing." + key, Yard.valid(bad), false)
	var accepted := []
	for value in [true, null, {}, [5.0], "5", INF, NAN]:
		for field in ["schema", "cargo_id", "payload_kg", "parachute_area_m2", "stages",
				"engine_id", "tank_id", "serial", "fuel_kg", "dry_kg", "area_m2", "exhaust_mps", "thrust_n"]:
			var malformed := draft.duplicate(true)
			if malformed.has(field):
				malformed[field] = value
			else:
				malformed.stages[0][field] = value
			if Yard.valid(malformed):
				accepted.append(field)
	check("restore.malformed_types", accepted, [])
	var duplicate := draft.duplicate(true)
	duplicate.stages[1].serial = duplicate.stages[0].serial
	check("restore.duplicate", Yard.valid(duplicate), false)
	model.edit("Blank")
	check("empty.valid", Yard.valid(model.draft), true)
	check("empty.zero", Yard.stats(model.draft).delta_v_mps, 0)
	check("empty.removal", model.edit("RemoveStage"), false)
	model.edit("AddStage")
	model.edit("AddStage")
	check("build.from_scratch", model.draft.stages, draft.stages)
	var before := model.draft.duplicate(true)
	model.edit("NextPayload")
	var payload_change := model.draft.duplicate(true)
	model.edit("Earlier")
	check("reorder.serial", model.draft.stages[0].serial, before.stages[1].serial)
	model.edit("RemoveStage")
	model.edit("Undo")
	check("undo.selection", model.draft.stages[model.selected].serial, before.stages[1].serial)
	model.edit("Undo")
	check("undo.move", model.draft, payload_change)
	model.edit("Undo")
	check("undo.payload", model.draft, before)
	model.edit("Redo")
	check("redo.payload", model.draft, payload_change)
	model.edit("NextTank")
	check("redo.branch", model.can_edit("Redo"), false)
	var failures_in_catalogue := []
	for engine in Yard.ENGINES:
		for tank in Yard.TANKS:
			var candidate := draft.duplicate(true)
			candidate.stages = [Yard.make_stage(1, engine, tank)]
			var row: Dictionary = Yard.stats(candidate).stages[0]
			var stage: Dictionary = candidate.stages[0]
			var spent: float = row.burn_s * stage.thrust_n / stage.exhaust_mps
			if not Yard.valid(candidate) or absf(spent - stage.fuel_kg) > 1e-8:
				failures_in_catalogue.append([engine, tank])
	check("catalogue.mass_flow", failures_in_catalogue, [])


func click_at(point: Vector2) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.pressed = down
		root.push_input(event, true)
		await process_frame


func click(id: String) -> void:
	await click_at(view.get_node(id).get_global_rect().get_center())


func key(code: Key, ctrl := false) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.ctrl_pressed = ctrl
		event.pressed = down
		root.push_input(event, true)
		await process_frame


func layout_issue() -> String:
	var rect := Rect2(0, 72, 1280, 728)
	for child in view.get_children():
		if not child is Control or not child.visible:
			continue
		if not rect.encloses(child.get_rect()):
			return child.name + " outside assembly area"
		for other in view.get_children():
			if child != other and other is Control and other.visible and child.get_rect().intersects(other.get_rect()):
				return child.name + " overlaps " + other.name
	return ""


func editor() -> void:
	view = View.new()
	view.launch_requested.connect(func(data: Dictionary): launches.append(data))
	view.design_changed.connect(func(data: Dictionary): revisions.append(data))
	root.add_child(view)
	await process_frame
	await process_frame
	check("layout.start", layout_issue(), "")
	await click("Launch")
	check("launch.default", launches, [Yard.default_design()])
	await click("NextEngine")
	check("edit.engine", view.design().stages[0].engine_id, "anchor")
	check("edit.event", revisions.size(), 1)
	check("launch.frozen", launches[0].stages[0].engine_id, "towline")
	await click("NextTank")
	check("edit.tank", view.design().stages[0].fuel_kg, 30000)
	check("edit.event_snapshot", revisions[0].stages[0].fuel_kg, 20000)
	await click("NextPayload")
	check("edit.payload", view.design().payload_kg, 1200)
	await click("Undo")
	check("edit.undo", view.design().payload_kg, 900)
	await click("Redo")
	check("edit.redo", view.design().payload_kg, 1200)
	await click("Stage1")
	await click("PrevTank")
	check("edit.second", view.design().stages[1].tank_id, "flask")
	await click("Earlier")
	check("edit.order", view.design().stages[0].serial, 2)
	check("edit.weak_thrust", Yard.stats(view.design()).twr < 1 and not view.get_node("Launch").disabled, true)
	await click("Later")
	check("edit.move_back", view.design().stages[1].serial, 2)
	await click("Preset1")
	check("preset.three", view.design(), Yard.preset(1))
	await click("Spread")
	check("view.explode", view.get_node("Spread").text, "Join")
	await click("Launch")
	check("launch.alternative", launches[1], Yard.preset(1))
	await click("Blank")
	check("layout.empty", layout_issue(), "")
	check("edit.blank", view.design().stages, [])
	check("edit.no_engine", view.get_node("Launch").disabled, true)
	await click("Launch")
	check("launch.no_engine", launches.size(), 2)
	for i in 6:
		await click("AddStage")
	check("edit.six", view.design().stages.size(), 6)
	check("layout.long", layout_issue(), "")
	await click("PreviousPage")
	check("page.first", view.has_node("Stage0"), true)
	await click("NextPage")
	check("page.last", view.has_node("Stage5"), true)
	await click("RemoveStage")
	check("edit.remove", view.design().stages.size(), 5)
	await key(KEY_Z, true)
	check("keyboard.undo", view.design().stages.size(), 6)
	await key(KEY_Y, true)
	check("keyboard.redo", view.design().stages.size(), 5)
	await click("VehicleName")
	view.get_node("VehicleName").text = "Gannet"
	await key(KEY_ENTER)
	check("edit.rename", view.design().name, "Gannet")
	var restored: Dictionary = JSON.parse_string(JSON.stringify(view.design()))
	await click("Preset0")
	view.set_design(restored)
	check("reload.custom", view.design().name, "Gannet")
	check("reload.stages", view.design().stages.size(), 5)
	check("reload.undo_reset", view.get_node("Undo").disabled, true)
	restored.stages[0].dry_kg = 0
	check("reload.detached", view.design().stages[0].dry_kg, 3000)
	view.set_design(restored)
	check("reload.invalid", view.design().stages[0].dry_kg, 3000)
	await click("Preset0")
	await click("Spread")
	await process_frame
	await click_at(Vector2(586, 301))
	await click("NextEngine")
	check("edit.hull", view.design().stages[1].engine_id, "towline")
	view.queue_free()
	await process_frame
