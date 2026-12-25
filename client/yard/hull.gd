extends RefCounted
## Vector cutaway in target-local pixels. The three illustrations in the parts
## inspector reuse the same fittings as the ship. Sizes are schematic.

const DARK := Color("102030")
const GUNMETAL := Color("344757")
const METAL := Color("839ba6")
const WHITE := Color("ececde")
const MINT := Color("63e8c1")
const ORANGE := Color("ff9851")
const COPPER := Color("a65a35")
const WIDTHS := {"flask": 66., "drum": 83., "cask": 114., "cistern": 130.}
const LENGTHS := {"flask": 90., "drum": 114., "cask": 162., "cistern": 192.}
const BELLS := {"wren": 1, "kite": 1, "towline": 3, "anchor": 5}

var canvas: Control


func _init(target: Control) -> void:
	canvas = target


func _box(x: float, y: float, w: float, h: float, color: Color) -> void:
	canvas.draw_rect(Rect2(x, y, w, h), color)


func _line(a: Vector2, b: Vector2, color: Color, width := 1.0) -> void:
	canvas.draw_line(a, b, color, width, true)


func _poly(points: Array, color: Color) -> void:
	canvas.draw_colored_polygon(PackedVector2Array(points), color)


func _band(width: float, y: float, height: float, color: Color) -> void:
	# A brushed cylinder lit from above and left.
	var left := -width * 0.5
	_box(left, y, width, height, color)
	_box(left, y, width * 0.08, height, color.darkened(0.25))
	_box(left + width * 0.08, y, width * 0.1, height, color.darkened(0.09))
	_box(left + width * 0.18, y, width * 0.16, height, color.lightened(0.27))
	_box(left + width * 0.34, y, width * 0.025, height, color.lightened(0.53))
	_box(width * 0.12, y, width * 0.19, height, color.darkened(0.09))
	_box(width * 0.31, y, width * 0.14, height, color.darkened(0.26))
	_box(width * 0.45, y, width * 0.05, height, color.darkened(0.44))


func pod(base: float) -> void:
	var y := base - 83
	_box(-1, y - 6, 2, 16, METAL)
	canvas.draw_circle(Vector2(0, y - 6), 2.6, ORANGE, true, -1, true)
	_poly([Vector2(-30, y + 54), Vector2(-13, y + 9), Vector2(-8, y),
		Vector2(8, y), Vector2(13, y + 9), Vector2(30, y + 54)], WHITE)
	_poly([Vector2(4, y), Vector2(8, y), Vector2(13, y + 9), Vector2(30, y + 54),
		Vector2(10, y + 54)], Color("9baeb3"))
	_poly([Vector2(-30, y + 54), Vector2(-13, y + 9), Vector2(-8, y),
		Vector2(-5, y), Vector2(-20, y + 54)], Color("c2d0cf"))
	_line(Vector2(-12, y + 8), Vector2(12, y + 8), GUNMETAL, 1.5)
	_poly([Vector2(-17, y + 22), Vector2(16, y + 22), Vector2(20, y + 34),
		Vector2(-21, y + 34)], DARK)
	_poly([Vector2(-14, y + 24), Vector2(-2, y + 24), Vector2(-2, y + 31),
		Vector2(-17, y + 31)], Color("7fd4d9"))
	_poly([Vector2(1, y + 24), Vector2(13, y + 24), Vector2(16, y + 31),
		Vector2(1, y + 31)], Color("42758b"))
	_band(60, y + 52, 4, DARK)
	_band(64, y + 56, 12, ORANGE)
	_band(65, y + 68, 8, WHITE)
	_band(66, y + 76, 7, GUNMETAL)
	for i in 5:
		_box(-23 + i * 11, y + 78, 3, 3, METAL)


func shoulder(width: float, y: float) -> void:
	var span := width * 0.5
	_poly([Vector2(-30, y - 17), Vector2(30, y - 17), Vector2(span, y), Vector2(-span, y)], WHITE)
	_poly([Vector2(8, y - 17), Vector2(30, y - 17), Vector2(span, y), Vector2(width * 0.15, y)], Color("9baeb3"))
	_poly([Vector2(-30, y - 17), Vector2(-20, y - 17), Vector2(-width * 0.29, y),
		Vector2(-span, y)], Color("c2d0cf"))


func tank(width: float, height: float, number: int, selected: bool, detail := true) -> void:
	var accent := ORANGE if selected else Color("50baa9")
	var span := width * 0.5
	_band(width, 0, height, WHITE)
	_band(width, 0, 5, GUNMETAL)
	_band(width, 5, 5, METAL)
	_band(width, 12, 8, accent)
	_band(width, 21, 2, GUNMETAL)
	_band(width + 2, height - 19, 3, DARK)
	_band(width, height - 16, 11, GUNMETAL)
	_band(width + 2, height - 5, 5, METAL)
	# Ribbed collar with distributed latch plates.
	for i in range(-4, 5):
		_box(i * width / 10 - 1.5, height - 15, 3, 8, METAL if i < 3 else DARK)
	if not detail:
		return
	var mid := height * 0.5
	_band(width, height - 28, 1, Color("7f8e93"))
	_box(-span + 5, 5, 6, height - 15, GUNMETAL)
	_box(-span + 6, 5, 2, height - 15, METAL)
	_box(span - 10, 21, 3, height - 40, Color("7d9299"))
	for i in 3:
		_box(-span + 4, 25 + i * (height - 52) * 0.5, 8, 3, DARK)
	var text := "%02d" % number
	var font_size := int(minf(26, width * 0.27))
	canvas.draw_string(ThemeDB.fallback_font, Vector2(-span, mid + font_size * 0.32),
		text, HORIZONTAL_ALIGNMENT_CENTER, width, font_size, DARK)
	if height >= 108:
		_box(-11, mid + 15, 22, 3, accent)
		for i in 4:
			_box(10 + i * 3, 27, 1.5, 5, DARK)


