extends Control
## Surface-relative pilot scope. Its top follows the inspection camera.
const Expedition = preload("res://core/surface/expedition.gd")
const UI = preload("res://client/program/palette.gd")
const CENTER := Vector2(1140, 226)
const RADIUS := 78.0
var trip: Expedition
var bearing := 0.0
var span := 100.0


func present(active: Expedition, yaw: float) -> void:
	trip = active
	bearing = yaw
	var p := trip.position()
	span = maxf(45.0, maxf(p.distance_to(trip.hatch()), p.distance_to(trip.target_position())) * 1.15)
	queue_redraw()


func _point(x: float, z: float) -> Vector2:
	return CENTER + (Vector2(x, z) - trip.position()).rotated(bearing) * RADIUS / span


func _draw() -> void:
	if not trip:
		return
	var s := trip.state
	var line := Color("365367")
	draw_circle(CENTER, RADIUS, Color("071420"), true, -1.0, true)
	for r in [RADIUS * 0.5, RADIUS]:
		draw_arc(CENTER, r, 0, TAU, 88, line, 1.0, true)
	for i in 12:
		var outer := Vector2.UP.rotated(TAU * i / 12 + bearing)
		var inner := 0.0 if i % 3 == 0 else RADIUS * 0.94
		draw_line(CENTER + outer * inner, CENTER + outer * RADIUS, line, 1.0, true)
	var font := ThemeDB.fallback_font
	var north := CENTER + Vector2.UP.rotated(bearing) * (RADIUS + 12)
	draw_string(font, north + Vector2(-5, 5), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UI.SUB)
	var target := _point(trip.target().x, trip.target().z)
	draw_dashed_line(CENTER, target, UI.SUN, 1.5, 4)
	for deposit in Expedition.Terrain.OUTCROPS:
		var p := _point(deposit.x, deposit.z)
		if p.distance_to(CENTER) <= RADIUS:
			var color := UI.EDGE if deposit.id in s.site.taken else UI.SEA
			draw_rect(Rect2(p - Vector2.ONE * 3, Vector2.ONE * 6), color)
	for m in s.site.beacons:
		var at := _point(m.x, m.z)
		if at.distance_to(CENTER) < RADIUS:
			draw_circle(at, 5, UI.SEA, false, 1.7, true)
	if not s.beacon.is_empty():
		var at := _point(s.beacon.x, s.beacon.z)
		if at.distance_to(CENTER) < RADIUS:
			draw_circle(at, 5, UI.SEA, false, 1.7, true)
	draw_circle(target, 7.5, UI.SUN, false, 1.7, true)
	var ship := _point(s.x, s.z)
	draw_line(ship + Vector2(-5, 0), ship + Vector2(5, 0), UI.TEXT, 2.0)
	draw_line(ship + Vector2(0, -5), ship + Vector2(0, 5), UI.TEXT, 2.0)
	draw_colored_polygon(PackedVector2Array([CENTER + Vector2.UP * 6, CENTER + Vector2(5, 5),
		CENTER + Vector2(0, 3), CENTER + Vector2(-5, 5)]), UI.TEXT)
