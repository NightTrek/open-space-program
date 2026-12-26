extends Control
## Orthographic sight along the ship's +Y nose. Right on the instrument
## is local +X. Up on the instrument is local +Z, the dorsal direction.
const F = preload("res://core/rigid/frame.gd")
const UI = preload("res://client/program/palette.gd")
const HORIZON = preload("res://client/attitude/horizon.gdshader")
const CENTER := Vector2(286, 263)
const RADIUS := 200.0
const INK := Color("061321")
const LOCAL := Color("9cd7ff")
const Y := [0.0, 1.0, 0.0]
const Z := [0.0, 0.0, 1.0]

var cues := {}
var heading := ""
var pitch := 0.0
var bank := 0.0
var _top := Vector3.ZERO
var _north := Vector3.ZERO
var _east := Vector3.ZERO
var _shader := ShaderMaterial.new()
var _roll_tip := Vector2.ZERO
var _meridian := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shader.shader = HORIZON
	var globe := ColorRect.new()
	globe.name = "Hemisphere"
	globe.position = CENTER - Vector2.ONE * RADIUS
	globe.size = Vector2.ONE * RADIUS * 2.0
	globe.show_behind_parent = true
	globe.material = _shader
	globe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(globe)


static func _plane(direction: Vector3) -> Vector2:
	return Vector2(direction.x, -direction.z)


static func project(direction: Vector3, fallback := Vector2.UP) -> Dictionary:
	if direction == Vector3.ZERO:
		return {}
	var unit := direction.normalized()
	var offset := _plane(unit)
	var behind := unit.y < 0.0
	if behind:
		offset = (offset.normalized() if offset.length_squared() > 1e-12 else fallback) * 0.91
	return {"point": CENTER + offset * RADIUS, "behind": behind, "body": unit}


func present(s: Dictionary, report: Dictionary) -> void:
	var back := F.conjugate(s.attitude_q)
	var radial := F.vector(s.position_m).normalized()
	var east := Vector3.LEFT.cross(radial)
	_meridian = east.length_squared() > 1e-12
	east = east.normalized() if _meridian else Vector3.UP
	_top = F.vector(F.rotate(back, F.array(radial))).normalized()
	_east = F.vector(F.rotate(back, F.array(east))).normalized()
	_north = _top.cross(_east).normalized()
	_shader.set_shader_parameter("up", _top)
	_shader.set_shader_parameter("north", _north)
	_shader.set_shader_parameter("east", _east)
	pitch = rad_to_deg(asin(clampf(_top.y, -1.0, 1.0)))
	bank = rad_to_deg(atan2(_top.x, _top.z))
	var visible_heading := _meridian and _plane(_top).length_squared() > 1e-12
	var azimuth := fposmod(rad_to_deg(atan2(_east.y, _north.y)), 360.0)
	heading = "%03d°" % (roundi(azimuth) % 360) if visible_heading else "—"
	cues.clear()
	_roll_tip = Vector2.ZERO
	if report.goal_q:
		var nose := F.vector(F.rotate(back, F.rotate(report.goal_q, Y)))
		var turn := Vector2(report.yaw_deg, -report.pitch_deg)
		cues.aim = project(nose, turn.normalized() if turn != Vector2.ZERO else Vector2.UP)
		if report.roll_lock:
			_roll_tip = _plane(F.vector(F.rotate(back, F.rotate(report.goal_q, Z)))).normalized()
	if F.norm(s.velocity_mps) > 0.0:
		cues.velocity = project(F.vector(F.rotate(back, s.velocity_mps)))
	queue_redraw()


func _label(at: Vector2, text: String, color: Color, points := 13) -> void:
	var font := get_theme_default_font()
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x
	var start := (at + Vector2(-width * 0.5, points * 0.34)).round()
	draw_string_outline(font, start, text, HORIZONTAL_ALIGNMENT_LEFT, -1, points, 4, INK)
	draw_string(font, start, text, HORIZONTAL_ALIGNMENT_LEFT, -1, points, color)


func _clear(at: Vector2) -> bool:
	for cue in cues.values():
		if at.distance_to(cue.point) < 33.0:
			return false
	var delta := at - CENTER
	return absf(delta.x) > 61 or absf(delta.y) > 18


