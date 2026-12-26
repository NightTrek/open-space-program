extends Control
## Body coordinates remain in metres. Only the displayed meshes and their
## socket markers receive the exploded view's offsets.
const Rig = preload("res://client/studios/rig.gd")
const Reading = preload("res://client/load_paths/readout.gd")
const F = Reading.F
const UI = preload("res://client/program/palette.gd")
const WASH := Color("081827")
const CYAN := Color("86cfff")
signal picked(id: int)

var horizontal := false
var separated := false
var rig := Rig.new()
var camera := Camera3D.new()
var model: Reading
var _scene := SubViewport.new()
var _ink := Control.new()
var _pivot := Vector3.ZERO
var _azimuth := 0.0
var _elevation := 0.0
var _pressed := 0
var _start := Vector2.ZERO
var _dragging := false
var _path := []
var _arrow := {}


func _ready() -> void:
	clip_contents = true
	var glass := SubViewportContainer.new()
	glass.mouse_filter = MOUSE_FILTER_IGNORE
	glass.size = size
	add_child(glass)
	_scene.size = Vector2i(size)
	_scene.own_world_3d = true
	_scene.transparent_bg = true
	_scene.render_target_update_mode = SubViewport.UPDATE_DISABLED
	glass.add_child(_scene)
	_scene.add_child(rig)
	_scene.add_child(camera)
	camera.current = true
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("bed4f5")
	env.ambient_light_energy = 0.45
	camera.environment = env
	_light(Vector3(-32, 34, 0), Color("fff5df"), 1.05)
	_light(Vector3(-6, -55, 0), Color("bad9ff"), 0.70)
	_light(Vector3(38, 158, 0), Color("79dcff"), 1.30)
	_ink.mouse_filter = MOUSE_FILTER_IGNORE
	_ink.size = size
	_ink.draw.connect(_annotate)
	add_child(_ink)


func _light(degrees: Vector3, color: Color, energy: float) -> void:
	var lamp := DirectionalLight3D.new()
	lamp.light_color = color
	lamp.light_energy = energy
	lamp.rotation_degrees = degrees
	_scene.add_child(lamp)


func reset(aircraft: bool) -> void:
	horizontal = aircraft
	separated = false
	_azimuth = 1.22 if aircraft else 0.46
	_elevation = 0.49 if aircraft else 0.12
	_pressed = 0


func present(reading: Reading, rebuild: bool, external := {}) -> void:
	model = reading
	_arrow = external
	if rebuild:
		var plan := model.draft(horizontal)
		rig.assemble(plan, 0.0, 0)
		if separated:
			# A gap proportional to typical part spacing remains visible on
			# both an aircraft and a tall stack.
			var gap := rig.bounds.size.length() / maxf(plan.parts.size(), 1.0) * 0.42
			rig.assemble(plan, gap, 0)
		fit()
	if rebuild or _path != model.chain:
		_path = model.chain.duplicate()
		rig.highlight(model.id, 0, _path.slice(1))
		_scene.render_target_update_mode = SubViewport.UPDATE_ONCE
	_ink.queue_redraw()


func profile(side: bool) -> void:
	_azimuth = PI * 0.5 if side else 0.0
	_elevation = 0.0
	fit()


func toggle_split() -> void:
	separated = not separated
	present(model, true, _arrow)


func _pose() -> Basis:
	return Basis(Vector3.UP, _azimuth) * Basis(Vector3.RIGHT, -_elevation)


func fit() -> void:
	_pivot = rig.bounds.get_center()
	var view := _pose().transposed()
	var span := 0.0
	for corner in rig.corners:
		var local: Vector3 = view * (corner - _pivot)
		span = maxf(span, maxf(absf(local.y), absf(local.x) * size.y / size.x))
	camera.size = maxf(span * 2.45, 0.01)
	_frame()


