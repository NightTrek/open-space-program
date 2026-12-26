extends "res://tests/drafting_ui.gd"
## Real workshop, live ghost rig, batch confirmation and bench transaction.
var inspector
var booster := 0
var aircraft := 0
var vehicle := 0
var notes := []


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	failed = failed or not ok
	count += 1
	print("CASE ", JSON.stringify({"id": "ASSEMBLY_FIT." + id, "ok": ok, "actual": actual, "expected": expected}))


func run() -> void:
	app = Builder.new()
	app.message.connect(func(copy): notes.append(copy))
	root.add_child(app)
	await process_frame
	app.present(store)
	inspector = app.inspector
	var available: bool = inspector != null and inspector.has_method("set_assembly") and inspector.has_method("cancel_assembly")
	check("mode", available, true)
	if available:
		await _session()
	app.queue_free()
	await process_frame
	print("DONE ", count)
	quit(1 if failed else 0)


func _session() -> void:
	booster = store.capture_assembly("Orbital lift pair", 6)
	vehicle = store.capture_assembly("Spire", 1)
	var before := store.bench.snapshot()
	check("choose", inspector.set_assembly(store, booster), true)
	check("identity", inspector.assembly_id, booster)
	check("untouched", store.bench.snapshot() == before, true)
	check("members", app.ghosts.size(), 2)
	await click("Inspector/Side")
	await click("Inspector/Mirror")
	check("mirrored", app.ghosts.size(), 4)
	await click("Inspector/CancelAssembly")
	check("cancel", inspector.assembly_id, 0)
	check("cleared", app.ghosts, [])
	check("no_write", store.bench.snapshot() == before, true)
	check("normal.stage", app.get_node("Inspector/Ignition").visible, true)
	check("normal.reset", app.get_node("Inspector/ResetFit").size.x, 297.0)
	check("normal.attach", app.get_node("Inspector/Commit").disabled, true)
	await _pair()
	await _events()
	await _transitions()
	await _patterns()
	await _stale()
	await _blank()


func _pick(field: String, key: Variant, tag: String) -> void:
	var box: OptionButton = inspector.get_node(field)
	await click("Inspector/"+field)
	var popup := box.get_popup()
	check(tag+".open", popup.visible, true)
	if not popup.visible:
		return
	for i in popup.item_count+1:
		var at := popup.get_focused_item()
		if at >= 0:
			var value = inspector._host_key[at] if field == "Installed" else box.get_item_metadata(at)
			if value == key:
				break
		await press(KEY_DOWN)
	await press(KEY_ENTER)
	check(tag+".closed", not popup.visible, true)


func _same_members(placements: Array) -> bool:
	for item in placements:
		if store.bench.item(item.id) != item:
			return false
	return true


func _ghosts_match(placements: Array, shift := Vector3.ZERO) -> bool:
	var rig = app.studio.rig
	if rig.ghosts.size() != placements.size():
		return false
	for i in placements.size():
		var member: Dictionary = placements[i]
		var expected: Transform3D = Transform3D(rig.basis_hall, shift) * member.transform
		var mesh: MeshInstance3D = rig.ghosts[i]
		if not mesh.transform.is_equal_approx(expected) or mesh.mesh.resource_name != member.part_id:
			return false
	return true


