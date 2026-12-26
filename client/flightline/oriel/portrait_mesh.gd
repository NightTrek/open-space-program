extends RefCounted
## Indexed hardware in bench millimetres. +Z points out of each local face.
## UV holds the finish ID and the aperture coordinates use UV2.
const FACE := Vector3.BACK
const UP := Basis(Vector3.RIGHT, -PI / 2.0)
const SIDE := Basis(Vector3.UP, PI / 2.0)
const PAINT := 0
const METAL := 1
const BLACK := 2
const LAMP := 3
const GLASS := 4
const FINDER := 5
const BRONZE := 6
const BENCH := 7
const KNURL := 8
const INK := Color("0d1924")
const RUBBER := Color("16222a")
const GRAPHITE := Color("273947")
const BLUE := Color("134957")
const TEAL := Color("1d8283")
const IVORY := Color("e3dac8")
const STEEL := Color("8ba3af")
const RIM := Color("c9d3d5")
const GOLD := Color("cf893f")
const BRASS := Color("f5bd63")
const ORANGE := Color("de6520")
const MINT := Color("77ffe5")
var frame := Transform3D.IDENTITY
var _points := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _uv := PackedVector2Array()
var _aperture := PackedVector2Array()
var _indices := PackedInt32Array()


func build(label: String, finish: Material) -> MeshInstance3D:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_TEX_UV] = _uv
	arrays[Mesh.ARRAY_TEX_UV2] = _aperture
	arrays[Mesh.ARRAY_INDEX] = _indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var result := MeshInstance3D.new()
	result.name = label
	result.mesh = mesh
	result.material_override = finish
	return result


func _vertex(p: Vector3, n: Vector3, paint: Color, finish: int, uv := Vector2.ZERO) -> void:
	_points.append(frame * p)
	_normals.append(frame.basis * n)
	_colors.append(paint)
	_uv.append(Vector2(finish, 0.0))
	_aperture.append(uv)


func _tri(a: int, b: int, c: int) -> void:
	_indices.append(a)
	_indices.append(c)
	_indices.append(b)


func _strip(start: int, sides: int, low := true, high := true) -> void:
	for i in sides:
		var a := start + i
		var b := start + ((i + 1) % sides)
		if low:
			_tri(a, b, b + sides)
		if high:
			_tri(a, b + sides, a + sides)


func _cap(start: int, sides: int, front: bool) -> void:
	for i in range(1, sides - 1):
		if front:
			_tri(start, start + i, start + i + 1)
		else:
			_tri(start, start + i + 1, start + i)


## Convex bezel, rolled edges and milled corners. Each corner has the
## same normals where its fillet joins the straight wall.
func shell(at: Vector3, size: Vector3, radius: float, edge: float, paint: Color, finish := PAINT, steps := 5) -> void:
	var r := minf(radius, minf(size.x, size.y) * 0.5)
	var bevel := minf(edge, minf(r * 0.95, size.z * 0.495))
	var depth := size.z * 0.5
	var inset := Vector3(size.x * 0.5 - r, size.y * 0.5 - r, 0)
	var corners := PackedVector3Array()
	var normals := PackedVector3Array()
	for i in 4:
		var quarter := PI * 0.5 * i
		var centre := at + Vector3(cos(quarter + PI / 4), sin(quarter + PI / 4), 0).sign() * inset
		for j in steps + 1:
			var angle := quarter + PI * 0.5 * j / steps
			corners.append(centre)
			normals.append(Vector3(cos(angle), sin(angle), 0))
	var sides := corners.size()
	var layers := 3 if steps > 2 else 1
	for signum in [-1, 1]:
		for i in layers + 1:
			var a := (float(i) / layers - 1.0 if signum < 0 else float(i) / layers) * PI * 0.5
			var start := _points.size()
			var z: float = signum * (depth - bevel) + sin(a) * bevel
			for j in sides:
				var p := corners[j] + normals[j] * (r - bevel + bevel * cos(a)) + FACE * z
				_vertex(p, normals[j] * cos(a) + FACE * sin(a), paint, finish)
			if signum < 0 and not i:
				_cap(start, sides, false)
			else:
				_strip(start - sides, sides)
			if signum > 0 and i == layers:
				_cap(start, sides, true)


