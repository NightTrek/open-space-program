extends RefCounted
## Target-relative orthographic coordinates. Retain scalar doubles through
## the dot products, scale change and clipping, then hand pixels to Godot.
const F = preload("res://core/rigid/frame.gd")
const CHANNELS := ["combined", "two_body", "forecast"]
var bounds: Rect2
var mode: String
var origin: Vector2
var scale_m := 0.0
var radius_m := 0.0
var radius_px := 0.0
var last_s := 0.0
var minimum_m := 0.0
var maximum_m := 0.0
var across := []
var up := []
var normal := []
var pixels: Array[Dictionary] = []
var _rows: Array


static func channel(point: Dictionary, key: String) -> Dictionary:
	return point if key == "combined" else point.get(key, {})


static func _unit(v: Array) -> Array:
	var largest := maxf(absf(v[0]), maxf(absf(v[1]), absf(v[2])))
	if largest <= 0.0 or not is_finite(largest):
		return []
	var scaled := [v[0]/largest, v[1]/largest, v[2]/largest]
	return F.scale(scaled, 1.0 / F.norm(scaled))


func _basis(point: Dictionary) -> void:
	up = _unit(point.relative_position_m)
	var speed := _unit(point.relative_velocity_mps)
	if not up:
		up = [0.0, 1.0, 0.0]
	normal = _unit(F.cross(up, speed)) if speed else []
	if not normal:
		# A stationary or purely radial encounter has no orbital pole.
		var reference := [1.0, 0.0, 0.0] if absf(up[0]) < absf(up[1]) else [0.0, 1.0, 0.0]
		normal = _unit(F.cross(up, reference))
	across = F.cross(normal, up)


func _init(points: Array, at: int, viewport_size: Vector2, style: String) -> void:
	_rows = points
	mode = style
	bounds = Rect2(Vector2(14, 15), viewport_size - Vector2(28, 30))
	var close: Dictionary = points[at]
	_basis(close)
	radius_m = close.target_radius_m
	last_s = points.back().elapsed_s
	if mode == "Height":
		bounds = Rect2(Vector2(108, 24), viewport_size - Vector2(138, 72))
		_height()
	else:
		_orthographic(close)


func _height() -> void:
	for point in _rows:
		for key in CHANNELS:
			var reading := channel(point, key)
			if reading:
				minimum_m = minf(minimum_m, reading.altitude_m)
				maximum_m = maxf(maximum_m, reading.altitude_m)
	for point in _rows:
		var x := bounds.position.x
		if last_s > 0.0:
			x += bounds.size.x * (point.elapsed_s / last_s)
		var row := {}
		for key in CHANNELS:
			var reading := channel(point, key)
			if reading:
				row[key] = [x, height_y(reading.altitude_m)]
		pixels.append(row)


func height_y(value: float) -> float:
	if maximum_m == minimum_m:
		return bounds.get_center().y
	return bounds.end.y - bounds.size.y * ((value - minimum_m) / (maximum_m - minimum_m))


func _orthographic(close: Dictionary) -> void:
	# Keep the entire sphere visible. In the close view the upper edge
	# also includes the measured closest reading. Keep both references
	# in view at the same instant, even when only one curve hits the body.
	var low_x := -radius_m
	var high_x := radius_m
	var low_y := -radius_m
	var high_y := maxf(radius_m, close.distance_m)
	var include_path := mode == "Path" or high_y == 0.0
	for point in _rows:
		var row := {}
		for key in CHANNELS:
			var reading := channel(point, key)
			if not reading:
				continue
			var x := F.dot(across, reading.relative_position_m)
			var y := F.dot(up, reading.relative_position_m)
			row[key] = [x, y]
			if include_path or is_same(point, close):
				low_x = minf(low_x, x)
				high_x = maxf(high_x, x)
				low_y = minf(low_y, y)
				high_y = maxf(high_y, y)
		pixels.append(row)
	var extent := bounds.size - Vector2(90, 62)
	scale_m = maxf((high_x - low_x) / extent.x, (high_y - low_y) / extent.y)
	origin = bounds.get_center()
	if scale_m > 0.0:
		origin.x -= (high_x + low_x) * 0.5 / scale_m
		origin.y += (high_y + low_y) * 0.5 / scale_m
		radius_px = radius_m / scale_m
	for row in pixels:
		for key in row:
			var p: Array = row[key]
			if scale_m > 0.0:
				p[0] = origin.x + p[0] / scale_m
				p[1] = origin.y - p[1] / scale_m
			else:
				row[key] = [origin.x, origin.y]


func position(index: int, key := "combined") -> Variant:
	if index < 0 or index >= pixels.size() or not pixels[index].has(key):
		return null
	var p: Array = pixels[index][key]
	if not is_finite(p[0]) or not is_finite(p[1]):
		return null
	if p[0] < bounds.position.x or p[0] > bounds.end.x or p[1] < bounds.position.y or p[1] > bounds.end.y:
		return null
	return Vector2(p[0], p[1])


## Clip the segment in parameter space. A close view can have samples
## many orders of magnitude outside the plot or gaps in the reference.
func segment(index: int, key: String) -> Array:
	if index < 1 or index >= pixels.size() or not pixels[index-1].has(key) or not pixels[index].has(key):
		return []
	var a: Array = pixels[index-1][key]
	var b: Array = pixels[index][key]
	var enter := 0.0
	var leave := 1.0
	for axis in 2:
		var delta: float = b[axis] - a[axis]
		if not is_finite(delta):
			return []
		if delta == 0.0:
			if a[axis] < bounds.position[axis] or a[axis] > bounds.end[axis]:
				return []
		else:
			var t0: float = (bounds.position[axis] - a[axis]) / delta
			var t1: float = (bounds.end[axis] - a[axis]) / delta
			enter = maxf(enter, minf(t0, t1))
			leave = minf(leave, maxf(t0, t1))
			if enter > leave:
				return []
	return [Vector2(lerpf(a[0], b[0], enter), lerpf(a[1], b[1], enter)),
		Vector2(lerpf(a[0], b[0], leave), lerpf(a[1], b[1], leave))]
