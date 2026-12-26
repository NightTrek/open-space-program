extends Control
## Quantities stay in SI doubles until the time and range offsets have
## been subtracted. Only the pixel displacements are converted to Vector2.
const UI = preload("res://client/program/palette.gd")
const Labels = preload("res://client/projection/legend.gd")
const BLUE := Color("78caff")
const LILAC := Color("caadff")
signal chose(row: Dictionary)
var _chart := Rect2()
var _first := 0.0
var _span := 0.0
var _bottom := 0.0
var _height := 0.0
var _relative := 0.0
var _data := {}
var _reading := {}
var _hover := {}
var _pixels := PackedVector2Array()


func _ready() -> void:
	mouse_default_cursor_shape = CURSOR_CROSS
	mouse_exited.connect(func():
		_hover = {}
		queue_redraw())


static func number(value: float) -> String:
	if value and (absf(value) >= 1.0e7 or absf(value) < 1.0e-3):
		return Labels.compact(value)
	return String.num(value, 3)


static func length_text(metres: float) -> String:
	if absf(metres) < 1.0e-6 and metres:
		return number(metres * 1.0e9) + " nm"
	if absf(metres) < 0.001 and metres:
		return number(metres * 1.0e6) + " µm"
	if absf(metres) < 1.0 and metres:
		return number(metres * 1000.0) + " mm"
	if absf(metres) >= 1.0e9:
		return number(metres / 1.0e9) + " Gm"
	if absf(metres) >= 1.0e7:
		return number(metres / 1.0e6) + " Mm"
	if absf(metres) >= 1000.0:
		return number(metres / 1000.0) + " km"
	return number(metres) + " m"


static func separation(row: Dictionary, precise := false) -> String:
	# A subtraction below the observation uncertainty has no meaningful
	# nonzero digits. Keep the unrounded measurement in the tooltip.
	if row.distance_m <= row.uncertainty_m and row.uncertainty_m > 0.0:
		return "≈ 0 m"
	if precise:
		if row.distance_m >= 1.0e3 and row.distance_m < 1.0e10:
			return String.num(row.distance_m / 1000.0, 6) + " km"
		if row.distance_m >= 1.0:
			return String.num(row.distance_m, 5) + " m" if row.distance_m < 1.0e3 else String.num(row.distance_m / 1.0e9, 6) + " Gm"
	return length_text(row.distance_m)


func clear() -> void:
	_data = {}
	_reading = {}
	_hover = {}
	_pixels.clear()
	queue_redraw()


func present(result: Dictionary) -> void:
	clear()
	_data = result
	_first = result.first_s
	_span = result.last_s - _first
	_chart = Rect2(118, 41, size.x - 159, size.y - 78)
	_bottom = result.closest.distance_m
	_height = maxf(0.0, result.farthest.distance_m - _bottom)
	if _height <= 2.0 * result.uncertainty_m:
		_height = 0.0
	# When hovering a high circular orbit, the variation can be very
	# small compared with the radius. Preserve it as a labelled offset.
	_relative = _bottom if _height > 0.0 and _height < 0.05 * _bottom else 0.0
	for point in result.points:
		_pixels.append(project(point))
	queue_redraw()


func select(reading: Dictionary) -> void:
	_reading = reading
	_hover = {}
	queue_redraw()


func project(row: Dictionary) -> Vector2:
	var x: float = (row.time_s - _first) / _span if _span else 0.5
	var y: float = (row.distance_m - _bottom) / _height if _height else 0.5
	return _chart.position + _chart.size * Vector2(x, 1.0 - clampf(y, 0.0, 1.0))


func _near(pixel: Vector2) -> Dictionary:
	if not _chart.grow(10.0).has_point(pixel) or not _data:
		return {}
	var best := INF
	var at := 0
	for i in _pixels.size():
		var d := _pixels[i].distance_squared_to(pixel)
		if d < best:
			best = d
			at = i
	return _data.points[at]


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_hover = _near(event.position)
		queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var hit := _near(event.position)
		if hit:
			chose.emit(hit)
			accept_event()


