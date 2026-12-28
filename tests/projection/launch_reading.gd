extends "res://tests/projection/launch_marker.gd"
## A shorter forecast frees the lower right of the track for the AP reading.
## The launch site stays there, even though the flight has moved on.
const Titles = preload("res://client/projection/legend.gd")
const AWAY := Vector2(400, 350)
const HOVER := Vector2(496, 580)
var events
var pan: Vector2
var launch: Vector2
var workshop: Dictionary
var queue: Dictionary
var readings := []


func _move(at: Vector2, delta := Vector2.ZERO) -> void:
	var mouse := InputEventMouseMotion.new()
	mouse.position = at
	mouse.relative = delta
	if delta != Vector2.ZERO:
		mouse.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(mouse, true)
	await process_frame
	await process_frame


func _button(at: Vector2, down: bool, shorten := false) -> void:
	var mouse := InputEventMouseButton.new()
	mouse.position = at
	mouse.pressed = down
	mouse.button_index = MOUSE_BUTTON_WHEEL_DOWN if shorten else MOUSE_BUTTON_LEFT
	mouse.shift_pressed = shorten
	if down and not shorten:
		mouse.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(mouse, true)
	await process_frame


func _frame(tag: String) -> Image:
	if DisplayServer.get_name() == "headless":
		return null
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	check(tag + ".png", frame.save_png("res://reports/launch_" + tag + ".png"), OK)
	return frame


# Keep the actual gold pixels at this horizon. Terrain and the dark keyline
# can vary, and an unrelated gold pixel must not replace a missing edge.
func _gold(frame: Image) -> Array[Vector2i]:
	var hits: Array[Vector2i] = []
	var centre := Vector2i(_screen(launch).round())
	for y in range(-11, 12):
		for x in range(-11, 12):
			var at := centre + Vector2i(x, y)
			if frame.get_pixelv(at).to_rgba32() == UI.SUN.to_rgba32():
				hits.append(at)
	return hits


func _width(text: String) -> float:
	return ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x


# Look for new text ink in each of the title, time and altitude spans.
func _appears(box: Rect2i, before: Image, hover: Image, after: Image) -> bool:
	for y in range(box.position.y, box.end.y):
		for x in range(box.position.x, box.end.x):
			var at := Vector2(x, y)
			if _ink(hover, at, UI.TEXT) and not _ink(before, at, UI.TEXT) and not _ink(after, at, UI.TEXT):
				return true
	return false


func _same_view(horizon: float, row: Dictionary) -> bool:
	return chart.tracking and not chart.pinned and chart._pan == pan and chart.zoom == 1.0 \
		and chart.project(EAST) == launch and chart.end_s == horizon and chart.markers.AP == row


func _passive() -> bool:
	return deck.rate == 0.0 and not deck.busy() and app.session.line.clock_s == 420.0 \
		and app.session.snapshot() == workshop and app.session.line.burns().snapshot() == queue


func _visit(steps: int, horizon: float) -> void:
	var tag := "reading_" + str(steps)
	var ap: Button = events.get_node("AP")
	var row: Dictionary = chart.markers.AP.duplicate(true)
	var delay := Titles.delay(row.time_s)
	var altitude := Titles.distance(row.altitude_m)
	var text := "Apoapsis    %s    ·    %s" % [delay, altitude]
	var width := ceilf(_width(text)) + 32
	await _move(AWAY)
	check(tag + ".before", not ap.is_hovered() and _same_view(horizon, row) and _passive(), true)
	var before := await _frame(tag + "_before")
	# The first pair shares the reported cursor position. At shorter
	# horizons the AP label can switch sides of the sampled track.
	var target := HOVER if steps < 4 else ap.get_global_rect().get_center()
	await _move(target)
	check(tag + ".hover", root.gui_get_hovered_control() == ap and ap.is_hovered() and ap.is_visible_in_tree()
		and not ap.disabled and ap.accessibility_name == "Apoapsis"
		and delay in ap.accessibility_description and altitude in ap.accessibility_description, true)
	var box: Rect2 = events._reading_rect(width)
	box.position += events.global_position
	var fits: bool = events.get_global_rect().encloses(box) and box.size.x >= width and box.size.y == 38
	check(tag + ".panel", fits, true)
	var marker := Rect2(_screen(launch), Vector2.ZERO).grow(11)
	readings.append([steps, chart.end_s, target, ap.get_global_rect(), box, marker.get_center()])
	check(tag + ".clear", not box.intersects(marker), true)
	var aligned := _same_view(horizon, row)
	var passive := _passive()
	var hover := await _frame(tag + "_hover")
	await _move(AWAY)
	check(tag + ".leave", not ap.is_hovered() and not ap.has_focus(), true)
	var after := await _frame(tag + "_after")
	check(tag + ".view", aligned and _same_view(horizon, row), true)
	check(tag + ".passive", passive and _passive(), true)
	if before:
		var gold := _gold(before)
		var during := _gold(hover)
		var left := _gold(after)
		readings.back().append([gold.size(), during.size(), left.size()])
		check(tag + ".gold", _square(before, launch) and not gold.is_empty() and during == gold and left == gold, true)
		var shown := fits
		for word in ["Apoapsis", delay, altitude]:
			var x := box.position.x + 16 + _width(text.left(text.find(word)))
			var span := Rect2i(int(x), int(box.position.y), int(_width(word)), int(box.size.y))
			shown = shown and _appears(span, before, hover, after)
		check(tag + ".text", shown, true)


func run() -> void:
	await _start("reading")
	check("reading.site", _place(EAST), true)
	await click("AssemblyFloor/Toolbar/Fly")
	deck = app.panels.Range
	chart = deck.chart
	var line = app.session.line
	check("reading.guide", line.guide(150000.0) and line.advance_to(420.0), true)
	deck.refresh()
	check("reading.orbit", [line.current().pad, line.active().state.name, line.active().state.phase,
		line.active().state.tick, line.clock_s], [EAST, "Spire", "orbit", 50400, 420.0])
	workshop = app.session.snapshot().duplicate(true)
	queue = line.burns().snapshot().duplicate(true)
	await press(KEY_M)
	await press(KEY_C)
	events = chart.get_node("OrbitalView/Events")
	check("reading.wide", events.is_visible_in_tree() and chart.size == Vector2(1280, 800)
		and chart.tracking and chart.zoom == 1.0 and chart._pan == Vector2.ZERO, true)
	var start := Vector2(400, 150)
	var end := Vector2(400, 549)
	await _move(start)
	await _button(start, true)
	await _move(end, end - start)
	await _button(end, false)
	pan = chart._pan
	launch = chart.project(EAST)
	_origin("reading", EAST)
	check("reading.drag", pan.y > 0 and pan.x == 0 and chart._drag == MOUSE_BUTTON_NONE
		and events.get_global_rect().encloses(Rect2(_screen(launch), Vector2.ZERO).grow(11)), true)
	if DisplayServer.get_name() != "headless":
		DirAccess.make_dir_recursive_absolute("res://reports")
	var horizon: float = chart.end_s
	for steps in [0, 2, 4, 6]:
		if steps:
			for i in 2:
				await _button(AWAY, true, true)
				await _button(AWAY, false, true)
				horizon *= 1.0 / 1.21
		await _visit(steps, horizon)
	for row in readings:
		print("READING steps, seconds, cursor, AP, panel, launch, rendered gold ", row)
	print("DONE ", count)
	quit(1 if failed else 0)
