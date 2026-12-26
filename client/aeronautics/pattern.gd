extends Control
## Surface-relative plan and descent ray. Dashed arcs are constant-bank
## references, not a forecast of the aircraft's finite-rate response.
const UI = preload("res://client/program/palette.gd")
const Course = preload("res://core/aeronautics/course.gd")
const AREA := Rect2(31, 51, 502, 148)
const TEAL := Color("369792")
const INK := Color("071726")
const GRID := Color("19374b")
var _r := {}
var _mode := ""
var _origin := Vector2.ZERO
var _scale := 1.0
var _entry := 0.0
var _exit := 0.0
var _radius := 0.0
var _side := 1.0
var point := Vector2.ZERO


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	size = Vector2(564, 352)


func present(reading: Dictionary, selected: String) -> void:
	_r = reading
	_mode = selected
	var p: Dictionary = reading.trial
	var site: Dictionary = p.runway
	var draft := {"phase": "Cruise", "options": p, "mode": selected}
	var leg := Course.guide(reading, reading, draft)
	_radius = leg.radius if is_finite(leg.radius) and selected == "circuit" else 0.0
	_side = -1.0 if p.bank_deg < 0 else 1.0
	_exit = site.length_m + _radius
	_entry = leg.base_gate if _radius > 0 else site.aim_m - p.altitude_m / tan(deg_to_rad(p.slope_deg))
	var left := minf(0.0, minf(reading.along_m, _entry - _radius))
	var right := maxf(reading.along_m, _exit + _radius)
	var upper := minf(0.0, minf(reading.cross_m, _side * 2.0 * _radius))
	var lower := maxf(0.0, maxf(reading.cross_m, _side * 2.0 * _radius))
	_scale = minf(AREA.size.x / (right - left), AREA.size.y / maxf(site.width_m, lower - upper))
	_origin = AREA.get_center() - Vector2((right + left) * 0.5, (upper + lower) * 0.5) * _scale
	point = _at(reading.along_m, reading.cross_m)
	queue_redraw()


func _at(d: float, x: float) -> Vector2:
	return _origin + Vector2(d, x) * _scale


func _text(at: Vector2, value: String, color := UI.TEXT, align := HORIZONTAL_ALIGNMENT_LEFT, px := 13) -> void:
	var font := get_theme_default_font()
	var width := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	if align == HORIZONTAL_ALIGNMENT_RIGHT:
		at.x -= width
	elif align == HORIZONTAL_ALIGNMENT_CENTER:
		at.x -= width * 0.5
	draw_string_outline(font, at.round(), value, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 3, INK)
	draw_string(font, at.round(), value, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)


func _arrow(at: Vector2, direction: Vector2) -> void:
	var x := direction * 5
	var y := x.orthogonal()
	draw_polyline(PackedVector2Array([at - x + y, at + x, at - x - y]), UI.SEA, 1.7, true)


func _guide() -> void:
	var site: Dictionary = _r.trial.runway
	var span: float = _radius * _scale
	var edge: float = _side * 2.0 * _radius
	var margin := minf(_entry, 0)
	draw_dashed_line(_at(margin, 0), _at(_exit, 0), TEAL, 1.5, 5)
	if span >= 1.0:
		for d in [_entry, _exit]:
			var mid := _at(d, edge * 0.5)
			var angle := PI / 2.0 if d == _entry else -PI / 2.0
			for i in 12:
				var a := angle + i * PI / 12
				draw_arc(mid, span, a, a + PI / 18, 8, TEAL, 1.6, true)
		draw_dashed_line(_at(_entry, edge), _at(_exit, edge), TEAL, 1.5, 5)
		_arrow(_at((_entry + _exit) * 0.5, edge), Vector2.LEFT)
		_arrow(_at(_entry - _radius, edge * 0.5), Vector2.UP * _side)
		_arrow(_at(_exit + _radius, edge * 0.5), Vector2.DOWN * _side)
	if _entry < 0.0:
		_arrow(_at(_entry * 0.5, 0.0), Vector2.RIGHT)
	var runway_size := Vector2(maxf(2.0, site.length_m * _scale), maxf(6.0, site.width_m * _scale))
	var runway := Rect2(_at(0.0, 0.0) - Vector2(0, runway_size.y * 0.5), runway_size)
	draw_rect(runway, Color("54687a"))
	draw_rect(runway, UI.TEXT, false, 1)
	draw_dashed_line(_origin, _at(site.length_m, 0.0), UI.TEXT, 1.0, 6)
	var aim := _at(site.aim_m, 0.0)
	draw_line(aim + Vector2(0, -7), aim + Vector2(0, 7), UI.SUN, 2)
	var title := runway.get_center()
	title.y += -_side * 19 + 4
	_text(title, UI.distance(site.length_m) + " strip", UI.SUB, HORIZONTAL_ALIGNMENT_CENTER, 12)


