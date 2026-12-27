extends "res://tests/atlas_day.gd"
## Inspect a stock Spire and a proposed transfer through the sandbox's
## own inputs. The live range must remain paused throughout inspection.
const UI = preload("res://client/program/palette.gd")
const Titles = preload("res://client/projection/legend.gd")
var console: Control


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("menu." + id, actual, expected)


func _state() -> Array:
	return [line.snapshot(), deck.rate, deck.busy(), atlas.clock_s, atlas.pinned,
		atlas.cursor_s, atlas.target_id, atlas.span_s, atlas.solution.duplicate(true)]


func _selected(id: String, other: String) -> bool:
	var tab: Button = console.get_node(id)
	var peer: Button = console.get_node(other)
	var active := tab.get_theme_stylebox("pressed") as StyleBoxFlat
	var idle := peer.get_theme_stylebox("normal") as StyleBoxFlat
	return tab.button_pressed and not peer.button_pressed and active.border_width_bottom > idle.border_width_bottom


func _label(id: String) -> String:
	var label := console.get_node_or_null(id) as Label
	return label.text if label and label.is_visible_in_tree() else ""


func _send(code: Key, shortcut := false, character := 0) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.ctrl_pressed = shortcut and not OS.has_feature("macos")
		event.meta_pressed = shortcut and OS.has_feature("macos")
		event.unicode = character
		event.pressed = down
		root.push_input(event, true)


func _field(id: String) -> void:
	var field: LineEdit = console.get_node(id)
	var before := field.text
	await type_digits(PANEL + id, "")
	_send(KEY_A, true)
	await process_frame
	var ring := field.get_theme_stylebox("focus") as StyleBoxFlat
	check(id + ".focus", field.has_focus() and ring.border_color == UI.FOCUS and ring.border_width_top >= 2, true)
	check(id + ".selection", field.select_all_on_focus and field.get_selected_text() == before
		and field.get_theme_color("selection_color") == UI.PRIMARY
		and field.get_theme_color("font_selected_color") == UI.DARK, true)
	_send(KEY_5, false, KEY_5)
	await process_frame
	check(id + ".replace", field.text, "5")
	await press(KEY_ESCAPE)
	check(id + ".reverted", field.text == before and not field.has_focus() and console.is_visible_in_tree(), true)


func _readings() -> Dictionary:
	var area := console.get_node_or_null("Elements") as Control
	var rows := {}
	if area and area.is_visible_in_tree():
		var names := {}
		for label in area.get_children():
			if label is Label and label.is_visible_in_tree():
				if label.horizontal_alignment == HORIZONTAL_ALIGNMENT_LEFT:
					names[label.position.y] = label.text
				else:
					rows[names.get(label.position.y, "")] = label.text
	return rows


func _details_visible() -> bool:
	var button := console.get_node_or_null("Details") as Button
	return button and button.is_visible_in_tree()


func _pad_accept() -> void:
	for down in [true, false]:
		var pad := InputEventJoypadButton.new()
		pad.button_index = JOY_BUTTON_A
		pad.pressed = down
		root.push_input(pad, true)
		await process_frame


func _inactive_pad(tag: String) -> void:
	var button := console.get_node_or_null("Details") as Button
	var before := _state()
	await _pad_accept()
	check(tag, button and not button.has_focus() and button.button_pressed and before == _state(), true)


func _reverse_tab() -> void:
	for down in [true, false]:
		var back := InputEventKey.new()
		back.keycode = KEY_TAB
		back.shift_pressed = true
		back.pressed = down
		root.push_input(back, true)
		await process_frame


