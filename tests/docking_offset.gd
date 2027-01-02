extends "res://tests/docking_day.gd"
## Read signed collar offsets in the paused flight and at greater separations.
const Console = preload("res://client/berthing/console.gd")
const Pair = preload("res://core/berthing/pair.gd")
const SCALE := {"m": 1.0, "km": 1e3, "Mm": 1e6, "Gm": 1e9, "Tm": 1e12}
var commands := []


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("offset." + id, actual, expected)


func _fits(label: Label, minimum: int) -> bool:
	var size := label.get_theme_font_size("font_size")
	var ink := label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size)
	var room := label.size - label.get_theme_stylebox("normal").get_minimum_size()
	return label.is_visible_in_tree() and root.get_visible_rect().encloses(label.get_global_rect()) \
		and size >= minimum and label.get_line_count() == 1 and label.get_visible_line_count() == 1 \
		and ink.x <= room.x and ink.y <= room.y


# Decode the printed places independently. Allow SI prefixes and exponents,
# with at most half a last place of error and half a part in a thousand.
func _accurate(text: String, metres: float) -> bool:
	var fields := text.replace("\u00a0", " ").replace("\u202f", " ").split(" ", false)
	if fields.size() != 2 or not SCALE.has(fields[1]) or not fields[0].is_valid_float():
		return false
	var number := fields[0].to_lower()
	if not number.begins_with("+" if metres > 0.0 else "-"):
		return false
	var exponent := number.get_slice("e", 1).to_int() if "e" in number else 0
	var base := number.get_slice("e", 0)
	var decimals := base.get_slice(".", 1).length() if "." in base else 0
	var place: float = pow(10.0, exponent - decimals) * SCALE[fields[1]]
	var shown: float = number.to_float() * SCALE[fields[1]]
	return is_finite(shown) and place > 0.0 and absf(shown - metres) <= 0.5 * minf(place, absf(metres) * 0.001)


