extends "res://client/studios/skin.gd"
## Separate-feed hardware. The art uses a unit radial envelope and axial
## heights from 0 (exit) to 1 (mount). Skin bakes the catalogued dimensions.
const Catalog := preload("res://core/parts/catalog.gd")
# Exit radius, skirt height, throat radius, skirt enamel, number of ribs.
const STYLES := {
	"pressure fed": [0.68, 0.453, 0.268, Color("275464"), 6],
	"electric pump": [0.82, 0.559, 0.236, Color("536273"), 8],
	"staged combustion": [0.95, 0.678, 0.186, Color("242e41"), 12],
	"closed expander": [0.985, 0.719, 0.162, Color("313f57"), 14],
	"split flow": [0.779, 0.512, 0.265, Color("643f4b"), 10],
}
const MARKS := {"ethanol": "ETH", "propane": "PRO", "oxygen": "LOX", "nitrous": "N2O",
	"hydrogen": "LH2", "methane": "CH4"}
var _aspect: float


static func supports(p: Dictionary) -> bool:
	if p.shape == "engine":
		return p.engine.has("feeds") and STYLES.has(p.specs.get("cycle"))
	return p.shape == "tank" and MARKS.has(p.propellant)


static func mouth(p: Dictionary) -> float:
	return STYLES[p.specs.cycle][0]


func build() -> void:
	_aspect = part.radius_m / size_m.y
	if part.shape == "tank":
		_tank()
	else:
		_motor()
	# One indexed surface per model, shared by every installed copy.
	_mesh.index()


func _motor() -> void:
	var cycle: String = part.specs.cycle
	var style: Array = STYLES[cycle]
	var h: float = style[1]
	var inputs: Array = part.engine.feeds.keys()
	_skirt(mouth(part), h, style[2], style[3], style[4])
	_mount(h, style[2], style[4])
	if cycle == "closed expander":
		_extension(h)
	for i in inputs.size():
		var ink := Catalog.species_color(inputs[i])
		var signum := 1.0 if i else -1.0
		var angle := 0.97 * signum
		match cycle:
			"pressure fed": _bottle(angle, ink)
			"electric pump": _electric(angle, ink)
			"staged combustion": _turbine(angle, ink)
			"closed expander": _expander(angle, ink)
			"split flow": _fork(angle, ink)
		# The opposite faces carry both marks even when viewed aft.
		for offset in [0.0, PI]:
			arc(0.947, 0.983, 0.999, 0.999, offset + signum * 0.527, 0.97, ink, 8)
		var rear := angle + PI
		_pipe([radial(rear) * 0.75 + Vector3.UP * 0.943,
			radial(rear) * 0.75 + Vector3.UP * 0.828,
			radial(rear + signum * 0.19) * 0.64 + Vector3.UP * (h + 0.09),
			radial(rear + signum * 0.35) * 0.31 + Vector3.UP * (h + 0.06)], 0.054, ink)


func _skirt(r: float, h: float, throat: float, enamel: Color, ribs: int) -> void:
	# Return along the outside after tracing the dark, recessed throat.
	# Each family has a different flare as well as a different lip diameter.
	var waist := lerpf(throat, r, 0.235 + 0.018 * ribs)
	var broad := lerpf(throat, r, 0.724 + 0.012 * ribs)
	profile([[h, 0.0], [h, throat * 0.83, INK], [h * 0.8, throat * 0.83, GASKET],
		[h * 0.57, waist * 0.91, Color("301f1e")], [h * 0.24, broad * 0.95, Color("5b362a")],
		[0.0, r * 0.962, Color("854634")], [0.0, r, SHINE], [h * 0.045, r, BRASS],
		[h * 0.061, r * 0.984, TITANIUM], [h * 0.24, broad, enamel],
		[h * 0.57, waist, enamel], [h * 0.795, throat, NAVY],
		[h * 0.867, throat, BRASS], [h, throat * 1.27, COPPER]])
	for i in 5:
		var t := i * 0.25
		var y := h * lerpf(0.24, 0.57, t)
		var radius := lerpf(broad, waist, t)
		ring(y - h * 0.011, radius + 0.023, y + h * 0.011, radius,
			SHINE if i == 0 else (BRASS if ribs == 6 else TITANIUM), Vector3.ZERO, 32)
	for i in ribs:
		var n := radial(TAU * i / ribs)
		var a := n * broad + Vector3.UP * h * 0.24
		var b := n * waist + Vector3.UP * h * 0.57
		var c := n * throat + Vector3.UP * h * 0.795
		strut(a, b, 0.021, BRASS if i % 2 == 0 else DARK)
		strut(b, c, 0.024, COPPER)


