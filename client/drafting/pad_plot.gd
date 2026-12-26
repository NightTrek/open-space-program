extends Control
## Body-fixed equirectangular graticule and local bearing dial. Keyboard
## equivalents are the signed degree fields beside these pointer controls.
const UI = preload("res://client/program/palette.gd")
const Angles = preload("res://client/drafting/pad_angles.gd")
const GRID := Rect2(36, 44, 284, 142)
const CENTRE := Vector2(88, 110)
const RADIUS := 54.0
const GRID_COLOR := Color("24415a")
signal location_chosen(latitude: float, longitude: float)
signal bearing_chosen(degrees: float)
var _dial: bool
var _drag := false
var _pad := {}


func _init(dial := false) -> void:
	_dial = dial
	name = "Compass" if _dial else "Map"
	position = Vector2(353, 0) if _dial else Vector2.ZERO
	size = Vector2(176 if _dial else 342, 226)
	mouse_filter = Control.MOUSE_FILTER_STOP
	tooltip_text = "Click or drag to set true bearing." if _dial else "Click or drag to choose coordinates."


func present(pad: Dictionary) -> void:
	_pad = pad
	queue_redraw()


func _inside(point: Vector2) -> bool:
	if _dial:
		return point.distance_to(CENTRE) <= RADIUS + 22.0
	return GRID.grow(5).has_point(point)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_drag = event.pressed and _inside(event.position)
	elif event is InputEventMouseMotion:
		mouse_default_cursor_shape = CURSOR_CROSS if _inside(event.position) else CURSOR_ARROW
		_drag = _drag and bool(event.button_mask & MOUSE_BUTTON_MASK_LEFT)
	else:
		return
	if _drag:
		_pick(event.position)
		accept_event()


func _pick(point: Vector2) -> void:
	if _dial:
		var arm := point - CENTRE
		if arm.length_squared() > 0.0:
			bearing_chosen.emit(fposmod(rad_to_deg(atan2(arm.x, -arm.y)), 360.0))
		return
	var xy := ((point - GRID.position) / GRID.size).clamp(Vector2.ZERO, Vector2.ONE)
	location_chosen.emit(90.0 - 180.0 * xy.y, 360.0 * xy.x - 180.0)


func _label(at: Vector2, text: String, color := UI.SUB, points := 12) -> void:
	var font := get_theme_default_font()
	var offset := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x * 0.5
	draw_string(font, Vector2(roundf(at.x - offset), roundf(at.y + points * 0.35)), text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, points, color)


func _draw() -> void:
	draw_style_box(UI.box(UI.DARK, 9, UI.EDGE), Rect2(Vector2.ZERO, size))
	if _dial:
		_compass()
	else:
		_grid()


func _grid() -> void:
	_label(Vector2(68, 20), "SURFACE GRID", UI.SUB, 13)
	_label(Vector2(269, 20), "Click or drag", UI.SEA, 13)
	draw_rect(GRID, Color("0d2234"))
	for i in 13:
		var x := roundf(GRID.position.x + GRID.size.x * i / 12.0)
		draw_line(Vector2(x, GRID.position.y), Vector2(x, GRID.end.y), UI.SUB if i == 6 else GRID_COLOR)
		if i % 3 == 0:
			var text: String = ["180W", "90W", "0°", "90E", "180E"][i / 3]
			_label(Vector2(x, 205), text)
	for i in 7:
		var y := roundf(GRID.position.y + GRID.size.y * i / 6.0)
		draw_line(Vector2(GRID.position.x, y), Vector2(GRID.end.x, y), UI.SUB if i == 3 else GRID_COLOR)
		if i % 3 == 0:
			_label(Vector2(18, y), ["N", "0°", "S"][i / 3])
	if _pad.is_empty():
		return
	var at := GRID.get_center() + Vector2(_pad.lon_rad, -_pad.lat_rad) * (GRID.size.x / TAU)
	draw_line(Vector2(GRID.position.x, at.y), Vector2(GRID.end.x, at.y), UI.SEA, 1.4)
	draw_line(Vector2(at.x, GRID.position.y), Vector2(at.x, GRID.end.y), UI.SEA, 1.4)
	draw_circle(at, 10.0, UI.DARK, true, -1.0, true)
	draw_circle(at, 9.0, UI.SEA, false, 1.8, true)
	draw_circle(at, 4.0, UI.SEA, true, -1.0, true)


func _compass() -> void:
	_label(Vector2(88, 20), "TRUE BEARING", UI.SUB, 13)
	draw_circle(CENTRE, RADIUS, Color("0d2234"), true, -1.0, true)
	draw_circle(CENTRE, RADIUS, GRID_COLOR, false, 1.5, true)
	for i in 36:
		var arm := Vector2.UP.rotated(TAU * i / 36.0)
		var major := i % 3 == 0
		draw_line(CENTRE + arm * (RADIUS - (8 if major else 4)), CENTRE + arm * RADIUS,
			UI.SUB if major else UI.EDGE, 1.3, true)
		if i % 9 == 0:
			_label(CENTRE + arm * (RADIUS + 14.0), ["N", "E", "S", "W"][i / 9],
				UI.SEA if i == 0 else UI.SUB, 14)
	if _pad.is_empty():
		return
	var nose := Vector2.UP.rotated(_pad.azimuth_rad)
	var tangent := Vector2(-nose.y, nose.x)
	draw_colored_polygon(PackedVector2Array([CENTRE + nose * 45.0, CENTRE + tangent * 7.0,
		CENTRE - tangent * 7.0]), UI.SUN)
	draw_colored_polygon(PackedVector2Array([CENTRE - nose * 35.0, CENTRE + tangent * 7.0,
		CENTRE - tangent * 7.0]), Color("6385a0"))
	draw_circle(CENTRE, 6.0, UI.DARK, true, -1.0, true)
	draw_circle(CENTRE, 3.0, UI.TEXT, true, -1.0, true)
	_label(Vector2(88, 203), Angles.bearing(_pad.azimuth_rad), UI.SUN, 17)
