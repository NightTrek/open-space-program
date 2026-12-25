extends Control
## Body selection and angular measurements over the live view.

const UI = preload("res://client/program/palette.gd")
const ORDER := ["vela", "skein", "orra", "star"]
const NAMES := {"vela": "Vela", "skein": "Skein", "orra": "Orra", "star": "Sun"}
const CENTER := Vector2(640, 380)
const TINT := {"vela": Color("7ee0ff"), "skein": Color("f9d2a4"),
	"orra": Color("fc9662"), "star": Color("ffca74")}

signal selected(body: String)
var half_tan := 1.0
var buttons := {}
var _name: Label
var _info: Label
var _markers: Array
var _survey := false
var _field := ""
var _last := "unset"


func _ready() -> void:
	size = Vector2(1280, 800)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var status := UI.panel(self, Rect2(154, 102, 300, 65), Color("07131fcf"))
	_name = UI.text(status, Rect2(14, 4, 277, 26), "", 17, UI.TEXT)
	_info = UI.text(status, Rect2(14, 29, 277, 26), "", 14, UI.SUB)
	for i in ORDER.size():
		var id: String = ORDER[i]
		var rect := Rect2(784 + i * 87, 105, 80, 36)
		var button := UI.button(self, id, rect, NAMES[id], selected.emit.bind(id), false, 15)
		button.tooltip_text = "Point the survey lens at " + NAMES[id]
		buttons[id] = button


func over_button(p: Vector2) -> bool:
	for button in buttons.values():
		if button.get_rect().has_point(p):
			return true
	return false


static func _distance(m: float) -> String:
	if m >= 1e9:
		return "%.3f Gm" % (m * 1.0e-9)
	if m >= 1e6:
		return "%.1f km" % (m * 0.001)
	return UI.distance(m)


static func _angle(rad: float) -> String:
	var degrees := rad_to_deg(rad)
	return "%.2f°" % degrees if degrees >= 0.1 else "%.1f″" % (degrees * 3600.0)


func present(mode: String, focus: String, destination: String, p: Dictionary,
		discs: Dictionary, light: float, frame: Basis, optical: float,
		detached: bool, carrier: Vector3, blocked: bool) -> void:
	half_tan = optical
	_survey = mode == "survey"
	var highlight := focus if _survey else ""
	if highlight != _last:
		for id in ORDER:
			var current: bool = id == highlight
			UI.paint(buttons[id], TINT[id] if current else Color("0d2236ec"), UI.DARK if current else TINT[id])
		_last = highlight
	_markers.clear()
	if _survey:
		var target: Dictionary = discs[focus]
		_name.text = NAMES[focus] + "    ·    " + _distance(target.range_m)
		_info.text = "Disc " + _angle(target.half_rad * 2.0) + "    /    "
		if target.blocked_by:
			_info.text += "Behind " + NAMES[target.blocked_by]
		else:
			_info.text += "Photosphere" if focus == "star" else "Phase %.0f%%" % (target.phase * 100.0)
		_field = "Field  " + _angle(2.0 * atan(optical))
	else:
		var place: String = NAMES[p.body] if p.body != "star" else "Sun"
		var height := "Range " + _distance(p.radius_m) if p.body == "star" else _distance(p.altitude_m) + " altitude"
		_name.text = place + "    ·    " + height
		_info.text = p.leg.capitalize() + "    /    "
		if detached:
			_info.text += "Carrier " + _distance(carrier.length())
			if blocked:
				_info.text += " behind " + place
		else:
			_info.text += "Sunlight %.0f%%" % (100.0 * light)
		for id in ORDER:
			var object: Dictionary = discs[id]
			if object.blocked_by or object.half_rad > 0.18 or (id != destination and object.half_rad < 0.004):
				continue
			_marker(object.direction, frame, NAMES[id], TINT[id], object.range_m, object.half_rad)
		if detached and not blocked and carrier.length() > 0.0:
			_marker(carrier.normalized(), frame, "Carrier", UI.SEA, carrier.length(), 0.0)
	queue_redraw()


func _marker(direction: Vector3, frame: Basis, tag: String, tint: Color, distance: float, half: float) -> void:
	var local := frame.inverse() * direction
	if local.z >= 0:
		return
	var pixel := CENTER + Vector2(local.x, -local.y) * (420.0 / (-local.z * half_tan))
	var r := maxf(7.0, 420.0 * tan(half) / half_tan + 5.0)
	if not Rect2(175, 197, 933, 403).has_point(pixel):
		return
	for entry in _markers:
		if entry.point.distance_to(pixel) < r + entry.radius + 100.0:
			return
	_markers.append({"point": pixel, "label": tag, "radius": r, "tint": tint, "d": distance})


func _draw() -> void:
	var font := ThemeDB.fallback_font
	for marker in _markers:
		var c: Vector2 = marker.point
		var color: Color = marker.tint
		var r: float = marker.radius
		for i in 4:
			var a := PI * 0.5 * i + 0.23
			draw_arc(c, r, a, a + 0.99, 14, color, 1.4, true)
		var side := 1.0 if c.x < 900 else -1.0
		var end := c + Vector2(side * (r + 26), -r - 18)
		var at := end if side > 0 else end - Vector2(125, 0)
		draw_line(c + Vector2(side, -1) * (r * 0.71), end, color, 1.2, true)
		draw_rect(Rect2(at - Vector2(0, 19), Vector2(125, 42)), Color("061225c9"))
		draw_string(font, at + Vector2(8, -2), marker.label, HORIZONTAL_ALIGNMENT_LEFT, 115, 14, color)
		draw_string(font, at + Vector2(8, 15), _distance(marker.d), HORIZONTAL_ALIGNMENT_LEFT, 115, 13, UI.TEXT)
	if not _survey:
		return
	for d in [Vector2.LEFT, Vector2.RIGHT]:
		var origin: Vector2 = CENTER + d * 349
		draw_line(origin - Vector2(0, 156), origin + Vector2(0, 156), Color("88c7ce88"), 1.0)
		for i in range(-10, 11):
			var a: Vector2 = origin + Vector2(0, i * 15)
			draw_line(a, a - d * (18 if i % 5 == 0 else 8), UI.SUB, 1.0)
	draw_rect(Rect2(927, 609, 188, 39), Color("07131fc7"))
	draw_string(font, Vector2(939, 635), _field, HORIZONTAL_ALIGNMENT_LEFT, 165, 16, UI.SEA)