## The radial cross section travels from the back toward the viewer,
## then inward across the front. Use split normals for machined facets.
func turn(at: Vector3, profile: Array, paint: Color, finish := METAL, sides := 40) -> void:
	var circle := PackedVector3Array()
	for i in sides:
		circle.append(Vector3(cos(TAU * i / sides), sin(TAU * i / sides), 0))
	for j in range(1, profile.size()):
		var low: Vector2 = profile[j - 1]
		var high: Vector2 = profile[j]
		var d := (high - low).normalized()
		var start := _points.size()
		if low.y == high.y and (low.x == 0.0 or high.x == 0.0):
			# One edge loop closes a machined end face. Avoid a second
			# ring of coincident vertices at the spindle axis.
			for ray in circle:
				var r := ray * maxf(low.x, high.x)
				_vertex(at + r + FACE * high.y, -FACE * d.x, paint, finish, Vector2(r.x, r.y))
			_cap(start, sides, high.x == 0.0)
			continue
		for q in [low, high]:
			for ray in circle:
				var offset: Vector3 = ray * q.x + FACE * q.y
				_vertex(at + offset, ray * d.y - FACE * d.x, paint, finish, Vector2(offset.x, offset.y))
		_strip(start, sides, low.x > 0, high.x > 0)


func rim(at: Vector3, radius: float, depth: float, paint: Color, finish := METAL,
		bevel := 0.8, bore := 0.0, sides := 40) -> void:
	var b := minf(bevel, minf((radius - bore) * 0.45, depth * 0.45))
	var profile := [Vector2(bore, 0.0), Vector2(radius - b, 0.0), Vector2(radius, b),
		Vector2(radius, depth - b), Vector2(radius - b, depth)]
	if bore:
		profile.append_array([Vector2(bore + b, depth), Vector2(bore, depth - b), Vector2(bore, 0.0)])
	else:
		profile.append(Vector2(0, depth))
	turn(at, profile, paint, finish, sides)


func bolt(at: Vector3, r := 2.6) -> void:
	rim(at, r, 1.15, STEEL, METAL, 0.33, 0.0, 12)
	turn(at + FACE * 1.2, [Vector2(r * 0.5, 0), Vector2(0, 0)], INK, BLACK, 6)


func stud(at: Vector3, size: Vector3, paint: Color, finish := METAL, basis := Basis.IDENTITY) -> void:
	var axes := [basis.x, basis.y, basis.z]
	for i in 3:
		var n: Vector3 = axes[i]
		var u: Vector3 = axes[(i + 1) % 3] * size[(i + 1) % 3] * 0.5
		var v: Vector3 = axes[(i + 2) % 3] * size[(i + 2) % 3] * 0.5
		for side in [-1, 1]:
			var p: Vector3 = at + n * (size[i] * 0.5 * side)
			var start := _points.size()
			for q in [-u - v, u - v, u + v, -u + v]:
				_vertex(p + q, n * side, paint, finish)
			_cap(start, 4, side > 0)


func cable(a: Vector3, b: Vector3, c: Vector3, d: Vector3, radius: float, paint: Color, finish := BLACK) -> void:
	var across := Vector3.RIGHT if absf((b - a).normalized().x) < 0.8 else Vector3.UP
	for i in 21:
		var t := i / 20.0
		var at := a.bezier_interpolate(b, c, d, t)
		var axis := a.bezier_derivative(b, c, d, t).normalized()
		var tall := axis.cross(across).normalized()
		across = tall.cross(axis)
		var start := _points.size()
		for j in 10:
			var n := across * cos(TAU * j / 10) + tall * sin(TAU * j / 10)
			_vertex(at + n * radius, n, paint, finish)
		if i:
			_strip(start - 10, 10)


## Sculpt an optical blank as a spherical segment. UV2 is the unit-radius
## aperture so the coating and iris stay centred for every viewing angle.
func objective(at: Vector3, radius: float, sag: float, finish: int) -> void:
	var sphere := (radius * radius + sag * sag) / (2 * sag)
	var sides := 64
	for j in 13:
		var r := radius * (1.0 - j / 12.0)
		var z := sqrt(sphere * sphere - r * r)
		var start := _points.size()
		for i in sides:
			var uv := Vector2(cos(TAU * i / sides), sin(TAU * i / sides)) * (r / radius)
			var n := Vector3(uv.x * radius, uv.y * radius, z)
			_vertex(at + n - FACE * (sphere - sag), n / sphere, Color.WHITE, finish, uv)
		if j:
			_strip(start - sides, sides, true, j < 12)