func _mount(h: float, throat: float, ribs: int) -> void:
	# A broad thrust ring leaves open space around the moving yoke.
	profile([[0.909, 0.0], [0.909, 0.75, INK], [0.934, 1.0, STEEL],
		[0.944, 1.0, ICE], [0.945, 0.988, STEEL], [0.987, 0.988, NAVY],
		[0.99, 1.0, SHINE], [1.0, 1.0, ICE], [1.0, 0.81, TITANIUM], [1.0, 0.0, INK]])
	profile([[h, throat * 1.27], [h, 0.37, BRASS], [h + 0.035, 0.37, COPPER],
		[h + 0.052, 0.329, HONEY], [0.795, 0.329, STEEL], [0.809, 0.418, SHINE],
		[0.844, 0.418, INK], [0.912, 0.358, TITANIUM]], 20)
	var count := 6 if ribs == 6 else 4
	for i in count:
		var t := TAU * i / count
		var n := radial(t)
		var anchor := n * 0.798 + Vector3.UP * 0.936
		var joint := n * 0.312 + Vector3.UP * (h + 0.058)
		strut(anchor, joint, 0.076, SHINE)
		strut(anchor, anchor.lerp(joint, 0.512), 0.114, NAVY)
		detail(t, 0.918, 0.809, Vector3(0.202, 0.051, 0.173), TITANIUM)
		detail(t, 0.922, 0.904, Vector3(0.081, 0.033, 0.025), HONEY)
	for i in 8:
		detail(TAU * (i + 0.5) / 8.0, 0.958, 0.973, Vector3(0.069, 0.026, 0.052), GASKET)


# Bend a hexagonal line through successive planes. Keeping the same radial
# frame at a joint joins the elbow without a stack of intersecting cylinders.
func _pipe(points: Array, radius: float, tint: Color) -> void:
	var last := PackedVector3Array()
	var reference := Vector3.RIGHT
	var scale_y := Vector3(1.0, _aspect, 1.0)
	for i in points.size():
		var begin: Vector3 = points[maxi(0, i - 1)]
		var end: Vector3 = points[mini(points.size() - 1, i + 1)]
		var axis := ((end - begin) / scale_y).normalized()
		if absf(axis.dot(reference)) > 0.95:
			reference = Vector3.BACK if absf(axis.z) < 0.95 else Vector3.UP
		var side := axis.cross(reference).normalized()
		reference = side.cross(axis)
		var section := PackedVector3Array()
		for j in 6:
			var a := TAU * j / 6
			section.append(points[i] + radius * (cos(a) * reference + sin(a) * side) * scale_y)
		if last:
			for j in 6:
				var k := (j + 1) % 6
				quad(last[j], last[k], section[k], section[j], tint)
		last = section


func _bottle(angle: float, tint: Color) -> void:
	var n := radial(angle)
	var center := n * 0.642
	drum(0.546, 0.366, 0.106, TITANIUM, center, 12)
	ring(0.558, 0.106, 0.59, 0.193, SHINE, center, 12)
	ring(0.59, 0.193, 0.842, 0.193, ICE, center, 12)
	ring(0.842, 0.193, 0.893, 0.106, SHINE, center, 12)
	ring(0.653, 0.195, 0.756, 0.195, tint, center, 12)
	for y in [0.616, 0.8]:
		ring(y, 0.2, y + 0.019, 0.2, GASKET, center, 12)
	_pipe([center + Vector3.UP * 0.571, center + Vector3.UP * 0.508,
		n * 0.514 + Vector3.UP * 0.47, n * 0.29 + Vector3.UP * 0.47], 0.06, BRASS)


