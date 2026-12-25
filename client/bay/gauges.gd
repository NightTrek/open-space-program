extends Control
## Project the service mount and joined mass centres through the live camera.

const UI = preload("res://client/program/palette.gd")
const Yard = preload("res://core/yard/yard.gd")
const Layout = preload("res://client/bay/layout.gd")
const GLASS := Color("071522df")
const INK := Color("f4f9ff")
const BLUE := Color("97d8fc")
const HEAT := Color("ffbe6b")

var host: Control
var _tags := {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func tag_at(point: Vector2) -> int:
	for i in _tags:
		if _tags[i].has_point(point):
			return i
	return -1


func _label(at: Vector2, width: float, copy: String, tint := INK, height := 14,
		alignment := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	draw_string(ThemeDB.fallback_font, at, copy, alignment, width, height, tint)


func _card(rect: Rect2, shade := GLASS, border := Color.TRANSPARENT) -> void:
	draw_style_box(UI.box(shade, 7, border), rect)


func _mass(kg: float) -> String:
	return "%.2f t" % (kg * 0.001) if kg >= 1000 else "%.0f kg" % kg


func _caption(p: Dictionary) -> void:
	var start := (size.x - 510) * 0.5
	var rect := Rect2(start, size.y - 59, 510, 52)
	_card(rect, Color("071522f2"), UI.EDGE)
	var item: String
	var description := "Stage %02d    ·    " % (p.index + 1)
	match p.kind:
		"Engine":
			item = Yard.ENGINES[p.id].name + " engine"
		"Tank":
			item = Yard.TANKS[p.id].name + " tank"
		_:
			description = "Payload    ·    "
			item = Yard.CARGO[p.id].name
	var at := rect.position + Vector2(49, 21)
	_label(at, 412, description + item + "    ·    " + _mass(p.wet_kg), UI.SEA, 16)
	_label(at + Vector2(0, 20), 412, "Drag to orbit   /   Right-drag to pan   /   Wheel to zoom", UI.SUB, 13)


func _witness(y: float, label: String, tint: Color, left: bool) -> void:
	var display := Layout.display_height(host.layout, y)
	if not host.on_axis_visible(display):
		return
	var point: Vector2 = host.project(display)
	if not Rect2(Vector2.ZERO, size).has_point(point):
		return
	# Keep nearly coincident centres independently visible at the same height.
	point.x += -12.0 if left else 12.0
	var x := 138.0 if left else size.x - 138.0
	var at := Vector2(x, clampf(point.y, 72.0, size.y - 98))
	var button: Rect2 = host.buttons.Insert.get_rect().grow(12)
	if left and button.has_point(Vector2(90, at.y)):
		at.y += 51 if at.y < size.y / 2 else -51
	var rect := Rect2(at - Vector2(123 if left else 0, 15), Vector2(123, 30))
	_card(rect, GLASS, tint)
	draw_line(point, at, tint, 1.4, true)
	draw_circle(point, 7.0, GLASS)
	draw_arc(point, 7, 0, TAU, 28, tint, 1.5, true)
	draw_line(point - Vector2(5, 0), point + Vector2(5, 0), tint, 1.5)
	draw_line(point - Vector2(0, 5), point + Vector2(0, 5), tint, 1.5)
	_label(rect.position + Vector2(0, 20), rect.size.x, "%s  %.2f m" % [label, y], tint)


func _centres() -> void:
	_witness(host.layout.wet_m, "Wet", UI.SEA, true)
	_witness(host.layout.dry_m, "Dry", HEAT, false)
	var rect := Rect2(size.x - 187, 61, 174, 76)
	_card(rect)
	_label(rect.position + Vector2(0, 21), rect.size.x, "Assembled stack", INK, 15)
	_label(rect.position + Vector2(0, 43), rect.size.x, "Height  %.2f m" % host.layout.length_m, UI.SUB)
	_label(rect.position + Vector2(0, 63), rect.size.x, "Centres from base", UI.SUB, 13)


func _loads() -> void:
	for m in host.layout.mounts:
		if not host.on_axis_visible(m.y):
			continue
		var point: Vector2 = host.project(m.y)
		if point.y < 61 or point.y > size.y - 87:
			continue
		var tint := HEAT if m.index == host.selected else BLUE
		draw_line(point - Vector2(0, 24), point + Vector2(0, 24), tint, 2.4, true)
		for side in [-1, 1]:
			for end in [-1, 1]:
				draw_line(point + Vector2(0, 23 * end), point + Vector2(7 * side, 14 * end), tint, 2, true)
		if m.index == host.selected:
			var top := clampf(point.y - 48, 57, size.y - 186)
			var rect := Rect2(size.x - 183, top, 171, 106)
			draw_line(point, Vector2(rect.position.x, top + 50), tint, 1.6, true)
			_card(rect, GLASS, tint)
			_label(rect.position + Vector2(0, 21), rect.size.x, "Mount %02d at ignition" % (m.index + 1), INK)
			_label(rect.position + Vector2(0, 47), rect.size.x, "%.1f kN" % (m.force_n * 0.001), tint, 19)
			_label(rect.position + Vector2(0, 70), rect.size.x, "Mean  %.1f kPa" % (m.pressure_pa * 0.001), UI.SUB)
			_label(rect.position + Vector2(0, 92), rect.size.x, "Rigid axial estimate", UI.SUB, 13)
	if host.layout.mounts.is_empty():
		_card(Rect2(size.x - 194, 67, 182, 38))
		_label(Vector2(size.x - 194, 91), 182, "No stage mounts yet", UI.SUB)


func _tags_for_parts() -> void:
	var plan: Dictionary = host.layout
	var current: int = host.active_part()
	var order := [current]
	for i in plan.parts.size():
		if i != current and plan.parts[i].kind != "Engine":
			order.append(i)
	for i in order:
		var p: Dictionary = plan.parts[i]
		if not host.on_axis_visible(p.y + p.height_m * 0.51):
			continue
		var point: Vector2 = host.project(p.y + p.height_m * 0.51)
		var active: bool = i == current
		if point.y < 74 or point.y >= size.y - 91:
			continue
		if host.focused and not active:
			continue
		var width := 112.0
		var rect := Rect2(size.x - width - 14, point.y - 16, width, 32)
		var room := true
		for other in _tags.values():
			if other.grow(6.0).intersects(rect):
				room = false
				break
		if not room or rect.position.x < point.x:
			continue
		_tags[i] = rect
		var title := "Payload" if p.index < 0 else "Stage %02d" % (p.index + 1)
		if active and p.kind == "Engine":
			title = "Engine %02d" % (p.index + 1)
		var tint := UI.SEA if active else UI.SUB
		var r := p.radius_m as float
		var width_m: float = host.camera.unproject_position(
			Vector3.UP * (p.y + p.height_m * 0.51) + host.camera.basis.x * r).distance_to(point)
		var pin := point + Vector2(minf(width_m + 6.0, rect.position.x - point.x - 8), 0)
		draw_line(pin, Vector2(rect.position.x, pin.y), tint, 1.2, true)
		draw_circle(pin, 3.2, tint)
		_card(rect, GLASS, tint if active else Color.TRANSPARENT)
		_label(rect.position + Vector2(0, 21), width, title, tint, 15)


func _draw() -> void:
	_tags.clear()
	if not host or not host.camera or host.layout.is_empty():
		return
	var plan: Dictionary = host.layout
	var p: Dictionary = plan.parts[host.active_part()]
	if host.spread:
		for i in range(1, plan.parts.size()):
			var a: Dictionary = plan.parts[i - 1]
			var b: Dictionary = plan.parts[i]
			if not host.on_axis_visible(a.y + a.height_m) or not host.on_axis_visible(b.y):
				continue
			var start: Vector2 = host.project(a.y + a.height_m)
			var end: Vector2 = host.project(b.y)
			if get_rect().has_point(start) and get_rect().has_point(end):
				draw_dashed_line(start, end, UI.SEA, 1.4, 4)
	var socket: float = plan.mounts[host.selected].y if host.selected >= 0 else 0.0
	var mount: Vector2 = host.project(socket) if host.on_axis_visible(socket) else Vector2.ZERO
	var insert: Rect2 = host.buttons.Insert.get_rect()
	if mount.y >= 57 and mount.y < size.y - 61 and mount.x > insert.end.x:
		var c := Vector2(insert.end.x, insert.get_center().y)
		var radius: float = plan.parts[2 * (host.selected + 1)].radius_m
		var rim: Vector2 = host.camera.unproject_position(
			Vector3.UP * socket - host.camera.basis.x * radius)
		var pin := Vector2(maxf(c.x + 8.0, rim.x - 12.0), mount.y)
		draw_line(c, pin, UI.SEA, 1.5, true)
		draw_arc(pin, 5, 0, TAU, 18, UI.SEA, 1.8, true)
	match host.overlay:
		"Mass": _centres()
		"Loads": _loads()
		_: _tags_for_parts()
	_caption(p)
