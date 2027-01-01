extends "res://tests/program.gd"
## Read the compact altimeter on both sides of M. Keep the rollout untouched
## and feed the same HUD independently configured poses of the stock hardware.
const Workshop = preload("res://core/flightline/workshop.gd")
const System = preload("res://core/astrodynamics/system.gd")
const SCALE := {"m": 1.0, "km": 1.0e3, "Mm": 1.0e6, "Gm": 1.0e9}
const STAR := 19722871833.17
var top: Control
var height: Label


func _fits(label: Label, points: int) -> bool:
	var size := label.get_theme_font_size("font_size")
	var text := label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size)
	var room := label.size - label.get_theme_stylebox("normal").get_minimum_size()
	return label.is_visible_in_tree() and root.get_visible_rect().encloses(label.get_global_rect()) \
		and size >= points and label.get_line_count() == 1 and label.get_visible_line_count() == 1 \
		and text.x <= room.x and text.y <= room.y


# A decimal or exponent can both work. Compare in metres to half the last
# printed place and reject a reading coarser than one part in a thousand.
func _scaled(copy: String, metres: float) -> bool:
	var fields := copy.replace("\u00a0", " ").replace("\u202f", " ").split(" ", false)
	if fields.size() != 2 or not SCALE.has(fields[1]) or not fields[0].is_valid_float():
		return false
	var number := fields[0].to_lower()
	var exponent := number.get_slice("e", 1).to_int() if "e" in number else 0
	var base := number.get_slice("e", 0)
	var decimals := base.get_slice(".", 1).length() if "." in base else 0
	var value: float = number.to_float() * SCALE[fields[1]]
	var place: float = pow(10.0, exponent - decimals) * SCALE[fields[1]]
	return is_finite(value) and place > 0.0 and place <= absf(metres) * 0.001 \
		and absf(value - metres) <= 0.5 * place + 0.00001


