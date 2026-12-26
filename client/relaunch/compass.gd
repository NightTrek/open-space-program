extends Control
## A polar input surface over the orthographic body. The cyan ray is
## an orbital tangent. Amber is measured motion relative to the ground.
const UI = preload("res://client/program/palette.gd")
const Worlds = preload("res://client/worlds/surfaces.gd")
const F = Worlds.F
const RIM := Color("58738b")
const GRID := Color("c4dbe456")
const INK := Color("061221e8")
signal selected(degrees: float)
var _material := ShaderMaterial.new()
var _data := {}
var _editable := false


func _radius() -> float:
	return 0.39*minf(size.x, size.y)


func _ready() -> void:
	clip_contents = true
	var globe := ColorRect.new()
	globe.mouse_filter = MOUSE_FILTER_IGNORE
	globe.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	globe.show_behind_parent = true
	_material.shader = preload("res://client/relaunch/compass.gdshader")
	_material.set_shader_parameter("weather", Worlds.texture())
	globe.material = _material
	add_child(globe)


func present(data: Dictionary, ship, editable: bool) -> void:
	_data = data
	_editable = editable
	mouse_default_cursor_shape = CURSOR_CROSS if editable else CURSOR_ARROW
	var s: Dictionary = ship.state
	var track: Dictionary = data.track
	var id: String = data.primary
	var epoch: float = ship.solved_epoch_s()
	var spin := F.spin(F.IDENTITY, s.environment.rotation_rps, -epoch)
	var light := F.basis(spin)*Worlds.light(id, epoch)
	_material.set_shader_parameter("world", Worlds.terrain(id) if id else -1)
	_material.set_shader_parameter("sun_vec", light)
	_material.set_shader_parameter("up_axis", F.vector(track.up))
	_material.set_shader_parameter("north_axis", F.vector(track.north))
	_material.set_shader_parameter("east_axis", F.vector(track.east))
	_material.set_shader_parameter("canvas", size)
	_material.set_shader_parameter("planet_radius", _radius())
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if not _editable:
		return
	var click: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	var drag: bool = event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0
	if not click and not drag:
		return
	var d: Vector2 = event.position-size*0.5
	if d != Vector2.ZERO:
		selected.emit(fposmod(rad_to_deg(atan2(d.x, -d.y)), 360.0))
	accept_event()


func _caption(at: Vector2, text: String, tint: Color, points: int) -> void:
	var font := ThemeDB.fallback_font
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x
	var offset := 0.5*(font.get_ascent(points)-font.get_descent(points))
	draw_string(font, at+Vector2(-width*0.5, offset), text, HORIZONTAL_ALIGNMENT_LEFT, -1, points, tint)


func _ticks(center: Vector2, radius: float) -> void:
	draw_arc(center, radius, 0.0, TAU, 144, RIM, 1.2, true)
	draw_arc(center, radius+16.0, 0.0, TAU, 144, RIM, 1.0, true)
	var labels := ["N", "E", "S", "W"]
	for degree in range(0, 360, 5):
		var dir := Vector2.UP.rotated(deg_to_rad(degree))
		var major := degree % 30 == 0
		draw_line(center+dir*(radius+16.0), center+dir*(radius+(3.0 if major else 10.0)),
			UI.TEXT if major else UI.SUB, 1.6 if major else 1.0, true)
		if major:
			var pole := degree % 90 == 0
			var txt: String = labels[int(degree/90)] if pole else "%03d" % degree
			_caption(center+dir*(radius+34.0), txt, UI.TEXT if pole else UI.SUB, 17 if pole else 13)


func _arrow(center: Vector2, angle: float, length: float, tint: Color, hollow: bool) -> void:
	var dir := Vector2.UP.rotated(angle)
	var side := dir.orthogonal()
	var tip := center+dir*length
	var base := tip-17.0*dir
	var chevron := PackedVector2Array([base+side*8.0, tip, base-side*8.0])
	draw_line(center, base, INK, 5.0, true)
	draw_line(center, base, tint, 2.0, true)
	draw_polyline(chevron, INK, 6.0, true)
	if hollow:
		draw_polyline(chevron, tint, 2.5, true)
	else:
		draw_colored_polygon(chevron, tint)


func _draw() -> void:
	if not _data:
		return
	var center := size*0.5
	var r := _radius()
	_ticks(center, r)
	for scale in [0.5, 0.8660254]:
		draw_arc(center, r*scale, 0.0, TAU, 144, GRID, 1.0, true)
	for axis in [Vector2.RIGHT, Vector2.UP]:
		draw_line(center-axis*r, center+axis*r, GRID, 1.0, true)
	if _data.plan:
		var az := deg_to_rad(_data.plan.heading_deg)
		var inverse := Vector2.DOWN.rotated(az)
		draw_dashed_line(center, center+inverse*r, UI.SEA, 1.4, 5.0, true)
		_arrow(center, az, r+16, UI.SEA, false)
	if _data.track.heading_rad != null:
		_arrow(center, _data.track.heading_rad, r*0.74, UI.SUN, true)
	draw_circle(center, 9.0, INK)
	draw_circle(center, 6.0, UI.TEXT, false, 1.8, true)
	draw_circle(center, 2.1, UI.TEXT)
