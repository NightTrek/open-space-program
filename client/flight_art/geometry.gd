extends RefCounted
## Batch a rigid assembly into one vertex-painted mesh. Local +Y is the vehicle nose.

const TUBE := 48
const STEEL := Color("778697")
const METAL := Color("9ba5a8")
const GASKET := Color("182330")
const DARK := Color("263949")
const WHITE := Color("eeeadd")
const ORANGE := Color("e45b2a")
const GOLD := Color("f5ad45")
const AQUA := Color("1da3a8")
const GLASS := Color("08263a")
const LAMP := Color("7cffff")
const RED := Color("ff5230")

var _mesh := SurfaceTool.new()


func _init() -> void:
	_mesh.begin(Mesh.PRIMITIVE_TRIANGLES)


func finish(id: String, mat: Material) -> MeshInstance3D:
	var result := MeshInstance3D.new()
	result.name = id
	result.mesh = _mesh.commit()
	result.material_override = mat
	return result


static func radial(angle: float) -> Vector3:
	return Vector3(sin(angle), 0, cos(angle))


func _vertex(pos: Vector3, normal: Vector3, uv: Vector2, color: Color) -> void:
	_mesh.set_color(color)
	_mesh.set_normal(normal)
	_mesh.set_uv(uv)
	_mesh.add_vertex(pos)


# Faces are specified counter-clockwise from outside. Godot draws clockwise fronts.
func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	var n := (b - a).cross(c - a).normalized()
	_vertex(a, n, Vector2.ZERO, color)
	_vertex(c, n, Vector2.ONE, color)
	_vertex(b, n, Vector2.RIGHT, color)
	_vertex(a, n, Vector2.ZERO, color)
	_vertex(d, n, Vector2.DOWN, color)
	_vertex(c, n, Vector2.ONE, color)


func box(center: Vector3, dimensions: Vector3, color: Color, basis := Basis.IDENTITY) -> void:
	var half := dimensions * 0.5
	var axes := [basis.x * half.x, basis.y * half.y, basis.z * half.z]
	for i in 3:
		var u: Vector3 = axes[(i + 1) % 3]
		var v: Vector3 = axes[(i + 2) % 3]
		var front: Vector3 = center + axes[i]
		var back: Vector3 = center - axes[i]
		quad(front - u - v, front + u - v, front + u + v, front - u + v, color)
		quad(back + u - v, back - u - v, back - u + v, back + u + v, color)


func strut(a: Vector3, b: Vector3, width: float, color: Color) -> void:
	var axis := (b - a).normalized()
	var ref := Vector3.RIGHT if absf(axis.y) > 0.9 else Vector3.UP
	var x := axis.cross(ref).normalized()
	box((a + b) / 2, Vector3(width, a.distance_to(b), width), color, Basis(x, axis, x.cross(axis)))


# A single ring on a lathe, optionally cone-shaped or a flat closure.
func ring(bottom: float, r0: float, top: float, r1: float, color: Color,
		origin := Vector3.ZERO, sides := TUBE, start := 0.0, sweep := TAU) -> void:
	var v := Vector2(top - bottom, r0 - r1).normalized()
	var direction := radial(start)
	var normal := direction * v.x + Vector3.UP * v.y
	var low := origin + direction * r0 + Vector3.UP * bottom
	var high := origin + direction * r1 + Vector3.UP * top
	for i in sides:
		var u0 := float(i) / sides
		var u1 := float(i + 1) / sides
		var d := radial(start + sweep * u1)
		var n := d * v.x + Vector3.UP * v.y
		var low_b := origin + d * r0 + Vector3.UP * bottom
		var high_b := origin + d * r1 + Vector3.UP * top
		if r0 > 0:
			_vertex(low, normal, Vector2(u0, 0), color)
			_vertex(high_b, n, Vector2(u1, 1), color)
			_vertex(low_b, n, Vector2(u1, 0), color)
		if r1 > 0:
			_vertex(low, normal, Vector2(u0, 0), color)
			_vertex(high, normal, Vector2(u0, 1), color)
			_vertex(high_b, n, Vector2(u1, 1), color)
		low = low_b
		high = high_b
		normal = n


func drum(y: float, h: float, r: float, color: Color, origin := Vector3.ZERO, sides := TUBE) -> void:
	ring(y, 0, y, r, color, origin, sides)
	ring(y, r, y + h, r, color, origin, sides)
	ring(y + h, r, y + h, 0, color, origin, sides)


func band(y: float, height: float, radius: float, color: Color) -> void:
	ring(y, radius, y + height, radius, color)


func detail(angle: float, y: float, radius: float, dimensions: Vector3, color: Color) -> void:
	box(radial(angle) * radius + Vector3.UP * y, dimensions, color, Basis(Vector3.UP, angle))
