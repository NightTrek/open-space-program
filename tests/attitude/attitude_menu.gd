extends "res://tests/docking_day.gd"
## Follow a real Spire and then Plover. Every change goes through a viewport event.
const DIAL := "Range/Pointing/"
const DETAILS := "Telemetry/Details"
const UI = preload("res://client/program/palette.gd")
var page


func run() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = root.content_scale_size
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://attitude-menu.json"
	root.add_child(app)
	await process_frame
	await click("Workshop/Fly")
	deck = app.panels.Range
	line = app.session.line
	await click("Range/Attitude/Steering")
	page = app.get_node_or_null(DIAL)
	var status: Label = page.find_child("Status", true, false) if page else null
	check("entry", status != null, true)
	if not status:
		print("DONE ", count)
		quit(1)
		return
	var notice := status.get_global_rect()
	var action: Button = page.get_node("Engage")
	var box := action.get_global_rect()
	print("Spire · ", status.text, " · centre distance ", notice.get_center().distance_to(box.get_center()), " px")
	check("spire.paused", line.active().state.name == "Spire" and line.clock_s == 0.0 and
		deck.rate == 0.0 and not line.attitude().active() and not deck.busy(), true)
	check("spire.authority", status.text, "No steering authority")
	check("spire.at_action", status.is_visible_in_tree() and notice.position.x >= box.position.x and
		notice.end.x <= box.end.x and notice.end.y <= box.position.y and box.position.y - notice.end.y < notice.size.y, true)
	check("spire.permitted", action.text == "Engage hold" and not action.disabled, true)
	check("spire.warning", status.get_theme_color("font_color") == UI.SUN and
		action.accessibility_description.contains(status.text) and
		action.get_theme_stylebox("normal").bg_color != UI.PRIMARY, true)
	check("spire.disclosure", page.has_node(DETAILS), true)
	check("spire.terse", not page.get_node("Telemetry/YawMax").is_visible_in_tree(), true)
	await capture("attitude_menu_spire")
	if page.has_node(DETAILS):
		await _spire()
		await _plover()
	app.queue_free()
	await process_frame
	await _long_arm()
	print("DONE ", count)
	quit(1 if failed else 0)


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	failed = failed or not ok
	count += 1
	print("CASE ", JSON.stringify({"id": "ATTITUDE_MENU." + id, "ok": ok, "actual": actual, "expected": expected}))


func _marked(mode: String) -> bool:
	for key in page.MODES:
		var button: Button = page.get_node(key.capitalize())
		var selected: bool = key == mode
		if button.text != page.MODES[key] or button.button_pressed != selected:
			return false
		var ring: StyleBoxFlat = button.get_theme_stylebox("focus")
		if ring.border_width_left < 2 or ring.border_color != UI.FOCUS:
			return false
		for state in ["normal", "pressed", "hover", "hover_pressed"]:
			var face: StyleBoxFlat = button.get_theme_stylebox(state)
			if selected != (face.border_width_left >= 3) or (not selected and state == "normal" and face.bg_color.a > 0.0):
				return false
	return true


func _fits() -> bool:
	for label in page.telemetry.find_children("*", "Label", true, false):
		if not label.is_visible_in_tree():
			continue
		var font: Font = label.get_theme_font("font")
		var points: int = label.get_theme_font_size("font_size")
		if font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x > label.size.x:
			return false
		if not page.telemetry.get_global_rect().encloses(label.get_global_rect()):
			return false
	return true


func _values() -> Array:
	# Keep the local draft as well as the pilots, held inputs and bodies.
	return [line.snapshot(), deck.rate, deck.busy(), page.selected, page.target_id,
		page.get_node("Companion").selected, page.get_node("RollOffset").text, page.get_node("RollOffset").editable,
		page.get_node("Jets").text, page.get_node("Owner").text, page.get_node("Draft").text,
		page.get_node("Clock").text, page.get_node("Hint").text, page.get_node("Interval").text,
		page.get_node("Damping").text, page.reading].duplicate(true)


func _visible(open: bool) -> bool:
	for id in ["Storage", "Authority", "PitchRequest", "RollCommand", "YawMin", "YawMax"]:
		if page.get_node("Telemetry/" + id).is_visible_in_tree() != open:
			return false
	for id in ["Supply", "Used", "PitchError", "RollRate", "YawSlip"]:
		if not page.get_node("Telemetry/" + id).is_visible_in_tree():
			return false
	return page.get_node(DETAILS).button_pressed == open


func _hint_visible() -> bool:
	var hint: Label = page.get_node_or_null("Telemetry/ScaleHint")
	return hint != null and hint.is_visible_in_tree()


func _hint_fits(hint: Label) -> bool:
	if not hint or hint.text != "Hover for full values":
		return false
	for heading in page.telemetry.get_children():
		if heading is Label and heading.text == "Rotation":
			return heading.position.y == hint.position.y and heading.get_rect().end.x <= hint.position.x and _fits()
	return false