func _label(at: Vector2, width: float, copy: String, color := UI.SUB, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string(ThemeDB.fallback_font, at, copy, align, width, 14, color)


func _axes() -> void:
	var start := _chart.position
	var finish := _chart.end
	for i in 5:
		var y := lerpf(finish.y, start.y, i / 4.0)
		draw_line(Vector2(start.x,y), Vector2(finish.x,y), UI.EDGE, 1.0)
		if _height or i == 2:
			var metres := (_bottom - _relative) + _height * (i / 4.0)
			_label(Vector2(0, y + 5), start.x - 15, length_text(metres), UI.SUB, HORIZONTAL_ALIGNMENT_RIGHT)
	var factor := 86400.0 if _span >= 2.0 * 86400.0 else (3600.0 if _span >= 7200.0 else 1.0)
	var unit := "d" if factor == 86400.0 else ("h" if factor == 3600.0 else "s")
	var base := _first if _span > 0.0 and _span < 0.001 * _first else 0.0
	for i in 6:
		if not _span and i > 0:
			break
		var u := i / 5.0 if _span else 0.5
		var x := lerpf(start.x, finish.x, u)
		draw_line(Vector2(x, start.y), Vector2(x, finish.y), UI.EDGE, 1.0)
		var label := number(((_first - base) + _span * u) / factor) + " " + unit
		_label(Vector2(x - 63, finish.y + 24), 126, label, UI.SUB, HORIZONTAL_ALIGNMENT_CENTER)
	var caption := "Range" if not _relative else "Range above " + String.num(_relative, 5) + " m"
	if base:
		caption += "    /    Time after +" + String.num(base, 6) + " s"
	_label(Vector2(4, 17), size.x - 4, caption, UI.TEXT)


func _marker(row: Dictionary) -> void:
	var p := project(row)
	if row.get("until_s", row.time_s) > row.time_s:
		var finish := project({"time_s": row.until_s, "distance_m": row.distance_m})
		var tint := UI.SEA if row.tag == "stationary" else UI.SUN
		draw_rect(Rect2(p.x, _chart.position.y, finish.x - p.x, _chart.size.y), Color(tint, 0.095))
	if row.boundaries:
		draw_dashed_line(Vector2(p.x, _chart.position.y), Vector2(p.x, _chart.end.y), LILAC, 1.3, 5)
		draw_rect(Rect2(p - Vector2(4, 4), Vector2(8, 8)), LILAC)
	match row.tag:
		"pass", "peak":
			var direction := 1.0 if row.verified_pass else -1.0
			var color := UI.SEA if row.verified_pass else UI.SUN
			draw_colored_polygon(PackedVector2Array([p + Vector2(0, 6 * direction),
				p + Vector2(-6, -5 * direction), p + Vector2(6, -5 * direction)]), color)
		"estimate", "unresolved":
			draw_arc(p, 4.0, 0, TAU, 16, UI.SUN, 2.0, true)
		"stationary", "endpoint":
			draw_circle(p, 4.0, BLUE, true, -1.0, true)


func _draw() -> void:
	if not _data:
		return
	_axes()
	if _pixels.size() > 1:
		draw_polyline(_pixels, BLUE, 2.0, true)
	for event in _data.events:
		_marker(event)
	if _reading:
		var p := project(_reading)
		draw_line(Vector2(p.x, _chart.position.y), Vector2(p.x, _chart.end.y), UI.TEXT, 1)
		draw_arc(p, 9.0, 0, TAU, 28, UI.TEXT, 2.1, true)
	if _hover:
		var hit := project(_hover)
		draw_circle(hit, 4.5, UI.TEXT, true, -1.0, true)
		var label := "+" + number(_hover.time_s) + " s     " + separation(_hover)
		var w := ThemeDB.fallback_font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 25
		var left := clampf(hit.x - w * 0.5, 0.0, size.x - w)
		var top := hit.y - 45 if hit.y > 85.0 else hit.y + 17
		draw_rect(Rect2(left, top, w, 31), UI.DARK)
		draw_rect(Rect2(left, top, w, 31), UI.EDGE, false, 1.0)
		_label(Vector2(left, top + 21), w, label, UI.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
