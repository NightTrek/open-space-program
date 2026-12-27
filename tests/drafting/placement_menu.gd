extends "res://tests/drafting_ui.gd"
## Exercise the same inspector the pilot sees, including the empty bench.
const MOUNTS := ["Socket", "Mate", "Below", "Side", "Surface", "Single", "Mirror", "Radial", "Count"]
const FIT := ["StandOff", "Twist", "Ignition", "ResetFit", "Commit", "AssemblyStages", "CancelAssembly"]
var column: Rect2
var workspace: Rect2


func _shown(names: Array) -> bool:
	return names.all(func(key): return app.inspector.get_node(key).is_visible_in_tree())


func _hidden(names: Array) -> bool:
	return names.all(func(key): return not app.inspector.get_node(key).is_visible_in_tree())


func _stage_hint_fits() -> bool:
	var hint: Label = app.inspector.get_node("Help")
	var font := hint.get_theme_font("font")
	var points := hint.get_theme_font_size("font_size")
	# Measure the full text before the label can replace its last line with an ellipsis.
	var wrapped := font.get_multiline_string_size(hint.text, hint.horizontal_alignment, hint.size.x, points)
	var lines := roundi(wrapped.y / font.get_height(points))
	wrapped.y += (lines - 1) * hint.get_theme_constant("line_spacing")
	return hint.is_visible_in_tree() and lines > 0 and lines <= hint.get_visible_line_count() and \
		wrapped.x <= hint.size.x and wrapped.y <= hint.size.y


func _usable_focus(in_inspector: bool) -> bool:
	var focus := root.gui_get_focus_owner()
	return focus != null and focus.is_visible_in_tree() and focus.focus_mode != Control.FOCUS_NONE and \
		not (focus is BaseButton and focus.disabled) and app.inspector.is_ancestor_of(focus) == in_inspector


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
			print("Layout conflict for ", item.name, " ", area, " in ", bounds, " against ", used)
			return false
		used.append(area)
	return true


func _background() -> Rect2:
	var panel: Panel = app.inspector._panel
	if not panel.is_visible_in_tree() or panel.clip_contents or app.inspector.clip_contents:
		return Rect2()
	var face := panel.get_theme_stylebox("panel") as StyleBoxFlat
	return panel.get_global_rect().grow_individual(face.expand_margin_left, face.expand_margin_top,
		face.expand_margin_right, face.expand_margin_bottom)


func _column(tag: String, height: float, action: String, target: Rect2) -> void:
	# Only the backdrop fills the column. Preserve the viewport and pointer targets.
	check("placement." + tag + "_background", _background(), column)
	check("placement." + tag + "_geometry", [app.studio.get_global_rect(), app.inspector.get_global_rect(),
		app.inspector.get_node(action).get_rect()], [workspace, Rect2(column.position, Vector2(column.size.x, height)), target])


func _contrast(ink: Color, fill: Color) -> float:
	var a := ink.srgb_to_linear().get_luminance()
	var b := fill.srgb_to_linear().get_luminance()
	return (maxf(a, b) + 0.05) / (minf(a, b) + 0.05)


func _legible() -> bool:
	for control in app.inspector.get_children():
		if not control is Button or not control.is_visible_in_tree() or control.disabled:
			continue
		var ring := control.get_theme_stylebox("focus") as StyleBoxFlat
		var normal: StyleBoxFlat = control.get_theme_stylebox("normal")
		var bright := normal.bg_color.get_luminance() > 0.45
		var outline := Builder.UI.DARK if bright else Builder.UI.FOCUS
		if not ring or ring.border_color != outline or ring.border_width_top < 2 or ring.border_width_bottom < 2 \
				or ring.border_width_left < 2 or ring.border_width_right < 2:
			return false
		for state in ["normal", "hover", "pressed"]:
			var key: String = "font_color" if state == "normal" else "font_" + state + "_color"
			var ink: Color = control.get_theme_color(key)
			var face: StyleBoxFlat = control.get_theme_stylebox(state)
			if _contrast(ink, face.bg_color) < 4.5 or _contrast(ring.border_color, face.bg_color) < 3.0:
				return false
	return true