func engine(width: float, y: float, engine_id: String) -> void:
	var count: int = BELLS[engine_id]
	var spacing := minf(38, width / count)
	var span := spacing * 0.40
	_band(width * 0.8, y, 9, DARK)
	for i in count:
		var x := (i - (count - 1) * 0.5) * spacing
		_box(x - 6, y + 6, 12, 16, METAL)
		_box(x + 3, y + 6, 3, 16, GUNMETAL)
		for j in 3:
			_box(x - 8, y + 9 + j * 3, 16, 1.5, COPPER)
		_poly([Vector2(x - 5, y + 19), Vector2(x + 5, y + 19),
			Vector2(x + span, y + 43), Vector2(x - span, y + 43)], Color("576774"))
		_poly([Vector2(x + 1, y + 19), Vector2(x + 5, y + 19),
			Vector2(x + span, y + 43), Vector2(x + 1, y + 43)], GUNMETAL)
		_line(Vector2(x - 3, y + 19), Vector2(x - span + 3, y + 43), METAL, 1.5)
		_box(x - span - 1, y + 41, span * 2 + 2, 3, COPPER)
		_box(x - span - 1, y + 44, span * 2 + 2, 2, ORANGE)


func fins(width: float, bottom: float) -> void:
	for sign_x in [-1, 1]:
		var edge: float = sign_x * width * 0.5
		_poly([Vector2(edge, bottom - 72), Vector2(edge + sign_x * 26, bottom - 20),
			Vector2(edge + sign_x * 26, bottom), Vector2(edge, bottom - 7)], METAL)
		_poly([Vector2(edge, bottom - 26), Vector2(edge + sign_x * 26, bottom - 20),
			Vector2(edge + sign_x * 26, bottom), Vector2(edge, bottom - 7)], ORANGE)
		_box(edge - 3, bottom - 63, 6, 62, GUNMETAL)
		_box(edge - 2, bottom - 63, 2, 62, Color("a8b7b6"))


func interstage(width: float, lower_width: float, y: float) -> void:
	for side in [-1, 1]:
		var start := Vector2(side * (width * 0.5 - 2), y)
		var end := Vector2(side * (lower_width * 0.5 - 2), y + 51)
		_line(start, end, METAL, 4)
		_line(start + Vector2(-12 * side, 0), end, GUNMETAL, 3)
		_line(start, end + Vector2(-16 * side, 0), METAL, 2)


func icon(kind: String, center: Vector2, data: Dictionary) -> void:
	match kind:
		"Engine":
			canvas.draw_set_transform(center + Vector2(0, -14), 0.0, Vector2.ONE * 0.65)
			engine(64, 0, data.engine_id)
		"Tank":
			canvas.draw_set_transform(center + Vector2(0, -21), 0.0, Vector2.ONE * 0.45)
			tank(WIDTHS[data.tank_id] * 0.72, 94, 0, true, false)
		"Payload":
			canvas.draw_set_transform(center + Vector2(0, 23), 0.0, Vector2.ONE * 0.53)
			pod(0)
	canvas.draw_set_transform(Vector2.ZERO)


# Return the stage hit areas in viewport coordinates, independent of order.
func draw_vehicle(stages: Array, selected: int, exploded: bool, center: Vector2, height: float) -> Array:
	var gap := 25.0 if exploded else 0.0
	var total := 106.0
	for stage in stages:
		total += LENGTHS[stage.tank_id] + 51.0 + gap
	var scale := minf(1.35, height / total)
	var origin := center - Vector2(0, total * scale * 0.5)
	var boxes := []
	boxes.resize(stages.size())
	canvas.draw_set_transform(origin, 0, Vector2.ONE * scale)
	pod(89)
	var y := 106.0 + gap
	for i in range(stages.size() - 1, -1, -1):
		var stage: Dictionary = stages[i]
		var width: float = WIDTHS[stage.tank_id]
		var length: float = LENGTHS[stage.tank_id]
		canvas.draw_set_transform(origin + Vector2(0, y * scale), 0, Vector2.ONE * scale)
		if i == stages.size() - 1:
			shoulder(width, 0)
		tank(width, length, i + 1, i == selected)
		engine(width, length, stage.engine_id)
		if i == 0:
			fins(width, length + 28)
		elif not exploded:
			interstage(width, WIDTHS[stages[i - 1].tank_id], length)
		boxes[i] = Rect2(origin + Vector2(-width * 0.5, y) * scale, Vector2(width, length + 49) * scale)
		y += length + 51 + gap
	canvas.draw_set_transform(Vector2.ZERO)
	return boxes