func _aircraft() -> void:
	var axis := Vector2.RIGHT.rotated(_r.nose)
	var right := Vector2.DOWN.rotated(_r.nose)
	if _r.ground_mps > 0.0:
		var leader := Vector2.RIGHT.rotated(_r.track) * minf(77, _r.ground_mps * 10.0 * _scale)
		draw_line(point, point + leader, UI.SUN, 1.6, true)
		draw_circle(point + leader, 2.5, UI.SUN)
	var hull := PackedVector2Array()
	for v in [Vector2(15,0), Vector2(3,2), Vector2(-1,13), Vector2(-4,13), Vector2(-2,2),
			Vector2(-10,1.5), Vector2(-12,5), Vector2(-14,4), Vector2(-13,0),
			Vector2(-14,-4), Vector2(-12,-5), Vector2(-10,-1.5), Vector2(-2,-2),
			Vector2(-4,-13), Vector2(-1,-13), Vector2(3,-2), Vector2(15,0)]:
		hull.append(point + axis * v.x + right * v.y)
	draw_polyline(hull, INK, 4, true)
	draw_colored_polygon(hull.slice(0, hull.size() - 1), UI.SEA)


func _descent() -> void:
	var p: Dictionary = _r.trial
	var site: Dictionary = p.runway
	var aim: float = site.aim_m
	var slope := tan(deg_to_rad(p.slope_deg))
	var length := maxf(site.length_m, absf(p.altitude_m) / slope)
	var left := minf(_r.along_m, aim - length)
	var right := maxf(_r.along_m, maxf(aim, site.length_m))
	var gap: float = _r.wheel_gap_m if _r.wheel_gap_m != null else _r.clearance_m
	var high := maxf(1.0, maxf(gap, length * slope))
	var horizontal := 512.0 / (right - left)
	var vertical := 60.0 / high
	var ground := Vector2(26.0 - left * horizontal, 337)
	var hit := ground + Vector2(aim * horizontal, 0)
	var pos := ground + Vector2(_r.along_m * horizontal, -maxf(gap, 0.0) * vertical)
	draw_line(Vector2(15, ground.y), Vector2(549, ground.y), UI.EDGE, 2)
	draw_line(ground, ground + Vector2(site.length_m * horizontal, 0), UI.SUB, 4)
	draw_dashed_line(hit, hit - Vector2(length * horizontal, length * slope * vertical), UI.SUN, 2, 5)
	draw_line(hit + Vector2(0,-8), hit + Vector2(0,6), UI.SUN, 2)
	draw_line(pos, Vector2(pos.x, ground.y), TEAL, 1)
	draw_circle(pos, 6.0, UI.DARK)
	draw_circle(pos, 4.5, UI.SEA)
	_text(Vector2(13, 253), "DESCENT    /    %.1f°" % p.slope_deg, UI.SUN)
	_text(Vector2(550, 253), "Wheel gap   %s" % UI.distance(gap), UI.TEXT, HORIZONTAL_ALIGNMENT_RIGHT)


func _draw() -> void:
	if not _r:
		return
	draw_rect(Rect2(Vector2.ZERO, size), INK)
	for i in 17:
		draw_line(Vector2(26 + i * 32, 35), Vector2(26 + i * 32, 218), GRID)
	for i in 6:
		draw_line(Vector2(14, 46 + 32 * i), Vector2(550, 46 + 32 * i), GRID)
	draw_line(Vector2(14, 228), Vector2(550, 228), UI.EDGE)
	_text(Vector2(13, 21), "SURFACE PLAN", UI.SEA)
	var note := "Steady turn   R %s" % UI.distance(_radius) if _radius > 0 else "Strip direction   →"
	_text(Vector2(550, 21), note, UI.SUB, HORIZONTAL_ALIGNMENT_RIGHT)
	_guide()
	_aircraft()
	_descent()
