extends "res://client/flight_art/geometry.gd"
## Shared lathe tools for the two studios and flight. Recipes use unit height
## and a unit radial envelope. Bake dimensions once, including normal scale,
## so a reusable mesh instance needs only the physical part's rigid transform.

const INK := Color("102132")
const NAVY := Color("18354b")
const ICE := Color("eff6f2")
const HONEY := Color("ea982d")
const BRASS := Color("cc7b41")
const COPPER := Color("ae5026")
const TITANIUM := Color("788391")
const SHINE := Color("c8d3d5")
const BLUE := Color("206b8e")
const TEAL := Color("128d91")
const TYRE := Color("15212d")
const SIGNAL := Color("ec4921")
const PORT := Color("e25444")
const STARBOARD := Color("64f1bc")

var part: Dictionary
var size_m: Vector3
var shell: Color
var trim: Color
var paint: Color


func prepare(p: Dictionary) -> void:
	part = p
	size_m = p.size_m
	shell = p.finish
	trim = p.accent
	paint = {"kerolox": ORANGE, "methalox": TEAL, "hydrolox": BLUE, "solid": HONEY,
		"mono": COPPER, "jet": BLUE}.get(p.propellant, trim)


func bake() -> ArrayMesh:
	# A final fit includes any raised screws, joints, or instrument housings.
	# Always return the catalogued extents with the origin at the centre.
	var raw := _mesh.commit()
	var bounds := raw.get_aabb()
	var scale := size_m / bounds.size
	var center := bounds.get_center()
	var arrays := raw.surface_get_arrays(0)
	var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	for i in positions.size():
		positions[i] = (positions[i] - center) * scale
		normals[i] = (normals[i] / scale).normalized()
	arrays[Mesh.ARRAY_VERTEX] = positions
	arrays[Mesh.ARRAY_NORMAL] = normals
	var model := ArrayMesh.new()
	model.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	model.resource_name = part.id
	return model


func tube(a: float, b: float, outer: float, inner: float, tint: Color, sides := 32) -> void:
	ring(a, inner, a, outer, tint, Vector3.ZERO, sides)
	ring(a, outer, b, outer, tint, Vector3.ZERO, sides)
	ring(b, outer, b, inner, tint, Vector3.ZERO, sides)
	ring(b, inner, a, inner, DARK, Vector3.ZERO, sides)


# One continuous surface, from bottom to top. Each row gives the height,
# radius and the finish of the segment that ends at this row.
func profile(rows: Array, sides := 32) -> void:
	for i in range(1, rows.size()):
		var low: Array = rows[i - 1]
		var high: Array = rows[i]
		ring(low[0], low[1], high[0], high[1], high[2], Vector3.ZERO, sides)


func studs(y: float, r: float, n: int, w: float, color: Color) -> void:
	for i in n:
		detail(i * TAU / n, y, r, Vector3(w, w * 0.435, w * 0.35), color)


func seam(y: float, r: float, color: Color, w := 0.01) -> void:
	band(y - w * 0.5, w, r, color)


func arc(a: float, b: float, r1: float, r2: float, angle: float, width: float, tint: Color, sides := 6) -> void:
	ring(a, r1, b, r2, tint, Vector3.ZERO, sides, angle - width * 0.5, width)


func triangle(a: Vector3, b: Vector3, c: Vector3, tint: Color) -> void:
	var normal := (b - a).cross(c - a).normalized()
	_vertex(a, normal, Vector2.ZERO, tint)
	_vertex(c, normal, Vector2.ONE, tint)
	_vertex(b, normal, Vector2.RIGHT, tint)


func rim_face(center: Vector3, axis: Vector3, radius: float, half: float, tint: Color, count := 20) -> void:
	var ref := Vector3.RIGHT if absf(axis.y) > 0.9 else Vector3.UP
	var cross := axis.cross(ref).normalized()
	var up := cross.cross(axis).normalized()
	var a := center - axis * half
	var b := center + axis * half
	for i in count:
		var t := i * TAU / count
		var u := (i + 1) * TAU / count
		var l := radius * (cos(t) * up + sin(t) * cross)
		var r := radius * (cos(u) * up + sin(u) * cross)
		triangle(b, b + l, b + r, tint)
		triangle(a, a + r, a + l, tint)
		quad(a + l, a + r, b + r, b + l, tint)