func _point(at: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	root.push_input(motion, true)


func _help(tag: String, metres: float) -> void:
	_point(height.get_global_rect().get_center())
	var hint := height.get_tooltip(height.size / 2)
	var speech := height.accessibility_name + " " + height.accessibility_description
	var full := "%.1f m" % metres
	check(tag + ".hover", root.gui_get_hovered_control() == height and height.focus_mode == Control.FOCUS_NONE, true)
	check(tag + ".detail", full in hint and "centre of mass" in hint.to_lower(), true)
	check(tag + ".speech", full in speech and "centre of mass" in speech.to_lower(), true)


# Read the open window independently of the text a new hover would request.
func _popup() -> String:
	for child in height.get_children():
		if child is PopupPanel and child.visible:
			var caption := child.get_child(0) as Label if child.get_child_count() == 1 else null
			if not caption or not caption.is_visible_in_tree() or not child.is_embedded() \
					or not root.get_visible_rect().encloses(Rect2(child.position, child.size)) \
					or caption.get_line_count() != caption.get_visible_line_count() \
					or "centre of mass" not in caption.text.to_lower():
				return "<unreadable>"
			return caption.text.get_slice("\n", 0)
	return "<closed>"


func _contrast(ink: Color, fill: Color) -> float:
	var a := fill.blend(ink).srgb_to_linear().get_luminance()
	var b := fill.srgb_to_linear().get_luminance()
	return (maxf(a, b) + 0.05) / (minf(a, b) + 0.05)


# The open tooltip can cross both bright clouds and dark space.
func _popup_contrast() -> Dictionary:
	for child in height.get_children():
		if child is PopupPanel and child.visible:
			var face := child.get_theme_stylebox("panel") as StyleBoxFlat
			if not face or not face.draw_center or _popup() != height.text:
				break
			var caption: Label = child.get_child(0)
			var ink := caption.get_theme_color("font_color")
			var white := _contrast(ink, Color.WHITE.blend(face.bg_color))
			var black := _contrast(ink, Color.BLACK.blend(face.bg_color))
			return {} if minf(white, black) >= 4.5 else {"white": white, "black": black}
	return {"popup": "Missing or unreadable tooltip"}


# The embedded window and HUD controls share viewport coordinates.
func _covered() -> Array:
	for child in height.get_children():
		if child is PopupPanel and child.visible:
			var area := Rect2(child.position, child.size)
			if not area.has_area():
				return ["<empty>"]
			var blocked := []
			for key in ["Datum", "Height", "Vertical", "Climb", "Cut", "Map", "Camera", "Propulsion", "Details"]:
				var field: Control = top.get_node(key)
				if field.is_visible_in_tree() and area.intersects(field.get_global_rect()):
					blocked.append(key)
			return blocked
	return ["<closed>"]


# Use the compact plot's own marker coordinates on the paused pad.
# The plot draws in chart units with its local position subtracted.
func _ship_visible() -> bool:
	var chart = app.panels.Range.chart
	var plot: Control = chart._plot
	var ship: Vector2 = chart.project(chart.coast.initial)
	var marker := Rect2(ship - plot.position, Vector2.ZERO).grow(13.0)
	var area := plot.get_global_transform_with_canvas() * marker
	if not plot.is_visible_in_tree() or not root.get_visible_rect().encloses(area):
		return false
	for child in height.get_children():
		if child is PopupPanel and child.visible:
			return not Rect2(child.position, child.size).intersects(area)
	return false


func _upper_hover(map: bool) -> void:
	var tag := "height.map.upper" if map else "height.flight.upper"
	var pause: Button = top.get_node("Pause")
	var cue: Label = top.get_node("Propulsion")
	var rect := height.get_global_rect()
	var away := rect.position - Vector2(16, 0)
	pause.grab_focus()
	_point(away)
	await process_frame
	var ready: bool = pause.has_focus() and _popup() == "<closed>"
	_point(Vector2(rect.get_center().x, rect.position.y + 5))
	await create_timer(float(ProjectSettings.get_setting("gui/timers/tooltip_delay_sec", 0.5))).timeout
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	check(tag + ".text", [height.text, _popup(), top.get_node("Climb").text,
		cue.is_visible_in_tree() and not cue.text.is_empty()], ["6.0 m", "6.0 m", "+0.0 m/s", map])
	check(tag + ".contrast", _popup_contrast(), {})
	check(tag + ".bounds", _covered(), [])
	if map:
		check(tag + ".ship", _ship_visible(), true)
	check(tag + ".focus", ready and root.gui_get_hovered_control() == height and pause.has_focus(), true)
	_point(away)
	await process_frame
	check(tag + ".dismiss", pause.has_focus() and _popup() == "<closed>", true)
	pause.release_focus()


func _live_help(tag: String, metres: float) -> void:
	var full := "%.1f m" % metres
	if metres != STAR:
		await process_frame
		await process_frame
		check(tag + ".stationary", [root.gui_get_hovered_control() == height, _popup()], [true, full])
		check(tag + ".bounds", _covered(), [])
		check(tag + ".accessible", height.accessibility_name, "Centre altitude, " + full)
		# Start the next comparison from a fresh hover even if this one failed.
		_point(Vector2(640, 300))
		await process_frame
		check(tag + ".dismissed", _popup(), "<closed>")
		if metres == 119981.0:
			return
		_point(height.get_global_rect().get_center())
	await create_timer(float(ProjectSettings.get_setting("gui/timers/tooltip_delay_sec", 0.5))).timeout
	await process_frame
	await process_frame
	check(tag + ".popup", [root.gui_get_hovered_control() == height, _popup()], [true, full])


func _display(tag: String, metres: float, exact: String, map: bool) -> void:
	var caption: Label = top.get_node("Datum")
	var vertical: Label = top.get_node("Vertical")
	var climb: Label = top.get_node("Climb")
	var right: Button = top.get_node("Cut" if map else "Map")
	if exact.is_empty():
		check(tag + ".amount", _scaled(height.text, metres), true)
	else:
		check(tag + ".amount", height.text, exact)
	check(tag + ".fit", _fits(height, 24) and _fits(caption, 12) and caption.text == "CENTRE ALTITUDE", true)
	check(tag + ".climb", _fits(vertical, 12) and _fits(climb, 19) and vertical.text == "CLIMB" \
		and climb.text == "+0.0 m/s", true)
	check(tag + ".space", top.get_node("Fleet").get_global_rect().end.x <= height.global_position.x \
		and height.get_global_rect().end.x <= climb.global_position.x \
		and caption.get_global_rect().end.x <= vertical.global_position.x \
		and climb.get_global_rect().end.x <= right.global_position.x and right.is_visible_in_tree(), true)
	if absf(metres) == STAR:
		_help(tag, metres)
	elif exact == "119.98 km":
		var help := height.tooltip_text + height.accessibility_name + height.accessibility_description
		check(tag + ".fresh", "19722871833" in help, false)
	elif absf(metres) < 1.0:
		check(tag + ".detail", [height.tooltip_text.get_slice("\n", 0), height.accessibility_name],
			[exact, "Centre altitude, " + exact])


func _poses(map: bool) -> void:
	var prefix := "height.map." if map else "height.flight."
	var trial := Workshop.new()
	check(prefix + "rollout", trial.rollout(), true)
	var deck = app.panels.Range
	deck.present(trial)
	var craft = trial.line.active()
	var design := trial.library.bench.resolved()
	var samples := [["star", STAR, ""], ["orbit", 119980.0, "119.98 km"]]
	if not map:
		samples.append_array([["same", 119981.0, "119.98 km"], ["zero", -0.04, "0.0 m"],
			["decimetre", -0.06, "-0.1 m"]])
		samples.append_array([["below", 9999.94, "9999.9 m"], ["rounded", 9999.96, "10000.0 m"],
			["threshold", 10000.0, "10.00 km"], ["vela", 217228718.33, ""], ["negative", -STAR, ""]])
		# One metre short can round up to another digit. Keep the sign on
		# the widest case and check precision beyond the last scale change.
		samples.append_array([["below_mega", 1.0e7 - 1.0, ""], ["mega", 1.0e7, ""],
			["below_giga", 1.0e9 - 1.0, ""], ["giga", 1.0e9, ""],
			["signed_limit", -(1.0e13 - 1.0), ""], ["limit", 1.0e13, ""], ["far", 1.234e13, ""]])
	for sample in samples:
		var tag: String = prefix + sample[0]
		var metres: float = sample[1]
		var env := System.environment("star" if absf(metres) >= STAR else "vela")
		# A wider reference sphere keeps the radius positive for signed readings.
		if metres <= -STAR:
			env.radius_m = 2.0e10 if metres == -STAR else 2.0e13
		var radius: float = env.radius_m + metres
		var pose := {"environment": env, "position_m": [0.0, radius, 0.0],
			"velocity_mps": [0.0, 0.0, -sqrt(env.mu / radius)]}
		check(tag + ".pose", craft.configure(design, pose) and absf(craft.state.altitude_m - metres) < 0.00001, true)
		await process_frame
		_display(tag, metres, sample[2], map)
		if not map and DisplayServer.get_name() != "headless" and sample[0] in ["star", "orbit", "same"]:
			await _live_help(tag, metres)
	deck.present(app.session)


func _hover_area() -> Rect2:
	_point(height.get_global_rect().get_center())
	await create_timer(float(ProjectSettings.get_setting("gui/timers/tooltip_delay_sec", 0.5))).timeout
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	for child in height.get_children():
		if child is PopupPanel and child.visible:
			return Rect2(child.position, child.size)
	return Rect2()


func _wide_hover() -> void:
	var trial := Workshop.new()
	var line := trial.line
	var ready := trial.rollout() and line.guide(150000.0) and line.advance_to(60.0)
	check("height.map.wide.launch", ready and line.active().state.tick == 7200 and line.control_owner() == "ascent", true)
	if not ready:
		return
	var before := trial.snapshot()
	var deck = app.panels.Range
	deck.present(trial)
	var chart = deck.chart
	var mark: Button = chart.get_node("OrbitalView/Events/CONTACT")
	await press(KEY_C)
	# Zoom out towards the header so the wide caption straddles both
	# tooltip anchors while the vehicle stays on screen.
	var anchor := Vector2(560, 72)
	_point(anchor)
	for i in 9:
		for down in [true, false]:
			var wheel := InputEventMouseButton.new()
			wheel.position = anchor
			wheel.global_position = anchor
			wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
			wheel.pressed = down
			root.push_input(wheel, true)
	_point(Vector2(455, 30))
	await process_frame
	for i in 22:
		if mark.has_focus(true):
			break
		await press(KEY_TAB)
	if mark.has_focus(true):
		await press(KEY_ENTER)
	var face := mark.get_global_rect()
	check("height.map.wide.pin", chart.tracking and chart.pinned and chart.probe == chart.markers.get("CONTACT") \
		and mark.has_focus(true) and mark.is_visible_in_tree() and mark.text.begins_with("Ground crossing") \
		and _popup() == "<closed>", true)
	var area := await _hover_area()
	check("height.map.wide.popup", area.has_area() and root.gui_get_hovered_control() == height \
		and _popup() == "%.1f m" % line.active().state.altitude_m, true)
	check("height.map.wide.both", Rect2(Vector2(12, 64), area.size).intersects(face) \
		and Rect2(Vector2(1268 - area.size.x, 64), area.size).intersects(face), true)
	check("height.map.wide.clear", mark.has_focus(true) and mark.get_global_rect() == face \
		and not area.intersects(face.grow(3.0)), true)
	var blocked := _covered()
	for button in chart.find_children("*", "Button", true, false):
		if button is Button and button != mark and button.is_visible_in_tree() and area.intersects(button.get_global_rect()):
			blocked.append(str(button.name))
	var plot: Control = chart._plot
	for id in chart.markers:
		var at: Vector2 = chart.project(chart.markers[id]) - plot.position
		if area.grow(18.0).has_point(plot.get_global_transform_with_canvas() * at):
			blocked.append(id)
	check("height.map.wide.neighbours", [blocked, _ship_visible()], [[], true])
	_point(Vector2(455, 30))
	await process_frame
	check("height.map.wide.return", _popup() == "<closed>" and mark.has_focus(true) and chart.pinned \
		and chart.probe == chart.markers.get("CONTACT") and deck.rate == 0.0 and line.clock_s == 60.0 \
		and trial.snapshot() == before, true)
	await press(KEY_C)
	deck.present(app.session)


# Read the actual screen footprints, including the outline. The plot
# subtracts its own position when drawing in the chart's coordinates.
func _in_orbit() -> void:
	var trial := Workshop.new()
	var line := trial.line
	var launched := trial.rollout() and line.guide(150000.0) and line.advance_to(420.0)
	var deck = app.panels.Range
	deck.present(trial)
	var chart = deck.chart
	var pause: Button = top.get_node("Pause")
	pause.grab_focus()
	_point(Vector2(455, 30))
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var before := trial.snapshot()
	var plot: Control = chart._plot
	var frame := root.get_texture().get_image()
	var boxes: Array[Rect2] = []
	for i in chart.traces.size():
		var point: Vector2 = chart.project(chart.traces[i].coast.initial)
		if chart.PLOT.grow(-8.0).has_point(point):
			var radius := 14.0 if i == 0 else 8.0
			boxes.append(plot.get_global_transform_with_canvas() * Rect2(point - plot.position, Vector2.ZERO).grow(radius))
	check("height.map.coast.launch", launched and line.active().state.phase == "orbit"
		and not chart.tracking and plot.is_visible_in_tree() and _popup() == "<closed>", true)
	check("height.map.coast.markers", boxes.size() >= 2 and boxes.size() == chart.traces.size(), true)
	var area := await _hover_area()
	check("height.map.coast.popup", area.has_area() and root.gui_get_hovered_control() == height
		and _popup() == "%.1f m" % line.active().state.altitude_m and _covered().is_empty(), true)
	check("height.map.coast.ring", not boxes.is_empty() and not area.intersects(boxes[0]), true)
	check("height.map.coast.stage", boxes.size() > 1 and boxes.slice(1).all(func(box): return not area.intersects(box)), true)
	var opened := root.get_texture().get_image()
	var changed := 0
	for box in boxes:
		var region := Rect2i(box).intersection(Rect2i(Vector2i.ZERO, frame.get_size()))
		for y in range(region.position.y, region.end.y):
			for x in range(region.position.x, region.end.x):
				if frame.get_pixel(x, y) != opened.get_pixel(x, y):
					changed += 1
	check("height.map.coast.pixels", changed, 0)
	_point(Vector2(455, 30))
	await process_frame
	check("height.map.coast.return", pause.has_focus() and _popup() == "<closed>" and deck.rate == 0.0
		and line.clock_s == 420.0 and trial.snapshot() == before, true)
	await _edge_pin(chart, pause, trial)
	pause.release_focus()
	deck.present(app.session)


func _left(at: Vector2, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = at
	event.global_position = at
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	event.pressed = down
	root.push_input(event, true)


# At the upper edge of the map a pin can still circle the ship even
# after panning just far enough to hide the ship's arrow.
func _edge_pin(chart, pause: Button, trial: Workshop) -> void:
	var before := trial.snapshot()
	var start := Vector2(600, 430)
	var finish := Vector2(493, 365)
	_point(start)
	await process_frame
	_left(start, true)
	var drag := InputEventMouseMotion.new()
	drag.position = finish
	drag.global_position = finish
	drag.relative = finish - start
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(drag, true)
	await process_frame
	_left(finish, false)
	var ruler := Vector2(25, 720)
	_point(ruler)
	await process_frame
	_left(ruler, true)
	await process_frame
	_left(ruler, false)
	_point(Vector2(455, 30))
	pause.grab_focus()
	await process_frame
	await RenderingServer.frame_post_draw
	var here: Vector2 = chart.project(chart.coast.initial)
	var sample: Dictionary = chart.probe.duplicate(true)
	var frame: Rect2 = chart.PLOT
	check("height.map.edge.pin", chart.pinned and not sample.is_empty()
		and not frame.grow(-8.0).has_point(here) and frame.grow(-6.0).has_point(chart.project(sample))
		and here.distance_to(chart.project(sample)) < 4.0, true)
	var plot: Control = chart._plot
	var ring := plot.get_global_transform_with_canvas() * Rect2(here - plot.position, Vector2.ZERO).grow(17.0)
	var area := await _hover_area()
	check("height.map.edge.popup", area.has_area() and _covered().is_empty() and _popup() == "%.1f m" % trial.line.active().state.altitude_m, true)
	check("height.map.edge.ring", not area.intersects(ring), true)
	_point(Vector2(455, 30))
	await process_frame
	check("height.map.edge.return", pause.has_focus() and _popup() == "<closed>"
		and chart.pinned and chart.probe == sample and trial.snapshot() == before, true)


func run() -> void:
	check("height.boot", change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")), OK)
	await scene_changed
	await process_frame
	app = current_scene
	await click("AssemblyFloor/Toolbar/Fly")
	top = app.get_node("FlightView/Top")
	height = top.get_node("Height")
	var before: Dictionary = app.session.snapshot()
	check("height.pad", [app.page, height.text, height.is_visible_in_tree()], ["Range", "6.0 m", true])
	for map in [false, true]:
		check("height.map" if map else "height.flight", app.panels.Range.chart.is_visible_in_tree(), map)
		if DisplayServer.get_name() != "headless":
			await _upper_hover(map)
		await _poses(map)
		if map and DisplayServer.get_name() != "headless":
			await _wide_hover()
			await _in_orbit()
		await press(KEY_M)
	check("height.return", [height.text, app.panels.Range.chart.visible, app.session.snapshot() == before],
		["6.0 m", false, true])
	print("DONE ", count)
	quit(1 if failed else 0)