func _toggle(tag: String, keyboard: bool) -> void:
	var details: Button = page.get_node(DETAILS)
	var box := details.get_global_rect()
	var opening := not details.button_pressed
	var before := _values()
	if keyboard:
		await press(KEY_ENTER)
	else:
		await click(DIAL + DETAILS)
	check(tag + ".state", _visible(opening), true)
	check(tag + ".focus", details.has_focus() and box == details.get_global_rect(), true)
	check(tag + ".passive", _values() == before, true)


func _spire() -> void:
	var details: Button = page.get_node(DETAILS)
	check("spire.summary", _visible(false) and details.text.contains("Torque") and details.text.contains("actuators"), true)
	check("summary.fit", _fits(), true)
	check("scale.spire_closed", _hint_visible(), false)
	await _toggle("open", false)
	check("scale.spire_open", _hint_visible(), false)
	await press(KEY_TAB)
	check("next.control", page.get_node("Play").has_focus(), true)
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = KEY_TAB
		event.shift_pressed = true
		event.pressed = down
		root.push_input(event, true)
		await process_frame
	check("previous.control", details.has_focus(), true)
	await _toggle("close", true)
	await click(DIAL + "Engage")
	check("spire.armed", line.attitude().mode == "hold" and page.get_node("Draft").text == "ACTIVE", true)
	await click(DIAL + "Cancel")
	check("spire.released", not line.attitude().active() and line.clock_s == 0.0, true)
	var before: Dictionary = line.snapshot()
	for mode in page.MODES:
		var id: String = mode.capitalize()
		await click(DIAL + id)
		check("mode." + mode, page.selected == mode and _marked(mode), true)
	check("modes.private", line.snapshot() == before, true)
	await click(DIAL + "Hold")
	await press(KEY_TAB)
	await press(KEY_ENTER)
	check("mode.keyboard", page.selected == "target" and _marked("target"), true)
	await click(DIAL + "Engage")
	check("target.missing", page.get_node("Companion").disabled and page.get_node("Hint").text.contains("another flight"), true)
	await click(DIAL + "Prograde")
	await text_in(DIAL + "RollOffset", "bad")
	await click(DIAL + "Engage")
	check("draft.rejected", page.get_node("Hint").text.contains("finite roll") and line.snapshot() == before, true)
	await _toggle("invalid", false)
	await _toggle("invalid.close", true)
	await text_in(DIAL + "RollOffset", "21.5")
	await click(DIAL + "Jets")
	# The stationary launch has no prograde vector. A valid heading is
	# needed before the preview can query the selected steering jets.
	check("dry.prograde", page.get_node("Hint").text, "Velocity is zero in this primary's frame.")
	await click(DIAL + "Hold")
	check("dry.jets", page.get_node("Hint").text.contains("no lit monopropellant jets"), true)
	await _toggle("dry", false)
	await _toggle("dry.close", true)
	await press(KEY_T)
	check("spire.exit", not page.visible and line.snapshot() == before, true)