func _frame() -> void:
	var view := _pose()
	var distance := maxf(rig.bounds.size.length() * 2.0, 1.0)
	camera.far = distance * 2.0
	camera.transform = Transform3D(view, _pivot + view.z * distance)
	_scene.render_target_update_mode = SubViewport.UPDATE_ONCE
	queue_redraw()
	_ink.queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if not model:
		return
	if event is InputEventMouseButton:
		var key: int = event.button_index
		if event.pressed and key in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var amount := 1.0 / 1.18 if key == MOUSE_BUTTON_WHEEL_UP else 1.18
			var before := camera.size
			camera.size = before * amount
			var local: Vector2 = event.position - 0.5 * size
			_pivot += camera.basis * Vector3(local.x, -local.y, 0) * ((before - camera.size) / size.y)
			_frame()
		elif event.pressed and key in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			_start = event.position
			_pressed = key
			_dragging = false
			if event.double_click:
				_pressed = 0
				fit()
		elif not event.pressed and _pressed == key:
			_pressed = 0
			if key == MOUSE_BUTTON_LEFT and not _dragging:
				var hit := rig.hit(camera, event.position)
				if hit:
					picked.emit(hit.id)
	elif event is InputEventMouseMotion and _pressed:
		if not _dragging and _start.distance_to(event.position) < 3.0:
			return
		_dragging = true
		var movement: Vector2 = event.relative
		if _pressed == MOUSE_BUTTON_LEFT:
			_azimuth -= movement.x * 0.009
			_elevation = clampf(_elevation + movement.y * 0.009, -PI * 0.5, PI * 0.5)
		else:
			_pivot -= camera.basis * Vector3(movement.x, -movement.y, 0) * (camera.size / size.y)
		_frame()
	accept_event()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), WASH)
	if not camera.is_inside_tree() or camera.size <= 0.0:
		return
	var unit := pow(10.0, floorf(log(camera.size * 0.25) / log(10)))
	if unit / camera.size < 0.05:
		unit *= 2.0
	var px := unit * size.y / camera.size
	for k in 2:
		var v := Vector2.RIGHT if k == 0 else Vector2.DOWN
		var length := size[k]
		var far := Vector2(0, size.y) if k == 0 else Vector2(size.x, 0)
		for j in range(ceili(-0.5 * length / px), ceili(0.5 * length / px)):
			var start := v * (length * 0.5 + j * px)
			draw_line(start, start + far, Color("20394b") if not j % 5 else Color("11293b"))
	if separated:
		return
	var mark := Vector2(18, size.y - 22)
	draw_line(mark, mark + Vector2.RIGHT * px, UI.SUB, 1.25)
	for end in [mark, mark + Vector2.RIGHT * px]:
		draw_line(end - Vector2.DOWN * 4, end + Vector2.DOWN * 4, UI.SUB, 1.25)
	draw_string(get_theme_default_font(), mark + Vector2(0, -10),
		str(unit) + " m", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UI.SUB)


func _mark(point: Vector2, color: Color, radius: float) -> void:
	_ink.draw_circle(point, radius + 1.5, WASH, true, -1.0, true)
	_ink.draw_circle(point, radius, color, false, 1.7, true)