func _electric(angle: float, tint: Color) -> void:
	var n := radial(angle)
	var center := n * 0.661
	drum(0.602, 0.314, 0.149, NAVY, center, 12)
	drum(0.633, 0.181, 0.186, TITANIUM, center, 12)
	for i in 4:
		var y := 0.65 + 0.042 * i
		ring(y, 0.19, y + 0.014, 0.19, INK, center, 12)
	drum(0.816, 0.069, 0.203, tint, center, 12)
	detail(angle, 0.717, 0.846, Vector3(0.184, 0.128, 0.088), INK)
	detail(angle, 0.716, 0.899, Vector3(0.122, 0.082, 0.034), tint)
	for side in [-1, 1]:
		var duct := radial(angle + side * 0.318)
		_pipe([n * 0.798 + Vector3.UP * 0.859, duct * 0.765 + Vector3.UP * 0.846,
			duct * 0.76 + Vector3.UP * 0.641, n * 0.596 + Vector3.UP * 0.586,
			n * 0.333 + Vector3.UP * 0.578], 0.041, BRASS if side == 1 else tint)


func _turbine(angle: float, tint: Color) -> void:
	var n := radial(angle)
	var center := n * 0.603
	drum(0.683, 0.231, 0.157, STEEL, center, 16)
	drum(0.765, 0.096, 0.216, tint, center, 16)
	drum(0.865, 0.038, 0.193, INK, center, 16)
	# Outward-facing impeller cover and a separate return duct.
	var point := Vector3.UP * 0.808
	rim_face(point + n * 0.806, n, 0.097, 0.058, TITANIUM, 12)
	rim_face(point + n * 0.878, n, 0.076, 0.018, INK, 12)
	rim_face(point + n * 0.902, n, 0.043, 0.016, BRASS, 8)
	var outside := radial(angle + signf(angle) * 0.39)
	var inside := radial(angle * 0.485)
	_pipe([center + point, outside * 0.73 + point, outside * 0.764 + Vector3.UP * 0.712,
		n * 0.681 + Vector3.UP * 0.642, n * 0.315 + Vector3.UP * 0.593], 0.06, BRASS)
	_pipe([center + point, inside * 0.81 + point, inside * 0.685 + Vector3.UP * 0.72,
		inside * 0.343 + Vector3.UP * 0.697], 0.053, tint)


# The long Sundew nozzle ends in overlapping pale extension panels.
func _extension(h: float) -> void:
	for i in 16:
		var angle := TAU * i / 16.0
		arc(h * 0.076, h * 0.228, 0.978, 0.91, angle, 0.373, ICE if i % 2 else SHINE, 2)
		arc(h * 0.104, h * 0.123, 0.973, 0.965, angle, 0.214, NAVY, 2)
	ring(h * 0.224, 0.916, h * 0.239, 0.916, HONEY)
	ring(h * 0.066, 0.98, h * 0.078, 0.98, COPPER)


func _expander(angle: float, tint: Color) -> void:
	var n := radial(angle)
	var center := n * 0.668
	drum(0.714, 0.192, 0.145, BRASS, center, 12)
	drum(0.765, 0.086, 0.174, NAVY, center, 12)
	ring(0.779, 0.18, 0.837, 0.18, tint, center, 12)
	for side in [-1, 1]:
		var end := radial(angle + side * 0.42)
		var elbow := radial(angle + side * 0.21)
		_pipe([center + Vector3.UP * 0.75, elbow * 0.719 + Vector3.UP * 0.693,
			end * 0.709 + Vector3.UP * 0.636, end * 0.534 + Vector3.UP * 0.553,
			end * 0.304 + Vector3.UP * 0.513], 0.042, tint if side == 1 else SHINE)
		strut(elbow * 0.905 + Vector3.UP * 0.935, end * 0.529 + Vector3.UP * 0.556, 0.038, TITANIUM)


