extends "res://tests/docking_day.gd"
## Follow the two real practice flights through lock and separation.
const Glass = preload("res://client/berthing/glass.gd")
const OPEN := ["Chaser port 2", "Target port 2"]
const LOCKED := ["Chaser port 2 → Target port 2"]


# Record the actual exterior text through the same draw path, off the image.
class Captions:
	extends "res://client/berthing/glass.gd"
	var words := []

	func _draw() -> void:
		words.clear()
		super._draw()

	func _word(_at: Vector2, text: String, _ink := LIGHT, _points := 14, _align := 0) -> void:
		if text.begins_with("Chaser") or text.begins_with("Target") or text.begins_with("Joint"):
			words.append(text)


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("tags." + id, actual, expected)


func _fits(glass, s: Dictionary, a: Vector2, b: Vector2, expected: Array) -> bool:
	if not glass.has_method("_port_tags"):
		return false
	var tags: Array = glass._port_tags(s, a, b)
	if tags.map(func(t): return t.text) != expected:
		return false
	var font: Font = glass.get_theme_default_font()
	var safe := Rect2(Vector2(0, 70), glass.size - Vector2(0, 106))
	var reserved := []
	if glass._edge(a) and glass._edge(b) and a.distance_to(b) > 140 and s.gap_m >= 0.0:
		reserved.append(Rect2((a+b)*0.5 - Vector2(60, 26), Vector2(120, 25)))
	for tag in tags:
		var rect: Rect2 = tag.rect
		var width := font.get_string_size(tag.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		var ink := Rect2(tag.at - Vector2(0, font.get_ascent(14)),
			Vector2(width, font.get_ascent(14) + font.get_descent(14)))
		if not safe.encloses(rect) or not rect.encloses(ink.grow(3)):
			return false
		for p in [a, b]:
			if p.is_finite() and rect.grow(12).has_point(p):
				return false
		if glass.eye:
			for hull in glass.eye.hulls:
				var projected := PackedVector2Array()
				for i in 8:
					var corner: Vector3 = hull.transform * hull.bounds.get_endpoint(i)
					projected.append(glass.eye.camera.unproject_position(corner))
				var bounds := Rect2(projected[0], Vector2.ZERO)
				for pixel in projected:
					bounds = bounds.expand(pixel)
				if rect.intersects(bounds):
					return false
		for other in reserved:
			if rect.grow(3).intersects(other):
				return false
		reserved.append(rect)
	return true


func _pose(eye) -> Array:
	return [eye.camera.transform, eye.camera.near, eye.camera.far, eye.camera.fov, eye.faces.duplicate()]


func _observe(tag: String, eye, expected: Array) -> void:
	var before: Dictionary = app.session.snapshot().duplicate(true)
	var pose := _pose(eye)
	var focus := root.gui_get_focus_owner()
	var probe := Captions.new()
	probe.eye = eye
	probe.size = eye.size
	probe.position = -probe.size
	probe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(probe)
	await process_frame
	check(tag + ".words", probe.words, expected)
	probe.free()
	check(tag + ".fit", _fits(eye._glass, eye.state, eye.project(0), eye.project(1), expected), true)
	check(tag + ".passive", before == app.session.snapshot() and pose == _pose(eye)
		and focus == root.gui_get_focus_owner(), true)


func _edges() -> void:
	# Exercise the same layout with detached projections at the lens edges.
	var glass := Glass.new()
	root.add_child(glass)
	var s := {"a": {"id": 123456789}, "b": {"id": 9876543210}, "gap_m": 40.0, "locked": false}
	var both := ["Chaser port 123456789", "Target port 9876543210"]
	var joined := ["Chaser port 123456789 → Target port 9876543210"]
	for extent in [Vector2(754, 440), Vector2(754, 448), Vector2(890, 542)]:
		glass.size = extent
		for i in 4:
			var p := Vector2(24 if (i & 1) == 0 else extent.x-25, 62 if i < 2 else extent.y-45)
			var q: Vector2 = p + (extent*0.5 - p).sign()
			var tag := "edge.%d.%d" % [extent.y, i]
			s.locked = false
			check(tag + ".close", _fits(glass, s, p, q, both), true)
			check(tag + ".same", _fits(glass, s, p, p, both), true)
			s.locked = true
			check(tag + ".locked", _fits(glass, s, p, p, joined), true)
	var center := glass.size * 0.5
	check("outside.joint", _fits(glass, s, center, Vector2.INF, []), true)
	s.locked = false
	check("outside.chaser", _fits(glass, s, Vector2.INF, center, [both[1]]), true)
	check("outside.target", _fits(glass, s, center, Vector2(-20, 40), [both[0]]), true)
	check("outside.both", _fits(glass, s, Vector2.INF, Vector2.INF, []), true)
	check("middle.gap", _fits(glass, s, center-Vector2(80, 0), center+Vector2(80, 0), both), true)
	glass.free()


func run() -> void:
	if DisplayServer.get_name() != "headless":
		root.size = root.content_scale_size
		DirAccess.make_dir_recursive_absolute("res://reports")
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://berthing-tags.json"
	root.add_child(app)
	await process_frame
	await click("Workshop/Fly")
	line = app.session.line
	deck = app.panels.Range
	var original: Dictionary = app.session.snapshot().duplicate(true)
	await click("Range/Flights")
	await click("Range/Report/Rehearse")
	var preview = app.get_node(FORM + "Preview")
	check("kit", [preview.state.primary_name, preview.state.target_name, preview.state.a.id, preview.state.b.id],
		["Plover", "Beacon House", 2, 2])
	await _observe("preview", preview, OPEN)
	await click(FORM + "TargetPortNext")
	check("rear", preview.state.b.id, 6)
	await _observe("alternate", preview, ["Chaser port 2", "Target port 6"])
	await capture("berthing_tags_rear")
	await click(FORM + "TargetPortPrev")
	check("preview.unchanged", app.session.snapshot() == original, true)
	await click(FORM + "Confirm")
	var eye = app.get_node(ROOT + "Flight/Observer")
	check("flights", [line.berth_ids(), line.clock_s, eye.mode, eye.state.a.id, eye.state.b.id],
		[[2, 3], 0.0, 0, 2, 2])
	await _observe("exterior", eye, OPEN)
	await capture("berthing_tags_open")
	await press(KEY_G)
	check("guide", line.berthing().view().mode, "guide")
	await _step("18")
	check("lock", [line.clock_s, eye.state.locked, deck.rate, deck.busy()], [18.0, true, 0.0, false])
	await _observe("joint", eye, LOCKED)
	await capture("berthing_tags_locked")
	await click(PILOT + "Release")
	check("separate", [line.clock_s, eye.state.locked, eye.state.closure_mps < 0], [18.0, false, true])
	await _observe("released", eye, OPEN)
	await capture("berthing_tags_released")
	_edges()
	print("DONE ", count)
	quit(1 if failed else 0)
