extends "res://client/studios/skin.gd"
## Turned parts use the radial envelope of the parent motor. Axial positions
## still run from 0 at the nozzle exit to 1 at the mount. Alpha selects the
## opaque surface finish in finish.gdshader, leaving the model in one batch.
const BORE := Color("624f45", 0.15)
const GRAPHITE := Color("454440", 0.30)
const JACKET := Color("918982", 0.45)
const LINER := Color("ae7650", 0.45)
const NICKEL := Color("a39e95", 0.60)
const INOX := Color("c2c3bf", 0.60)
const OXIDE := Color("5b5652", 0.60)
const BRONZE := Color("ad6636", 0.60)
const CARBON := Color("252729")
var _aspect: float


func prepare(p: Dictionary) -> void:
	super.prepare(p)
	_aspect = p.radius_m / size_m.y


# Radius, axial height and outward normal slope. Integrate a tangent that
# rolls out of the throat and straightens towards the exit. Normals follow
# the curve even between the closely spaced sections around the waist.
static func _contour(t: float, h: float, exit: float, throat: float, inner := false) -> Vector3:
	var decay := exp(-t / 0.034)
	var span := (exit - throat) / (1.8 * (1.0 - 0.034) - 0.73)
	var r := throat + span * (1.8 * (t - 0.034 * (1.0 - decay)) - 0.73 * t * t)
	var slope := span * (1.8 * (1.0 - decay) - 1.46 * t)
	if inner:
		r -= throat * 0.23 * (1.0 - smoothstep(0.0, 1.0, t)) + 0.012 * exit
		slope += throat * 1.38 * t * (1.0 - t)
	return Vector3(r, h * (1.0 - t), slope / h)


func _wall(a: Vector3, b: Vector3, u: float, v: float, color: Color, sides: int) -> void:
	var direction := 1.0 if a.y < b.y else -1.0
	var left := Vector3.BACK
	for i in sides:
		var s := float(i) / sides
		var t := float(i + 1) / sides
		var right := radial(TAU * t)
		var p := left * a.x + Vector3.UP * a.y
		var q := right * b.x + Vector3.UP * b.y
		var n := (left + Vector3.UP * a.z).normalized() * direction
		var m := (right + Vector3.UP * b.z).normalized() * direction
		_vertex(p, n, Vector2(s, u), color)
		_vertex(q, m, Vector2(t, v), color)
		_vertex(right * a.x + Vector3.UP * a.y, (right + Vector3.UP * a.z).normalized() * direction, Vector2(t, u), color)
		_vertex(p, n, Vector2(s, u), color)
		_vertex(left * b.x + Vector3.UP * b.y, (left + Vector3.UP * b.z).normalized() * direction, Vector2(s, v), color)
		_vertex(q, m, Vector2(t, v), color)
		left = right


# A rolled reinforcing hoop follows the nozzle taper. Its lower edge sits
# inside the outer jacket, avoiding an open seam when viewed up the bell.
func _hoop(point: Vector3, width: float, rise: float, tint: Color, sides: int) -> void:
	var half := width * _aspect * 0.5
	var change := half * point.z
	var r := point.x
	var y := point.y
	profile([[y - half, r + change - 0.003], [y - half * 0.55, r + change * 0.55 + rise, tint],
		[y + half * 0.55, r - change * 0.55 + rise, tint], [y + half, r - change - 0.003, tint]], sides)


func _bell(height: float, mouth: float, throat: float, metal := JACKET, extended := false, sides := 64) -> void:
	var h := height * 0.87
	var exit := mouth * 0.991
	var steps := [0.0, 0.009, 0.021, 0.036, 0.054, 0.078, 0.11, 0.16, 0.22, 0.28, 0.34,
		0.4, 0.46, 0.52, 0.58, 0.64, 0.7, 0.76, 0.82, 0.88, 0.94, 1.0]
	var outer := _contour(0.0, h, exit, throat)
	var inner := _contour(0.0, h, exit, throat, true)
	var chamber := throat * 1.5
	# Converging wall and the shadowed injector end, recessed above the throat.
	profile([[height, 0.0], [height, chamber * 0.84, Color("0d0e0e")],
		[lerpf(h, height, 0.72), chamber * 0.84, Color("1d1918")],
		[lerpf(h, height, 0.18), inner.x * 1.06, Color("2c201d")], [h, inner.x, Color("201a17")]], sides)
	profile([[h, throat], [lerpf(h, height, 0.2), throat * 1.04, metal],
		[lerpf(h, height, 0.8), chamber, metal], [height, chamber, NICKEL]], sides)
	for i in range(1, steps.size()):
		var t: float = steps[i]
		var last: float = steps[i - 1]
		var outside := _contour(t, h, exit, throat)
		var inside := _contour(t, h, exit, throat, true)
		_wall(outside, outer, t, last, GRAPHITE if extended and last >= 0.46 else metal, sides)
		_wall(inner, inside, last, t, BORE, sides)
		outer = outside
		inner = inside
	profile([[0.0, inner.x], [0.0, mouth, INOX], [h * 0.009, mouth, OXIDE],
		[h * 0.017, _contour(0.983, h, exit, throat).x - 0.002, NICKEL]], sides)
	if extended:
		_hoop(_contour(0.46, h, exit, throat), 0.055, 0.023, NICKEL, sides)
		_hoop(_contour(0.51, h, exit, throat), 0.019, 0.011, INOX, sides)
		_hoop(_contour(0.92, h, exit, throat), 0.018, 0.006, OXIDE, sides)
	elif part.shape != "thruster":
		for t in [0.21, 0.28, 0.36, 0.46, 0.58, 0.72, 0.89]:
			_hoop(_contour(t, h, exit, throat), 0.018, 0.009, NICKEL, sides)


