extends "res://tests/flyline_ui.gd"
## Exercise the same physical range and pointer targets as flyline_ui.
const UI = preload("res://client/program/palette.gd")
const RECTS := {
	"Runway": Rect2(14, 5, 92, 27), "Departure": Rect2(112, 5, 111, 27),
	"Target": Rect2(14, 61, 107, 35), "Guide": Rect2(14, 103, 209, 33),
	"Throttle": Rect2(16, 174, 205, 24), "Full": Rect2(14, 204, 101, 33),
	"Cut": Rect2(122, 204, 101, 33), "Stage": Rect2(14, 300, 209, 43),
	"Gear": Rect2(14, 359, 101, 33), "Flap": Rect2(122, 359, 101, 33),
	"Damp": Rect2(14, 403, 101, 33), "Brake": Rect2(122, 403, 101, 33),
	"Chute": Rect2(14, 447, 101, 33), "Secure": Rect2(122, 447, 101, 33)}
var panel: Control


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("power." + id, actual, expected)


func _contrast(ink: Color, fill: Color) -> float:
	var a := fill.blend(ink).srgb_to_linear().get_luminance()
	var b := fill.srgb_to_linear().get_luminance()
	return (maxf(a, b) + 0.05) / (minf(a, b) + 0.05)


func _target_contrast(target: LineEdit) -> bool:
	var face := "normal" if target.editable else "read_only"
	var ink := target.get_theme_color("font_color" if target.editable else "font_uneditable_color")
	var background := UI.PANEL.blend(target.get_theme_stylebox(face).bg_color)
	var focused := background.blend(target.get_theme_stylebox("focus").bg_color)
	return _contrast(ink, background) >= 4.5 and _contrast(ink, focused) >= 4.5


func _tooltip_faces() -> Dictionary:
	var faces := {}
	for id in ["Gear", "Guide", "Throttle"]:
		var item: Control = panel.get_node(id)
		var box := item.get_theme_stylebox("panel", "TooltipPanel") as StyleBoxFlat
		# Save the colors too, so mutating a cached box in place is observable.
		var fill := box.bg_color if box and box.draw_center else Color.TRANSPARENT
		faces[id] = {"box": box, "fill": fill, "ink": item.get_theme_color("font_color", "TooltipLabel")}
	return faces


func _guided_tooltips(before: Dictionary) -> void:
	var faces := _tooltip_faces()
	var flights: Button = app.get_node("Flights")
	var outside := flights.get_theme_stylebox("panel", "TooltipPanel")
	var shared := []
	for id in faces:
		var face: Dictionary = faces[id]
		# A single warning can span the bright hull and the dark water.
		var white := _contrast(face.ink, Color.WHITE.blend(face.fill))
		var black := _contrast(face.ink, Color.BLACK.blend(face.fill))
		var legible := face.box != null and minf(white, black) >= 4.5
		check("tooltip." + id + ".contrast", {} if legible else {"white": white, "black": black}, {})
		if face.box == outside:
			shared.append(id)
	check("tooltip.local", shared, [])
	check("tooltip.takeover", faces == before, true)


func _marked(id: String) -> bool:
	var mark := panel.get_node_or_null(id + "/Active") as ColorRect
	return mark and mark.is_visible_in_tree() and mark.size.y >= 2 and mark.mouse_filter == Control.MOUSE_FILTER_IGNORE


func _cue(id: String) -> String:
	var item: Control = panel.get_node(id)
	return item.tooltip_text if item.tooltip_text == item.accessibility_description else ""


func _hover(position: Vector2) -> Control:
	var motion := InputEventMouseMotion.new()
	motion.position = position
	root.push_input(motion, true)
	return root.gui_get_hovered_control()


func _faces() -> Array:
	var result := []
	for id in ["Guide", "Stage", "Gear", "Flap", "Damp", "Brake", "Chute", "Secure"]:
		result.append(panel.get_node(id).get_theme_stylebox("normal"))
	return result


