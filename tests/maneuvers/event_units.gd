extends "res://tests/maneuver_ui.gd"
## Inspect the width passed to the font after the planner places each card.

class MeasuredInk extends "res://client/maneuvers/ink.gd":
	var lines := {}
	var cards := {}

	func _draw() -> void:
		lines.clear()
		cards.clear()
		super()

	func _card(p: Vector2, title: String, detail: String, hue: Color) -> void:
		var before := _taken.size()
		super(p, title, detail, hue)
		if _taken.size() > before:
			cards[title] = _taken.back()

	func _label(at: Vector2, value: String, px: int, tint: Color, width := -1.0, right := false) -> void:
		var advance := ThemeDB.fallback_font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		lines[value] = {"at": at, "advance": advance, "width": width}
		super(at, value, px, tint, width, right)

	func fits(text: String, box: Rect2) -> bool:
		if not lines.has(text):
			return false
		var line: Dictionary = lines[text]
		print(text, " needs ", line.advance, " px, offered ", line.width, " px")
		return box.has_point(line.at) and line.advance <= line.width and line.at.x + line.width <= box.end.x


var ink := MeasuredInk.new()


func _check_card(id: String, title: String, detail: String) -> void:
	var box: Rect2 = ink.cards.get(title, Rect2())
	check(id + ".title", ink.fits(title, box), true)
	check(id + ".detail", ink.fits(detail, box), true)
	check(id + ".inside", box.has_area() and Rect2(Vector2.ZERO, ink.size).encloses(box), true)
	var clear := true
	for other in ink.cards:
		if other != title and ink.cards[other].intersects(box):
			clear = false
	for knob in desk.plot.handles:
		if box.intersects(Rect2(knob.at - Vector2(16, 16), Vector2(32, 32))):
			clear = false
	check(id + ".clear", clear, true)


func _at_pixel(at: Vector2) -> Array:
	var offset: Vector2 = (at - desk.plot.center) / desk.plot.pixels_per_m
	return F.add(F.scale(desk.plot._axes[0], offset.x), desk.plot._axes[1], -offset.y)


func _edge() -> void:
	# Three short cards occupy the slots to the left. The full encounter
	# can fit on the right with a shorter leader after panning.
	var plot = desk.plot
	var at := Vector2(660, 440)
	plot.result = desk.trace.duplicate(true)
	plot.result.events = []
	for i in 3:
		plot.result.events.append({"kind": "AP", "time_s": 60.0 * (i + 1),
			"position_m": _at_pixel(Vector2(440, 440 - i * 54)), "altitude_m": 150010.0})
	plot.result.events.append({"kind": "ENCOUNTER", "time_s": 124.71 * 86400.0,
		"position_m": _at_pixel(at), "altitude_m": 2.48e10, "frame": "vela", "primary": "star"})
	ink.queue_redraw()
	await process_frame
	await process_frame
	var title := "ENCOUNTER   +124.71 d"
	var box: Rect2 = ink.cards.get(title, Rect2())
	check("units.edge.neighbors", ink.cards.has_all(["AP   +1m 00s", "AP   +2m 00s", "AP   +3m 00s"]), true)
	check("units.edge.gap", box.position.x >= at.x + 14 and box.end.x <= plot.size.x - 9, true)
	_check_card("units.edge", title, "Star  2.48e10 m")
	plot.result = desk.trace


func _corner() -> void:
	# Near the corner only two positions fit. The AP dot clears both by
	# more than three pixels, but the corners of its bounding square do not.
	var plot = desk.plot
	var ap := Vector2(267, 126)
	plot.result = desk.trace.duplicate(true)
	plot.result.events = [
		{"kind": "PE", "time_s": 60.0, "position_m": _at_pixel(Vector2(80, 45)), "altitude_m": 120000.0},
		{"kind": "AP", "time_s": 499.0, "position_m": _at_pixel(ap), "altitude_m": 150010.0},
	]
	ink.queue_redraw()
	await process_frame
	await process_frame
	var box: Rect2 = ink.cards.get("PE   +1m 00s", Rect2())
	check("units.corner.both", box.has_area() and ink.cards.has("AP   +8m 19s"), true)
	check("units.corner.gap", box.has_area() and ap.distance_to(ap.clamp(box.position, box.end)) >= 8, true)
	plot.result = desk.trace


func _neighbor(reverse_order: bool) -> void:
	# The AP dot lies in the extra width needed on the right. Try both draw orders.
	var plot = desk.plot
	var offset := _at_pixel(plot.center + Vector2(200, 0))
	var events := [
		{"kind": "No usable thrust / node-1", "time_s": 7200.0, "position_m": F.ZERO, "altitude_m": 120000.0},
		{"kind": "AP", "time_s": 499.0, "position_m": offset, "altitude_m": 150010.0},
	]
	if reverse_order:
		events.reverse()
	plot.result = desk.trace.duplicate(true)
	plot.result.events = events
	ink.queue_redraw()
	await process_frame
	await process_frame
	var id := "units.dot_first" if reverse_order else "units.dot_last"
	var box: Rect2 = ink.cards.get("No usable thrust   +2h 00m", Rect2())
	check(id + ".both", box.has_area() and ink.cards.has("AP   +8m 19s"), true)
	check(id + ".clear", not box.grow(5).has_point(plot.project(offset)), true)
	plot.result = desk.trace


func run() -> void:
	ship = vehicle("Aurora", R, 0.0)
	burns = Queue.new()
	var before := burns.snapshot()
	desk = Desk.new()
	desk.plot._ink.free()
	desk.plot._ink = ink
	desk.position = Vector2(0, 76)
	desk.size = Vector2(1280, 724)
	root.add_child(desk)
	desk.present(ship, burns)
	await settle()
	await _corner()
	await _neighbor(false)
	await _neighbor(true)
	await _edge()
	desk.new_burn(120.0)
	await settle()
	# Fit puts the draft near the edge. Zoom out to exercise all six handles.
	print("Handles at fit ", desk.plot.handles.size())
	for i in 4:
		mouse(desk.plot.position + desk.plot.center, MOUSE_BUTTON_WHEEL_DOWN, true)
	# Replace only the event overlay. Keep the actual vessel, trajectory and handles.
	var original: Dictionary = desk.trace.duplicate(true)
	desk.plot.result = desk.trace.duplicate(true)
	desk.plot.result.events = [
		{"kind": "ENCOUNTER", "time_s": 124.75 * 86400.0, "position_m": F.ZERO,
			"altitude_m": 2.48e10, "frame": "vela", "primary": "star"},
		{"kind": "No usable thrust / node-1", "time_s": 7200.0, "position_m": F.ZERO, "altitude_m": 120000.0},
		{"kind": "AP", "time_s": 499.0, "position_m": F.ZERO, "altitude_m": 150010.0},
	]
	ink.queue_redraw()
	await process_frame
	await process_frame
	check("units.handles", desk.plot.handles.size(), 6)
	_check_card("units.encounter", "ENCOUNTER   +124.75 d", "Star  2.48e10 m")
	_check_card("units.outcome", "No usable thrust   +2h 00m", "120.00 km")
	_check_card("units.short", "AP   +8m 19s", "150.01 km")
	check("units.trace", desk.trace == original, true)
	check("units.queue", burns.snapshot() == before, true)
	desk.queue_free()
	await process_frame
	print("DONE ", checks)
	quit(1 if failures else 0)