# Juniper uses a pair of fluted housings on each side of its shorter frame.
func _fork(angle: float, tint: Color) -> void:
	var joint := radial(angle) * 0.628 + Vector3.UP * 0.576
	for side in [-1, 1]:
		var theta: float = angle + side * 0.245
		var center := radial(theta) * 0.665
		drum(0.623, 0.283, 0.128, TITANIUM, center, 12)
		ring(0.652, 0.133, 0.802, 0.133, NAVY, center, 12)
		ring(0.767, 0.139, 0.813, 0.139, tint, center, 12)
		for i in [-1, 0, 1]:
			var axis := radial(theta + i * 0.66)
			var a := center + axis * 0.132 + Vector3.UP * 0.657
			strut(a, a + Vector3.UP * 0.093, 0.018, SHINE)
		_pipe([center + Vector3.UP * 0.64, joint, radial(angle) * 0.342 + Vector3.UP * 0.546], 0.065, BRASS)
	detail(angle, 0.867, 0.714, Vector3(0.48, 0.068, 0.173), GASKET)
	detail(angle, 0.868, 0.806, Vector3(0.33, 0.049, 0.022), tint)


# Artwork in a 4 by 6 stencil grid. Bend each stroke around the cylinder
# so the codes stay legible in side views, with no textures or label nodes.
const GLYPHS := {
	"E": [[4, 6, 0, 6, 0, 0, 4, 0], [0, 3, 3, 3]],
	"T": [[0, 6, 4, 6], [2, 6, 2, 0]],
	"H": [[0, 0, 0, 6], [4, 0, 4, 6], [0, 3, 4, 3]],
	"P": [[0, 0, 0, 6, 3, 6, 4, 5, 4, 4, 3, 3, 0, 3]],
	"R": [[0, 0, 0, 6, 3, 6, 4, 5, 4, 4, 3, 3, 0, 3], [2, 3, 4, 0]],
	"O": [[0, 1, 0, 5, 1, 6, 3, 6, 4, 5, 4, 1, 3, 0, 1, 0, 0, 1]],
	"L": [[0, 6, 0, 0, 4, 0]],
	"X": [[0, 0, 4, 6], [0, 6, 4, 0]],
	"N": [[0, 0, 0, 6, 4, 0, 4, 6]],
	"2": [[0, 5, 1, 6, 3, 6, 4, 5, 4, 4, 0, 1, 0, 0, 4, 0]],
	"C": [[4, 5, 3, 6, 1, 6, 0, 5, 0, 1, 1, 0, 3, 0, 4, 1]],
	"4": [[3, 0, 3, 6, 0, 2, 4, 2]],
}


func _project_mark(angle: float, p: Vector2) -> Vector3:
	return radial(angle + p.x * 0.057) * 0.982 + Vector3.UP * (0.5 + p.y * 0.057 * _aspect)


func _stroke(angle: float, a: Vector2, b: Vector2) -> void:
	var along := a.direction_to(b)
	var side := Vector2(-along.y, along.x) * 0.51
	a -= along * 0.352
	b += along * 0.352
	var steps := ceili(absf(b.x - a.x) / 2.5) if a.x != b.x else 1
	for i in steps:
		var low := a.lerp(b, float(i) / steps)
		var high := a.lerp(b, float(i + 1) / steps)
		quad(_project_mark(angle, low - side), _project_mark(angle, high - side),
			_project_mark(angle, high + side), _project_mark(angle, low + side), Color("0d2032"))


func _stencil(code: String, angle: float) -> void:
	for i in code.length():
		var origin := Vector2(6.6 * (i - 1) - 2.0, -3.0)
		for path in GLYPHS[code[i]]:
			var point := origin + Vector2(path[0], path[1])
			for j in range(2, path.size(), 2):
				var to := origin + Vector2(path[j], path[j + 1])
				_stroke(angle, point, to)
				point = to