func _layout(tag: String, primary: String, accent: Color) -> void:
	var moved := []
	var clipped := []
	var flat := true
	var contrast := true
	var focus := true
	var named := true
	for id in RECTS:
		var item: Control = panel.get_node(id)
		if item.get_rect() != RECTS[id] or not item.is_visible_in_tree():
			moved.append(id)
		named = named and not item.accessibility_name.is_empty() and not item.accessibility_description.is_empty()
		if not item is Button:
			continue
		var font := item.get_theme_font("font")
		if font.get_string_size(item.text, HORIZONTAL_ALIGNMENT_LEFT, -1, item.get_theme_font_size("font_size")).x > item.size.x:
			clipped.append(id)
		var idle: StyleBoxFlat = item.get_theme_stylebox("normal")
		if id != primary:
			flat = flat and idle.bg_color.a == 0 and idle.shadow_size == 0
		var ring: StyleBoxFlat = item.get_theme_stylebox("focus")
		focus = focus and ring.border_color == UI.FOCUS and ring.border_width_top >= 2 and \
			(ring.expand_margin_top > ring.border_width_top or _contrast(ring.border_color, UI.PANEL.blend(idle.bg_color)) >= 3)
		for state in ["normal", "hover", "pressed", "disabled"]:
			var fill := UI.PANEL.blend(item.get_theme_stylebox(state).bg_color)
			var key := "font_color" if state == "normal" else "font_%s_color" % state
			contrast = contrast and _contrast(item.get_theme_color(key), fill) >= 4.5
	check(tag+".positions", moved, [])
	check(tag+".text", clipped, [])
	check(tag+".primary", panel.get_node(primary).get_theme_stylebox("normal").bg_color, accent)
	check(tag+".secondary", flat, true)
	check(tag+".focus", focus, true)
	check(tag+".contrast", contrast, true)
	check(tag+".named", named, true)


func _tap(path: String) -> void:
	# Pause in the same frame so guidance cannot stage before manual takeover.
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = app.get_node(path).get_global_rect().get_center()
		event.pressed = down
		root.push_input(event, true)