# On a shared straight the adjoining bends need R * (tan(a/2) + tan(b/2))
# of room. Keep one bend radius and a short straight between elbows.
static func _bend_radius(route: PackedVector3Array, radius: float) -> float:
	var bend := radius * 2.4
	var previous := 0.0
	for i in range(1, route.size()):
		var incoming := route[i] - route[i - 1]
		var turn := incoming.angle_to(route[i + 1] - route[i]) if i + 1 < route.size() else 0.0
		var trim := tan(turn * 0.5)
		if previous + trim > 0.0:
			bend = minf(bend, 0.92 * incoming.length() / (previous + trim))
		previous = trim
	return bend


# Tangent circular elbows in physical space. Transport the tube frame
# with the exact arc tangents so the inner wall stays on the inside.
func _pipe(points: Array, radius: float, tint: Color, sides := 12) -> void:
	var stretch := Vector3(1.0, _aspect, 1.0)
	var route := PackedVector3Array()
	for p in points:
		route.append(p / stretch)
	var bend := _bend_radius(route, radius)
	var path := PackedVector3Array([route[0]])
	var axes := PackedVector3Array([route[0].direction_to(route[1])])
	for i in range(1, route.size() - 1):
		var incoming := route[i - 1].direction_to(route[i])
		var outgoing := route[i].direction_to(route[i + 1])
		var turn := incoming.angle_to(outgoing)
		var steps := ceili(turn / (PI / 12.0))
		if steps == 0:
			continue
		var axle := incoming.cross(outgoing).normalized()
		var entry := route[i] - incoming * bend * tan(turn * 0.5)
		var center := entry + axle.cross(incoming) * bend
		for j in steps + 1:
			var tangent := incoming.rotated(axle, turn * j / steps)
			path.append(center - axle.cross(tangent) * bend)
			axes.append(tangent)
	path.append(route[-1])
	axes.append(route[-2].direction_to(route[-1]))
	var last := PackedVector3Array()
	var normals := PackedVector3Array()
	var north := Vector3.UP if absf(axes[0].y) < 0.9 else Vector3.RIGHT
	for i in path.size():
		var axis := axes[i]
		if i > 0:
			north = Quaternion(axes[i - 1], axis) * north
		var east := axis.cross(north).normalized()
		north = east.cross(axis)
		var section := PackedVector3Array()
		var outward := PackedVector3Array()
		for j in sides:
			var angle := TAU * j / sides
			var n := cos(angle) * north + sin(angle) * east
			section.append((path[i] + radius * n) * stretch)
			outward.append((n / stretch).normalized())
		if last:
			for j in sides:
				var k := (j + 1) % sides
				_vertex(last[j], normals[j], Vector2.ZERO, tint)
				_vertex(section[k], outward[k], Vector2.ZERO, tint)
				_vertex(last[k], normals[k], Vector2.ZERO, tint)
				_vertex(last[j], normals[j], Vector2.ZERO, tint)
				_vertex(section[j], outward[j], Vector2.ZERO, tint)
				_vertex(section[k], outward[k], Vector2.ZERO, tint)
		last = section
		normals = outward


# Match the pipe's circular section in physical space. Bearing caps are
# radial, but a coolant coupling faces along the normal of a tapered bell.
func _cover(start: Vector3, axis: Vector3, radius: float, depth: float, tint: Color, sides := 24) -> void:
	var center := start + axis * depth
	_pipe([start, center], radius, tint, sides)
	var stretch := Vector3(1.0, _aspect, 1.0)
	var normal := (axis / stretch).normalized()
	var across := normal.cross(Vector3.UP).normalized() * radius
	var up := across.cross(normal) * stretch
	var point := center + up
	for i in sides:
		var theta := TAU * (i + 1) / sides
		var next := center + up * cos(theta) + across * sin(theta)
		triangle(center, point, next, tint)
		point = next


