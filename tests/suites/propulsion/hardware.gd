extends "res://tests/sandbox_day.gd"
## Find sets in both bays, inspect their actual geometry and read a shared
## jet supply in flight. Drive the native selection popups by key.
const OVERLAY := "Workshop/Overlay/"


func _filter(name: String, value: String) -> void:
	var field: OptionButton = app.get_node(OVERLAY + name)
	var label := name + "." + value.to_snake_case().replace(" ", "_")
	var popup := field.get_popup()
	var index := -1
	for i in field.item_count:
		if field.get_item_text(i) == value:
			index = i
	check("sets.option." + label, index >= 0, true)
	if index < 0:
		return
	await click(OVERLAY + name)
	check("sets.popup." + label, popup.visible, true)
	for i in field.item_count:
		if popup.get_focused_item() == index:
			break
		await press(KEY_DOWN)
	await press(KEY_ENTER)
	await process_frame
	var updated: OptionButton = app.get_node(OVERLAY + name)
	check("sets.selected." + label, updated.get_item_text(updated.selected), value)


func _gesture(model: Control, button: MouseButton, delta := Vector2.ZERO) -> void:
	var pos := model.get_global_rect().get_center()
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = button
		event.position = pos
		event.pressed = down
		root.push_input(event, true)
		await process_frame
		if down and not delta.is_zero_approx():
			var motion := InputEventMouseMotion.new()
			pos += delta
			motion.position = pos
			motion.relative = delta
			root.push_input(motion, true)
			await process_frame


func _manipulate(model) -> void:
	var pose: Transform3D = model.camera.transform
	var angle: float = model.camera.fov
	await _gesture(model, MOUSE_BUTTON_LEFT, Vector2(32, -40))
	check("model.rotate", model.camera.transform.basis != pose.basis, true)
	pose = model.camera.transform
	await _gesture(model, MOUSE_BUTTON_RIGHT, Vector2(18, 30))
	check("model.pan", model.camera.transform.origin != pose.origin and
		model.camera.basis.is_equal_approx(pose.basis), true)
	await _gesture(model, MOUSE_BUTTON_WHEEL_UP)
	check("model.zoom", model.camera.fov < angle, true)
	await _gesture(model, MOUSE_BUTTON_WHEEL_DOWN)
	check("model.unzoom", is_equal_approx(model.camera.fov, angle), true)
	await click(OVERLAY + "Mount")
	check("model.mount", model.camera.position.y > 0.0, true)
	await click(OVERLAY + "Side")
	check("model.side", is_zero_approx(model.camera.position.y), true)


func _in_frame(model) -> bool:
	var points: PackedVector3Array = model.actor.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for point in points:
		if not model.camera.is_position_in_frustum(model.actor.to_global(point)):
			return false
	return true


func _model(code: String, tag: String) -> void:
	var before: Dictionary = app.session.library.bench.snapshot()
	await click("Workshop/Browse/Details")
	await click(OVERLAY + "Inspect3D")
	if not app.has_node(OVERLAY + "Model"):
		return
	var model = app.get_node(OVERLAY + "Model")
	check(tag + ".mesh", model.actor.mesh.resource_name, code)
	var shared = app.panels.Workshop.studio.rig.library.mesh_for(app.panels.Workshop.popup.record)
	check(tag + ".cached", model.actor.mesh == shared, true)
	check(tag + ".smooth", model.camera.get_viewport().msaa_3d != Viewport.MSAA_DISABLED, true)
	var initial: Transform3D = model.camera.transform
	await capture(tag)
	if DisplayServer.get_name() != "headless":
		var frame: Image = model.texture.get_image()
		var lit := false
		for i in range(frame.get_width() / 4, frame.get_width() * 3 / 4):
			if frame.get_pixel(i, frame.get_height() / 2).get_luminance() > 0.3:
				lit = true
				break
		check(tag + ".hardware_visible", lit, true)
	if tag == "cryo_sundew":
		await _manipulate(model)
	if tag in ["cryo_hydrogen", "cryo_booster"]:
		# Looking straight up a long body puts its rim much closer than
		# its centre. Drag to this angle without touching the zoom wheel.
		await _gesture(model, MOUSE_BUTTON_LEFT, Vector2(0, -150))
		check(tag + ".end_on", is_equal_approx(model.camera.basis.z.y, -1.0), true)
		check(tag + ".complete_rim", _in_frame(model), true)
	await click(OVERLAY + "Outlet")
	check(tag + ".angle", model.camera.transform != initial, true)
	if tag == "cryo_sundew":
		await capture("cryo_throat")
	await click(OVERLAY + "Fit")
	check(tag + ".fit", model.camera.transform == initial, true)
	if tag != "cryo_thruster":
		await click(OVERLAY + "Back")
		check(tag + ".details", app.panels.Workshop.popup.mode, "Details")
	await click(OVERLAY + "Close")
	check(tag + ".released", not app.has_node(OVERLAY + "Model"), true)
	check(tag + ".unchanged", before == app.session.library.bench.snapshot(), true)


