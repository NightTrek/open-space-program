extends "res://tests/drafting_ui.gd"
## Exercise the same inspector the pilot sees, including the empty bench.
const MOUNTS := ["Socket", "Mate", "Below", "Side", "Surface", "Single", "Mirror", "Radial", "Count"]
const FIT := ["StandOff", "Twist", "Ignition", "ResetFit", "Commit", "AssemblyStages", "CancelAssembly"]


func _shown(names: Array) -> bool:
	return names.all(func(key): return app.inspector.get_node(key).is_visible_in_tree())


func _hidden(names: Array) -> bool:
	return names.all(func(key): return not app.inspector.get_node(key).is_visible_in_tree())


func _fits() -> bool:
	var bounds := Rect2(Vector2.ZERO, app.inspector.size)
	var used: Array[Rect2] = []
	for item in app.inspector.get_children():
		if not item is Control or not item.is_visible_in_tree():
			continue
		var area: Rect2 = item.get_rect()
		if item is Panel:
			if area != bounds:
				return false
			continue
		if not bounds.encloses(area) or used.any(func(other): return area.intersects(other)):
			return false
		used.append(area)
	return true


func _legible() -> bool:
	for control in app.inspector.get_children():
		if not control is Button or not control.is_visible_in_tree() or control.disabled:
			continue
		var ring := control.get_theme_stylebox("focus") as StyleBoxFlat
		if not ring or ring.border_color != Builder.UI.FOCUS or ring.border_width_top < 2:
			return false
		for state in ["normal", "hover", "pressed"]:
			var key: String = "font_color" if state == "normal" else "font_" + state + "_color"
			var ink: Color = control.get_theme_color(key)
			var face: StyleBoxFlat = control.get_theme_stylebox(state)
			var a := ink.srgb_to_linear().get_luminance()
			var b := face.bg_color.srgb_to_linear().get_luminance()
			if (maxf(a, b) + 0.05) / (minf(a, b) + 0.05) < 4.5:
				return false
	return true


func run() -> void:
	app = Builder.new()
	root.add_child(app)
	await process_frame
	app.present(store)
	await process_frame
	var inspector = app.inspector
	var before := store.bench.snapshot()
	check("placement.idle", _hidden(MOUNTS + FIT), true)
	check("placement.compact", inspector.size.y <= 144 and _fits(), true)
	check("placement.host", _shown(["Installed", "Prev", "Next", "Attach", "Adjust", "Stages"]), true)
	check("placement.cue", _shown(["Help"]) and inspector.get_node("Help").text.contains("catalog"), true)
	check("placement.idle_ink", _legible(), true)
	await capture("placement_idle")
	await click("Inspector/Prev")
	check("placement.previous", store.bench.selected, 5)
	await click("Inspector/Next")
	check("placement.next", store.bench.selected, 6)
	inspector.get_node("Adjust").grab_focus()
	await press(KEY_ENTER)
	check("placement.adjust", _shown(["Fill", "Shift0", "Apply", "Copy", "Move"]) and _fits(), true)
	await click("Inspector/Stages")
	check("placement.stages", _shown(["Event0", "Order", "SetStage"]) and _fits(), true)
	await click("Inspector/Attach")
	check("placement.return", _hidden(MOUNTS + FIT) and _fits(), true)
	await text_in("Browse/Search", "sprit")
	await click("Browse/Part0")
	check("placement.attach", _shown(["Socket", "Mate", "Side", "Radial", "Ignition", "Commit"]), true)
	check("placement.single", _hidden(["Count", "CancelAssembly", "AssemblyStages"]) and _fits(), true)
	check("placement.attach_ink", _legible(), true)
	await click("Inspector/Side")
	await click("Inspector/Radial")
	await text_in("Inspector/Count", "3")
	check("placement.pattern", _shown(["Count", "Copies"]) and _fits() and app.ghosts.size() == 3, true)
	await click("Inspector/Mirror")
	check("placement.pair", _hidden(["Count"]) and app.ghosts.size() == 2, true)
	check("placement.preview", store.bench.snapshot() == before, true)
	await capture("placement_pair")
	inspector.get_node("Commit").grab_focus()
	await press(KEY_ENTER)
	check("placement.installed", store.bench.resolved().parts.size(), 9)
	check("placement.clear", _hidden(MOUNTS + ["Commit"]) and app.ghosts.is_empty() and _fits(), true)
	check("placement.commit_focus", root.gui_get_focus_owner() == inspector.get_node("Attach"), true)
	await text_in("Inspector/Ignition", "7")
	check("placement.next_stage", _shown(["Ignition"]) and inspector.get_node("Ignition").text == "7", true)
	await click("Undo")
	check("placement.undo", store.bench.snapshot() == before, true)
	await click("Inspector/Adjust")
	await click("Inspector/Copy")
	# Live branch copies preview the root and commit all descendants.
	check("placement.copy", _shown(["Socket", "Commit"]) and _fits() and
		app.ghosts.size() == 1 and inspector.candidate.count == 2, true)
	await click("Inspector/ResetFit")
	check("placement.copy_reset", app.ghosts.is_empty() and _hidden(MOUNTS + FIT), true)
	var pair := store.capture_assembly("Lower stage", 6)
	check("placement.reuse", inspector.set_assembly(store, pair) and _fits(), true)
	inspector.get_node("CancelAssembly").grab_focus()
	await press(KEY_ENTER)
	check("placement.cancel_focus", root.gui_get_focus_owner() == inspector.get_node("Attach"), true)
	check("placement.restored", _shown(["Ignition", "StandOff", "Twist", "ResetFit"]) and
		_hidden(MOUNTS + ["Commit", "AssemblyStages", "CancelAssembly"]) and _fits(), true)
	await click("Inspector/ResetFit")
	check("placement.reset", _hidden(MOUNTS + FIT) and store.bench.snapshot() == before, true)
	store.blank("vertical")
	app.present(store)
	check("placement.blank", _hidden(MOUNTS + FIT) and _fits(), true)
	check("placement.first_assembly", inspector.set_assembly(store, pair) and _fits(), true)
	await press(KEY_ESCAPE)
	var fallback := root.gui_get_focus_owner()
	check("placement.blank_focus", fallback != null and fallback.is_visible_in_tree() and
		fallback.focus_mode != Control.FOCUS_NONE and not inspector.is_ancestor_of(fallback), true)
	await text_in("Browse/Search", "pod")
	await click("Browse/Part0")
	check("placement.root", _shown(["Ignition", "Commit"]) and _hidden(MOUNTS + ["Twist", "StandOff"]) and _fits(), true)
	await text_in("Inspector/Ignition", "2")
	inspector.get_node("Commit").grab_focus()
	await press(KEY_ENTER)
	check("placement.started", store.bench.item(store.bench.selected).get("stage"), 2)
	check("placement.root_focus", root.gui_get_focus_owner() == inspector.get_node("Attach"), true)
	app.queue_free()
	await process_frame
	print("DONE ", count)
	quit(1 if failed else 0)
