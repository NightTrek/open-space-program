extends Control
## Screen-space guides never affect a triangle hit. Socket labels move apart
## when the physical anchors coincide in projection, retaining a leader line.

const UI = preload("res://client/program/palette.gd")
const Catalog = preload("res://core/parts/catalog.gd")
const AXES := [Color("ff976f"), Color("7cedae"), Color("79c9ff")]
const BACK := Color("061928e6")
const FONT := 14
const PAD := 13.0
const EDGE := Color("9cd1e3aa")

var host
var mounts := []
var axes := []
var pointer := Vector2(-1e7,-1e7)
var _center := Vector2.ZERO
var _scale := 0.0


func _project(v: Vector3) -> Vector2:
	var eye: Vector3 = host.camera.basis.transposed() * v
	return Vector2(eye.x, -eye.y)


func _clearance(point: Vector2, axis: Vector2) -> Vector2:
	var best := point
	var inset := Rect2(Vector2(PAD,PAD), size - Vector2.ONE * (PAD*2.0))
	var vector := Vector2.from_angle(0.0) if axis.length_squared() < 0.001 else axis.normalized()
	for i in 12:
		var step := ceilf(float(i)/2.0) * (1 if i%2 else -1)
		var proposal := point + vector.rotated(step*PI/6.0) * (25.0 if i else 0.0)
		if not inset.has_point(proposal):
			continue
		var free := true
		for other in mounts:
			if proposal.distance_to(other.pixel) < 23.0:
				free = false
				break
		if free:
			return proposal
	return best


func update_points() -> void:
	mounts.clear()
	axes.clear()
	_center = size - Vector2(64,63)
	if host.options.get("axes", true):
		for i in 3:
			var dir: Vector3 = host.rig.basis_hall[i]
			var p := _project(dir)
			var ratio: float = host.camera.basis.z.dot(dir)
			for side in [-1,1]:
				var pixel: Vector2 = _center + p * 36.0 * side
				axes.append({"pixel": pixel, "index": i, "signum": side, "depth": ratio * side})
		axes.sort_custom(func(a,b): return a.depth < b.depth)
	_scale = 0
	if host._distance > 0.0:
		_scale = size.y * host._factor / (2 * host._distance * tan(deg_to_rad(host.camera.fov)*0.5))
	queue_redraw()
	if not host.rig.actors.has(host.selected) or not host.options.get("mounts", false):
		return
	if host.options.get("surface", false):
		return
	var piece: MeshInstance3D = host.rig.actors[host.selected]
	if not piece.visible:
		return
	var part := Catalog.get_part(host.rig.items[host.selected].part_id)
	for entry in part.mounts:
		var anchor: Vector3 = piece.global_transform * entry.position
		if host.camera.is_position_behind(anchor):
			continue
		var at: Vector2 = host.camera.unproject_position(anchor)
		if not Rect2(Vector2.ZERO,size).has_point(at):
			continue
		var axis: Vector3 = piece.global_basis * entry.normal
		var dir := _project(axis)
		var back: bool = axis.dot(host.camera.position - anchor) < 0
		if dir.length_squared() < 0.033:
			dir = Vector2(-1,0.5) if back else Vector2(1,-0.5)
		var suggested := at + dir.normalized()*19.0
		var point := _clearance(suggested, dir)
		mounts.append({"pixel": point, "at": at, "id": entry.id, "back": back, "kind": entry.kind})


func axis_at(p: Vector2) -> Dictionary:
	for i in range(axes.size()-1,-1,-1):
		var axis: Dictionary = axes[i]
		if axis.pixel.distance_to(p) < 11.0:
			return axis
	return {}


func mount_at(p: Vector2) -> Dictionary:
	for marker in mounts:
		if marker.pixel.distance_to(p) < 12:
			return marker
	return {}


