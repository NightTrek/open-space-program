extends RefCounted
## Batch revolved profiles and extrusions. Coordinates are in millimetres.
var vertices := PackedVector3Array()
var normals := PackedVector3Array()
var colors := PackedColorArray()
var finish := Color.WHITE
var start := 0.0
var sweep := TAU


func _point(p: Vector3, n: Vector3) -> void:
	vertices.append(p * 0.001)
	normals.append(n)
	colors.append(finish)


func _face(a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3) -> void:
	var side := (b - a).cross(c - a).dot(na)
	if is_zero_approx(side):
		return
	_point(a, na)
	if side < 0.0:
		_point(b, nb)
		_point(c, nc)
	else:
		_point(c, nc)
		_point(b, nb)


func _cap(profile: PackedVector2Array, plane: Transform3D, normal: Vector3) -> void:
	var indices := Geometry2D.triangulate_polygon(profile)
	for i in range(0, indices.size(), 3):
		var points := []
		for j in 3:
			var p := profile[indices[i + j]]
			points.append(plane * Vector3(p.x, p.y, 0))
		_face(points[0], points[1], points[2], normal, normal, normal)


# Profile winding is counterclockwise in its local XY plane.
func _band(profile: PackedVector2Array, left: Transform3D, right: Transform3D) -> void:
	for i in profile.size():
		var p := profile[i - 1]
		var q := profile[i]
		var n := Vector3(q.y - p.y, p.x - q.x, 0).normalized()
		var a := Vector3(p.x, p.y, 0)
		var b := Vector3(q.x, q.y, 0)
		var na := left.basis * n
		var nb := right.basis * n
		_face(left * a, left * b, right * b, na, na, nb)
		_face(left * a, right * b, right * a, na, nb, nb)


func turn(profile: PackedVector2Array, color: Color, from: float, angle: float,
		steps: int, frame := Transform3D.IDENTITY, section := Color.TRANSPARENT) -> void:
	finish = color
	var low := frame * Transform3D(Basis(Vector3.UP, -from), Vector3.ZERO)
	var last := low
	for i in range(1, steps + 1):
		var high := frame * Transform3D(Basis(Vector3.UP, -from - angle * i / steps), Vector3.ZERO)
		_band(profile, last, high)
		last = high
	if angle < TAU - 0.00001:
		if section.a:
			finish = section
		_cap(profile, low, -low.basis.z)
		_cap(profile, last, last.basis.z)


func ring(profile: PackedVector2Array, color: Color, section := Color.TRANSPARENT) -> void:
	turn(profile, color, start, sweep, roundi(sweep * 144 / TAU), Transform3D.IDENTITY, section)


func plate(profile: PackedVector2Array, width: float, color: Color, frame := Transform3D.IDENTITY) -> void:
	finish = color
	var a := frame.translated_local(Vector3.FORWARD * width * 0.5)
	var b := frame.translated_local(Vector3.BACK * width * 0.5)
	_band(profile, a, b)
	_cap(profile, a, -a.basis.z)
	_cap(profile, b, b.basis.z)


func band(r0: float, r1: float, y0: float, y1: float, color: Color,
		section := Color.TRANSPARENT) -> void:
	ring([Vector2(r0,y0), Vector2(r1,y0), Vector2(r1,y1), Vector2(r0,y1)], color, section)


func block(frame: Transform3D, center: Vector3, size: Vector3, color: Color) -> void:
	var a := size.x * 0.5
	var b := size.y * 0.5
	plate([Vector2(-a,-b), Vector2(a,-b), Vector2(a,b), Vector2(-a,b)], size.z,
		color, frame.translated_local(center))


func boss(frame: Transform3D, radius: float, height: float, color: Color, sides := 12) -> void:
	turn([Vector2.ZERO, Vector2(radius,0), Vector2(radius,height), Vector2(0,height)],
		color, 0.0, TAU, sides, frame)


func socket(frame: Transform3D, size: float) -> void:
	boss(frame, size, 2.5, Color("172934"))
	boss(frame.translated_local(Vector3.UP * 2.5), size * 0.74, 5.0, Color("c4d6d7"), 6)
	boss(frame.translated_local(Vector3.UP * 7.5), size * 0.37, 0.3, Color("253945"), 6)


func mesh() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return result