func _return_focus(button: Button) -> void:
	var pinned := _state()
	await press(KEY_TAB)
	check("next", console.get_node("Events").has_focus(), true)
	await _reverse_tab()
	check("reverse", button and button.has_focus() and button.button_pressed and _state() == pinned, true)
	# Synthetic A through the viewport. Observe both complete presses
	# to catch double activation on release.
	var activations := []
	var observe := func(): activations.append(button.button_pressed)
	if button and button.has_focus():
		button.pressed.connect(observe)
		await _pad_accept()
		await _pad_accept()
	check("synthetic_pad", activations, [false, true])
	check("pad_focus", button and button.has_focus() and _state() == pinned, true)
	# Bind A in this test process if the engine did not. The native
	# button must handle the mapped event exactly once.
	activations.clear()
	var binding := InputEventJoypadButton.new()
	binding.button_index = JOY_BUTTON_A
	binding.pressed = true
	var added := not InputMap.action_has_event("ui_accept", binding)
	if added:
		InputMap.action_add_event("ui_accept", binding)
	var mapped := binding.is_action_pressed("ui_accept")
	if button and button.has_focus():
		await _pad_accept()
	if added:
		InputMap.action_erase_event("ui_accept", binding)
	if button and button.pressed.is_connected(observe):
		button.pressed.disconnect(observe)
	check("mapped_once", [mapped, activations, _state() == pinned], [true, [false], true])
	if button and button.has_focus():
		await press(KEY_ENTER)


func _details() -> void:
	var button := console.get_node_or_null("Details") as Button
	check("collapsed", _details_visible() and not button.button_pressed
		and button.text.contains("Show") and _readings().is_empty(), true)
	await click(PANEL + "Orbit")
	var seen := []
	while button and not button.has_focus() and root.gui_get_focus_owner() not in seen:
		seen.append(root.gui_get_focus_owner())
		await press(KEY_TAB)
	check("reachable", button and button.has_focus(), true)
	if button and button.has_focus():
		await press(KEY_ENTER)
	var e: Dictionary = atlas.orbit_snapshot()
	var expected := {
		"Eccentricity": "%.6f" % e.eccentricity, "Semimajor axis": Titles.distance(e.axis_m),
		"Ascending node": "—", "Peri. longitude": "%.3f°" % e.peri_longitude_deg,
		"True anomaly": "%.3f°" % e.true_anomaly_deg,
		"Specific energy": "%.4f MJ/kg" % (e.energy_m2ps2 / 1e6), "Semilatus rectum": Titles.distance(e.semilatus_m)}
	check("elements", _readings(), expected)
	var legend := _label("OrbitNote")
	check("expanded_note", legend.contains("meridian") and legend.contains("undefined"), true)
	check("keyboard", button and button.button_pressed and button.has_focus() and button.text.contains("Hide")
		and button.accessibility_name.contains("Hide"), true)
	await inspect("atlas_menu_details")
	await _return_focus(button)
	if button and button.has_focus():
		await press(KEY_ENTER)
	check("collapse", button and not button.button_pressed and button.has_focus() and _readings().is_empty(), true)
	if button:
		await click(PANEL + "Details")
	check("pointer", button and button.button_pressed and _readings() == expected, true)


func _move(point: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = point
	root.push_input(event, true)
	await process_frame


func _path_point() -> Vector2:
	var row: Dictionary = atlas.coast.at(643.5, atlas.focus_id)
	return atlas.plot.global_position + atlas.plot.project(row.position_m)


func _fits(button: Button) -> bool:
	var font := button.get_theme_font("font")
	var width := font.get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		button.get_theme_font_size("font_size")).x
	return width + button.get_theme_stylebox("normal").get_minimum_size().x <= button.size.x \
		and button.size.x <= console.get_node("Events").size.x


func _draft_time(tag: String, expected: float) -> void:
	planner = deck.get_node_or_null("Planner")
	check(tag + ".opened", planner and planner.visible and not atlas.visible, true)
	if not planner or not planner.visible:
		return
	await _wait()
	check(tag + ".epoch", planner.editing.epoch_s, expected)
	await _desk("Return")
	await click("Range/Chart/System")


