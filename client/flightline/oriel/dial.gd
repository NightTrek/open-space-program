extends Control
## Body-fixed compass rose. Amber diamond = surface target. Formed
## mint arrow = ground track. The two pointers use different radii so
## they remain distinguishable on exactly the same bearing.
const UI = preload("res://client/program/palette.gd")
const FACE := Color("0d2230")
const LIGHT := Color("bed8e3")
const AMBER := Color("ffbe64")
const BOLT := Color("748998")
const GRID := Color("1d3c4d")
const POINTS := ["N", "E", "S", "W"]

var _target: Variant = null
var _track: Variant = null


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	accessibility_name = "Surface bearing and ground track, true north up"


func indicate(bearing: Variant, track: Variant) -> void:
	if _target != bearing or _track != track:
		_target = bearing
		_track = track
		queue_redraw()


static func _ray(degrees: int) -> Vector2:
	return Vector2.UP.rotated(deg_to_rad(float(degrees)))


func _ring(radius: float, color: Color, width := 1.0) -> void:
	draw_circle(Vector2.ZERO, radius, color, false, width, true)


func _spoke(direction: Vector2, start: float, end: float, color: Color, width := 1.0) -> void:
	draw_line(direction * start, direction * end, color, width, true)


func _letter(at: Vector2, word: String, height: int, color: Color) -> void:
	var font := get_theme_default_font()
	var w := font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1.0, height).x
	var y := (font.get_ascent(height) - font.get_descent(height)) * 0.5
	draw_string(font, (at + Vector2(-0.5 * w, y)).round(), word,
		HORIZONTAL_ALIGNMENT_LEFT, -1.0, height, color)


func _bezel() -> void:
	draw_circle(Vector2(0, 4), 226.0, Color("040b10"), true, -1.0, true)
	draw_circle(Vector2.ZERO, 223.0, Color("253e50"), true, -1.0, true)
	_ring(223.0, Color("537380"), 1.2)
	_ring(219.0, Color("14222b"), 2.0)
	_ring(214.0, Color("354f5a"), 5.0)
	draw_circle(Vector2.ZERO, 210.0, Color("06141d"), true, -1.0, true)
	_ring(209.0, Color("071017"), 3.0)
	draw_arc(Vector2.ZERO, 223.0, -PI * 0.87, -PI * 0.17, 100, LIGHT, 1.0, true)
	draw_circle(Vector2.ZERO, 152.0, FACE, true, -1.0, true)
	_ring(152.0, Color("305162"), 1.4)
	for i in 4:
		var at := _ray(45 + i * 90) * 215.0
		draw_circle(at, 5.7, Color("0a141e"), true, -1.0, true)
		draw_circle(at, 4.2, BOLT, true, -1.0, true)
		var pin := _ray(80 + i * 110) * 3.6
		draw_line(at - pin, at + pin, Color("182e3c"), 1.6, true)


func _scale() -> void:
	for angle in range(0, 360, 2):
		var ray := _ray(angle)
		var major := angle % 30 == 0
		if major:
			var north := angle == 0
			var cardinal := angle % 90 == 0
			var word: String = POINTS[angle / 90] if cardinal else str(angle)
			var color := AMBER if north else UI.TEXT
			_letter(ray * 169.0, word, 23 if cardinal else 15, color if cardinal else LIGHT)
			_spoke(ray, 185, 204, color, 3.0)
			_spoke(ray, 17, 133, GRID, 1.6 if cardinal else 1.0)
		elif angle % 10 == 0:
			_spoke(ray, 191, 204, LIGHT, 1.8)
		else:
			_spoke(ray, 197, 204, Color("688994"), 1.0)
	for radius in [51.0, 96.0, 134.0]:
		_ring(radius, GRID, 1.1)
	for i in 8:
		var ray := _ray(i * 45)
		var side := ray.orthogonal()
		var end := 121.0 if i % 2 == 0 else 76.0
		draw_colored_polygon(PackedVector2Array([ray * end, side * 11, Vector2.ZERO]), Color("2a4655"))
		draw_colored_polygon(PackedVector2Array([ray * end, -side * 11, Vector2.ZERO]), Color("1a3444"))


func _bearing(ray: Vector2) -> void:
	var side := ray.orthogonal()
	for i in range(15, 128, 13):
		_spoke(ray, i, i + 8, AMBER, 2.8)
	var tip := PackedVector2Array([ray * 150, ray * 135 + side * 10, ray * 120,
			ray * 135 - side * 10, ray * 150])
	draw_colored_polygon(tip.slice(0, 4), Color("2d241d"))
	draw_polyline(tip, AMBER, 3.6, true)


func _course(ray: Vector2) -> void:
	var side := ray.orthogonal()
	var needle := PackedVector2Array([ray * 106, ray * 78 + side * 11, ray * 83 + side * 3.4,
			-ray * 39 + side * 2.8, -ray * 46, -ray * 39 - side * 2.8, ray * 83 - side * 3.4,
			ray * 78 - side * 11])
	draw_polyline(needle + PackedVector2Array([needle[0]]), UI.DARK, 4.5, true)
	draw_colored_polygon(needle, UI.SEA)
	_spoke(ray, 15, 83, Color("baffeb"), 1.4)


func _draw() -> void:
	draw_set_transform(size * 0.5)
	_bezel()
	_scale()
	if _target != null:
		_bearing(Vector2.UP.rotated(_target))
	if _track != null:
		_course(Vector2.UP.rotated(_track))
	draw_circle(Vector2.ZERO, 14.0, UI.DARK, true, -1.0, true)
	_ring(12.0, BOLT, 2.3)
	_ring(7.5, Color("334e5d"), 4.0)
	draw_circle(Vector2.ZERO, 3.4, UI.TEXT, true, -1.0, true)
	draw_set_transform(Vector2.ZERO)