func _tank() -> void:
	var code: String = MARKS[part.propellant]
	var oxidizer: bool = Catalog.PROPELLANTS[part.propellant].role == "oxidizer"
	var hull := SHINE if oxidizer else ICE
	var end := _aspect * 0.145
	var gap := _aspect * 0.29
	profile([[0.0, 0.0], [0.0, 0.795, GASKET], [0.0, 1.0, STEEL],
		[end * 0.27, 1.0, NAVY], [end * 0.41, 0.981, TITANIUM],
		[end * 0.73, 0.981, trim], [end, 0.968, DARK],
		[0.5 - 1.12 * gap, 0.968, hull], [0.5 - gap, 0.968, NAVY],
		[0.5, 0.968, trim], [0.5 + gap, 0.968, trim], [0.5 + 1.12 * gap, 0.968, NAVY],
		[1.0 - end, 0.968, hull], [1.0 - end * 0.76, 0.984, SHINE],
		[1.0 - end * 0.43, 0.984, trim], [1.0 - end * 0.33, 1.0, STEEL],
		[1.0, 1.0, INK], [1.0, 0.803, SHINE], [1.0 - end * 0.46, 0.764, DARK],
		[1.0 - end * 0.46, 0.294, TITANIUM], [1.0 - end * 0.19, 0.261, NAVY],
		[1.0 - end * 0.19, 0.132, trim], [1.0 - end * 0.19, 0.0, GASKET]])
	if oxidizer:
		for side in [-1, 1]:
			var y: float = 0.5 + side * gap * 1.42
			ring(y - gap * 0.113, 0.973, y + gap * 0.113, 0.973, trim, Vector3.ZERO, 32)
	if part.tank.insulation_m > 0.0:
		_blanket(end, gap * (1.72 if oxidizer else 1.27))
	elif size_m.y > size_m.x:
		for h in [0.22, 0.78]:
			ring(h - _aspect * 0.011, 0.972, h + _aspect * 0.011, 0.972, TITANIUM, Vector3.ZERO, 32)
	for i in 4:
		var theta := 0.18 + i * PI * 0.5
		_stencil(code, theta)
		var rail := theta + PI * 0.25
		detail(rail, 0.5, 0.974, Vector3(0.113, 1.0 - end * 1.3, 0.041), STEEL)
		detail(rail, 0.5, 0.997, Vector3(0.051, 1.0 - end * 1.34, 0.015), INK)
		for y in [end, 0.5, 1.0 - end]:
			detail(rail, y, 0.985, Vector3(0.18, 0.063 * _aspect, 0.045), NAVY)
			detail(rail, y, 1.01, Vector3(0.105, 0.036 * _aspect, 0.018), trim)
		for y in [end * 0.45, 1.0 - end * 0.45]:
			detail(theta, y, 0.98, Vector3(0.16, end * 0.735, 0.041), GASKET)
			detail(theta, y, 1.004, Vector3(0.091, end * 0.341, 0.016), HONEY)


# Overlapping foil panels stop short of the painted belt. A darker shell
# distinguishes the methane vessel from hydrogen even in monochrome.
func _blanket(end: float, edge: float) -> void:
	var colors: Array = {
		"methane": [Color("35435b"), Color("40536a")],
		"hydrogen": [Color("d4b481"), Color("f0d7a3")],
		"oxygen": [Color("b1c8d8"), Color("c7ddea")],
	}[part.propellant]
	for span in [[end, 0.5 - edge], [0.5 + edge, 1.0 - end]]:
		var lo: float = span[0]
		var hi: float = span[1]
		for i in 16:
			var angle := TAU * i / 16.0
			arc(lo, hi, 0.976, 0.976, angle, 0.375, colors[i % 2], 2)
		for h in [lo, hi]:
			ring(h - _aspect * 0.009, 0.981, h + _aspect * 0.009, 0.981, NAVY)
		if part.propellant == "hydrogen":
			for j in [0.335, 0.665]:
				var y := lerpf(lo, hi, j)
				ring(y - _aspect * 0.012, 0.979, y + _aspect * 0.012, 0.979, BRASS)
