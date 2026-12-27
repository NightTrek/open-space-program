extends "res://tests/attitude/attitude_menu.gd"
## Exercise the sandbox's own keyboard path, including the live Plover turn.
const INSPECT := "Telemetry/Inspect"


func run() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = root.content_scale_size
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://attitude-precision.json"
	root.add_child(app)
	await process_frame
	await click("Workshop/Fly")
	deck = app.panels.Range
	line = app.session.line
	await _unscaled()
	await _turn()
	await _leave()
	app.queue_free()
	await process_frame
	await _fixtures()
	print("DONE ", count)
	quit(1 if failed else 0)


func _back_tab() -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = KEY_TAB
		event.shift_pressed = true
		event.pressed = down
		root.push_input(event, true)
		await process_frame


func _turn() -> void:
	await click("Range/Flights")
	await click("Range/Report/Rehearse")
	await click(FORM + "Confirm")
	await click(PILOT + "Return")
	await click("Range/Flights")
	await click("Range/Report/End")
	await press(KEY_T)
	page = app.get_node(DIAL)
	await click(DIAL + "Retrograde")
	await text_in(DIAL + "RollOffset", "21.5")
	await click(DIAL + "Jets")
	await click(DIAL + "Engage")
	await text_in(DIAL + "Interval", "0.41")
	await click(DIAL + "Advance")
	while deck.busy():
		await process_frame
	await process_frame
	check("precision.plover", line.active().state.name == "Plover" and line.clock_s == 0.41 and
		deck.rate == 0.0 and page.reading.limited and line.attitude().mode == "retrograde", true)
	var before := _values()
	for i in 3:
		await _back_tab()
	check("precision.details", page.get_node(DETAILS).has_focus(), true)
	if not page.get_node(DETAILS).has_focus():
		return
	await press(KEY_ENTER)
	var yaw: Label = page.telemetry.get_node("YawRequest")
	check("precision.mouse", _visible(true) and _hint_visible() and yaw.text == "-2.35 k" and
		yaw.tooltip_text == "%+.2f N·m" % page.reading.request_nm[2], true)
	await press(KEY_TAB)
	var target := root.gui_get_focus_owner()
	check("precision.keyboard", str(target.name) if target else "", "Inspect")
	if target and target.name == "Inspect":
		await _plover_keys(target)
	check("precision.paused", _values() == before, true)


func _unscaled() -> void:
	await press(KEY_T)
	page = app.get_node(DIAL)
	var before := _values()
	await click(DIAL + DETAILS)
	check("precision.unscaled", _visible(true) and not _hint_visible() and
		not page.get_node(INSPECT).is_visible_in_tree(), true)
	await press(KEY_TAB)
	check("precision.play", page.get_node("Play").has_focus(), true)
	await _back_tab()
	check("precision.back", page.get_node(DETAILS).has_focus(), true)
	await press(KEY_ENTER)
	check("precision.unscaled.close", _visible(false) and _values() == before, true)
	await press(KEY_T)


func _inside(button: Button) -> bool:
	var font := button.get_theme_font("font")
	var points := button.get_theme_font_size("font_size")
	var ink := font.get_multiline_string_size(button.text, HORIZONTAL_ALIGNMENT_CENTER, -1, points)
	var box := button.get_rect()
	return _fits() and Rect2(16, 0, 348, 40).encloses(box) and ink.x + 8 <= box.size.x and ink.y <= box.size.y


# Include antialiased pixels. A gap of zero means the outline touches ink
# even when it did not replace any glyph pixels in the original label.
func _clear_pixels(frame: Image, box: Rect2i) -> int:
	var gap := box.size.x
	for y in range(box.position.y + 1, box.end.y - 2):
		var edges: Array[int] = []
		for x in range(box.position.x - 4, box.end.x + 3):
			if frame.get_pixel(x, y).to_rgba32() == UI.FOCUS.to_rgba32():
				edges.append(x)
		if edges.size() != 2:
			return -1
		for x in range(edges[0] + 1, edges[1]):
			if frame.get_pixel(x, y).to_rgba32() != UI.DARK.to_rgba32():
				gap = mini(gap, mini(x - edges[0], edges[1] - x) - 1)
	return gap if gap < box.size.x else -1


func _clearance(tag: String, frame: Image, cell: Label) -> void:
	var gap := _clear_pixels(frame, Rect2i(cell.get_global_rect()))
	var good := gap >= 2
	failed = failed or not good
	count += 1
	print("CASE ", JSON.stringify({"id": "ATTITUDE_MENU." + tag + ".clearance", "ok": good,
		"actual": gap, "expected": "At least two background pixels between the outline and text"}))


