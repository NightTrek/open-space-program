extends "res://client/flight_art/geometry.gd"
## Closed elliptical shells with longitudinal stripes and smoothly rounded sides.
## +Z runs from nose to stern. Sections give station z, half-width, half-height, center y.

const YELLOW := Color("ffac19")
const AMBER := Color("fc7119")
const INK := Color("103149")
const TRIM := Color("166675")
const CREAM := Color("f5f2de")
const WINDOW := Color("145075")
const CYAN := Color("7cffff")
const RUBBER := Color("111923")


static func contour(s: Vector4, angle: float, lift := 0.0) -> Vector3:
	return Vector3(sin(angle) * (s.y + lift), cos(angle) * (s.z + lift) + s.w, s.x)


func loft(sections: Array, panels: Array, origin := Vector3.ZERO, sides := 24) -> void:
	for i in sections.size() - 1:
		var s: Vector4 = sections[i]
		var t: Vector4 = sections[i + 1]
		for j in sides:
			var a := TAU * j / sides
			var b := TAU * (j + 1) / sides
			var p := contour(s, a) + origin
			var q := contour(t, a) + origin
			var r := contour(t, b) + origin
			var u := contour(s, b) + origin
			# Tangents keep a rounded profile around the circumference while
			# the change of slope at each longitudinal station remains visible.
			var tangent_a := Vector3(cos(a) * (s.y + t.y), -sin(a) * (s.z + t.z), 0)
			var tangent_b := Vector3(cos(b) * (s.y + t.y), -sin(b) * (s.z + t.z), 0)
			var na := (q - p).cross(tangent_a).normalized()
			var nb := (r - u).cross(tangent_b).normalized()
			var tint: Color = panels[i]
			if s.y > 0:
				_vertex(p, na, Vector2.ZERO, tint)
				_vertex(u, nb, Vector2.ONE, tint)
				_vertex(r, nb, Vector2.RIGHT, tint)
			if t.y > 0:
				_vertex(p, na, Vector2.ZERO, tint)
				_vertex(r, nb, Vector2.ONE, tint)
				_vertex(q, na, Vector2.DOWN, tint)


func patch(s: Vector4, t: Vector4, start: float, end: float,
		color: Color, lift := 0.012, count := 12) -> void:
	for j in count:
		var a := lerpf(start, end, float(j) / count)
		var b := lerpf(start, end, float(j + 1) / count)
		quad(contour(s, a, lift), contour(t, a, lift), contour(t, b, lift), contour(s, b, lift), color)


# Extrude a polygon in local (Z, Y) space to make wing panels / hinged surfaces.
func span(x0: float, x1: float, section: Array, finish_section: Array, colors: Array) -> void:
	var a: Array[Vector3] = []
	var b: Array[Vector3] = []
	var ca := Vector3.ZERO
	var cb := Vector3.ZERO
	for i in section.size():
		a.append(Vector3(x0, section[i].y, section[i].x))
		b.append(Vector3(x1, finish_section[i].y, finish_section[i].x))
		ca += a[i]
		cb += b[i]
	ca /= a.size()
	cb /= b.size()
	for i in section.size():
		var j := (i + 1) % section.size()
		quad(a[i], a[j], b[j], b[i], colors[i])
		quad(ca, a[j], a[i], ca, colors[i])
		quad(cb, b[i], b[j], cb, colors[i])


func airfoil(x0: float, x1: float, y0: float, y1: float,
		front0: float, front1: float, aft: float, paint: Color, edge: Color) -> void:
	var sections := []
	for p in [Vector2(front0, y0), Vector2(front1, y1)]:
		var nose: float = p.x
		var h: float = (aft - nose) * 0.086
		var y: float = p.y
		sections.append([Vector2(nose, y), Vector2(nose + h, y + h * 0.78),
			Vector2(lerpf(nose, aft, 0.36), y + h), Vector2(aft, y + 0.046),
			Vector2(aft, y - 0.046), Vector2(nose + h, y - h * 0.62)])
	span(x0, x1, sections[0], sections[1], [edge, paint, paint, INK, CREAM, edge])


func flap(length: float, chord: float, color: Color) -> void:
	var shape := [Vector2(0, 0.044), Vector2(chord, -0.01), Vector2(chord, -0.045), Vector2(0, -0.044)]
	span(0, length, shape, shape, [color, INK, CREAM, STEEL])
	for f in [0.14, 0.83]:
		box(Vector3(length * f, -0.048, 0.045), Vector3(0.08, 0.056, 0.18), INK)