func _pad() -> void:
	_layout("spire", "Guide", UI.PRIMARY)
	check("bounds", panel.get_global_rect(), Rect2(1029, 133, 237, 506))
	check("gear_setting", _marked("Gear") and panel.get_node("Gear").accessibility_description.contains("command")
		and panel.get_node("Gear").accessibility_description.contains("100%"), true)
	var shortcuts := {"Runway":"R", "Departure":"H", "Full":"Z", "Cut":"X", "Stage":"Enter",
		"Gear":"G", "Flap":"F", "Brake":"B", "Chute":"P"}
	check("keys", shortcuts.keys().all(func(id): return panel.get_node(id).accessibility_description.contains(
		"Shortcut " + shortcuts[id])), true)
	var cut: Button = panel.get_node("Cut")
	check("solid_cut", cut.get_tooltip() == "Cut throttle. Lit solid motors keep burning. Shortcut X."
		and cut.accessibility_description == cut.get_tooltip(), true)
	var at: Label = panel.get("_flight")
	# The status shares its top two rows with the Runway and Departure targets.
	for id in ["Runway", "Departure"]:
		var button: Button = panel.get_node(id)
		check(id+".edge", _hover(button.get_global_rect().end - Vector2.ONE) == button, true)
	var before := line.snapshot()
	var faces := _faces()
	var tooltips := _tooltip_faces()
	# A stopped pilot can change the status while the control owner stays manual.
	var pilot = line.computer()
	var original: String = pilot.status
	var message := "No restart thrust • manual control"
	var font := at.get_theme_font("font")
	var points := at.get_theme_font_size("font_size")
	pilot.status = message
	app.refresh()
	check("status", _hover(at.get_global_rect().get_center()) == at and at.get_tooltip() == at.text and
		at.accessibility_name == at.text and at.text == message and
		font.get_string_size(message, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x > at.size.x, true)
	pilot.status = original
	app.refresh()
	check("short_status", _hover(at.get_global_rect().get_center()) == at and at.text == "Manual" and
		at.get_tooltip().is_empty() and at.accessibility_name == at.text and
		font.get_string_size(at.text, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x <= at.size.x, true)
	check("stable", faces == _faces() and line.snapshot() == before, true)
	check("tooltip.refresh", _tooltip_faces() == tooltips, true)
	await capture("power_rocket")
	await press(KEY_H)
	check("departure", app.get_node("Departure").is_visible_in_tree(), true)
	await press(KEY_H)
	await click("Power/Secure")
	check("secured", line.active().state.secured and _marked("Secure") and panel.get_node("Secure").text == "Release", true)
	await click("Power/Secure")
	check("release", not line.active().state.secured and not _marked("Secure"), true)
	await text_in("Power/Target", "165")
	var target: LineEdit = panel.get_node("Target")
	check("editable_ink", target.editable and _target_contrast(target), true)
	app.refresh()
	await press(KEY_H)
	check("editing", target.has_focus() and target.text == "165" and not app.get_node("Departure").visible, true)
	await press(KEY_ESCAPE)
	check("leave_field", not target.has_focus() and line.active().state.stage == 0, true)
	_tap("Power/Guide")
	_tap("Time/Speed0")
	check("target", line.computer().active() and line.computer().state.target_m == 165000.0 and
		not panel.get_node("Target").editable and panel.get_node("Guide").text == "Take manual control", true)
	check("readonly_ink", not target.editable and _target_contrast(target), true)
	check("guidance_status", at.text == "Vertical departure" and at.accessibility_name == at.text
		and at.get_tooltip().is_empty(), true)
	_layout("takeover", "Guide", UI.SUN)
	_guided_tooltips(tooltips)
	await capture("power_takeover")
	await click("Power/Guide")
	check("manual", not line.computer().active() and panel.get_node("Guide").text == "Guide to orbit" and
		panel.get_node("Target").editable and panel.get_node("Guide").get_theme_stylebox("normal").bg_color == UI.PRIMARY, true)


func _release() -> void:
	panel.get_node("Throttle").value = 0.417
	check("precision", is_equal_approx(line.active().state.controls.throttle, 0.417) and panel.get("_percent").text == "42 %", true)
	await press(KEY_Z)
	check("full", line.active().state.controls.throttle, 1.0)
	root.gui_release_focus()
	await press(KEY_ENTER)
	check("stage", line.active().state.stage == 1 and panel.get_node("Stage").text.begins_with("Stage 1"), true)
	await jump("5")
	var s: Dictionary = line.active().state
	check("instruments", panel.get("_thrust").text == "%.2f kN   •   %.1f kg/s" % [s.thrust_n * 0.001, s.flow_kg_s] and
		panel.get("_fuel").text == "%.1f kg propellant" % s.fuel_kg, true)
	check("capture.off", _cue("Secure").contains("Arm capture on contact") and
		_cue("Secure").contains("propulsion off"), true)
	await click("Power/Secure")
	check("arm", s.secure_on_contact and _marked("Secure") and panel.get_node("Secure").text == "On contact", true)
	check("capture.armed", _cue("Secure").contains("Select to disarm") and
		_cue("Secure").contains("propulsion off"), true)
	await click("Power/Secure")
	check("disarm", not s.secure_on_contact and not _marked("Secure"), true)
	await click("Power/Stage")
	check("spent", line.pieces().size() == 2 and panel.get_node("Stage").disabled and
		panel.get_node("Stage").text == "Staging complete", true)
	await press(KEY_X)
	check("cut", line.active().state.controls.throttle, 0.0)
	await press(KEY_P)
	check("deploy", line.active().state.controls.parachute and _marked("Chute") and
		panel.get_node("Chute").text.begins_with("Cut chute"), true)
	await click("Power/Chute")
	check("cut_chute", not line.active().state.controls.parachute and not _marked("Chute"), true)
	await click("Flights")
	await click("Report/Focus1")
	check("detached", line.focus == 1 and panel.get_node("Guide").disabled and
		panel.get_node("Guide").accessibility_description.contains("Detached"), true)


func _aircraft(workshop: Workshop) -> void:
	check("aircraft", workshop.library.example("swift") and workshop.rollout(), true)
	app.present(workshop)
	_layout("swift", "Stage", UI.PRIMARY)
	await press(KEY_R)
	check("runway", app.get_node("Aircraft").is_visible_in_tree(), true)
	await press(KEY_R)
	for pair in [["Gear", KEY_G], ["Flap", KEY_F], ["Brake", KEY_B]]:
		var id: String = pair[0]
		var key := id.to_lower()
		var start: float = line.active().state.controls[key]
		await press(pair[1])
		var desc: String = panel.get_node(id).accessibility_description
		check(key+".key", line.active().state.controls[key] == 1.0 - start and _marked(id) == (start == 0) and
			desc.contains("command 100%" if start == 0 else "command 0%"), true)
		await click("Power/" + id)
		check(key+".click", line.active().state.controls[key] == start and _marked(id) == (start != 0), true)
	await click("Power/Damp")
	check("damp", line.active().state.controls.damping == 0.75 and _marked("Damp") and
		panel.get_node("Damp").accessibility_description.contains("75%"), true)
	await capture("power_aircraft")
	await click("Flights")
	await click("Report/Focus0")
	check("rocket_again", line.selected == 0 and not _marked("Damp") and panel.get_node("Stage").disabled, true)
	await click("Flights")
	await click("Report/Focus2")
	check("swift_again", line.selected == 1 and _marked("Damp") and not panel.get_node("Stage").disabled, true)
	await click("Power/Damp")
	check("damp_off", line.active().state.controls.damping == 0.0 and not _marked("Damp"), true)
	await press(KEY_R)
	await click("Aircraft/Circuit")
	await click("Aircraft/Stage")
	await click("Aircraft/Engage")
	await press(KEY_R)
	check("other_pilot", line.control_owner() == "aircraft" and _cue("Gear").contains("command")
		and not _cue("Gear").contains("ascent"), true)
	var switches := ["Gear", "Flap", "Damp", "Brake", "Chute", "Secure", "Guide"]
	var controls := switches + ["Throttle", "Full", "Cut"]
	check("circuit.warning", controls.filter(func(id):
		var detail := _cue(id)
		return (not detail.contains("releases the aircraft pilot") or detail.contains("cuts throttle")
			or detail.contains("ascent"))), [])
	check("circuit.gear_hint", _cue("Gear").contains("keeps the throttle setting"), true)
	var s: Dictionary = line.active().state
	var gear: float = s.controls.gear
	var expected := [s.controls.throttle, s.fuel_kg, s.stage, line.clock_s]
	await click("Power/Gear")
	check("circuit.takeover", [line.control_owner(), line.aircraft().active(), s.controls.gear,
		panel.get_node("Target").editable], ["manual", false, 1.0 - gear, true])
	check("circuit.still", [s.controls.throttle, s.fuel_kg, s.stage, line.clock_s], expected)
	check("circuit.manual", controls.filter(func(id):
		return _cue(id).is_empty() or _cue(id).contains("aircraft pilot")), [])


func _held_warning(gear: Button) -> void:
	# Use Godot's timer and mouse dispatch so this also tests popup placement.
	var before := line.snapshot()
	var focus := root.gui_get_focus_owner()
	var motion := InputEventMouseMotion.new()
	motion.position = gear.get_global_rect().get_center()
	motion.global_position = motion.position
	root.push_input(motion, true)
	var delay := float(ProjectSettings.get_setting("gui/timers/tooltip_delay_sec", 0.5))
	await create_timer(delay).timeout
	await process_frame
	await process_frame
	var tip: PopupPanel
	for child in gear.get_children():
		if child is PopupPanel and child.visible and child.theme_type_variation == &"TooltipPanel":
			tip = child
	var native := is_instance_valid(tip) and tip.is_embedded()
	check("warning.shown", native and root.gui_get_hovered_control() == gear, true)
	var caption: Label = tip.get_child(0) as Label if native and tip.get_child_count() == 1 else null
	var box := Rect2(tip.position, tip.size) if native else Rect2()
	var area := panel.get_global_rect()
	var clock: Control = app.get_node("Time")
	check("warning.clear", native and root.get_visible_rect().encloses(box)
		and box.end.x < area.position.x and not clock.get_global_rect().intersects(box), true)
	check("warning.copy", caption != null and caption.text == gear.accessibility_description
		and caption.get_line_count() == caption.get_visible_line_count()
		and Rect2(Vector2.ZERO, box.size).encloses(caption.get_global_rect()), true)
	check("warning.still", root.gui_get_focus_owner() == focus and line.snapshot() == before and not app.busy(), true)
	_hover(Vector2(640, 380))
	await process_frame
	check("warning.dismiss", not is_instance_valid(tip) or not tip.visible, true)


func _guided_gear() -> void:
	# A fresh Spire has no landing gear, but its Gear command still takes control.
	var launch := Workshop.new()
	line = launch.line
	check("ascent.launch", launch.rollout(), true)
	app.present(launch)
	_tap("Power/Guide")
	_tap("Time/Speed0")
	await jump("1")
	var s: Dictionary = line.active().state
	check("ascent.powered", line.control_owner() == "ascent" and app.rate == 0.0 and line.clock_s == 1.0 and
		s.thrust_n > 0.0 and s.controls.throttle == 1.0 and s.controls.gear == 1.0, true)
	var switches := ["Gear", "Flap", "Damp", "Brake", "Chute", "Secure", "Stage", "Guide"]
	check("ascent.switches", switches.filter(func(id):
		var detail := _cue(id)
		return not (detail.contains("If accepted") and detail.contains("cancels ascent guidance and cuts throttle")
			and detail.contains("Lit solid motors keep burning"))), [])
	check("ascent.power", ["Throttle", "Full", "Cut"].filter(func(id):
		var detail := _cue(id)
		return not detail.contains("cancels ascent guidance") or detail.contains("and cuts throttle")), [])
	await _held_warning(panel.get_node("Gear"))
	var before := [line.clock_s, s.stage, s.fuel_kg, line.pieces().size()]
	await click("Power/Gear")
	check("ascent.gear", [line.control_owner(), line.computer().active(), s.controls.gear, s.controls.throttle,
		_marked("Gear"), panel.get_node("Target").editable], ["manual", false, 0.0, 0.0, false, true])
	check("ascent.still", [line.clock_s, s.stage, s.fuel_kg, line.pieces().size()], before)
	check("ascent.manual", (switches + ["Full", "Cut", "Throttle"]).filter(func(id):
		return _cue(id).is_empty() or _cue(id).contains("ascent guidance")), [])


func _engage_circuit() -> void:
	await press(KEY_R)
	await click("Aircraft/Circuit")
	await click("Aircraft/Engage")
	await press(KEY_R)


func _powered_swift() -> void:
	var launch := Workshop.new()
	line = launch.line
	check("swift.launch", launch.library.example("swift") and launch.rollout(), true)
	app.present(launch)
	# Stage from the deck while Circuit still owns the unstaged aircraft.
	await _engage_circuit()
	var stage: Button = panel.get_node("Stage")
	check("swift.unstaged", line.control_owner() == "aircraft" and line.active().state.stage == 0
		and stage.is_visible_in_tree() and not stage.disabled and stage.text.begins_with("Stage 0"), true)
	check("swift.stage_warning", stage.accessibility_name == "Stage 0" and _cue("Stage").contains("Shortcut Enter")
		and _cue("Stage").contains("releases the aircraft pilot") and not _cue("Stage").contains("cuts throttle"), true)
	await click("Power/Stage")
	check("swift.stage_release", [line.control_owner(), line.aircraft().active(), line.active().state.stage,
		stage.disabled, stage.text, _cue("Stage")], ["manual", false, -1, true, "Staging complete", "No remaining stage actions."])

	# Engagement alone leaves throttle at zero. Let the pilot power the jet.
	await _engage_circuit()
	await jump("1")
	var s: Dictionary = line.active().state
	check("swift.powered", line.control_owner() == "aircraft" and line.clock_s == 1.0 and app.rate == 0.0
		and s.controls.throttle > 0.0 and s.thrust_n > 0.0 and s.burned_kg > 0.0, true)
	check("swift.gear_warning", _cue("Gear").contains("releases the aircraft pilot")
		and _cue("Gear").contains("keeps the throttle setting"), true)
	var gear: float = s.controls.gear
	var throttle: float = s.controls.throttle
	var before := [line.clock_s, s.fuel_kg, s.stage]
	await click("Power/Gear")
	check("swift.gear_release", [line.control_owner(), line.aircraft().active(), s.controls.gear,
		_marked("Gear")], ["manual", false, 1.0 - gear, gear == 0.0])
	check("swift.gear_power", [s.controls.throttle, panel.get_node("Throttle").value, line.clock_s, s.fuel_kg,
		s.stage], [throttle, throttle, before[0], before[1], before[2]])
	check("swift.gear_cleared", _cue("Gear").contains("Gear command") and not _cue("Gear").contains("aircraft pilot"), true)

	# Re-engage at the same instant. Cut must release the pilot and close the throttle.
	await _engage_circuit()
	check("swift.cut_ready", line.control_owner() == "aircraft" and s.controls.throttle > 0.0 and s.thrust_n > 0.0
		and _cue("Cut").contains("releases the aircraft pilot") and not _cue("Cut").contains("keeps the throttle"), true)
	await click("Power/Cut")
	check("swift.cut_release", [line.control_owner(), line.aircraft().active(), s.controls.throttle,
		panel.get_node("Throttle").value, s.thrust_n], ["manual", false, 0.0, 0.0, 0.0])
	check("swift.cut_still", [line.clock_s, s.fuel_kg, s.stage], before)
	check("swift.cut_cleared", _cue("Cut"), "Cut throttle. Lit solid motors keep burning. Shortcut X.")


func _burn_warning(id: String) -> bool:
	var tip := _cue(id).to_lower()
	return (tip.contains("schedule") or tip.contains("maneuver")) and (tip.contains("interrupt")
		or tip.contains("disarm") or tip.contains("cancel") or tip.contains("stop"))


func _scheduled_burn() -> void:
	var launch := Workshop.new()
	line = launch.line
	check("burn.launch", launch.rollout(), true)
	app.present(launch)
	await click("Power/Stage")
	var manual := _cue("Gear")
	var node := {"epoch_s": 0.0, "forward_mps": 0.0, "outward_mps": 100.0, "normal_mps": 0.0}
	check("burn.queue", line.burn("add", node) and line.burn("arm") and line.control_owner() == "burn", true)
	app.refresh()
	var pending: Array = line.burns().snapshot().nodes
	check("burn.queued_warning", _burn_warning("Gear"), true)
	# Before the first tick the same switch disarms without consuming the node.
	await click("Power/Gear")
	var draft := line.burns().snapshot()
	check("burn.queued_release", [line.control_owner(), line.clock_s, draft.nodes, draft.history],
		["manual", 0.0, pending, []])
	check("burn.rearm", line.burn("arm"), true)
	app.refresh()
	await jump("0.3125")
	var s: Dictionary = line.active().state
	check("burn.powered", line.control_owner() == "burn" and app.rate == 0.0 and line.clock_s == 0.3125
		and s.controls.throttle > 0.0 and s.thrust_n > 0.0 and s.burned_kg > 0.0, true)
	var firing := line.snapshot()
	var before := [line.clock_s, s.fuel_kg, s.stage]
	var gear: Button = panel.get_node("Gear")
	var hovered := _hover(gear.get_global_rect().get_center())
	await process_frame
	check("burn.hover", hovered == gear and line.snapshot() == firing, true)
	check("burn.gear_warning", _burn_warning("Gear") and _cue("Gear").to_lower().contains("cuts throttle"), true)
	await click("Power/Gear")
	check("burn.release", [line.control_owner(), s.controls.gear, s.controls.throttle, s.thrust_n, _cue("Gear")],
		["manual", 1.0, 0.0, 0.0, manual])
	var interrupted := line.burns().snapshot()
	check("burn.interrupted", interrupted.nodes.is_empty() and interrupted.history.size() == 1
		and interrupted.history[0].outcome == "Interrupted", true)
	check("burn.still", [line.clock_s, s.fuel_kg, s.stage], before)

	# Repeat at the same instant. A throttle command applies its own setting.
	check("burn.restore", line.restore(firing), true)
	app.refresh()
	check("burn.power_warning", ["Throttle", "Full"].filter(func(id):
		return not _burn_warning(id) or _cue(id).to_lower().contains("cuts throttle")), [])
	await click("Power/Full")
	check("burn.override", [line.control_owner(), line.active().state.controls.throttle, line.clock_s,
		line.active().state.fuel_kg], ["manual", 1.0, before[0], before[1]])


func _move_throttle() -> void:
	var slider: HSlider = panel.get_node("Throttle")
	var at := slider.global_position + slider.size * Vector2(0.78, 0.5)
	_hover(at)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		event.position = at
		event.pressed = down
		root.push_input(event, true)
		await process_frame
	await physics_frame
	await process_frame


func _paired_throttle() -> void:
	var shop := Workshop.new()
	line = shop.line
	var approach := {"pitch_deg": 0.0, "yaw_deg": 0.0, "roll_deg": 0.0, "right_m": 0.0,
		"up_m": 0.0, "right_mps": 0.0, "up_mps": 0.0, "closure_mps": 0.07, "gap_m": 0.002, "activate": false}
	var locked := line.rehearse({}, {}, 2, 2, approach) and line.advance(0.125) and line.control_owner() == "locked"
	check("pair.locked", locked, true)
	if not locked:
		return
	app.present(shop)
	await process_frame
	var commands := ["Gear", "Stage", "Full", "Cut", "Throttle"]
	check("pair.locked_hints", commands.filter(func(id):
		return not _cue(id).to_lower().contains("release the joint")), [])
	var held := line.snapshot()
	var slider: HSlider = panel.get_node("Throttle")
	await _move_throttle()
	check("pair.refused", line.reason == Line.Formation.RELEASE_FIRST and line.snapshot() == held, true)
	check("pair.thumb", [slider.value, panel.get("_percent").text], [0.0, "0 %"])
	check("pair.release", line.berth("release") and line.control_owner() == "berthing", true)
	app.refresh()
	check("pair.free_hints", commands.filter(func(id):
		return not _cue(id).to_lower().contains("ends the docking pair")), [])
	var fuel: float = line.active().state.fuel_kg
	await _move_throttle()
	var demand: float = line.active().state.controls.throttle
	check("pair.accept", line.control_owner() == "manual" and line.berth_ids(1).is_empty()
		and line.berth_ids(2).is_empty() and demand > 0.5 and slider.value == demand, true)
	check("pair.still", [line.clock_s, app.rate, line.active().state.fuel_kg], [0.125, 0.0, fuel])


func run() -> void:
	var workshop := Workshop.new()
	line = workshop.line
	check("launch", workshop.rollout(), true)
	app = Deck.new()
	root.add_child(app)
	await process_frame
	app.present(workshop)
	panel = app.get_node("Power")
	await _pad()
	await _release()
	await _aircraft(workshop)
	await _guided_gear()
	await _powered_swift()
	await _scheduled_burn()
	await _paired_throttle()
	app.queue_free()
	await process_frame
	print("DONE ", count)
	quit(1 if failed else 0)