func _capture_header(tag: String, button: Button) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	var box := Rect2i(button.get_global_rect())
	var amber := 0
	var ink := 0
	for x in range(box.position.x, box.end.x):
		for y in range(box.position.y, box.end.y):
			var pixel := frame.get_pixel(x, y)
			if pixel.r > 0.92 and pixel.g > 0.70 and pixel.g < 0.86 and pixel.b < 0.50:
				amber += 1
			if pixel.r > 0.75 and pixel.g > 0.75 and pixel.b > 0.75:
				ink += 1
	check("precision.focus." + tag, frame.get_size() == Vector2i(1280, 800) and amber > box.size.x and ink > 50, true)
	if tag == "attitude_precision_yaw":
		_clearance("precision.yaw", frame, page.telemetry.get_node("YawRequest"))
	DirAccess.make_dir_recursive_absolute("res://reports")
	check("render." + tag, frame.save_png("res://reports/" + tag + ".png"), OK)


func _plover_keys(button: Button) -> void:
	var details: Button = page.get_node(DETAILS)
	var hint: Label = page.telemetry.get_node("ScaleHint")
	var bounds := button.get_global_rect()
	var expected := _expected()
	var notices := []
	page.command_requested.connect(func(action, _args): notices.append(action))
	page.advance.connect(func(seconds): notices.append(seconds))
	page.play_requested.connect(func(on): notices.append(on))
	check("precision.invite", button.text == "Inspect" and button.accessibility_name.contains("scaled") and
		button.accessibility_description.contains("Enter") and _hint_fits(hint) and
		hint.get_global_rect().end.x <= bounds.position.x and _inside(button), true)
	await _capture_header("attitude_precision_ready", button)
	await press(KEY_ENTER)
	check("precision.yaw", _matches(button, "YawRequest", expected.YawRequest), true)
	check("precision.exact", expected.YawRequest[1], "-2348.97 N·m")
	await _capture_header("attitude_precision_yaw", button)
	await press(KEY_ENTER)
	check("precision.restore", button.has_focus() and button.text == "Inspect" and
		button.get_global_rect() == bounds and _hint_visible(), true)
	await press(KEY_ENTER)
	await _back_tab()
	check("precision.previous", details.has_focus() and button.text == "Inspect" and _hint_visible(), true)
	await press(KEY_ENTER)
	check("precision.fold", details.has_focus() and _visible(false) and not button.visible, true)
	await click(DIAL + DETAILS)
	await click(DIAL + INSPECT)
	check("precision.click", _matches(button, "YawRequest", expected.YawRequest), true)
	await click(DIAL + DETAILS)
	check("precision.pointer.fold", details.has_focus() and _visible(false) and not button.visible, true)
	await press(KEY_ENTER)
	await press(KEY_TAB)
	await press(KEY_ENTER)
	await press(KEY_TAB)
	check("precision.next", page.get_node("Play").has_focus() and button.text == "Inspect" and _hint_visible(), true)
	await _back_tab()
	await press(KEY_ENTER)
	check("precision.reopen", _matches(button, "YawRequest", expected.YawRequest), true)
	check("precision.no_commands", notices.is_empty(), true)
	# The two deliberate clock shortcuts occur in the same frame.
	for running in [true, false]:
		for down in [true, false]:
			var event := InputEventKey.new()
			event.keycode = KEY_SPACE
			event.pressed = down
			root.push_input(event, true)
		check("precision.space." + str(running), (deck.rate > 0.0) == running and button.has_focus(), true)
	check("precision.shortcuts", notices, [true, false])


func _leave() -> void:
	var before := line.snapshot()
	await press(KEY_T)
	check("precision.return", not page.visible and line.snapshot() == before, true)
	await press(KEY_T)
	check("precision.reset", page.visible and page.get_node(INSPECT).text == "Inspect", true)
	await press(KEY_ESCAPE)
	check("precision.escape", not page.visible and line.snapshot() == before, true)


