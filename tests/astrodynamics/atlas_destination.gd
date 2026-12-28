extends "res://tests/cruise_day.gd"
## At the correction the selected planet passes close to the burn.
## Follow the three actual labels on the fitted route without moving the camera.
const NAMES := ["Depart", "Correct", "Capture"]
var flight: Dictionary
var schedule: Dictionary
var owner: String
var offer: Dictionary
var camera: Array


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("destination." + id, actual, expected)


func _camera() -> Array:
	var plot = atlas.plot
	return [atlas.focus_id, atlas.frame_mode, plot.basis, plot.scale_px, plot.project(System.F.ZERO)]


func _steady(tag: String, delay: float) -> void:
	check(tag + ".pin", atlas.pinned and atlas.cursor_s == delay, true)
	check(tag + ".offer", atlas.solution == offer and atlas.selects_body("orra") and _camera() == camera, true)
	check(tag + ".clock", [line.clock_s, line.active().state.tick, deck.rate, deck.busy()], [420.0, 50400, 0.0, false])
	check(tag + ".flight", line.control_owner() == owner and app.session.snapshot() == flight, true)
	check(tag + ".queue", not line.burns().active() and line.burns().snapshot() == schedule, true)


# A disk or nearby path is not a substitute for the named hit.
func _badge(id: String) -> Rect2:
	var ink = atlas.plot._ink
	var found := Rect2()
	for hit in ink._hits:
		var key: String = hit.key.get("title", "") if hit.key is Dictionary else str(hit.key)
		if key != id:
			continue
		if found.has_area() or not Rect2(Vector2.ZERO, ink.size).encloses(hit.rect) \
				or not is_same(ink.pick(hit.rect.get_center(), false), hit.key):
			return Rect2()
		found = hit.rect
	return found


func _pick(box: Rect2) -> void:
	if not box.has_area():
		return
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = atlas.plot.global_position + box.get_center()
		event.pressed = down
		root.push_input(event, true)
		await process_frame


func _clear(box: Rect2) -> bool:
	if not box.has_area():
		return false
	for other in atlas.plot._ink._labels:
		if other != box and other.intersects(box):
			return false
	for body in atlas.plot.bodies:
		if box.grow(5).has_point(body.at):
			return false
	for mark in atlas.marks:
		if mark.kind == "BURN" and box.grow(5).has_point(atlas.plot.project(mark.position_m)):
			return false
	for path in atlas.rows:
		if path.role == "plan":
			for sample in path.points:
				if box.grow(2).has_point(atlas.plot.project(sample.position_m)):
					return false
	return true


# Ignore the border and leader. Require bright warm ink in both halves of the name.
func _caption(box: Rect2) -> bool:
	var image := root.get_texture().get_image()
	if image.get_size() != Vector2i(1280, 800) or not box.has_area():
		return false
	var rect := Rect2i(Rect2(atlas.plot.global_position + box.position, box.size)).grow(-4)
	var left := false
	var right := false
	for x in range(rect.position.x, rect.end.x):
		for y in range(rect.position.y, rect.end.y):
			var ink := image.get_pixel(x, y)
			if ink.r > ink.b and ink.get_luminance() > 0.51:
				left = left or x < rect.get_center().x
				right = right or x >= rect.get_center().x
	return left and right


func _visit(id: String, delay: float) -> void:
	var tag := id.to_lower()
	var burn := _badge(id)
	check(tag + ".button", burn.has_area() and atlas.console.section == "Transfer", true)
	await _pick(burn)
	var names := []
	for hit in atlas.plot._ink._hits:
		if hit.key is Dictionary:
			names.append(hit.key.get("title", hit.key.kind))
	check(tag + ".burns", names, NAMES)
	var worlds: Array = atlas.plot.bodies.filter(func(b): return b.id == "orra")
	check(tag + ".planet", worlds.size() == 1 and worlds[0].inside and worlds[0].frame == "star"
		and worlds[0].epoch_s == atlas.coast.world_s + delay, true)
	var orra := _badge("orra")
	check(tag + ".name", [orra.has_area(), _clear(orra)], [true, true])
	_steady(tag, delay)
	await inspect("orra_" + tag)
	if DisplayServer.get_name() != "headless":
		check(tag + ".ink", _caption(orra), true)
	if id == "Correct":
		# Never substitute a click at the origin when the label is missing.
		await _pick(orra)
		check("correct.target", orra.has_area() and atlas.console.section == "Target", true)
		_steady("target", delay)
		if atlas.console.section == "Target":
			await click(PANEL + "Transfer")


func _journey() -> void:
	check("scene", change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")), OK)
	if failed:
		return
	await scene_changed
	await process_frame
	app = current_scene
	await click("AssemblyFloor/Toolbar/Fly")
	deck = app.panels.Range
	line = app.session.line
	await press(KEY_F3)
	await process_frame
	_tap("Range/Power/Guide")
	_tap("Range/Time/Speed0")
	check("guide", line.computer().active() and line.clock_s == 0.0 and deck.rate == 0.0, true)
	if failed:
		return
	await _advance("420")
	var state: Dictionary = line.active().state
	check("parking", [state.name, line.computer().status, "%.2f" % (state.altitude_m / 1000.0)],
		["Spire", "Orbit established", "150.00"])
	flight = app.session.snapshot().duplicate(true)
	schedule = line.burns().snapshot().duplicate(true)
	owner = line.control_owner()
	check("empty", schedule.nodes.is_empty(), true)
	if failed or not await _chart("entry"):
		return
	await click(PANEL + "Transfer")
	if not await _target_orra():
		return
	check("defaults", [atlas.console.get_node("Altitude").text, atlas.console.get_node("Earliest").text], ["120", "0"])
	await click(PANEL + "Find")
	offer = atlas.solution.duplicate(true)
	check("estimate", offer.get("ok", false) and not offer.finite and offer.destination == "orra"
		and atlas.frame_mode == "transfer" and atlas.focus_id == "star", true)
	var burns: Array = atlas.proposed.events.filter(func(e): return e.kind == "BURN")
	check("count", burns.size(), 3)
	if failed:
		return
	camera = _camera()
	for i in NAMES.size():
		await _visit(NAMES[i], burns[i].time_s)


func run() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = root.content_scale_size
	await _journey()
	print("DONE ", count)
	quit(1 if failed else 0)