func _catalog_offsets() -> void:
	var inspector = app.inspector
	var pending: Label = inspector.get_node("Candidate")
	var toggle: Button = inspector.get_node_or_null("Offsets")
	check("placement.offsets_folded", _hidden(["StandOff", "Twist"]) and toggle != null and
		toggle.is_visible_in_tree() and _shown(["StageCaption", "Ignition"]), true)
	check("placement.preview_name", pending.text.contains("Preview") and pending.text.contains("Sprit") and
		pending.tooltip_text == pending.text and pending.accessibility_name == pending.text, true)
	if not toggle:
		return
	var before: Array = app.ghosts.duplicate(true)
	toggle.grab_focus()
	await press(KEY_ENTER)
	check("placement.offsets_open", _shown(["GapCaption", "TwistCaption", "StandOff", "Twist", "Ignition"]) and
		_fits() and toggle.has_focus() and app.ghosts == before, true)
	await press(KEY_TAB)
	check("placement.offsets_tab", inspector.get_node("StandOff").has_focus(), true)
	await text_in("Inspector/StandOff", "1.5")
	await text_in("Inspector/Twist", "30")
	await click("Inspector/Offsets")
	check("placement.offsets_status", _hidden(["StandOff", "Twist"]) and toggle.text.contains("set") and
		toggle.tooltip_text.contains("1.5 m") and toggle.tooltip_text.contains("30°"), true)
	await click("Browse/Part0")
	check("placement.offsets_retained", _shown(["StandOff", "Twist"]) and
		inspector.get_node("StandOff").text == "1.5" and inspector.get_node("Twist").text == "30", true)
	await text_in("Inspector/Twist", "bad")
	await click("Browse/Part0")
	check("placement.offsets_error", _shown(["Twist", "Help"]) and inspector.get_node("Commit").disabled and
		app.ghosts.is_empty() and _fits(), true)
	await click("Inspector/ResetFit")
	check("placement.offsets_reset", _shown(["Offsets", "Ignition"]) and _hidden(["StandOff", "Twist"]) and
		app.ghosts == before and not inspector.get_node("Commit").disabled, true)
	await click("Inspector/Offsets")
	await click("Inspector/Offsets")
	check("placement.offsets_close", _hidden(["StandOff", "Twist"]) and _fits(), true)


func _branch_keys() -> void:
	var inspector = app.inspector
	var before := store.bench.snapshot()
	await text_in("Inspector/StandOff", "1.5")
	await text_in("Inspector/Twist", "30")
	await text_in("Inspector/Ignition", "7")
	for action in ["Copy", "Move"]:
		await click("Inspector/Adjust")
		inspector.get_node(action).grab_focus()
		await press(KEY_ENTER)
		check("placement.%s_key_focus" % action.to_lower(), _usable_focus(true), true)
		check("placement.%s_preferences" % action.to_lower(), _shown(["StandOff", "Twist", "Ignition"]) and
			inspector.get_node("StandOff").text == "1.5" and inspector.get_node("Twist").text == "30" and
			inspector.get_node("Ignition").text == "7" and inspector.get_node("Commit").text.begins_with(action) and
			app.ghosts.size() == 1 and store.bench.snapshot() == before and _fits(), true)


func _type_decimal(field: LineEdit) -> Array:
	for down in [true, false]:
		var mouse := InputEventMouseButton.new()
		mouse.button_index = MOUSE_BUTTON_LEFT
		mouse.position = field.get_global_rect().get_center()
		mouse.pressed = down
		root.push_input(mouse, true)
		await process_frame
	var trace := []
	for ch in "a0.5":
		for down in [true, false]:
			var event := InputEventKey.new()
			event.keycode = ch.to_upper().unicode_at(0)
			event.ctrl_pressed = ch == "a"
			event.unicode = ch.unicode_at(0) if down and not event.ctrl_pressed else 0
			event.pressed = down
			root.push_input(event, true)
			await process_frame
		if ch != "a":
			trace.append(field.text if field.has_focus() and field.is_visible_in_tree() else "focus lost")
	return trace