# Derive the signed values independently from the controller. No displayed
# string is the reference for another displayed string.
func _expected() -> Dictionary:
	var r: Dictionary = page.reading
	var result := {}
	for i in 3:
		var axis: String = ["Pitch", "Roll", "Yaw"][i]
		for cell in [
			["Error", "angle error", r[axis.to_lower() + "_deg"], "°"],
			["Rate", "rate", r.rate_dps[i], "°/s"],
			["Slip", "slip", r.error_dps[i], "°/s"],
			["Request", "torque request", r.request_nm[i], "N·m"],
			["Command", "torque command", r.command_nm[i], "N·m"],
			["Min", "minimum torque", r.bias_nm[i] + r.negative_nm[i], "N·m"],
			["Max", "maximum torque", r.bias_nm[i] + r.positive_nm[i], "N·m"]
		]:
			if absf(cell[2]) >= 1000.0:
				result[axis + cell[0]] = [axis + " " + cell[1], "%+.2f %s" % [cell[2], cell[3]]]
	return result


func _matches(button: Button, id: String, entry: Array) -> bool:
	var cell: Label = page.telemetry.get_node(id)
	for part in entry:
		if not button.text.contains(part) or not button.accessibility_name.contains(part):
			return false
	return button.has_focus() and button.is_visible_in_tree() and _inside(button) and cell.is_visible_in_tree() and \
		cell.tooltip_text == entry[1] and cell.accessibility_description == entry[1] and \
		cell.mouse_filter == Control.MOUSE_FILTER_PASS and button.text.contains("Enter")


func _cycle(tag: String, required: Array) -> void:
	var expected := _expected()
	var ids := expected.keys()
	var button: Button = page.get_node(INSPECT)
	check(tag + ".scaled", expected.has_all(required) and ids.size() > 1, true)
	if not expected.has_all(required):
		return
	await press(KEY_ENTER)
	check(tag + ".browse", button.text.contains("←") and button.text.contains("→") and
		button.accessibility_description.contains("Left") and button.accessibility_description.contains("Right"), true)
	for id in ids:
		check(tag + "." + id, _matches(button, id, expected[id]), true)
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			_clearance(tag + "." + id, root.get_texture().get_image(), page.telemetry.get_node(id))
		await press(KEY_RIGHT)
	check(tag + ".wrap", _matches(button, ids[0], expected[ids[0]]), true)
	await press(KEY_LEFT)
	check(tag + ".reverse", _matches(button, ids[-1], expected[ids[-1]]), true)
	await press(KEY_RIGHT)


# These detached views use the same pilot, parts and live projection as flight.
func _fixtures() -> void:
	page = load("res://client/attitude/view.gd").new()
	root.add_child(page)
	var details: Button = page.get_node(DETAILS)
	var button: Button = page.get_node(INSPECT)
	for side in ["port", "starboard"]:
		var tag: String = "precision." + side
		var plan := Library.Plan.new()
		var example := Line.new()
		var ready := plan.place("harbor_extended") and plan.place("carousel", 1, "top") and \
			plan.place("viaduct", 1, side, {"gap_m": 7500.0}) and example.launch(plan.snapshot()) and \
			example.command("stage") and example.command("throttle", 1.0)
		check(tag + ".ready", ready, true)
		if not ready:
			continue
		var before := example.snapshot()
		page.present(example.active(), example.attitude())
		if not details.button_pressed:
			details.grab_focus()
			await press(KEY_ENTER)
			await press(KEY_TAB)
		await _cycle(tag, ["YawCommand", "YawMin", "YawMax"])
		await press(KEY_ENTER)
		check(tag + ".unchanged", example.snapshot() == before and button.has_focus(), true)
	var spinning := Line.Craft.new()
	var pilot = page.Controller.new()
	var design := store.bench.resolved()
	var ready := spinning.configure(design, {"angular_rps": [-20.0, 30.0, 40.0]})
	check("precision.spin.ready", ready, true)
	if ready:
		page.present(spinning, pilot)
		var before := spinning.snapshot()
		await _cycle("precision.spin", ["PitchRate", "PitchSlip", "RollRate", "RollSlip", "YawRate", "YawSlip"])
		check("precision.spin.unchanged", spinning.snapshot() == before, true)
		var previous := button.text
		check("precision.spin.update", spinning.configure(design, {"angular_rps": [25.0, -45.0, 70.0]}), true)
		page.present(spinning, pilot)
		await process_frame
		check("precision.spin.live", button.text != previous and _matches(button, "PitchRate", _expected().PitchRate), true)
		check("precision.spin.stop", spinning.configure(design), true)
		page.present(spinning, pilot)
		await process_frame
		check("precision.spin.unscaled", not button.visible and not _hint_visible() and details.has_focus(), true)
		await press(KEY_TAB)
		check("precision.spin.next", page.get_node("Play").has_focus(), true)
	page.queue_free()
	await process_frame
