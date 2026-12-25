extends Control
## Schematic sizes for small destinations. All paths are sampled from the
## solver in the chosen primary's frame, including the arrival position.
const Route = preload("res://core/routes/route.gd")
const UI = preload("res://client/program/palette.gd")
const COLORS := {"star": Color("ffdba1"), "vela": Color("39beef"),
	"skein": Color("b0bbd0"), "orra": Color("fa9565")}
const NAMES := {"star": "Altair", "vela": "Vela", "skein": "Skein", "orra": "Orra"}
var world
var plan: Dictionary
var dest := "skein"
var frame := "vela"
var scale_m := 1.0
var center := Vector2(296, 260)
var stars := PackedVector2Array()
var branch := PackedVector2Array()
var trace := PackedVector2Array()
var dot := Vector2.ZERO
var mark := false
var stop := Vector2.ZERO
var arrivals := {}
var zoom := 1.0
var pan := Vector2.ZERO


func _ready() -> void:
	clip_contents = true
	var rng := RandomNumberGenerator.new()
	rng.seed = 649201
	for i in 710:
		stars.append(Vector2(rng.randf() * size.x, rng.randf() * size.y))


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.double_click:
			zoom = 1.0
			pan = Vector2.ZERO
		elif event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var factor := 1.23 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.23
			pan = (event.position - size * 0.5) * (1.0 - factor) + pan * factor
			zoom *= factor
		else:
			return
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		pan += event.relative
	else:
		return
	if world:
		present(world, plan, dest)


func present(fleet, course: Dictionary, destination: String) -> void:
	world = fleet
	plan = course
	dest = destination
	var before := frame
	var live = world.route()
	var body: String = live.state.body if live else "vela"
	var local: bool = course.has("max_thrust_n") or (live and live.state.phase == "surface")
	frame = "skein" if local else "star" if dest == "orra" or body == "orra" else "vela"
	if course.has("parent"):
		frame = course.parent
	if before != frame:
		zoom = 1.0
		pan = Vector2.ZERO
	center = size * 0.5 + pan
	var radius: float = {"vela": Route.BODIES.skein.orbit_m, "star": Route.BODIES.orra.orbit_m,
		"skein": Route.Paths.PARKING_M.skein}[frame]
	scale_m = 206.0 * zoom / radius
	arrivals.clear()
	branch.clear()
	trace.clear()
	mark = false
	if course.has("segments"):
		for leg in course.segments:
			if leg.kind == "wait":
				continue
			for i in 81:
				var when := lerpf(leg.start_s, leg.end_s, i / 80.0)
				var point := spot(Route.sample(course, when, frame))
				trace.append(point)
				if when <= world.clock_s:
					branch.append(point)
		stop = spot(Route.sample(course, course.arrival_s, frame))
		if dest in Route.BODIES and dest != frame:
			arrivals[dest] = spot(Route.ephemeris(dest, course.arrival_s, frame))
	if world.active():
		if live.active():
			dot = spot(live.position(world.clock_s, frame))
		else:
			var s: Dictionary = world.active().state
			var state := Route.Paths.polar(Route.BODIES.vela.radius_m + s.altitude_m, s.angle_rad, s.vertical_mps, s.horizontal_mps)
			dot = spot(Route.Paths.project(state, "vela", world.clock_s, frame))
		mark = true
	queue_redraw()


func spot(value: Dictionary) -> Vector2:
	return center + Vector2(value.x_m * scale_m, -value.y_m * scale_m)


func words(point: Vector2, value: String, color := UI.TEXT, height := 14) -> void:
	draw_string(ThemeDB.fallback_font, point, value, HORIZONTAL_ALIGNMENT_LEFT, -1, height, color)


func body_at(id: String, point: Vector2) -> void:
	var r := maxf(Route.BODIES[id].radius_m * scale_m, 10.0 if id != frame else 20.0)
	var c: Color = COLORS[id]
	var lit := (center - point).normalized() if point != center else Vector2(-0.74, -0.67)
	if id == "star":
		for i in range(10, 0, -1):
			draw_circle(point, r + i * 4.0, Color(c, 0.04))
		draw_circle(point, r, c, true, -1, true)
	else:
		draw_circle(point, r + 5.0, Color(c, 0.1))
		draw_circle(point, r, c.darkened(0.7), true, -1, true)
		for i in 16:
			var t := i / 16.0
			draw_circle(point + lit * r * (0.25 + 0.52 * t), r * (0.74 - 0.55 * t), c.darkened(0.45 * (1.0 - t)), true, -1, true)
		draw_arc(point, r, 0, TAU, 96, Color(c, 0.77), 1.0, true)
	var x := point.x - 26.0
	var y := point.y + r + 26.0
	if y > size.y - 36:
		y = point.y - r - 14
	if id == "skein" and frame == "skein":
		y = point.y
	var tag: String = NAMES[id].to_upper()
	draw_style_box(UI.box(Color("081526df"), 4), Rect2(x - 6, y - 16, 68, 23))
	words(Vector2(x, y), tag, c, 14)


func _draw() -> void:
	draw_style_box(UI.box(Color("071523"), 10, UI.EDGE), Rect2(Vector2.ZERO, size))
	for i in stars.size():
		draw_circle(stars[i], 1.22 if i % 23 == 0 else 0.77, Color(0.59, 0.79, 1, 0.17 + float(i % 5) * 0.105))
	if not world:
		return
	var positions := {}
	positions[frame] = center
	for id in Route.BODIES:
		if Route.BODIES[id].parent != frame:
			continue
		var distance: float = Route.BODIES[id].orbit_m * scale_m
		draw_arc(center, distance, 0.0, TAU, 300, Color("2c4b65"), 1.5, true)
		positions[id] = spot(Route.ephemeris(id, world.clock_s, frame))
	if frame == "skein":
		draw_arc(center, Route.Paths.PARKING_M.skein * scale_m, 0, TAU, 190, UI.EDGE, 2.0, true)
	for id in positions:
		body_at(id, positions[id])
	if trace.size() > 1:
		draw_polyline(trace, Color("ffbf72"), 2.25, true)
		if branch.size() > 1:
			draw_polyline(branch, UI.SEA, 2.75, true)
		for planet in arrivals:
			var aim: Vector2 = arrivals[planet]
			draw_arc(aim, 13.0, 0, TAU, 40, Color(UI.SUN, 0.7), 1.75, true)
		draw_arc(stop, 7.0, 0, TAU, 32, UI.SUN, 2.0, true)
	if mark:
		draw_circle(dot, 9.0, UI.DARK, true, -1, true)
		draw_colored_polygon(PackedVector2Array([dot + Vector2(0, -9), dot + Vector2(7, 7),
			dot + Vector2(0, 4), dot + Vector2(-7, 7)]), UI.SEA)
	words(Vector2(17, 26), "FRAME   /   " + NAMES[frame].to_upper(), UI.SUB)
	words(Vector2(size.x - 138, 26), "T+ " + UI.clock(world.clock_s), UI.SEA)
	words(Vector2(17, size.y - 16), "◆  Vessel", UI.SEA)
	words(Vector2(133, size.y - 16), "○  Arrival", UI.SUN)
	words(Vector2(size.x - 288, size.y - 16), "Drag   •   Scroll   •   Double-click to reset", UI.SUB)