func _preview() -> void:
	var plan: Button = console.get_node("Plan")
	var before := _state()
	check("now_fit", _fits(plan) and plan.text.contains("now"), true)
	await _move(_path_point())
	var delay: float = atlas.cursor_s
	check("hover", not atlas.pinned and delay > 0.0 and _label("Inspection").begins_with("PREVIEW")
		and console.get_node("Advance").disabled, true)
	check("preview_label", plan.text.contains("preview") and not plan.text.contains("pin"), true)
	var spoken := plan.accessibility_description
	check("preview_actions", plan.text.contains("N") and plan.text.contains("click") and plan.text.contains("now")
		and spoken.contains("preview") and spoken.contains("now") and spoken.contains("pin"), true)
	check("preview_fit", _fits(plan), true)
	await inspect("atlas_menu_preview")
	var epoch: float = atlas.coast.elapsed_s + delay
	await press(KEY_N)
	await _draft_time("hover_key", epoch)
	# Moving to the button leaves the path, so the same time would need a pin.
	await _move(_path_point())
	check("hover_again", atlas.cursor_s, delay)
	await _move(plan.get_global_rect().get_center())
	check("left_path", _state() == before and plan.text.contains("now") and _label("Inspection").begins_with("NOW"), true)
	check("now_action", plan.text.contains("Plan burn now") and not plan.accessibility_description.contains("preview"), true)
	await click(PANEL + "Plan")
	await _draft_time("hover_click", line.active().state.elapsed_s)
	check("hover_return", _state() == before, true)


func _cameras() -> void:
	var before := _state()
	var orientation: Basis = atlas.plot.basis
	var bases: Array[Basis] = []
	for id in ["ViewEdge", "ViewPlane", "ViewOrbit"]:
		var button: Button = console.get_node(id)
		var focus := button.get_theme_stylebox("focus") as StyleBoxFlat
		var hover := button.get_theme_stylebox("hover") as StyleBoxFlat
		await _move(button.get_global_rect().get_center())
		check(id + ".hover", button.is_hovered() and not button.has_focus(), true)
		await click(PANEL + id)
		check(id + ".action", button.flat and not button.toggle_mode and button.has_focus()
			and button.size == Vector2(68, 36) and hover.bg_color.a > 0.0
			and focus.border_color == UI.FOCUS and focus.border_width_top >= 2 and _fits(button), true)
		bases.append(atlas.plot.basis)
		await _move(console.get_node("Plan").get_global_rect().get_center())
		await press(KEY_TAB)
		await _reverse_tab()
		check(id + ".focus", button.has_focus() and not button.is_hovered(), true)
	check("camera_actions", bases[0] != bases[1] and orientation not in [bases[0], bases[1]]
		and bases[2] == orientation and _state() == before, true)