func _screen(tag: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await process_frame
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image().get_region(Rect2i(0, 76, 1280, 724))
	DirAccess.make_dir_recursive_absolute("res://reports")
	check("png."+tag, frame.save_png("res://reports/assembly_fit_"+tag+".png"), OK)
	var field: Label = inspector.get_node("Help")
	check("visible."+tag, field.get_line_count() <= field.get_visible_line_count(), true)


func _pair() -> void:
	await text_in("Inspector/Ignition", "17")
	await text_in("Inspector/StandOff", "4")
	check("pair.begin", inspector.set_assembly(store, booster), true)
	check("pair.focus", inspector.get_node("Socket").has_focus(), true)
	check("pair.reset", inspector.get_node("StandOff").text, "0")
	check("pair.stage", inspector.get_node("Ignition").visible, false)
	check("pair.saved", app.ghosts[0].mate, "top")
	check("pair.occupied", inspector.get_node("HostInfo").text.contains("In use"), true)
	var incoming: OptionButton = inspector.get_node("Socket")
	var hints := []
	for i in incoming.item_count:
		hints.append(incoming.get_item_text(i))
	check("pair.parent", "Top   ·   Parent" in hints, true)
	check("pair.child", "Bottom   ·   In use" in hints, true)
	await _pick("Installed", 3, "pair.host")
	check("pair.drum", store.bench.selected, 3)
	await _pick("Socket", "starboard", "pair.port")
	check("pair.starboard", inspector.port, "starboard")
	await _pick("Mate", "port", "pair.mate")
	check("pair.named", inspector.mate, "port")
	await text_in("Inspector/StandOff", "1.5")
	await text_in("Inspector/Twist", "30")
	await click("Inspector/Mirror")
	var before := store.bench.snapshot()
	var mass: float = app.stats.mass_kg
	var cost: int = app.stats.cost_mcr
	var sample := store.assembly(booster)
	var materials := 0
	for part in sample.parts:
		materials += int(Library.Plan.Catalog.get_part(part.part_id).cost_mcr)
	var proposal := store.propose_assembly(booster, 3, "starboard", {
		"mate": "port", "gap_m": 1.5, "twist_rad": PI/6.0, "symmetry": "mirror"})
	var expected: Array = proposal.preview_branch(2).placements
	check("pair.preview", app.ghosts == expected, true)
	check("pair.rig", _ghosts_match(expected), true)
	check("pair.values", inspector.get_node("Help").text.begins_with("Adds 46.00 t   ·   %.2f cr" % (materials*0.002)), true)
	check("pair.fit", inspector.get_node("HostInfo").text, "Starboard   →   Port")
	check("pair.no_mass", app.stats.mass_kg, mass)
	await _screen("pair")
	await click("Inspector/AssemblyStages")
	var events: PopupMenu = inspector.get_node("AssemblyStages").get_popup()
	check("pair.events", events.visible, true)
	check("pair.ignition", events.get_item_text(1).contains("Stage 0   ·   Fire Towline"), true)
	await press(KEY_ESCAPE)
	check("pair.escape", not events.visible and inspector.assembly_id == booster, true)
	await click("Spread")
	var rig = app.studio.rig
	var shift: Vector3 = rig.actors[3].position - rig.basis_hall * store.bench.item(3).transform.origin
	check("pair.spread", not shift.is_zero_approx(), true)
	check("pair.shift", _ghosts_match(expected, shift), true)
	await click("Spread")
	check("pair.unchanged", before == store.bench.snapshot(), true)
	await click("Inspector/Commit")
	check("pair.applied", _same_members(expected), true)
	check("pair.linked", store.bench.linked(store.bench.selected).size(), 2)
	check("pair.mass", app.stats.mass_kg - mass, 2.0 * sample.mass_kg)
	check("pair.cost", app.stats.cost_mcr - cost, 2 * materials)
	check("pair.stage_restored", inspector.get_node("Ignition").text, "17")
	check("pair.gap_restored", inspector.get_node("StandOff").text, "4")
	check("pair.done", inspector.assembly_id, 0)
	check("pair.no_ghost", app.studio.rig.ghosts.size(), 0)
	await click("Undo")
	check("pair.undone", before == store.bench.snapshot(), true)
	await click("Redo")
	check("pair.redone", _same_members(expected), true)
	await click("Undo")
	await click("Inspector/ResetFit")


func _events() -> void:
	var before := store.bench.snapshot()
	store.bench.edit(6, {"fill": 0.375})
	store.bench.edit(7, {"stage": 3, "enabled": false})
	store.bench.edit(4, {"stage": 17})
	var train := store.capture_assembly("Tug and upper stage", 3)
	for i in 3:
		store.bench.undo()
	check("events.seed", store.bench.snapshot() == before, true)
	app.rebuilt()
	check("events.begin", inspector.set_assembly(store, train), true)
	await click("Inspector/Side")
	await _pick("Mate", "port", "events.mate")
	await click("Inspector/AssemblyStages")
	var popup: PopupMenu = inspector.get_node("AssemblyStages").get_popup()
	check("events.open", popup.visible, true)
	check("events.count", popup.item_count, 4)
	check("events.drop", popup.get_item_text(1).begins_with("Stage 1   ·   Release"), true)
	check("events.isolated", popup.get_item_text(2).begins_with("Stage 3   ·   Off Towline"), true)
	check("events.fire", popup.get_item_text(3).begins_with("Stage 17   ·   Fire Kite"), true)
	await _screen("events")
	await press(KEY_ESCAPE)
	var expected: Array = app.ghosts.duplicate(true)
	var cost: int = app.stats.cost_mcr
	var mass: float = app.stats.mass_kg
	await click("Inspector/Commit")
	check("events.installed", _same_members(expected), true)
	var motor: Dictionary = store.bench.item(expected[4].id)
	check("events.enabled", not motor.enabled and motor.stage == 3, true)
	check("events.fill", store.bench.item(expected[3].id).fill, 0.375)
	check("events.mass", app.stats.mass_kg - mass, store.assembly(train).mass_kg)
	check("events.cost", app.stats.cost_mcr > cost, true)
	await click("Undo")
	check("events.undo", store.bench.snapshot() == before, true)
	var passive := store.capture_assembly("Recovery", 2)
	check("events.passive", inspector.set_assembly(store, passive), true)
	check("events.none", inspector.get_node("AssemblyStages").disabled, true)
	await click("Inspector/CancelAssembly")


func _transitions() -> void:
	var before := store.bench.snapshot()
	check("mode.branch", inspector.set_assembly(store, booster), true)
	await click("Inspector/Surface")
	check("mode.wait", not inspector.candidate.ok and app.ghosts.is_empty(), true)
	var center: Vector2 = app.studio.global_position + app.studio.project(store.bench.selected)
	for down in [true, false]:
		var click3d := InputEventMouseButton.new()
		click3d.position = center
		click3d.button_index = MOUSE_BUTTON_LEFT
		click3d.pressed = down
		root.push_input(click3d, true)
		await process_frame
	check("mode.surface", inspector.candidate.ok and app.ghosts[0].port == "surface", true)
	check("mode.normal", inspector.normal.is_normalized(), true)
	await click("Inspector/Next")
	check("mode.repick", not inspector.candidate.ok and app.ghosts.is_empty(), true)
	await click("Inspector/Prev")
	check("mode.repick_previous", not inspector.candidate.ok and app.ghosts.is_empty(), true)
	await click("Inspector/Adjust")
	check("mode.adjust", inspector.assembly_id == 0 and app.ghosts.is_empty(), true)
	check("mode.title", inspector.get_node("Heading").text, "Assembly")
	await click("Inspector/Attach")
	check("mode.fields", inspector.get_node("Ignition").visible and not inspector.get_node("AssemblyStages").visible, true)
	check("mode.resume", inspector.set_assembly(store, booster), true)
	await click("Inspector/Stages")
	check("mode.stages", inspector.assembly_id == 0 and app.ghosts.is_empty(), true)
	check("mode.hardware", inspector.set_assembly(store, booster), true)
	await text_in("Browse/Search", "sprit")
	await click("Browse/Part0")
	check("mode.single", inspector.assembly_id == 0 and app.ghosts.size() == 1, true)
	check("mode.catalogue", inspector.choice, "sprit")
	check("mode.preview", store.bench.snapshot() == before, true)
	app.present(store)


func _finish_batch() -> void:
	await click("Pattern/Build")
	while app.batch.visible and app.batch.is_processing():
		await process_frame


func _patterns() -> void:
	var before := store.bench.snapshot()
	var slots: int = inspector.preview_slots
	var review := Builder.Batch.new()
	app.add_child(review)
	var count := slots + 1
	var proposal := store.propose_assembly(booster, store.bench.selected, "starboard",
		{"mate": "port", "symmetry": "radial", "count": count})
	var shown := ceili(slots / 2.0)
	var sampled := proposal.preview_branch(shown)
	var whole := proposal.preview_branch(count)
	review.present(proposal, sampled.placements.size())
	check("batch.sample", review.get_node("Summary").text.begins_with("The preview shows %d of %d" % [
		shown*2, count*2]), true)
	review.present(proposal, whole.placements.size())
	check("batch.complete", review.get_node("Summary").text.begins_with("The preview shows all %d" % [count*2]), true)
	review.cancel()
	review.queue_free()
	await process_frame
	check("batch.start", inspector.set_assembly(store, booster), true)
	check("batch.field", inspector.get_node("Count").get_rect().end.x <= inspector.get_node("Commit").get_rect().end.x, true)
	await click("Inspector/Side")
	await _pick("Mate", "port", "batch.mate")
	await click("Inspector/Radial")
	await text_in("Inspector/Count", "0")
	check("batch.zero", inspector.get_node("Commit").disabled and app.ghosts.is_empty(), true)
	await text_in("Inspector/Count", "1000000000")
	check("batch.billion", inspector.candidate.count, 2000000000)
	check("batch.budget", app.ghosts.size(), shown*2)
	await click("Inspector/Commit")
	check("batch.review", app.batch.visible, true)
	await click("Pattern/Cancel")
	check("batch.cancel", before == store.bench.snapshot() and not app.batch.visible, true)
	check("batch.retry", inspector.assembly_id, booster)
	await text_in("Inspector/Count", str(count))
	check("batch.members", app.ghosts == sampled.placements, true)
	check("batch.rig", _ghosts_match(sampled.placements), true)
	check("batch.notice", inspector.get_node("Help").text.contains("Showing %d of %d" % [shown, count]), true)
	await click("Inspector/Commit")
	check("batch.pending", app.batch.visible and before == store.bench.snapshot(), true)
	await _finish_batch()
	check("batch.installed", _same_members(whole.placements), true)
	check("batch.all_links", store.bench.linked(store.bench.selected).size(), count)
	check("batch.cleared", inspector.assembly_id == 0 and app.ghosts.is_empty(), true)
	await click("Undo")
	check("batch.undo", store.bench.snapshot() == before, true)
	check("batch.full", inspector.set_assembly(store, vehicle), true)
	await click("Inspector/Side")
	await click("Inspector/Radial")
	check("batch.four", inspector.candidate.samples, 4)
	check("batch.full_count", app.ghosts.size(), 28)
	var expected: Array = app.ghosts.duplicate(true)
	await click("Inspector/Commit")
	check("batch.confirm_full", app.batch.visible and before == store.bench.snapshot(), true)
	await _finish_batch()
	check("batch.four_installed", _same_members(expected), true)
	await click("Undo")
	check("batch.four_undo", store.bench.snapshot() == before, true)


func _start_large(id: int) -> void:
	inspector.set_assembly(store, id)
	await click("Inspector/Side")
	await click("Inspector/Radial")
	await click("Inspector/Commit")


func _stale() -> void:
	var before := store.bench.snapshot()
	var removed := store.capture_assembly("Disposable", 1)
	await _start_large(removed)
	check("stale.pending", app.batch.visible, true)
	store.remove_assembly(removed)
	await _finish_batch()
	check("stale.unpublished", store.bench.snapshot() == before, true)
	check("stale.dismiss", inspector.assembly_id == 0 and app.ghosts.is_empty(), true)
	check("stale.entry", not notes.is_empty() and notes.back().contains("saved assembly changed"), true)
	check("stale.missing", inspector.set_assembly(store, removed), false)
	check("stale.pick", inspector.set_assembly(store, booster), true)
	store.bench.select(1)
	var switched := store.bench.snapshot()
	await click("Inspector/Commit")
	check("stale.host", store.bench.snapshot() == switched and inspector.assembly_id == 0, true)
	check("stale.host_note", notes.back().contains("host changed"), true)
	app.rebuilt()
	await _start_large(vehicle)
	store.bench.rename_design("Revised host")
	var revised := store.bench.snapshot()
	await _finish_batch()
	check("stale.revision", store.bench.snapshot() == revised, true)
	check("stale.revision_note", notes.back().contains("design changed"), true)
	await _start_large(vehicle)
	inspector.cancel_assembly()
	await _finish_batch()
	check("stale.dismissed", store.bench.snapshot() == revised, true)
	check("stale.preview", notes.back().contains("placement changed"), true)
	await _start_large(vehicle)
	var old := store.bench
	store.example("swift")
	var new_design := store.bench.snapshot()
	await _finish_batch()
	check("stale.library", store.bench.snapshot() == new_design and old.snapshot() == revised, true)
	check("stale.original", inspector.set_assembly(store, booster), false)
	app.present(store)


func _blank() -> void:
	aircraft = store.capture_assembly("Coastal survey", 1)
	check("blank.saved", aircraft > 0, true)
	var archive := store.assembly(aircraft)
	store.blank("horizontal")
	app.present(store)
	await text_in("Browse/Search", "swift")
	var before := store.bench.snapshot()
	check("blank.begin", inspector.set_assembly(store, aircraft), true)
	check("blank.disabled", inspector.get_node("Mirror").disabled and inspector.get_node("Mate").disabled, true)
	check("blank.gap", not inspector.get_node("StandOff").editable, true)
	check("blank.focus", inspector.get_node("CancelAssembly").has_focus(), true)
	check("blank.hall", app.ghosts.size(), 17)
	check("blank.first", app.ghosts[0].transform, Transform3D.IDENTITY)
	check("blank.airframe", _ghosts_match(app.ghosts), true)
	var expected: Array = app.ghosts.duplicate(true)
	var supports := 0
	for ghost in app.studio.rig.ghosts:
		if ghost.has_node("Braces"):
			supports += 1
	check("blank.struts", supports > 0, true)
	await _screen("aircraft")
	await click("Inspector/Commit")
	check("blank.actual", _same_members(expected), true)
	check("blank.mass", app.stats.mass_kg, archive.mass_kg)
	var installed := 0
	for actor in app.studio.rig.actors.values():
		if actor.has_node("Braces"):
			installed += 1
	check("blank.gear", supports, installed)
	check("blank.editable", inspector.get_node("StandOff").editable and not inspector.get_node("Mirror").disabled, true)
	await click("Undo")
	check("blank.restore", store.bench.snapshot() == before, true)
	check("blank.archive", store.assembly(aircraft) == archive, true)