func _point(at: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	root.push_input(motion, true)


func _hover(value: Label, full: String) -> bool:
	var focus := root.gui_get_focus_owner()
	_point(value.get_global_rect().get_center())
	return value.mouse_filter == Control.MOUSE_FILTER_PASS and root.gui_get_hovered_control() == value \
		and value.focus_mode == Control.FOCUS_NONE and root.gui_get_focus_owner() == focus \
		and full == value.accessibility_description and full == value.tooltip_text \
		and full == value.get_tooltip(value.size / 2)


func _editing(field: LineEdit) -> bool:
	return root.gui_get_focus_owner() == field and field.is_editing() \
		and field.text == "1" and field.caret_column == 1


func _offset_help(ui: Console) -> void:
	var field := ui.interval
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = field.get_global_rect().get_center()
		event.pressed = down
		root.push_input(event, true)
		await process_frame
	await press(KEY_END)
	check("far.editor", _editing(field) and root.get_final_transform() == Transform2D.IDENTITY, true)
	var cells := [ui.labels.Value0, ui.labels.Value1, ui.labels.Detail0, ui.labels.Detail1]
	var panel: Panel
	for child in ui.get_children():
		if child is Panel and child.get_global_rect().encloses(ui.labels.Value0.get_global_rect()):
			panel = child
	var original: Dictionary = ui.panel.reading
	for i in 2:
		var id: String = ["far.right", "far.up"][i]
		var source: Label = cells[i]
		var full: String = ["-1234567.000 m", "+1334994.000 m"][i]
		var hovered := _hover(source, full)
		await create_timer(float(ProjectSettings.get_setting("gui/timers/tooltip_delay_sec", 0.5))).timeout
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		var tip: PopupPanel
		for child in source.get_children():
			if child is PopupPanel and child.visible and child.theme_type_variation == &"TooltipPanel":
				tip = child
		var caption := tip.get_child(0) as Label if tip and tip.get_child_count() == 1 else null
		var area := Rect2(tip.position, tip.size) if tip else Rect2()
		check(id + ".popup", hovered and tip and tip.is_embedded() and root.gui_get_hovered_control() == source \
			and caption and caption.text == full and _fits(caption, 1) \
			and Rect2(Vector2.ZERO, area.size).encloses(caption.get_global_rect()), true)
		check(id + ".bounds", area.has_area() and root.get_visible_rect().encloses(area) \
			and panel and not area.intersects(panel.get_global_rect()) and not area.intersects(field.get_global_rect()) \
			and not cells.any(func(cell): return area.intersects(cell.get_global_rect())), true)
		check(id + ".focus", _editing(field) and commands.is_empty() and line.clock_s == 0.0, true)
		# Keep the pointer still while the full metres change under the same rounded label.
		var compact: String = ["-1.235 Mm", "+1.335 Mm"][i]
		var shifted: Pair = Pair.demo(false, {
			"right_m": -1234567.375 if i == 0 else original.right_m,
			"up_m": 1334994.375 if i == 1 else original.up_m
		})
		var adjusted: String = ["-1234567.375 m", "+1334994.375 m"][i]
		for restore in [false, true]:
			var tag := id + (".restored" if restore else ".changed")
			var expected := full if restore else adjusted
			ui.panel.reading = original if restore else shifted.view()
			ui.refresh()
			await process_frame
			await RenderingServer.frame_post_draw
			check(tag + ".reading", [source.text, source.accessibility_description, source.tooltip_text,
				source.get_tooltip(source.size / 2), root.gui_get_hovered_control() == source,
				_editing(field), commands.is_empty() and line.clock_s == 0.0],
				[compact, expected, expected, expected, true, true, true])
			var held := is_instance_valid(tip) and tip.visible and tip.is_embedded() and tip.get_parent() == source \
				and is_instance_valid(caption) and caption.get_parent() == tip and _fits(caption, 1) \
				and Rect2(Vector2.ZERO, tip.size).encloses(caption.get_global_rect())
			check(tag + ".popup", caption.text if held else "<missing or replaced>", expected)
		_point(Vector2(640, 380))
		await process_frame
		check(id + ".away", (not is_instance_valid(tip) or not tip.visible) \
			and root.gui_get_hovered_control() != source and _editing(field), true)


func _rows(tag: String, labels: Dictionary, s: Dictionary) -> void:
	for i in 2:
		var axis: String = ["Right", "Up"][i]
		var id := tag + "." + axis.to_lower()
		var value: Label = labels["Value%d" % i]
		var rate: Label = labels["Detail%d" % i]
		var metres: float = [s.right_m, s.up_m][i]
		var full := "%+.3f m" % metres
		if full in ["-0.000 m", "+0.000 m"]:
			full = "0.000 m"
		check(id + ".fit", _fits(value, 15) and value.get_global_rect().end.x <= rate.global_position.x, true)
		if absf(metres) < 1000.0:
			check(id + ".value", value.text, full)
		else:
			check(id + ".value", _accurate(value.text, metres), true)
		check(id + ".detail", [value.accessibility_name, value.accessibility_description,
			value.tooltip_text, value.focus_mode], [axis + " offset", full, full, Control.FOCUS_NONE])
		check(id + ".hover", _hover(value, full), true)
		if tag == "carry":
			var shown := value.text.replace("\u00a0", " ").replace("\u202f", " ")
			check(id + ".promoted", shown, "+1.000 Mm" if metres > 0.0 else "-1.000 Mm")
	check(tag + ".drift", [labels.Detail0.text, labels.Detail1.text, _fits(labels.Detail0, 14), _fits(labels.Detail1, 14)],
		["-0.025 m/s", "+0.015 m/s", true, true])


func _samples(flight) -> void:
	# Use the same console fixture as port_motion. The public pair supplies
	# both face measurements without creating a second camera or steering.
	var copy := Console.new()
	var unexpected := func(_a = null, _b = null): commands.append("sample")
	copy.panel = {
		"eye": {"mode": 0, "reset": unexpected}, "running": false, "warning": "",
		"leave": unexpected, "camera": unexpected, "pick_ports": unexpected, "touch": unexpected,
		"issue": unexpected, "play": unexpected, "step": unexpected
	}
	copy.position = flight.ui.global_position
	copy.size = flight.ui.size
	root.add_child(copy)
	for row in [["far", -1234567.0, 1334994.0], ["reverse", 1234567.0, -1334994.0],
			["carry", 999999.875, -999999.875], ["giga", -12345678901234.0, 9876543210123.0],
			["mixed", 1234567.375, -0.0004999],
			# Straddle half a millimetre without depending on a binary tie.
			["zero", 0.0004999, -0.0004999], ["signed", -0.0005001, 0.0005001],
			["under", 999.9999, -999.9999], ["kilo", 1000.0, -1000.0],
			["round", 2006.499, -2006.501],
			["before_carry", 999999.375, -999999.375], ["wide", -999999000.0, 999999000.0],
			["giga_edge", 1e9, -1e9], ["tera_carry", 999999875000000.0, -999999875000000.0],
			["beyond", 1e15, -1.23456789e15], ["reset", 1.6, -0.8]]:
		var tag: String = row[0]
		var pair: Pair = Pair.demo(false, {"right_m": row[1], "up_m": row[2]})
		var reading := pair.view()
		check(tag + ".metres", ["%.3f" % reading.right_m, "%.3f" % reading.up_m], ["%.3f" % row[1], "%.3f" % row[2]])
		var before := pair.snapshot()
		copy.panel.reading = reading.duplicate(true)
		copy.refresh()
		await process_frame
		_rows(tag, copy.labels, reading)
		if tag == "far" and DisplayServer.get_name() != "headless":
			await _offset_help(copy)
		check(tag + ".passive", pair.snapshot() == before and copy.panel.reading == reading and commands.is_empty(), true)
	# Both rows must now have the same help as a fresh close approach.
	for i in 2:
		var restored: Label = copy.labels["Value%d" % i]
		var fresh: Label = flight.ui.labels["Value%d" % i]
		var axis: String = ["Right", "Up"][i]
		var full: String = ["+1.600 m", "-0.800 m"][i]
		var expected := [axis + " offset", full, full]
		check("reset.%s.fresh" % axis.to_lower(), [
			[restored.accessibility_name, restored.accessibility_description, restored.tooltip_text],
			[fresh.accessibility_name, fresh.accessibility_description, fresh.tooltip_text]], [expected, expected])
	copy.free()


# The two displayed angles answer different questions about the collars.
func _angle_rows(tag: String, labels: Dictionary, reading: Dictionary) -> void:
	var title: Label = labels.get("TiltTitle")
	var tilt: Label = labels.Value2
	var roll: Label = labels.Detail2
	var tilt_text := "%.2f°" % reading.alignment_deg
	var roll_text := "Collar roll  %+.2f°" % reading.roll_deg
	var tilt_help := "0° = face-to-face collar axes."
	var roll_help := "0° = matched collar twist."
	check(tag + ".angle.title", title != null and title.text == "Axis tilt" and _fits(title, 14), true)
	check(tag + ".angle.values", tilt.text == tilt_text and roll.text == roll_text
		and _fits(tilt, 15) and _fits(roll, 14)
		and tilt.get_global_rect().end.x <= roll.global_position.x, true)
	check(tag + ".angle.description", [tilt.accessibility_name, roll.accessibility_name,
		tilt.accessibility_description, roll.accessibility_description],
		["Axis tilt, " + tilt_text, "Collar roll, %+.2f°" % reading.roll_deg, tilt_help, roll_help])
	check(tag + ".angle.tilt_hover", _hover(tilt, tilt_help), true)
	check(tag + ".angle.roll_hover", _hover(roll, roll_help), true)


func _angle_help(ui: Console, tag: String) -> void:
	var field := ui.interval
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = field.get_global_rect().get_center()
		event.pressed = down
		root.push_input(event, true)
		await process_frame
	await press(KEY_END)
	var state: Dictionary = app.session.snapshot().duplicate(true)
	var panel: Panel
	for child in ui.get_children():
		if child is Panel and child.get_global_rect().encloses(ui.labels.Value2.get_global_rect()):
			panel = child
	for i in 2:
		var id := tag + (".tilt" if i == 0 else ".roll")
		var value: Label = ui.labels.Value2 if i == 0 else ui.labels.Detail2
		var copy: String = ["0° = face-to-face collar axes.", "0° = matched collar twist."][i]
		var hovered := _hover(value, copy)
		await create_timer(float(ProjectSettings.get_setting("gui/timers/tooltip_delay_sec", 0.5)) + 0.1).timeout
		await process_frame
		await RenderingServer.frame_post_draw
		var tip: PopupPanel
		for child in value.get_children():
			if child is PopupPanel and child.visible and child.theme_type_variation == &"TooltipPanel":
				tip = child
		var caption := tip.get_child(0) as Label if tip and tip.get_child_count() == 1 else null
		var area := Rect2(tip.position, tip.size) if tip else Rect2()
		check(id + ".popup", hovered and tip and tip.is_embedded() and caption and caption.text == copy
			and _fits(caption, 1) and Rect2(Vector2.ZERO, area.size).encloses(caption.get_global_rect()), true)
		check(id + ".bounds", area.has_area() and root.get_visible_rect().encloses(area)
			and panel and not area.intersects(panel.get_global_rect()) and not area.intersects(field.get_global_rect()), true)
		check(id + ".focus", _editing(field) and commands.is_empty() and app.session.snapshot() == state, true)
		await capture(tag + ("_tilt" if i == 0 else "_roll"))
		_point(Vector2(640, 380))
		await process_frame
		check(id + ".away", (not is_instance_valid(tip) or not tip.visible)
			and root.gui_get_hovered_control() != value and _editing(field), true)


func _stop_clear(ui: Console, area: Rect2) -> bool:
	if not area.has_area() or not root.get_visible_rect().encloses(area):
		return false
	for item in ui.get_children():
		if item is Control and item.visible and area.intersects(item.get_global_rect()):
			return false
	# The sight draws Closure and the Instruments heading directly in Glass.
	var sight: Control = ui.panel.eye
	var origin := sight.global_position
	if area.intersects(Rect2(origin + Vector2(sight.size.x - 188, 12), Vector2(174, 58))):
		return false
	var font := sight.get_theme_default_font()
	var heading := Rect2(origin + Vector2(557, 114 - font.get_ascent(13)),
		font.get_string_size("PORT ATTITUDE", HORIZONTAL_ALIGNMENT_LEFT, -1, 13))
	return ui.panel.camera_name() != "Instruments" or not area.intersects(heading)


func _stop_help(ui: Console, mode: String, before: Dictionary, usual: Variant = null) -> Rect2:
	var tag := "stop.target" if usual != null else "stop." + mode.to_lower()
	await click(PILOT + mode)
	await type_digits(PILOT + "Interval", "")
	await press(KEY_END)
	var value: Label = ui.labels.Detail3
	var full := "Ideal stop uses available reverse thrust. Excludes actuator delay and rotation."
	check(tag + ".reading", [ui.panel.camera_name(), value.text, _fits(value, 14), _editing(ui.interval)],
		[mode, "Stop  3.2 mm", true, true])
	check(tag + ".description", [value.accessibility_name, value.accessibility_description.replace("\n", " ")],
		[value.text, full])
	var eye = ui.panel.eye
	var aim: Vector2 = eye.global_position + eye.project(1) if usual != null else Vector2.ZERO
	# Aim at the printed, right-aligned estimate with the seconds editor active.
	var width := value.get_theme_font("font").get_string_size(value.text, HORIZONTAL_ALIGNMENT_LEFT,
		-1, value.get_theme_font_size("font_size")).x
	var at := Vector2(value.size.x - width / 2, value.size.y / 2)
	_point(value.global_position + at)
	check(tag + ".hover", root.gui_get_hovered_control() == value and value.focus_mode == Control.FOCUS_NONE
		and value.get_tooltip(at).replace("\n", " ") == full, true)
	await create_timer(float(ProjectSettings.get_setting("gui/timers/tooltip_delay_sec", 0.5)) + 0.1).timeout
	await process_frame
	await process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
	var tip: PopupPanel
	for child in value.get_children():
		if child is PopupPanel and child.visible and child.theme_type_variation == &"TooltipPanel":
			tip = child
	var caption := tip.get_child(0) as Label if tip and tip.get_child_count() == 1 else null
	var shown := caption.text.replace("\n", " ") if caption else "<missing>"
	var readable := caption != null and tip.is_embedded() and caption.is_visible_in_tree() \
		and caption.get_line_count() == caption.get_visible_line_count() \
		and Rect2(Vector2.ZERO, tip.size).encloses(caption.get_global_rect())
	var area := Rect2(tip.position, tip.size) if tip else Rect2()
	check(tag + ".popup", [shown, readable, _stop_clear(ui, area)], [full, true, true])
	if usual != null:
		# The whole 26 px target cross would fit behind the original popup.
		var cross := Rect2(aim, Vector2.ZERO).grow(26)
		var center: Vector2 = eye.get_global_rect().get_center()
		check(tag + ".position", usual.encloses(cross) and eye.zoom == 1.0 and aim == eye.global_position + eye.project(1)
			and root.gui_get_hovered_control() == value and area.size == usual.size and area.position.y == usual.position.y, true)
		check(tag + ".clear", area.has_area() and not area.intersects(cross)
			and center.distance_to(center.clamp(area.position, area.end)) > eye.size.y * 0.408, true)
	check(tag + ".focus", _editing(ui.interval) and commands.is_empty() and app.session.snapshot() == before, true)
	_point(ui.panel.eye.get_global_rect().get_center())
	await process_frame
	check(tag + ".away", (not is_instance_valid(tip) or not tip.visible)
		and root.gui_get_hovered_control() != value and _editing(ui.interval), true)
	return area


func _stop_readings(ui: Console, before: Dictionary) -> void:
	var usual := await _stop_help(ui, "Port", before)
	await _stop_help(ui, "Instruments", before)
	for id in ["Advance", "Brake"]:
		await press(KEY_TAB)
		var button: Button = ui.buttons[id]
		check("stop.tab." + id, button.has_focus(true) and not button.disabled, true)
	check("stop.paused", commands.is_empty() and app.session.snapshot() == before
		and not ui.panel.running and not deck.busy() and deck.rate == 0.0 and line.clock_s == 0.0, true)

	# Reuse the live console with the jets off. The old estimate must be gone.
	await click(PILOT + "Return")
	await click("Range/Flights")
	await click("Range/Report/End")
	await click("Range/Flights")
	await click("Range/Report/Rehearse")
	await click(FORM + "Jets")
	await click(FORM + "Confirm")
	var cold := line.berthing().view()
	check("stop.cold.pair", cold.jet_count == 0 and cold.closure_mps > 0.0
		and cold.braking_mps2 == 0.0 and cold.brake_distance_m == null, true)
	var value: Label = ui.labels.Detail3
	var help := value.accessibility_description
	check("stop.cold.reading", [value.text, _fits(value, 14), value.accessibility_name], ["No braking", true, "No braking"])
	check("stop.cold.help", "reverse thrust" in help.to_lower() and not help.begins_with("Ideal stop")
		and _hover(value, help), true)
	check("stop.cold.paused", ui.labels.Hint.text.begins_with("No active jets.") and commands.is_empty()
		and line.berthing().view() == cold and line.clock_s == 0.0 and deck.rate == 0.0 and not deck.busy(), true)

	# Keep the usual position below Closure when the target is clear.
	check("stop.port.anchor", Vector2(usual.end.x, usual.position.y) - ui.global_position, Vector2(908, 138))
	await click(PILOT + "Return")
	await click("Range/Flights")
	await click("Range/Report/End")
	await click("Range/Flights")
	await click("Range/Report/Rehearse")
	await text_in(FORM + "Right", "-6")
	await text_in(FORM + "Up", "-6")
	await click(FORM + "Confirm")
	var offset := line.berthing().view()
	check("stop.target.pair", ["%.3f" % offset.right_m, "%.3f" % offset.up_m, offset.jet_count, offset.a.id, offset.b.id],
		["-6.000", "-6.000", 8, 2, 2])
	var paused: Dictionary = app.session.snapshot().duplicate(true)
	await _stop_help(ui, "Port", paused, usual)
	check("stop.target.paused", commands.is_empty() and app.session.snapshot() == paused and line.berthing().view() == offset
		and not ui.panel.running and not deck.busy() and deck.rate == 0.0 and line.clock_s == 0.0, true)


func run() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = root.content_scale_size
		DirAccess.make_dir_recursive_absolute("res://reports")
	check("boot", change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")), OK)
	await scene_changed
	await process_frame
	app = current_scene
	await click("AssemblyFloor/Toolbar/Fly")
	await press(KEY_F3)
	line = app.session.line
	deck = app.panels.Range
	await click("Range/Flights")
	await click("Range/Report/Rehearse")
	await click(FORM + "Confirm")
	var flight = app.get_node(ROOT + "Flight")
	var pair := line.berthing()
	var reading := pair.view()
	check("practice", [reading.primary_name, reading.target_name, line.berth_ids(), reading.mode, reading.locked],
		["Plover", "Beacon House", [2, 3], "manual", false])
	check("close", ["%.3f" % reading.right_m, "%.3f" % reading.up_m], ["1.600", "-0.800"])
	var before: Dictionary = app.session.snapshot().duplicate(true)
	flight.command_requested.connect(func(action, _args): commands.append(action))
	flight.play_requested.connect(func(_enabled): commands.append("play"))
	flight.advance.connect(func(_seconds): commands.append("advance"))
	for mode in ["Port", "Instruments", "Chase", "Exterior"]:
		await click(PILOT + mode)
		var tag: String = mode.to_lower()
		check(tag + ".camera", [flight.camera_name(), flight.is_visible_in_tree()], [mode, true])
		if mode in ["Port", "Instruments"]:
			await capture("docking_offset_" + tag)
		_rows(tag, flight.ui.labels, reading)
		_angle_rows(tag, flight.ui.labels, reading)
		if mode == "Port" and DisplayServer.get_name() != "headless":
			await _angle_help(flight.ui, "docking_angle")
		check(tag + ".passive", line.berthing() == pair and flight.pair == pair and pair.view() == reading \
			and flight.reading == reading and flight.eye.state == reading and app.session.snapshot() == before \
			and commands.is_empty() and line.control_owner() == "berthing" and not flight.running \
			and not deck.busy() and deck.rate == 0.0 and line.clock_s == 0.0, true)
	await _samples(flight)
	check("unchanged", app.session.snapshot() == before and commands.is_empty(), true)
	await _stop_readings(flight.ui, before)
	print("DONE ", count)
	quit(1 if failed else 0)
