extends Control
## Body-centred orbital display, with pick targets in vehicle camera space.

const UI = preload("res://client/program/palette.gd")
const Bodies = preload("res://core/flight/bodies.gd")
const GLASS := Color("061422eb")
const CENTRE := Vector2(1045, 258)
const RADIUS := 64.0

var host: Control
var _camera := Transform3D.IDENTITY


func _process(_delta: float) -> void:
	if not is_visible_in_tree() or not host.ship:
		return
	if _camera != host.art.camera.transform:
		_camera = host.art.camera.transform
		queue_redraw()


func _draw() -> void:
	if not host.ship:
		return
	var s: Dictionary = host.ship.state
	draw_line(Vector2(30, 406), Vector2(273, 406), UI.EDGE)
	draw_line(Vector2(973, 330), Vector2(1247, 330), UI.EDGE)
	draw_line(Vector2(973, 545), Vector2(1247, 545), UI.EDGE)
	draw_line(Vector2(396, 692), Vector2(396, 765), UI.EDGE)
	draw_line(Vector2(1017, 692), Vector2(1017, 765), UI.EDGE)
	var item: Dictionary = s if s.fragments.is_empty() else s.fragments[host.focus]
	_plot(s, item)
	if host.tracking:
		return
	var chosen: Dictionary = host._chosen()
	for p in host._items:
		var point: Vector2 = host.point(p.id)
		if not Rect2(320, 159, 605, 460).has_point(point):
			continue
		var active: bool = p.id == host.selected_id or (host.linked and p.group == chosen.get("group", -1))
		var ink := UI.SEA if active else UI.SUB
		draw_arc(point, 15, 0, TAU, 28, GLASS, 4.0, true)
		draw_arc(point, 15, 0, TAU, 28, ink, 2.0, true)
		if active:
			var side := 1.0 if point.x > 610 else -1.0
			var foot := point + Vector2(58 * side, -18)
			if foot.x < 350 or foot.x > 897:
				continue
			draw_line(point + Vector2(14 * side, -6), foot, ink, 1.4, true)
			var box := Rect2(foot + Vector2(0 if side > 0 else -52, -13), Vector2(52, 26))
			draw_style_box(UI.box(GLASS, 6), box)
			draw_string(ThemeDB.fallback_font, box.position + Vector2(0, 18), "#%02d" % p.id,
				HORIZONTAL_ALIGNMENT_CENTER, 52, 14, ink)


func _plot(s: Dictionary, selected: Dictionary) -> void:
	var primary: String = selected.get("primary", "vela")
	var surface: float = Bodies.ALL[primary].radius_m
	var max_r: float = surface + selected.altitude_m
	var marks := []
	if primary == "vela":
		marks.append(s)
	for f in s.fragments:
		if f.primary == primary:
			marks.append(f)
	for body in marks:
		max_r = maxf(max_r, surface + body.altitude_m)
	var scale_factor := RADIUS / max_r
	var r := surface * scale_factor
	draw_circle(CENTRE, RADIUS + 5.0, Color("04101a"))
	draw_arc(CENTRE, RADIUS + 5.0, 0, TAU, 84, UI.EDGE, 1.4, true)
	draw_circle(CENTRE, r, Color("11405b") if primary == "vela" else Color("664736"))
	draw_arc(CENTRE, r, 0, TAU, 84, Color("4989a7"), 1.5, true)
	for i in 12:
		var direction := Vector2.RIGHT.rotated(-TAU * i / 12)
		draw_line(CENTRE + direction * 66, CENTRE + direction * 69, UI.SUB, 1.2, true)
	var destination := Vector2.ZERO
	for body in marks:
		var radial := Vector2.RIGHT.rotated(-body.angle_rad)
		var marker: Vector2 = CENTRE + radial * ((surface + body.altitude_m) * scale_factor)
		if selected == body:
			destination = marker
		var color := UI.SEA if body.has("kit_id") else UI.TEXT
		if body.phase == "crashed":
			color = UI.RED
		draw_circle(marker, 3.4, color)
	draw_line(CENTRE, destination, UI.SUN, 1.4, true)
	draw_circle(CENTRE, 2.5, UI.SUN)
	draw_arc(destination, 6.0, 0, TAU, 22, UI.SUN, 2.0, true)