func _plover() -> void:
	await click("Range/Flights")
	await click("Range/Report/Rehearse")
	await click(FORM + "Confirm")
	await click(PILOT + "Return")
	await press(KEY_T)
	check("pair.warning", page.get_node("Owner").text == "Docking control" and
		page.get_node("Hint").text.contains("replaces"), true)
	await _toggle("pair", false)
	await _toggle("pair.close", true)
	await press(KEY_T)
	await click("Range/Flights")
	await click("Range/Report/End")
	await press(KEY_T)
	check("plover.active", line.active().state.name == "Plover" and line.control_owner() == "manual", true)
	await click(DIAL + "Retrograde")
	await text_in(DIAL + "RollOffset", "21.5")
	await click(DIAL + "Jets")
	await click(DIAL + "Engage")
	var pilot = line.attitude()
	check("plover.engage", pilot.mode == "retrograde" and pilot.snapshot().jets and
		pilot.snapshot().roll_deg == 21.5 and line.clock_s == 0.0, true)
	await _toggle("live", false)
	var initial: String = page.get_node("Telemetry/YawRequest").text
	await text_in(DIAL + "Interval", "0.41")
	await click(DIAL + "Advance")
	while deck.busy():
		await process_frame
	await process_frame
	var r: Dictionary = page.reading
	check("plover.step", line.clock_s == 0.41 and r.used_kg > 0.0 and not deck.busy() and _visible(true), true)
	check("plover.limited", r.limited and page.get_node("Status").text == "Torque limited", true)
	var telemetry = page.get_node("Telemetry")
	check("torque.update", telemetry.get_node("YawRequest").text != initial and
		telemetry.get_node("YawRequest").text == "%+.2f k" % (r.request_nm[2] * 0.001), true)
	check("torque.command", telemetry.get_node("PitchCommand").text, "%+.2f" % r.command_nm[0])
	check("torque.min", telemetry.get_node("YawMin").text, "%+.2f" % (r.bias_nm[2] + r.negative_nm[2]))
	check("torque.max", telemetry.get_node("YawMax").text, "%+.2f" % (r.bias_nm[2] + r.positive_nm[2]))
	check("wheel.storage", telemetry.get_node("Storage").text, "%.1f / %.1f N·m·s" %
		[Line.Craft.F.norm(r.wheel_nms), r.wheel_capacity_nms])
	check("wheel.power", telemetry.get_node("Authority").text, "%.1f / %.1f N·m" % [r.wheel_nm, r.gimbal_nm])
	check("jets.supply", telemetry.get_node("Supply").text, "%d / %.3f kg" % [r.jet_count, r.jet_fuel_kg])
	check("jets.cost", telemetry.get_node("Used").text, "%.4f kg" % line.active().state.burned_kg)
	check("details.fit", _fits(), true)
	var hint: Label = telemetry.get_node_or_null("ScaleHint")
	var request: Label = telemetry.get_node("YawRequest")
	check("scale.live", _hint_visible() and request.tooltip_text == "%+.2f N·m" % r.request_nm[2] and
		request.accessibility_description == request.tooltip_text, true)
	check("scale.fit", _hint_fits(hint), true)
	check("scale.passive", hint != null and hint.mouse_filter == Control.MOUSE_FILTER_IGNORE and
		hint.focus_mode == Control.FOCUS_NONE and page.get_node("Advance").has_focus(), true)
	await capture("attitude_menu_torque")
	await _toggle("limited", false)
	check("scale.collapsed", _hint_visible(), false)
	check("summary.limited", page.get_node("Status").text == "Torque limited" and
		page.get_node("Status").is_visible_in_tree(), true)
	await click(DIAL + "Target")
	await click(DIAL + "Companion")
	var popup: PopupMenu = page.get_node("Companion").get_popup()
	check("target.picker", popup.visible and popup.item_count == 2, true)
	for i in popup.item_count:
		if popup.get_focused_item() == 1:
			break
		await press(KEY_DOWN)
	await press(KEY_ENTER)
	await click(DIAL + "RollLock")
	check("target.preview", page.target_id == 3 and page.get_node("Draft").text == "PREVIEW" and
		pilot.mode == "retrograde" and not page.get_node("RollOffset").editable, true)
	await _toggle("target", false)
	await _toggle("target.close", true)
	check("target.cost", telemetry.get_node("Used").text, "%.4f kg" % r.used_kg)
	await click(DIAL + "Engage")
	pilot = line.attitude()
	check("target.accepted", pilot.mode == "target" and pilot.target_id == 3 and not pilot.snapshot().roll_lock, true)
	await click(DIAL + "Cancel")
	check("plover.return", not pilot.active() and line.clock_s == 0.41 and page.get_node("Draft").text == "PREVIEW", true)


# A deliberately long radial gap amplifies the actual solid motor bias.
# This is a scale and sign check, without moving the range clock.
func _long_arm() -> void:
	page = load("res://client/attitude/view.gd").new()
	root.add_child(page)
	for side in ["port", "starboard"]:
		var plan := Library.Plan.new()
		var example := Line.new()
		var ready := plan.place("harbor_extended") and plan.place("carousel", 1, "top") and \
			plan.place("viaduct", 1, side, {"gap_m": 7500.0}) and example.launch(plan.snapshot()) and \
			example.command("stage") and example.command("throttle", 1.0)
		check(side + ".launch", ready, true)
		if not ready:
			continue
		var before := example.snapshot()
		page.present(example.active(), example.attitude())
		var details: Button = page.get_node(DETAILS)
		if not details.button_pressed:
			details.grab_focus()
			await press(KEY_ENTER)
		await process_frame
		check(side + ".fit", _visible(true) and _fits() and example.snapshot() == before, true)
		var r: Dictionary = page.reading
		var fields := {"YawMin": r.bias_nm[2] + r.negative_nm[2], "YawMax": r.bias_nm[2] + r.positive_nm[2],
			"YawCommand": r.command_nm[2]}
		for key in fields:
			var value: float = fields[key]
			var label: Label = page.telemetry.get_node(key)
			var full := "%+.2f N·m" % value
			check(side + "." + key, [label.text, label.tooltip_text, label.accessibility_description],
				["%+.2f G" % (value / 1e9), full, full])
		check(side + ".scale", _hint_visible() and details.has_focus(), true)
		if side == "port":
			# Keep the disclosure open while the readings change scale twice.
			var stock := Line.new()
			var launched := stock.launch(store.bench.snapshot())
			if launched:
				page.present(stock.active(), stock.attitude())
			check("scale.ordinary", launched and _visible(true) and not _hint_visible() and details.has_focus(), true)
	page.queue_free()
	await process_frame