func _aircraft() -> void:
	var bench = app.panels.Workshop
	await click("Workshop/Horizontal")
	await click("Nav/New")
	check("sets.aircraft", app.session.library.bench.bay, "horizontal")
	await click("Workshop/Browse/Sets")
	check("sets.hydrogen", bench.popup.has_node("sundew_225"), true)
	check("sets.methane", bench.popup.has_node("juniper_320"), true)
	if failed:
		return
	check("sets.deck", bench.popup.get_node("juniper_320").text, "783.6")
	await click(OVERLAY + "VacuumThrust")
	check("sets.thrust", bench.popup.get_node("juniper_320").text, "864.0")
	await click(OVERLAY + "VacuumIsp")
	check("sets.isp", bench.popup.get_node("sundew_225").text, "458.9")
	await capture("cryo_sets")
	await _filter("SetFuel", "Hydrogen")
	await _filter("SetOxidizer", "Nitrous oxide")
	check("sets.empty", not bench.popup.has_node("sundew_225") and not bench.popup.has_node("bellvine_125"), true)
	await click(OVERLAY + "ResetSets")
	check("sets.reset", bench.popup.has_node("sundew_225") and bench.popup.has_node("bellvine_125"), true)
	await _filter("SetOxidizer", "Oxygen")
	check("sets.oxidizer", not bench.popup.has_node("bellvine_125") and bench.popup.has_node("highwind_160"), true)
	await _filter("SetMount", "3.20 m")
	check("sets.diameter", not bench.popup.has_node("sundew_225") and bench.popup.has_node("sundew_320"), true)
	await _filter("SetFuel", "Methane")
	check("sets.methane_only", not bench.popup.has_node("sundew_320") and bench.popup.has_node("juniper_320"), true)
	if failed:
		return
	await click(OVERLAY + "juniper_320")
	check("sets.matched", bench.shelf.results.map(func(p): return p.id), ["methane_320", "oxygen_320", "juniper_320"])
	check("sets.no_attach", app.session.library.bench.selected, 0)
	await capture("cryo_matched")
	await click("Workshop/Browse/Part0")
	await _model("methane_320", "cryo_methane")
	await click("Workshop/Browse/Part1")
	await _model("oxygen_320", "cryo_oxygen")
	await click("Workshop/Browse/Part2")
	await _model("juniper_320", "cryo_juniper")
	await click("Workshop/Browse/Part1")
	await click("Workshop/Browse/Details")
	await click(OVERLAY + "Matching")
	check("sets.oxygen", bench.shelf.results.size() > 5 and bench.shelf.results.all(
		func(p): return p.engine.get("feeds", {}).has("oxygen")), true)


func _vertical() -> void:
	var bench = app.panels.Workshop
	await click("Workshop/Vertical")
	if not await _pick_part("sundew_225"):
		return
	await _model("sundew_225", "cryo_sundew")
	await click("Workshop/Browse/Details")
	await click(OVERLAY + "Matching")
	check("sets.from_motor", bench.shelf.results.map(func(p): return p.id), ["hydrogen_225", "oxygen_225", "sundew_225"])
	await click("Workshop/Browse/Part0")
	await _model("hydrogen_225", "cryo_hydrogen")
	await click("Workshop/Browse/Details")
	await click(OVERLAY + "Matching")
	check("sets.from_tank", bench.shelf.results.size() == 5 and bench.shelf.results.all(
		func(p): return p.family == "Sundew"), true)
	await click("Workshop/Browse/ClearFilters")
	if await _pick_part("krill"):
		await _model("krill", "cryo_thruster")