func _bezel() -> void:
	draw_arc(CENTER, RADIUS + 13, 0, TAU, 192, INK, 28, true)
	draw_arc(CENTER, RADIUS + 26, 0, TAU, 192, Color("324e64"), 1.8, true)
	draw_arc(CENTER, RADIUS, 0, TAU, 192, Color("6992a6"), 1.1, true)
	for degrees in range(0, 360, 5):
		var axis := Vector2.UP.rotated(deg_to_rad(degrees))
		var primary := degrees % 30 == 0
		var length := 16 if primary else (10 if degrees % 10 == 0 else 5)
		draw_line(CENTER + axis * (RADIUS + 4), CENTER + axis * (RADIUS + 4 + length),
			UI.TEXT if primary else Color("678498"), 2.5 if primary else 1.3, true)
	if _plane(_top).length_squared() > 1e-12:
		var up := _plane(_top).normalized()
		var side := up.orthogonal() * 8.0
		var peak := CENTER + up * (RADIUS - 3)
		var tail := CENTER + up * (RADIUS + 14)
		draw_colored_polygon(PackedVector2Array([peak, tail - side, tail + side]), LOCAL)
	if not _meridian:
		return
	for i in 4:
		var cardinal: Vector3 = [_north, _east, -_north, -_east][i]
		var marker := (cardinal + 0.095 * _top).normalized()
		var offset := _plane(marker)
		if marker.y > 0.35 and _clear(CENTER + offset * RADIUS):
			_label(CENTER + offset * RADIUS, ["N", "E", "S", "W"][i], UI.TEXT, 14)
	for latitude in [-60, -30, 30, 60]:
		var bearing := atan2(_east.y, _north.y)
		var horizontal := _north * cos(bearing) + _east * sin(bearing)
		var point := horizontal * cos(deg_to_rad(latitude)) + _top * sin(deg_to_rad(latitude))
		var offset := _plane(point)
		if point.y > 0.4 and offset.length() > 0.15 and _plane(_top).length() > 0.1:
			var place := CENTER + offset * RADIUS + _plane(_top).orthogonal().normalized() * 40.0
			if _clear(place):
				_label(place, "%+d" % latitude, Color("d2e8f4"), 12)


func _marker(cue: Dictionary, goal: bool) -> void:
	var at: Vector2 = cue.point
	var color := UI.SEA if goal else UI.SUN
	if cue.behind:
		var direction := (at - CENTER).normalized()
		var side := direction.orthogonal() * 8.0
		var shape := PackedVector2Array([at - side, at + direction * 10, at + side])
		draw_polyline(shape, INK, 7, true)
		draw_polyline(shape, color, 3.2, true)
		if goal:
			_label(at - direction * 20.0, "AFT", UI.SEA, 12)
	elif goal:
		var diamond := PackedVector2Array()
		for i in 5:
			diamond.append(at + Vector2.UP.rotated(i * PI / 2.0) * 16)
		draw_polyline(diamond, INK, 6, true)
		draw_polyline(diamond, color, 3, true)
		if _roll_tip != Vector2.ZERO:
			draw_line(at + _roll_tip * 18, at + _roll_tip * 27, INK, 6, true)
			draw_line(at + _roll_tip * 18, at + _roll_tip * 27, color, 3, true)
	else:
		for width in [5, 2]:
			var stroke := INK if width == 5 else color
			draw_arc(at, 8, 0, TAU, 36, stroke, width, true)
			for axis in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP]:
				draw_line(at + axis * 8, at + axis * 14, stroke, width, true)


func _draw() -> void:
	_bezel()
	if cues.has("aim"):
		var delta: Vector2 = cues.aim.point - CENTER
		var unit := delta.normalized()
		for distance in range(28, int(delta.length()) - 25, 13):
			var point := CENTER + unit * distance
			draw_line(point, point + unit * 6.0, Color("07131fa0"), 5, true)
			draw_line(point, point + unit * 6.0, UI.SEA, 2, true)
	if cues.has("velocity"):
		_marker(cues.velocity, false)
	if cues.has("aim"):
		_marker(cues.aim, true)
	for side in [-1, 1]:
		var path := PackedVector2Array([CENTER + Vector2(48 * side, 0),
			CENTER + Vector2(24 * side, 0), CENTER + Vector2(19 * side, 6)])
		draw_polyline(path, INK, 7, true)
		draw_polyline(path, UI.TEXT, 3.4, true)
	draw_circle(CENTER, 5.0, INK, true, -1.0, true)
	draw_circle(CENTER, 2.5, UI.TEXT, true, -1.0, true)
	_label(Vector2(155, 513), "◇   Aim", UI.SEA, 14)
	_label(Vector2(276, 513), "○   Velocity", UI.SUN, 14)
	_label(Vector2(418, 513), "▲   Local up", LOCAL, 14)