func _flange(center: Vector3, y: float, r: float, thickness: float, tint: Color, bolts := 0, bore := 0.0) -> void:
	var h := thickness * _aspect
	var low := y - h * 0.5
	var high := y + h * 0.5
	ring(low, bore, low, r, tint, center, 32)
	ring(low, r, high, r, tint, center, 32)
	ring(high, r, high, bore, tint, center, 32)
	for i in bolts:
		var pos := center + radial(i * TAU / bolts) * r * 0.87
		drum(y - h * 0.85, h * 1.7, minf(thickness * 0.55, r * 0.08), INOX, pos, 6)


# An open thrust frame transfers load to the mounting flange. Hydraulic
# rams run in two transverse planes, separate from the fluid circuits.
func _frame(h: float, chamber: float) -> void:
	profile([[0.936, 0.79], [0.936, 0.982, OXIDE], [0.942, 0.992, NICKEL],
		[0.95, 0.992, INOX], [0.95, 0.966, OXIDE], [0.984, 0.966, NICKEL],
		[0.986, 1.0, INOX], [1.0, 1.0, NICKEL], [1.0, 0.97, INOX], [0.989, 0.965, OXIDE],
		[0.989, 0.854, NICKEL], [1.0, 0.847, OXIDE], [1.0, 0.79, INOX], [0.936, 0.79, OXIDE]], 96)
	for i in 24:
		var theta := TAU * i / 24
		var pos := radial(theta) * 0.927
		drum(0.923, 0.014, 0.024, NICKEL, pos, 6)
		drum(0.988, 0.005, 0.031, OXIDE, pos, 12)
		drum(0.993, 0.007, 0.022, INOX, pos, 6)
		detail(theta, 0.967, 0.974, Vector3(0.042, 0.032, 0.028), OXIDE)
	for i in 4:
		var theta := i * PI * 0.5 + 0.13
		var foot := radial(theta) * 0.884 + Vector3.UP * 0.947
		var neck := radial(theta) * 0.097 + Vector3.UP * 0.884
		for side in [-1, 1]:
			var end := radial(theta + side * 0.51) * 0.256 + Vector3.UP * 0.884
			_pipe([foot, end], 0.041, OXIDE)
		_pipe([foot + Vector3.UP * 0.018, neck + Vector3.UP * 0.061], 0.039, NICKEL)
		_pipe([foot, foot + Vector3.UP * 0.04], 0.074, INOX)
		var pin := radial(theta) * (chamber + 0.018) + Vector3.UP * (h + 0.013)
		var socket := foot.lerp(pin, 0.62)
		_pipe([foot, pin], 0.022, INOX)
		_pipe([foot, socket], 0.049, NICKEL)
		_pipe([foot.lerp(pin, 0.49), socket], 0.058, OXIDE)
		_pipe([foot.lerp(pin, 0.54), foot.lerp(pin, 0.57)], 0.061, INOX)
		detail(theta, pin.y, chamber, Vector3(0.126, 0.038, 0.12), OXIDE)
		# External hydraulic line and rod eye.
		var side := radial(theta + PI * 0.5)
		_pipe([foot, foot.lerp(pin, 0.18) + side * 0.065, socket + side * 0.065, socket], 0.009, BRONZE, 8)
		_pipe([pin - side * 0.084, pin + side * 0.084], 0.032, NICKEL)
	drum(0.875, 0.096, 0.155, OXIDE)
	drum(0.966, 0.011, 0.128, NICKEL)
	drum(0.977, 0.012, 0.071, INOX, Vector3.ZERO, 6)
	_flange(Vector3.ZERO, 0.89, 0.31, 0.05, NICKEL, 12)


func _chamber(h: float, chamber: float, copper: bool) -> void:
	profile([[h, chamber], [0.783, chamber, OXIDE], [0.803, chamber * 1.12, NICKEL],
		[0.85, chamber * 1.12, OXIDE], [0.874, chamber * 0.84, INOX],
		[0.89, chamber * 0.84, NICKEL]], 64)
	_flange(Vector3.ZERO, h + 0.019, chamber + 0.044, 0.035, NICKEL, 16)
	_flange(Vector3.ZERO, 0.813, chamber * 1.27, 0.045, NICKEL, 18)
	_flange(Vector3.ZERO, 0.852, chamber * 1.19, 0.025, INOX)
	for i in 16:
		var pipe := radial(TAU * i / 16) * chamber
		drum(h + 0.014, 0.792 - h, 0.012, BRONZE if copper else NICKEL, pipe, 8)