func _stores() -> void:
	var shelf = app.panels.Workshop.shelf
	if not await _pick_part("krill"):
		return
	await click("Workshop/Browse/Details")
	await click(OVERLAY + "Matching")
	check("sets.mono", shelf.results.size() == 8 and shelf.results.all(
		func(p): return p.shape == "sphere" and p.propellant == "mono"), true)
	if failed:
		return
	await click("Workshop/Browse/Part0")
	await _model("droplet_18", "cryo_sphere")
	await click("Workshop/Browse/Details")
	await click(OVERLAY + "Matching")
	check("sets.steering", shelf.results.size() == 7 and shelf.results.all(
		func(p): return p.shape == "thruster"), true)
	await click("Workshop/Browse/ClearFilters")
	if not await _pick_part("beacon"):
		return
	await click("Workshop/Browse/Details")
	await click(OVERLAY + "Matching")
	check("sets.sealed", shelf.results.any(func(p): return p.id == "floe_long") and
		shelf.results.all(func(p): return p.propellant == "hydrolox" and p.shape == "tank"), true)
	await click("Workshop/Browse/ClearFilters")
	if await _pick_part("spur"):
		await click("Workshop/Browse/Details")
		check("sets.solid", app.has_node(OVERLAY + "Matching"), false)
		await click(OVERLAY + "Close")
		await _model("spur", "cryo_booster")
	# Liquid boosters can use other tanks in the same region. An airframe
	# reservoir can feed a jet even though it lives under Fuselages.
	for pair in [["flask", "skiff"], ["brooks_short", "ketch"], ["swift_fuselage", "swift_engine"]]:
		for i in 2:
			await click("Workshop/Browse/ClearFilters")
			if not await _pick_part(pair[i]):
				return
			await click("Workshop/Browse/Details")
			await click(OVERLAY + "Matching")
			if failed:
				return
			check("sets.link." + pair[i], shelf.results.any(func(p): return p.id == pair[1 - i])
				and shelf.results.all(func(p): return not p.engine.is_empty() if i == 0 else p.fuel_kg > 0.0), true)


func _shared_jets() -> void:
	# Plover has four Darter and four Minnow jets on one reservoir. The
	# planner selects valves. The stage budget fires the whole set at once.
	await click("Workshop/Fly")
	line = app.session.line
	await click("Range/Flights")
	await click("Range/Report/Rehearse")
	await click("Range/Docking/Pairing/Confirm")
	await click("Range/Docking/Flight/Console/Return")
	await click("Range/Flights")
	await click("Range/Report/End")
	if failed:
		return
	var before := line.snapshot()
	check("jets.active", line.active().propellants().engines.size(), 8)
	await click("Range/Measure")
	await click("Range/Report/Propellants")
	await click("Range/Report/Mixtures/Vacuum")
	var card: Control = app.get_node_or_null("Range/Report/Mixtures/Budget")
	check("jets.card", card != null and card.is_visible_in_tree(), true)
	if not card:
		return
	await process_frame
	check("jets.usable", card.get_node("Usable").text, "283.00 kg")
	check("jets.trapped", card.get_node("Trapped").text, "0.00 kg")
	check("jets.net", card.get_node("Total").text, "0 m/s")
	var names: Label = card.get_node_or_null("Stages/Rows/Motors0")
	check("jets.grouped", names.text if names else "", "4 × Darter, 4 × Minnow")
	check("jets.fit", names != null and names.get_theme_font("font").get_string_size(names.text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, names.get_theme_font_size("font_size")).x <= names.size.x, true)
	var note: Label = card.get_node_or_null("Assumptions")
	check("jets.opposing", note != null and note.text.contains("Opposing thrust cancels"), true)
	check("jets.valves", note != null and note.text.contains("select"), true)
	check("jets.legible", note != null and note.get_visible_line_count() == note.get_line_count(), true)
	check("jets.passive", line.snapshot() == before, true)
	await capture("shared_jets")


func run() -> void:
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://cryo-hardware.json"
	root.add_child(app)
	await process_frame
	var args := OS.get_cmdline_user_args()
	match args[0] if args else "cryo_aircraft":
		"cryo_aircraft": await _aircraft()
		"cryo_vertical": await _vertical()
		"cryo_stores": await _stores()
		"shared_jets": await _shared_jets()
		_: check("hardware.unknown_phase", false, true)
	print("DONE ", count)
	quit(1 if failed else 0)