func _read_orbit() -> void:
	var direct := ["Local", "Moons", "System", "ViewOrbit", "ViewPlane", "ViewEdge", "Fit", "Gravity",
		"Back", "Destination", "Focus", "Orbit", "Target", "Transfer", "Plan", "Events", "Play", "Now"]
	check("controls", direct.all(func(id): return console.get_node(id).is_visible_in_tree()), true)
	check("initial_frame", _selected("Local", "Moons"), true)
	check("initial_tab", _selected("Orbit", "Transfer"), true)
	var e: Dictionary = atlas.orbit_snapshot()
	check("compact_note", null not in [e.apo_m, e.peri_m, e.period_s, e.inclination_deg]
		and _label("OrbitNote").is_empty(), true)
	check("paused", _label("Live").contains("Paused") and _label("Inspection").begins_with("NOW")
		and console.get_node("Advance").disabled, true)
	await inspect("atlas_menu_orbit")
	await _preview()
	await _field("Span")
	await _field("Time")
	await text_in(PANEL + "Time", "123")
	await press(KEY_ENTER)
	check("delay", [atlas.pinned, atlas.cursor_s, console.get_node("Advance").disabled], [true, 123.0, false])
	check("pin", _label("Inspection").begins_with("PIN") and _label("Live").contains("Paused"), true)
	var pinned := _state()
	var plan: Button = console.get_node("Plan")
	await _move(_path_point())
	check("pin_action", _state() == pinned and _label("Inspection").begins_with("PIN")
		and plan.text.contains("Plan burn at pin") and not plan.accessibility_description.contains("preview"), true)
	await _move(plan.get_global_rect().get_center())
	check("pin_retained", _state() == pinned and plan.text.contains("pin") and _fits(plan), true)
	await click(PANEL + "Plan")
	await _draft_time("pin_click", 543.0)
	check("pin_return", _state() == pinned, true)
	await _details()
	check("details_data", _state() == pinned, true)
	await _cameras()
	await click(PANEL + "Moons")
	await _inactive_pad("unfocused_pad")
	await click(PANEL + "ViewPlane")
	await press(KEY_F)
	check("system_mode", atlas.frame_mode == "moons" and _selected("Moons", "Local"), true)
	await click(PANEL + "Target")
	check("target", _selected("Target", "Orbit") and console.get_node("Passes").is_visible_in_tree(), true)
	check("no_overlay", _readings().is_empty() and not _details_visible(), true)
	check("target_note", _label("OrbitNote").is_empty(), true)
	await _inactive_pad("hidden_pad")
	check("same_pin", _state() == pinned, true)


func _transfer() -> void:
	await click(PANEL + "Transfer")
	check("transfer", _selected("Transfer", "Target") and not _details_visible() and _readings().is_empty(), true)
	await _field("Earliest")
	await _field("Altitude")
	await click(PANEL + "Find")
	check("offer", not atlas.solution.is_empty() and atlas.pinned and not console.get_node("Review").disabled, true)
	await type_digits(PANEL + "Altitude", "")
	_send(KEY_A, true)
	await process_frame
	await inspect("atlas_menu_transfer")
	await press(KEY_ESCAPE)
	var offer := _state()
	await click(PANEL + "Orbit")
	if _details_visible():
		await click(PANEL + "Details")
	check("pointer_collapse", _details_visible() and _readings().is_empty(), true)
	check("same_offer", _state() == offer, true)


func _grounded() -> void:
	var before: Dictionary = line.snapshot()
	if await _chart("pad"):
		console = atlas.console
		var e: Dictionary = atlas.orbit_snapshot()
		var note := _label("OrbitNote")
		check("ground_note", e.kind == "Grounded" and e.period_s == null and _readings().is_empty()
			and note.contains("undefined") and not note.contains("meridian"), true)
		await press(KEY_ESCAPE)
		await press(KEY_M)
		check("ground_return", deck.sky.visible and deck.rate == 0.0 and line.snapshot() == before, true)


func run() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = root.content_scale_size
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://atlas-menu.json"
	root.add_child(app)
	await process_frame
	await click("Workshop/Fly")
	deck = app.panels.Range
	line = app.session.line
	await _grounded()
	_tap("Range/Power/Guide")
	_tap("Range/Time/Speed0")
	await _advance("420")
	check("spire", [line.active().state.name, line.clock_s, line.computer().status], ["Spire", 420.0, "Orbit established"])
	if await _chart("entry"):
		console = atlas.console
		var initial: Dictionary = line.snapshot()
		# Refit the orbit after the visit on the pad.
		await press(KEY_F)
		await _read_orbit()
		await _transfer()
		check("unchanged", line.snapshot() == initial and deck.rate == 0.0 and not deck.busy(), true)
		# Two complete key strokes in one frame, before any physics callback.
		_send(KEY_SPACE)
		check("play", deck.rate == 1.0 and _label("Live").contains("Running"), true)
		_send(KEY_SPACE)
		check("pause", deck.rate == 0.0 and line.snapshot() == initial, true)
		await press(KEY_ESCAPE)
		check("back", not atlas.visible and deck.chart.visible and line.snapshot() == initial, true)
	print("DONE ", count)
	quit(1 if failed else 0)
