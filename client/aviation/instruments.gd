extends Control
## Attitude indicator and the local deck chart. Chart +X points right and
## +Y points up. Heading increases clockwise from +X, as in the flight model.
const UI = preload("res://client/program/palette.gd")
var state := {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func present(s: Dictionary) -> void:
	state = s
	queue_redraw()


func _draw() -> void:
	if state.is_empty():
		return
	_horizon(Vector2(50, 54), 45.0)
	_chart(Rect2(0, 265, size.x, 107))


func _horizon(center: Vector2, radius: float) -> void:
	draw_circle(center, radius + 5, UI.DARK, true, -1.0, true)
	draw_circle(center, radius, Color("266692"), true, -1.0, true)
	var roll := -deg_to_rad(state.bank_deg)
	var pitch: float = state.pitch_deg
	var offset := asin(clampf(pitch / 32.0, -1.0, 1.0))
	if pitch < 32.0:
		var ground := PackedVector2Array()
		for i in 65:
			var a := lerpf(offset, PI - offset, i / 64.0)
			ground.append(center + Vector2.RIGHT.rotated(a + roll) * radius)
		draw_colored_polygon(ground, Color("784833"))
	for line in range(-90, 91, 5):
		var y := radius * (pitch - line) / 32.0
		if absf(y) >= radius - 1.0:
			continue
		var length := sqrt(radius * radius - y * y)
		if line != 0:
			length = minf(length, 13 if line % 10 == 0 else 6)
		var a := center + Vector2(-length, y).rotated(roll)
		var b := center + Vector2(length, y).rotated(roll)
		draw_line(a, b, UI.TEXT, 1.8 if line == 0 else 1.0, true)
	for degrees in [-60,-45,-30,-20,-10,0,10,20,30,45,60]:
		var radial := Vector2.UP.rotated(deg_to_rad(degrees))
		var tick := 7 if degrees % 30 == 0 else 4
		draw_line(center + radial * (radius - tick), center + radial * radius, UI.TEXT, 1.5, true)
	for side in [-1, 1]:
		var wing := PackedVector2Array([center + Vector2(side * 28, 0),
			center + Vector2(side * 10, 0), center + Vector2(side * 10, 5)])
		draw_polyline(wing, UI.DARK, 5, true)
		draw_polyline(wing, UI.SUN, 2.5, true)
	draw_circle(center, 4, UI.DARK, true, -1.0, true)
	draw_circle(center, 2.5, UI.SUN, true, -1.0, true)
	var pointer := PackedVector2Array()
	for point in [Vector2(-4, -33), Vector2(0, -40), Vector2(4, -33)]:
		pointer.append(center + point.rotated(roll))
	draw_colored_polygon(pointer, UI.SUN)


func _chart(rect: Rect2) -> void:
	draw_rect(rect, UI.DARK)
	for i in 8:
		var x := rect.position.x + i * rect.size.x / 8.0
		draw_line(Vector2(x, rect.position.y), Vector2(x, rect.end.y), Color("102538"))
	for i in 4:
		var y := rect.position.y + i * rect.size.y / 4.0
		draw_line(Vector2(rect.position.x, y), Vector2(rect.end.x, y), Color("102538"))
	var plane := Vector2(state.position_m[0], -state.position_m[1])
	var points := PackedVector2Array()
	var bounds := Rect2(plane, Vector2.ZERO)
	for deck in state.decks:
		var center := Vector2(deck.center_m[0], -deck.center_m[1])
		bounds = bounds.expand(center)
		points.append(center)
	var zoom := minf((rect.size.x - 52) / maxf(1, bounds.size.x), (rect.size.y - 49) / maxf(1, bounds.size.y))
	var origin := rect.get_center() + Vector2.DOWN * 5 - bounds.get_center() * zoom
	var aircraft := origin + plane * zoom
	draw_dashed_line(aircraft, origin + points[state.destination] * zoom, UI.SEA, 1.5, 5, true, true)
	for i in points.size():
		var p := origin + points[i] * zoom
		var deck: Dictionary = state.decks[i]
		var ink := UI.SEA if i == state.destination else UI.SUB
		var along := Vector2.RIGHT.rotated(deg_to_rad(deck.heading_deg))
		var half := along * maxf(deck.length_m * zoom * 0.5, 5)
		draw_line(p - half, p + half, ink, 5.0, true)
		var label_x := clampf(p.x - 27, rect.position.x, rect.end.x - 54)
		var label := Vector2(label_x, p.y - 11)
		draw_string(get_theme_default_font(), label, deck.name, HORIZONTAL_ALIGNMENT_CENTER, 54, 13, ink)
	var shape := PackedVector2Array()
	for point in [Vector2(11, 0), Vector2(-8, -6), Vector2(-5, 0), Vector2(-8, 6)]:
		shape.append(aircraft + point.rotated(deg_to_rad(state.heading_deg)))
	draw_colored_polygon(shape, UI.SUN)
	shape.append(shape[0])
	draw_polyline(shape, UI.DARK, 1.0, true)
