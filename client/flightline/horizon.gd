extends Control
## Body-frame artificial horizon. Track uses the velocity relative to the
## rotating surface. Rotate the instrument's reference, never the vehicle.
const UI = preload("res://client/program/palette.gd")
const R := 76.0
const CENTER := Vector2(102, 91)
var _pitch := 0.0
var _roll := 0.0
var _path := Vector3.ZERO


func present(reading: Dictionary) -> void:
	_pitch = reading.pitch_deg
	_roll = deg_to_rad(reading.bank_deg)
	_path = reading.path
	queue_redraw()


func _draw() -> void:
	var ink := Color("0d1924")
	var aqua := Color("408caa")
	var floor_color := Color("86543e")
	var offset := R * sin(deg_to_rad(_pitch))
	draw_circle(CENTER, R + 7, ink)
	draw_circle(CENTER, R, aqua)
	# Clip the lower disc to the horizon chord, even close to vertical.
	var theta := asin(clampf(offset / R, -1.0, 1.0))
	draw_set_transform(CENTER, _roll)
	if _pitch <= -90.0:
		draw_circle(Vector2.ZERO, R, floor_color)
	elif _pitch < 90.0:
		var arc := PackedVector2Array()
		for i in 65:
			arc.append(Vector2.from_angle(lerpf(theta, PI - theta, i / 64.0)) * R)
		if arc[0].distance_to(arc[-1]) > 0.1:
			draw_colored_polygon(arc, floor_color)
			draw_line(arc[0], arc[-1], UI.TEXT, 1.5, true)
	for degrees in range(-90, 91, 10):
		if degrees == 0:
			continue
		var distance := _pitch - degrees
		if absf(distance) > 61:
			continue
		var depth := sin(deg_to_rad(distance)) * R
		var width := 21.0 if degrees % 30 == 0 else 10.0
		draw_line(Vector2(-width, depth), Vector2(width, depth), Color("effaffce"), 1.25, true)
		if width > 10:
			draw_string(get_theme_default_font(), Vector2(width + 4, depth + 4), str(absi(degrees)),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 10, UI.TEXT)
	for degrees in [-60,-45,-30,-15,0,15,30,45,60]:
		var radius := Vector2.UP.rotated(deg_to_rad(degrees))
		draw_line(radius * 71, radius * 76, UI.TEXT, 2, true)
	draw_set_transform(CENTER)
	draw_arc(Vector2.ZERO, R + 2, 0, TAU, 96, UI.EDGE, 2.5, true)
	for direction in [-1, 1]:
		var sign_x: float = float(direction)
		draw_polyline(PackedVector2Array([Vector2(sign_x * 43, 0), Vector2(sign_x * 11, 0),
			Vector2(sign_x * 6, 6), Vector2.ZERO]), ink, 5, true)
		draw_polyline(PackedVector2Array([Vector2(sign_x * 43, 0), Vector2(sign_x * 11, 0),
			Vector2(sign_x * 6, 6), Vector2.ZERO]), UI.SUN, 2.5, true)
	draw_colored_polygon(PackedVector2Array([Vector2(0,-69), Vector2(-5,-78), Vector2(5,-78)]), UI.SUN)
	if not _path.is_zero_approx():
		var marker := Vector2(_path.x, -_path.z) * (R - 13)
		var hue := UI.SEA if _path.y >= 0.0 else UI.RED
		draw_circle(marker, 6, ink)
		draw_arc(marker, 5, 0, TAU, 24, hue, 2, true)
		for p in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP]:
			draw_line(marker + p * 5, marker + p * 10, hue, 2, true)
		if _path.y < 0:
			draw_line(marker - Vector2.ONE * 3, marker + Vector2.ONE * 3, hue, 2, true)
	draw_set_transform(Vector2.ZERO)
