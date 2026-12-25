extends Control
## Fleet overview in the same east/north metres used by the local air solver.
const UI = preload("res://client/program/palette.gd")
const Coast = preload("res://client/air_art/coast.gd")
const Aircraft = preload("res://core/aviation/aircraft.gd")
signal choose(index: int)

var world
var origin := "cairn"
var destination := "shoal"
var start := Vector2.ZERO
var finish := Vector2.ZERO
var centre := Vector2(3350, 0)
var scale_px := 0.06
var contours := []
var markers := {}


func _ready() -> void:
	clip_contents = true
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	# Coastline reference from the same basalt masses as the exterior view.
	var rng := RandomNumberGenerator.new()
	rng.seed = 91837
	for island in Coast.ISLE:
		var mid := Vector2(-island[1], -island[0])
		var ring := PackedVector2Array()
		for i in 100:
			var a := i * TAU / 100.0
			var r := 0.82 + 0.06 * sin(7 * a) + 0.056 * cos(13 * a) + rng.randf_range(-0.02, 0.02)
			ring.append(Vector2(island[3] * cos(a), island[2] * sin(a)) * r)
		contours.append([mid, ring, island[4]])


func present(fleet, home: String, goal: String) -> void:
	world = fleet
	origin = home
	destination = goal
	var bounds := Rect2(-500, -2200, 8000, 4300)
	for plane in world.aircraft:
		bounds = bounds.expand(local(plane.state.position_m))
	centre = bounds.get_center()
	scale_px = minf((size.x - 100) / bounds.size.x, (size.y - 126) / bounds.size.y)
	for deck in Aircraft.DECKS:
		if deck.id == origin:
			start = point(local(deck.center_m))
		if deck.id == destination:
			finish = point(local(deck.center_m))
	queue_redraw()


static func local(v: Array) -> Vector2:
	return Vector2(v[0], v[1])


func point(v: Vector2) -> Vector2:
	return size * 0.5 + (v - centre) * Vector2(scale_px, -scale_px)


func ink(pos: Vector2, text: String, px := 14, color := UI.TEXT) -> void:
	draw_string(ThemeDB.fallback_font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)


func _draw() -> void:
	if not world:
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color("092236"))
	for line in contours:
		for height in 5:
			var p := PackedVector2Array()
			for vertex in line[1]:
				p.append(point(line[0] + vertex * (1.0 - 0.16 * height)))
			var tone := Color("12364a").lerp(Color("295b60"), 0.22 * height)
			draw_colored_polygon(p, tone)
			p.append(p[0])
			draw_polyline(p, Color("4a858a", 0.42), 1.2, true)
	var spacing := pow(10.0, floorf(log(1.0 / scale_px * 100.0) / log(10.0)))
	var gap := maxf(1.0, scale_px * spacing)
	var grid := Color("73b0ce", 0.19)
	var corner := point(Vector2.ZERO)
	for i in ceili(size.x / gap) + 1:
		var x := fposmod(corner.x, gap) + i * gap
		draw_line(Vector2(x, 0), Vector2(x, size.y), grid)
	for i in ceili(size.y / gap) + 1:
		var y := fposmod(corner.y, gap) + i * gap
		draw_line(Vector2(0, y), Vector2(size.x, y), grid)
	draw_dashed_line(start, finish, UI.SUN, 2.2, 8, true, true)
	for deck in Aircraft.DECKS:
		var at := point(local(deck.center_m))
		var active: bool = deck.id in [origin, destination]
		var accent := UI.SUN if deck.id == destination else UI.SEA if active else UI.SUB
		var length: float = deck.length_m * scale_px
		draw_arc(at, 25, 0, TAU, 56, Color(accent, 0.52), 1.6, true)
		draw_arc(at, 34, 0, TAU, 56, Color(accent, 0.2), 1.0, true)
		draw_rect(Rect2(at.x - length / 2, at.y - 4, length, 8), accent)
		draw_dashed_line(at - Vector2(length / 2, 0), at + Vector2(length / 2, 0), UI.DARK, 1, 3)
		var pin := at + Vector2(-40, -67)
		draw_style_box(UI.box(Color("081927"), 6, Color(accent, 0.35)), Rect2(pin, Vector2(80, 29)))
		ink(pin + Vector2(13, 20), deck.name.to_upper(), 14, accent)
	markers.clear()
	for i in world.aircraft.size():
		var s: Dictionary = world.aircraft[i].state
		var p := point(local(s.position_m))
		markers[i] = p
		var selected: bool = world.air.selected == i
		if selected and s.surface == "air":
			draw_dashed_line(p, point(local(s.decks[s.destination].center_m)), UI.SEA, 1.8, 5)
		var arrow := PackedVector2Array()
		for v in [Vector2(12, 0), Vector2(-8, -8), Vector2(-3, 0), Vector2(-8, 8)]:
			arrow.append(p + v.rotated(-deg_to_rad(s.heading_deg)))
		draw_colored_polygon(arrow, UI.TEXT if selected else UI.SUB)
		arrow.append(arrow[0])
		draw_polyline(arrow, UI.DARK, 1.6, true)
		if selected:
			ink(p + Vector2(9, 24), "P%02d" % (i + 1), 14, UI.TEXT)
	draw_rect(Rect2(0, size.y - 40, size.x, 40), Color("081929d4"))
	draw_line(Vector2(17, size.y - 20), Vector2(17 + gap, size.y - 20), UI.SEA, 2)
	ink(Vector2(27 + gap, size.y - 15), UI.distance(spacing), 13, UI.SEA)
	ink(Vector2(size.x - 221, size.y - 15), "DECK CHART   /   VELA    +Y ↑", 13, UI.SUB)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		for key in markers:
			if event.position.distance_to(markers[key]) <= 18:
				choose.emit(key)
				accept_event()
				break
