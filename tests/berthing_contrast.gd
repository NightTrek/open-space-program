extends "res://tests/docking_day.gd"
## Inspect both captions and exercise all four camera gestures in the running sandbox.
const Glass = preload("res://client/berthing/glass.gd")
const UI = preload("res://client/program/palette.gd")
const HINT := "Drag to orbit   ·   Right-drag to pan   ·   Scroll to zoom   ·   Double-click to fit"


# Collect the words actually passed to the HUD font without creating another viewport.
class Captions:
	extends "res://client/berthing/glass.gd"
	var footer := []
	var ports := []

	func _draw() -> void:
		footer.clear()
		ports.clear()
		super._draw()

	func _word(at: Vector2, text: String, ink := LIGHT, points := 14, align := 0) -> void:
		if at.y >= size.y - 44:
			footer.append([at, text, ink.to_html(), points, align])
		elif text.begins_with("Chaser") or text.begins_with("Target"):
			ports.append(text)


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("contrast." + id, actual, expected)


func _button(at: Vector2, index: MouseButton, down: bool, twice := false) -> void:
	var event := InputEventMouseButton.new()
	event.position = at
	event.button_index = index
	event.pressed = down
	event.double_click = twice
	root.push_input(event, true)


func _move(at: Vector2, delta: Vector2, index: MouseButton) -> void:
	_button(at, index, true)
	var event := InputEventMouseMotion.new()
	event.position = at + delta
	event.relative = delta
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if index == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT
	root.push_input(event, true)
	_button(at + delta, index, false)


func _pose(eye) -> Array:
	return [eye.angle, eye.pan, eye.zoom, eye.camera.transform, eye.camera.fov, eye.faces.duplicate()]


func _gestures(tag: String, eye, at: Vector2) -> void:
	# Start each action over the lettering. An overlay must not swallow a click.
	var pose := _pose(eye)
	var target: Vector2 = eye.project(1)
	_move(at, Vector2(48, -20), MOUSE_BUTTON_LEFT)
	check(tag + ".orbit", eye.angle != pose[0] and target.distance_to(eye.project(1)) > 5, true)
	target = eye.project(1)
	_move(at, Vector2(32, -17), MOUSE_BUTTON_RIGHT)
	check(tag + ".pan", eye.pan == Vector2(32, -17) and target.distance_to(eye.project(1)) > 5, true)
	var fov: float = eye.camera.fov
	_button(at, MOUSE_BUTTON_WHEEL_UP, true)
	_button(at, MOUSE_BUTTON_WHEEL_UP, false)
	check(tag + ".zoom", eye.zoom > 1.0 and eye.camera.fov < fov, true)
	_button(at, MOUSE_BUTTON_LEFT, true, true)
	_button(at, MOUSE_BUTTON_LEFT, false)
	check(tag + ".fit", _pose(eye) == pose, true)


func _clear(eye, box: Rect2, right: float) -> bool:
	var footer := Rect2(0, eye.size.y - 44, eye.size.x, 44)
	if Glass.BOTTOM_INSET != 44 or not footer.encloses(box) or box.end.x >= right:
		return false
	var glass = eye._glass
	for hull in glass._hull_bounds():
		if box.intersects(hull):
			return false
	for port in glass._port_tags(eye.state, eye.project(0), eye.project(1)):
		if box.intersects(port.rect):
			return false
	return true


func _contrast(id: String, image: Image, area: Rect2i, ink: Color, minimum: int) -> void:
	# For every full-ink pixel, allow the darkest local background within the
	# three-pixel outline. Failing even this best contrast exposes a weak stroke.
	var foreground := ink.srgb_to_linear().get_luminance()
	var samples := 0
	var low := 0
	for x in range(area.position.x, area.end.x):
		for y in range(area.position.y, area.end.y):
			if image.get_pixel(x, y).to_rgba32() != ink.to_rgba32():
				continue
			samples += 1
			var background := 1.0
			for u in range(x - 3, x + 4):
				for v in range(y - 3, y + 4):
					background = minf(background, image.get_pixel(u, v).srgb_to_linear().get_luminance())
			if (foreground + 0.05) / (background + 0.05) < 4.5:
				low += 1
	check(id, [samples >= minimum, low], [true, 0])