func _tag(text: String, p: Vector2, tint: Color, h := 14) -> void:
	var font := ThemeDB.fallback_font
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, h).x
	var top := Vector2(clampf(p.x, 6, size.x-width-25), clampf(p.y,6,size.y-35))
	draw_style_box(UI.box(BACK, 6, Color("2a4d60")), Rect2(top, Vector2(width+18, 27)))
	draw_string(font, top + Vector2(9,18), text, HORIZONTAL_ALIGNMENT_LEFT, -1, h, tint)


func _axes() -> void:
	if axes.is_empty():
		return
	draw_circle(_center, 52.0, BACK)
	draw_arc(_center, 52.0, 0, TAU, 48, Color("486978"), 1.0, true)
	var marked := axis_at(pointer)
	for axis in axes:
		var p: Vector2 = axis.pixel
		var tint: Color = AXES[axis.index]
		var main: bool = axis.signum > 0
		if not main:
			tint = tint.darkened(0.42)
		draw_line(_center, p, tint, 2 if main else 1, true)
		draw_circle(p, 10.0 if main else 5.2, tint, true, -1, true)
		if main:
			draw_string(ThemeDB.fallback_font, p+Vector2(-10,5), "XYZ"[axis.index],
				HORIZONTAL_ALIGNMENT_CENTER, 20, FONT, UI.DARK)
		if axis == marked:
			draw_arc(p, 12.0, 0.0, TAU, 28, UI.TEXT, 1.6, true)


func _sockets() -> void:
	for marker in mounts:
		var tint := UI.SEA if marker.kind == "radial" else UI.SUN
		if marker.back:
			tint = tint.darkened(0.14)
		draw_line(marker.at, marker.pixel, UI.DARK, 3.2, true)
		draw_line(marker.at, marker.pixel, tint, 1.25, true)
		draw_circle(marker.at, 2.4, tint, true, -1, true)
		draw_circle(marker.pixel, 10.0, BACK, true, -1, true)
		draw_arc(marker.pixel, 9.0, 0, TAU, 24, tint, 1.5, true)
		for d in [Vector2(4,0), Vector2(0,4)]:
			draw_line(marker.pixel-d, marker.pixel+d, tint, 1.65, true)
	var near := mount_at(pointer)
	if not near.is_empty():
		_tag(near.id.capitalize(), near.pixel + Vector2(14,-35), UI.TEXT)


func _bar() -> void:
	if _scale <= 0.0 or not is_finite(_scale):
		return
	var decade := pow(10, floor(log(95.0 / _scale) / log(10)))
	var mark := 95.0 / (_scale * decade)
	var step := decade * (5.0 if mark >= 5 else (2.0 if mark >= 2 else 1.0))
	var base := Vector2(19,size.y-21)
	var end := base + Vector2.RIGHT * _scale*step
	var label := String.num(step, 3) + " m"
	if step < 1:
		label = String.num(step*100, 2) + " cm"
	draw_style_box(UI.box(BACK, 6), Rect2(base-Vector2(9,21), Vector2(end.x-base.x+83,32)))
	for p in [base, end]:
		draw_line(p, p+Vector2.UP*8.0, UI.TEXT, 1.6, true)
	draw_line(base, end, UI.TEXT, 1.6, true)
	draw_string(ThemeDB.fallback_font, end+Vector2(10,0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UI.TEXT)


func _draw() -> void:
	if not host or not host.rig:
		return
	_axes()
	_sockets()
	if host.options.get("labels", true):
		if host.rig.items.has(host.selected):
			var part := Catalog.get_part(host.rig.items[host.selected].part_id)
			if not part.is_empty():
				_tag("%02d    /    %s" % [host.selected, part.name], Vector2(12, 12), UI.SEA, 15)
		_bar()
	if host._hot and host.rig.items.has(host._hot):
		var title: String = Catalog.get_part(host.rig.items[host._hot].part_id).name
		_tag(title, pointer + Vector2(17,12), UI.TEXT)