func _undo_host() -> void:
	var inspector = app.inspector
	var pod := store.bench.snapshot()
	await text_in("Browse/Search", "drum")
	await click("Browse/Part0")
	for key in ["StandOff", "Twist"]:
		var tag := "placement.pending_" + ("gap" if key == "StandOff" else "twist")
		var field: LineEdit = inspector.get_node(key)
		await click("Inspector/Offsets")
		await text_in("Inspector/" + key, "1.5")
		await text_in("Inspector/Ignition", "7")
		await click("Undo")
		check(tag + ".blank", not store.bench.selected and inspector.choice == "drum" and
			_shown(["StandOff", "Twist", "Ignition"]) and field.text == "1.5" and _fits(), true)
		check(tag + ".typing", await _type_decimal(field), ["0", "0.", "0.5"])
		await click("Redo")
		check(tag + ".redo", store.bench.snapshot() == pod and field.text == "0.5" and
			inspector.get_node("Ignition").text == "7" and app.ghosts.size() == 1 and _fits(), true)
		await click("Undo")
		await click("Inspector/ResetFit")
		check(tag + ".reset", _hidden(["StandOff", "Twist", "GapCaption", "TwistCaption"]) and
			_shown(["Ignition", "Commit"]) and field.text == "0" and inspector.get_node("Ignition").text == "0"
			and inspector.choice == "drum" and _fits(), true)
		await click("Redo")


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
	check("placement.stage_hint", _stage_hint_fits(), true)
	await click("Inspector/Attach")
	check("placement.return", _hidden(MOUNTS + FIT) and _fits(), true)
	await text_in("Browse/Search", "sprit")
	await click("Browse/Part0")
	check("placement.attach", _shown(["Socket", "Mate", "Side", "Radial", "Ignition", "Commit"]), true)
	check("placement.single", _hidden(["Count", "CancelAssembly", "AssemblyStages"]) and _fits(), true)
	column = inspector.get_global_rect()
	workspace = app.studio.get_global_rect()
	check("placement.mounted_background", _background(), column)
	check("placement.attach_ink", _legible(), true)
	await _catalog_offsets()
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
	check("placement.copy_click_focus", _usable_focus(true), true)
	# Live branch copies preview the root and commit all descendants.
	check("placement.copy", _shown(["Socket", "Commit"]) and _fits() and
		app.ghosts.size() == 1 and inspector.candidate.count == 2, true)
	check("placement.copy_offsets", _shown(["StandOff", "Twist"]), true)
	await click("Inspector/ResetFit")
	check("placement.copy_reset", app.ghosts.is_empty() and _hidden(MOUNTS + FIT), true)
	await click("Inspector/Adjust")
	await click("Inspector/Move")
	check("placement.move_click_focus", _usable_focus(true), true)
	check("placement.move_offsets", _shown(["StandOff", "Twist"]) and _fits(), true)
	await _branch_keys()
	await click("Inspector/ResetFit")
	var pair := store.capture_assembly("Lower stage", 6)
	check("placement.reuse", inspector.set_assembly(store, pair) and _fits(), true)
	check("placement.assembly_offsets", _shown(["StandOff", "Twist"]), true)
	inspector.get_node("CancelAssembly").grab_focus()
	await press(KEY_ENTER)
	check("placement.cancel_focus", root.gui_get_focus_owner() == inspector.get_node("Attach"), true)
	check("placement.restored", _shown(["Ignition", "StandOff", "Twist", "ResetFit"]) and
		_hidden(MOUNTS + ["Commit", "AssemblyStages", "CancelAssembly"]) and _fits(), true)
	_column("restored", 262, "ResetFit", Rect2(14, 215, 297, 35))
	await click("Inspector/ResetFit")
	check("placement.reset", _hidden(MOUNTS + FIT) and store.bench.snapshot() == before, true)
	check("placement.compact_background", _background(), inspector.get_global_rect())
	store.blank("vertical")
	app.present(store)
	check("placement.blank", _hidden(MOUNTS + FIT) and _fits(), true)
	check("placement.first_assembly", inspector.set_assembly(store, pair) and _fits(), true)
	check("placement.first_assembly_offsets", _shown(["StandOff", "Twist"]) and
		not inspector.get_node("StandOff").editable, true)
	_column("first_assembly", 329, "Commit", Rect2(14, 201, 297, 50))
	await press(KEY_ESCAPE)
	var fallback := root.gui_get_focus_owner()
	check("placement.blank_focus", fallback != null and fallback.is_visible_in_tree() and
		fallback.focus_mode != Control.FOCUS_NONE and not inspector.is_ancestor_of(fallback), true)
	inspector.set_assembly(store, pair)
	await press(KEY_ENTER)
	check("placement.blank_cancel_key", _usable_focus(false) and inspector.assembly_id == 0 and app.ghosts.is_empty(), true)
	inspector.set_assembly(store, pair)
	await click("Inspector/CancelAssembly")
	check("placement.blank_cancel_click", _usable_focus(false) and inspector.assembly_id == 0 and app.ghosts.is_empty(), true)
	await text_in("Browse/Search", "pod")
	await click("Browse/Part0")
	check("placement.root", _shown(["Ignition", "Commit"]) and _hidden(MOUNTS + ["Twist", "StandOff"]) and _fits(), true)
	_column("first_part", 308, "Commit", Rect2(14, 180, 297, 50))
	await text_in("Inspector/Ignition", "2")
	inspector.get_node("Commit").grab_focus()
	await press(KEY_ENTER)
	check("placement.started", store.bench.item(store.bench.selected).get("stage"), 2)
	check("placement.root_focus", root.gui_get_focus_owner() == inspector.get_node("Attach"), true)
	await _undo_host()
	app.queue_free()
	await process_frame
	print("DONE ", count)
	quit(1 if failed else 0)