func _paint(tag: String, eye, area: Rect2i, mode: Rect2i) -> void:
	var frame := root.get_texture().get_image()
	_contrast(tag + ".clouds", frame, area, UI.SUB, 200)
	_contrast(tag + ".mode", frame, mode, Glass.LIGHT, 60)
	# Stress only the instruction area on the same camera. Keep the actual
	# text and outline on top. The unmodified screenshots precede these swatches.
	var swatch := ColorRect.new()
	swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	swatch.position = Vector2(area.position) - eye.global_position - Vector2(12, 8)
	swatch.size = Vector2(area.size) + Vector2(24, 16)
	eye.add_child(swatch)
	eye.move_child(swatch, eye._glass.get_index())
	var strips := []
	for shade in [Color.WHITE, Color.BLACK]:
		swatch.color = shade
		await process_frame
		await RenderingServer.frame_post_draw
		frame = root.get_texture().get_image()
		_contrast(tag + (".white" if shade == Color.WHITE else ".black"), frame, area, UI.SUB, 200)
		strips.append(frame.get_region(area).get_data())
		var corner := area.position - Vector2i(11, 7)
		check(tag + (".bright_source" if shade == Color.WHITE else ".dark_source"),
			frame.get_pixelv(corner).to_rgba32(), shade.to_rgba32())
	swatch.free()
	check(tag + ".stable_ink", strips[0] == strips[1], true)


func _observe(tag: String, eye) -> void:
	var original: Dictionary = app.session.snapshot().duplicate(true)
	var pose := _pose(eye)
	var focus := root.gui_get_focus_owner()
	var camera: Rect2 = eye.get_global_rect()
	var expected := Rect2(15, 143, 754, 448) if tag == "preview" else Rect2(14, 140, 890, 542)
	check(tag + ".camera", [camera, eye.mode], [expected, 3 if tag == "chase" else 0])
	var sample := Captions.new()
	sample.eye = eye
	sample.size = eye.size
	sample.position = -sample.size
	sample.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(sample)
	await process_frame
	var at := Vector2(18, camera.size.y - 17)
	var other := Vector2(camera.size.x - 18, at.y)
	var mode := "%.1f°    /    %s" % [eye.camera.fov, "CHASE" if tag == "chase" else "EXTERIOR"]
	check(tag + ".words", sample.footer, [[at, HINT, UI.SUB.to_html(), 13, 0],
		[other, mode, Glass.LIGHT.to_html(), 13, 2]])
	check(tag + ".ports", sample.ports, ["Chaser port 2", "Target port 2"])
	sample.free()
	var glass = eye._glass
	var font: Font = glass.get_theme_default_font()
	var ascent := ceilf(font.get_ascent(13))
	var height := ascent + ceilf(font.get_descent(13))
	var width := ceilf(font.get_string_size(HINT, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x)
	var right := ceilf(font.get_string_size(mode, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x)
	var text := Rect2(at - Vector2(0, ascent), Vector2(width, height))
	var label := Rect2(other - Vector2(right, ascent), Vector2(right, height))
	var plate := text.grow_individual(8, 4, 8, 4)
	var actual: Rect2 = glass._gesture_box(at) if glass.has_method("_gesture_box") else Rect2()
	check(tag + ".backing", actual, plate)
	check(tag + ".clear", _clear(eye, plate.grow(1), label.position.x - 3), true)
	await capture("berthing_contrast_" + tag)
	if DisplayServer.get_name() != "headless":
		text.position += camera.position
		label.position += camera.position
		await _paint(tag, eye, Rect2i(text), Rect2i(label))
	check(tag + ".passive", pose == _pose(eye) and focus == root.gui_get_focus_owner()
		and original == app.session.snapshot(), true)
	_gestures(tag, eye, camera.position + at + Vector2(120, -4))
	var untouched := true
	for suffix in ["", ".workshop", ".workshop.bak", ".workshop.tmp", ".workshop.bak.tmp"]:
		if FileAccess.file_exists(app.slot + suffix):
			untouched = false
	check(tag + ".paused", original == app.session.snapshot() and untouched
		and line.clock_s == 0 and deck.rate == 0.0 and not deck.busy(), true)


func run() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = root.content_scale_size
		DirAccess.make_dir_recursive_absolute("res://reports")
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://berthing-contrast.json"
	root.add_child(app)
	await process_frame
	await click("Workshop/Fly")
	line = app.session.line
	deck = app.panels.Range
	await click("Range/Flights")
	await click("Range/Report/Rehearse")
	var preview = app.get_node(FORM + "Preview")
	check("pair", [preview.state.primary_name, preview.state.target_name, preview.state.a.id, preview.state.b.id],
		["Plover", "Beacon House", 2, 2])
	await _observe("preview", preview)
	await click(FORM + "Confirm")
	var eye = app.get_node(ROOT + "Flight/Observer")
	check("flights", line.berth_ids(), [2, 3])
	await _observe("exterior", eye)
	await click(PILOT + "Chase")
	await _observe("chase", eye)
	print("DONE ", count)
	quit(1 if failed else 0)
