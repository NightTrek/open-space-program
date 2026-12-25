extends Control
## Categorical custody diagram. A center marker means in transit, never
## estimated progress along a flight path.
const UI = preload("res://client/program/palette.gd")
var side := -1
var direction := 1
var aircraft := false
var delayed := false
var assigned := true


func present(place: String, origin: String, destination: String, flying: bool, back: bool, alert: bool, has_vehicle: bool) -> void:
	assigned = has_vehicle
	side = -1 if place == origin else 1 if place == destination else 0
	direction = -1 if back else 1
	aircraft = flying
	delayed = alert
	queue_redraw()


func _draw() -> void:
	var color := UI.SUN if delayed else UI.SEA
	var arrow := Vector2(direction, 0)
	var a := Vector2(32, 24)
	var b := Vector2(size.x - 32, 24)
	draw_dashed_line(a, b, Color("466780"), 2, 6)
	for port in [a, b]:
		draw_circle(port, 13, Color("102b3b"))
		draw_circle(port, 12, Color("6385a0"), false, 1.6, true)
		draw_circle(port, 5, UI.SUB, true, -1.0, true)
	for i in [0.30, 0.70]:
		var center := a.lerp(b, i)
		draw_polyline(PackedVector2Array([center - arrow * 5 + Vector2.UP * 5, center,
			center - arrow * 5 + Vector2.DOWN * 5]), UI.SUB, 2, true)
	if not assigned:
		return
	var center := a.lerp(b, (side + 1) * 0.5)
	draw_circle(center, 21, UI.DARK, true, -1, true)
	draw_circle(center, 20, color, false, 1.5, true)
	var shape := [[14, 0], [9, -3], [0, -3], [-5, -8], [-11, -8],
		[-9, -3], [-11, -2], [-11, 2], [-9, 3], [-11, 8], [-5, 8], [0, 3], [9, 3]]
	if aircraft:
		shape = [[14, 0], [10, -2], [4, -2], [-3, -13], [-6, -13], [-3, -2], [-9, -2], [-11, -5],
			[-13, -5], [-12, 0], [-13, 5], [-11, 5], [-9, 2], [-3, 2], [-6, 13], [-3, 13], [4, 2], [10, 2]]
	var points := PackedVector2Array()
	for point in shape:
		points.append(center + Vector2(direction * point[0], point[1]))
	draw_colored_polygon(points, color)
