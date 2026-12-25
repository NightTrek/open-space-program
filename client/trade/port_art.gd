extends RefCounted
## Small vector portraits for the route schematic. These illustrate endpoints,
## not orbital geometry or flight progress.

const UI = preload("res://client/program/palette.gd")


static func capsule(canvas: CanvasItem, at: Vector2, paint: Color) -> void:
	canvas.draw_set_transform(at, -0.15)
	canvas.draw_rect(Rect2(-28, -10, 52, 23), Color("14384a"))
	canvas.draw_rect(Rect2(-19, -15, 36, 30), paint)
	canvas.draw_rect(Rect2(-19, 3, 36, 12), paint.darkened(0.35))
	for x in [-24, -12, 8, 18]:
		canvas.draw_rect(Rect2(x, -16, 5, 32), Color("6c90a6"))
		canvas.draw_rect(Rect2(x, -14, 4, 17), UI.TEXT)
	for y in [-7, -2]:
		canvas.draw_rect(Rect2(-4, y, 9, 2), UI.PANEL)
	canvas.draw_set_transform(Vector2.ZERO)


static func endpoint(canvas: CanvasItem, at: Vector2, port: String) -> void:
	canvas.draw_set_transform(at)
	for radius in [51, 56]:
		canvas.draw_circle(Vector2.ZERO, radius, Color("21465d"), false, 1, true)
	match port:
		"shoal", "alder", "tender":
			harbour(canvas, at, port)
		"loom":
			canvas.draw_set_transform(at, 0.30)
			for k in [-1, 1]:
				for i in 3:
					for j in 4:
						canvas.draw_rect(Rect2(k * (15 + i * 10) - 4, j * 9 - 18, 9, 8), Color("509bd4"))
				canvas.draw_rect(Rect2(k * 14 - 5, -2, 10, 4), UI.SUB)
			canvas.draw_rect(Rect2(-7, -30, 14, 60), UI.SUB)
			canvas.draw_rect(Rect2(-10, -21, 20, 42), UI.TEXT)
			for y in [-14, 10]:
				canvas.draw_rect(Rect2(-10, y, 20, 4), UI.SUN)
			canvas.draw_circle(Vector2.ZERO, 7, Color("426987"))
			canvas.draw_circle(Vector2.ZERO, 4, UI.SEA)
		"cairn":
			canvas.draw_circle(Vector2.ZERO, 42, Color("13618a"), true, -1, true)
			canvas.draw_arc(Vector2.ZERO, 41, 2.45, 5.65, 36, UI.SEA, 3, true)
			for i in 8:
				var p := Vector2(-26 + (i * 13) % 30, -23 + i * 6)
				canvas.draw_line(p, p + Vector2(18 + i % 4 * 3, -5), Color("5acaca"), 3, true)
			canvas.draw_arc(Vector2(-4, -5), 35, -0.7, 2.40, 35, Color("104369"), 11, true)
		"":
			capsule(canvas, at, UI.SUN)
		_:
			var paint := Color("ea955f") if port == "orra" else Color("cdc3ae")
			canvas.draw_circle(Vector2.ZERO, 42, paint.darkened(0.38), true, -1, true)
			canvas.draw_circle(Vector2(-5, -6), 35, paint, true, -1, true)
			for point in [Vector2(7, -21), Vector2(-23, -8), Vector2(-4, 14)]:
				canvas.draw_circle(point, 7, paint.darkened(0.22))
				canvas.draw_arc(point, 7, 0.1, 2.4, 14, paint.lightened(0.35), 2, true)
			if port == "orra":
				canvas.draw_set_transform(at, -0.3, Vector2(1, 0.28))
				canvas.draw_arc(Vector2.ZERO, 62, -0.75, 3.9, 50, UI.SUN, 6, true)
	canvas.draw_set_transform(Vector2.ZERO)


static func harbour(canvas: CanvasItem, at: Vector2, port: String) -> void:
	canvas.draw_circle(Vector2.ZERO, 42, Color("135479"), true, -1, true)
	for i in 6:
		var start := Vector2(-23 + i % 2 * 17, -29 + 11 * i)
		canvas.draw_line(start, start + Vector2(26, -1), Color("23879c"), 2, true)
	if port == "tender":
		canvas.draw_colored_polygon(PackedVector2Array([Vector2(-31, 3), Vector2(33, 3),
			Vector2(20, 17), Vector2(-22, 17)]), UI.SUN)
		canvas.draw_rect(Rect2(-19, -10, 28, 13), UI.TEXT)
		canvas.draw_rect(Rect2(-15, -18, 19, 8), UI.SUB)
		canvas.draw_line(Vector2(-4, -18), Vector2(-4, -30), UI.TEXT, 2, true)
		for i in 3:
			canvas.draw_rect(Rect2(-14 + 7 * i, -7, 5, 6), UI.DARK)
		canvas.draw_arc(Vector2(0, -22), 43, 0.95, 2.19, 24, UI.SEA, 2.0, true)
		return
	canvas.draw_set_transform(at, -0.37 if port == "shoal" else 0.66)
	var coast := Color("58bd9a") if port == "shoal" else Color("92ac84")
	for shelf in [Vector3(-14, -5, 17), Vector3(14, 3, 21), Vector3(0, 14, 13)]:
		var p := Vector2(shelf.x, shelf.y)
		canvas.draw_circle(p, shelf.z + 3, Color("3c9eac"), true, -1, true)
		canvas.draw_circle(p, shelf.z, coast, true, -1, true)
	canvas.draw_rect(Rect2(-35, -7, 70, 14), UI.TEXT)
	canvas.draw_rect(Rect2(-33, -5, 66, 10), UI.DARK)
	for i in 7:
		canvas.draw_rect(Rect2(-27 + i * 8, -1, 5, 2), UI.SUN)
	canvas.draw_rect(Rect2(10, -17, 16, 8), UI.SUB)
	for i in 3:
		canvas.draw_rect(Rect2(11 + i * 5, -16, 3, 4), UI.TEXT)


static func route(canvas: CanvasItem, origin: String, destination: String) -> void:
	for i in 63:
		var star := Vector2(382 + (i * 103) % 454, 199 + (i * i * 7) % 140)
		canvas.draw_circle(star, 0.6 + i % 3 * 0.3, Color("427895"))
	endpoint(canvas, Vector2(460, 268), origin)
	endpoint(canvas, Vector2(764, 268), destination)
	for i in 17:
		var t := float(i) / 16
		var point := Vector2(530 + t * 164, 266 - 28 * sin(t * PI))
		canvas.draw_circle(point, 2, UI.SEA)
	canvas.draw_set_transform(Vector2(612, 238))
	canvas.draw_circle(Vector2.ZERO, 17, UI.PANEL)
	canvas.draw_colored_polygon(PackedVector2Array([
		Vector2(-10, -10), Vector2(14, 0), Vector2(-10, 10), Vector2(-5, 0)]), UI.SEA)
	canvas.draw_set_transform(Vector2.ZERO)