func _leader(point: Vector2, right: bool, copy: String, color: Color, rise := 0.0) -> void:
	if not Rect2(Vector2.ZERO, size).has_point(point):
		return
	var font := get_theme_default_font()
	var width := font.get_string_size(copy, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 24.0
	var x := point.x + 72.0 if right else point.x - 72.0 - width
	var base := Vector2(clampf(x, 8, size.x - width - 8), clampf(point.y + rise, 20, size.y - 20))
	var anchor := base if right else base + Vector2(width, 0)
	var bend := anchor + Vector2(-18.0 if right else 18.0, 0)
	_ink.draw_polyline([point, bend, anchor], color, 1.3, true)
	_ink.draw_style_box(UI.box(Color("061320f8"), 6, color.darkened(0.52)),
		Rect2(base.x, base.y - 15, width, 30))
	_ink.draw_string(font, base.round() + Vector2(12, 5), copy, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, color)


func _reaction(point: Vector2, total: Array) -> void:
	var direction := camera.basis.transposed() * (rig.basis_hall * F.vector(total).normalized())
	var planar := Vector2(direction.x, -direction.y)
	# Scale the glyph to show direction only. Its projected length
	# shrinks as the force turns to face the camera.
	if planar.length() < 0.12:
		if direction.z < 0.0:
			for slope in [Vector2(4,4), Vector2(4,-4)]:
				_ink.draw_line(point - slope, point + slope, UI.SUN, 2, true)
		else:
			_ink.draw_circle(point, 3.0, UI.SUN)
		return
	var ray := planar.normalized()
	var tip := point + planar * 63.0
	var tail := tip - ray * minf(planar.length() * 29.0, 11)
	var wing := ray.orthogonal() * 5.0
	_ink.draw_line(point, tail, WASH, 6, true)
	_ink.draw_line(point, tail, UI.SUN, 3, true)
	_ink.draw_colored_polygon([tip, tail - wing, tail + wing], UI.SUN)


func _project(body_m: Array, part := 0) -> Vector2:
	var here := rig.basis_hall * F.vector(body_m)
	if part and separated:
		here += rig.actors[part].position - rig.basis_hall * F.vector(model.parts[part].position_m)
	return camera.unproject_position(here)


func load_arrow() -> Dictionary:
	return _arrow


func _source_marker() -> void:
	var point := _project(_arrow.point, _arrow.part)
	var total := F.norm(_arrow.vector)
	_mark(point, UI.SUN, 8.5)
	_leader(point, true, _arrow.label + "   " + Reading.units(total, "N"), UI.SUN, -24)
	if total > 0.0:
		_reaction(point, _arrow.vector)


func _annotate() -> void:
	if not model or not model.parts or not rig.actors.has(model.id):
		return
	var selected := _project(model.parts[model.id].position_m, model.id)
	var face: Dictionary = model.cuts.get(model.cut_id(), {})
	var total := model.vector()
	var route := PackedVector2Array()
	for number in ([] if _arrow else model.chain):
		var cut: Dictionary = model.cuts.get(number, {})
		if cut.get("point_m") != null:
			route.append(_project(cut.point_m, number))
	if route.size() > 1:
		_ink.draw_polyline(route, Color("fdb76980"), 1.3, true)
	for point in route:
		_mark(point, UI.SUN, 3)
	if not separated:
		var center: Array = model.report.center_m
		if not _arrow and model.mode == "impulse":
			center = model.report.separation.center_m
		elif model.report.available:
			center = model.report.sample_center_m
		var mark := _project(center)
		_mark(mark, CYAN, 8)
		for j in 4:
			var ray := Vector2.from_angle(PI * (0.25 + 0.5 * j))
			_ink.draw_line(mark, mark + ray * 11.0, CYAN, 1.25, true)
		_leader(mark, false, "Mass centre", CYAN, -62.0 if selected.y >= mark.y else 62.0)
	_leader(selected, false, "#%d   %s" % [model.id, model.parts[model.id].name], UI.SEA, 23)
	_mark(selected, UI.SEA, 5)
	if _arrow:
		_source_marker()
	elif model.mode == "impulse" and not face:
		var event: Dictionary = model.report.separation
		var part: int = event.child_id if event.detached else event.parent_id
		var release := _project(event.point_m, part)
		_mark(release, UI.SUN, 8.5)
		_leader(release, true, "Release   " + Reading.units(F.norm(total), "N·s"), UI.SUN, -22)
		if F.norm(total) > 0.0:
			_reaction(release, total)
	elif face.get("point_m") != null:
		var socket := _project(face.point_m, face.child_id)
		var legend := "#%d  →  #%d" % [face.child_id, face.parent_id]
		if total:
			var value := F.norm(total)
			legend += "    " + Reading.units(value, "N·s" if model.mode == "impulse" else "N")
		_leader(socket, true, legend, UI.SUN, -22)
		_mark(socket, UI.SUN, 8.5)
		if total and F.norm(total) > 0.0:
			_reaction(socket, total)
