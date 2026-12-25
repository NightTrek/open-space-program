extends RefCounted
## Local orbital schematic. The on-screen orbit is expanded for legibility.
## The shadow arc itself uses the actual angular width of the eclipse.

const UI = preload("res://client/program/palette.gd")
const Geometry = preload("res://core/relay/geometry.gd")
const Paths = preload("res://core/routes/paths.gd")


static func draw(canvas: CanvasItem, state: Dictionary, reading: Dictionary) -> void:
	var pose: Dictionary = reading.position
	var body: String = pose.body
	var origin := Vector2(640, 319)
	var radius := 87.0
	for i in 58:
		var point := Vector2(443 + (i * 73) % 387, 228 + (i * i * 19) % 172)
		canvas.draw_circle(point, 0.6 + (i % 3) * 0.25, Color("477899"))
	var sun_angle := PI
	if body != "star":
		sun_angle = -Paths.longitude("vela" if body == "skein" else body, state.clock_s) - PI
	var axis := Vector2.RIGHT.rotated(sun_angle)
	var normal := axis.orthogonal()
	var surface := 56.0
	var color: Color = {"vela": Color("1d7793"), "skein": Color("d2c0a3"),
		"orra": Color("e57f54"), "star": UI.SUN}[body]
	if body != "star":
		canvas.draw_colored_polygon(PackedVector2Array([origin - normal * surface, origin + normal * surface,
			origin + normal * surface - axis * 89, origin - normal * surface - axis * 89]), Color("061221"))
	canvas.draw_circle(origin, radius, UI.EDGE, false, 2, true)
	if body != "star":
		var half := asin(clampf(Paths.BODIES[body].radius_m / pose.radius_m, 0, 1))
		canvas.draw_arc(origin, radius, sun_angle + PI - half, sun_angle + PI + half, 60, Color("59799f"), 3, true)
		canvas.draw_arc(origin, radius, sun_angle - PI + half, sun_angle + PI - half, 60, UI.SUN, 2, true)
		# Keep the rays inside the plot when the sun moves above or below
		# the planet. The two small heads indicate the incident direction.
		for y in [-20, 0, 20]:
			var end: Vector2 = origin + axis * 92 + normal * y
			var span := 50.0 * absf(axis.x)
			if absf(axis.y) > 0.0:
				span = minf(span, (104.0 - absf(end.y - origin.y)) / absf(axis.y))
			canvas.draw_line(end + axis * maxf(8.0, span), end, Color("ad8055"))
			canvas.draw_line(end, end + axis * 7 + normal * 4, UI.SUN, 2, true)
			canvas.draw_line(end, end + axis * 7 - normal * 4, UI.SUN, 2, true)
	canvas.draw_circle(origin, 60, color.darkened(0.65), true, -1, true)
	canvas.draw_circle(origin, surface, color.darkened(0.28), true, -1, true)
	canvas.draw_circle(origin + axis * 4.0, surface - 5, color, true, -1, true)
	if body == "vela":
		for i in 11:
			var start := origin + Vector2(-36 + (i * 11) % 48, -32 + i * 6)
			canvas.draw_line(start, start + Vector2(15 + i % 4 * 3, -4), Color("57c0c6"), 3, true)
	elif body != "star":
		for p in [Vector2(-24, -23), Vector2(12, -32), Vector2(-26, 13), Vector2(10, 28)]:
			canvas.draw_circle(origin + p, 8, color.darkened(0.18))
	if body != "star":
		var dark := PackedVector2Array([origin])
		for i in 51:
			dark.append(origin + Vector2.RIGHT.rotated(sun_angle + PI * (0.5 + i * 0.02)) * surface)
		canvas.draw_colored_polygon(dark, Color("06162bc2"))
	var ship := origin + Vector2.RIGHT.rotated(-pose.angle_rad) * radius
	if body == "vela":
		var station := Geometry.position(state.hubs.loom.track, state.clock_s)
		var loom := origin + Vector2.RIGHT.rotated(-station.angle_rad) * 101.0
		var ground := origin + Vector2.RIGHT * surface
		if reading.link.ok and "loom" in reading.link.path:
			canvas.draw_polyline(PackedVector2Array([ship, loom, ground]), UI.SEA, 2, true)
		elif reading.link.ok and reading.link.path.size() == 2:
			canvas.draw_line(ship, ground, UI.SEA, 2, true)
		canvas.draw_circle(ground, 5, UI.SEA, true, -1, true)
		if state.hubs.loom.radio.enabled:
			canvas.draw_line(loom - Vector2(11, 0), loom + Vector2(11, 0), UI.SUB, 4)
			canvas.draw_rect(Rect2(loom - Vector2(3, 5), Vector2(6, 10)), UI.TEXT)
	canvas.draw_circle(ship, 10, UI.DARK, true, -1, true)
	canvas.draw_circle(ship, 6, UI.SEA if reading.link.ok else UI.RED, true, -1, true)
	canvas.draw_circle(ship, 13, UI.SEA if reading.link.ok else UI.RED, false, 1, true)
