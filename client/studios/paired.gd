extends "res://client/studios/nozzle.gd"
## Separate-feed hardware. The art uses a unit radial envelope and axial
## heights from 0 (exit) to 1 (mount). Skin bakes the catalogued dimensions.
const Catalog := preload("res://core/parts/catalog.gd")
# Exit radius, chamber height and jacket radius at the throat.
const STYLES := {
	"pressure fed": [0.68, 0.453, 0.202],
	"electric pump": [0.82, 0.559, 0.193],
	"staged combustion": [0.95, 0.678, 0.14],
	"closed expander": [0.985, 0.719, 0.136],
	"split flow": [0.779, 0.512, 0.19],
}
const MARKS := {"ethanol": "ETH", "propane": "PRO", "oxygen": "LOX", "nitrous": "N2O",
	"hydrogen": "LH2", "methane": "CH4"}


static func supports(p: Dictionary) -> bool:
	if p.shape == "engine":
		return p.engine.has("feeds") and STYLES.has(p.specs.get("cycle"))
	return p.shape == "tank" and MARKS.has(p.propellant)


static func mouth(p: Dictionary) -> float:
	return STYLES[p.specs.cycle][0]


func build() -> void:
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
	if cycle in ["closed expander", "split flow"]:
		_cryogenic(h, style[2], cycle == "split flow")
		return
	_bell(h, mouth(part), style[2], JACKET, cycle == "staged combustion")
	var chamber: float = style[2] * 1.5
	_frame(h, chamber)
	_chamber(h, chamber, cycle == "pressure fed")
	for i in inputs.size():
		var ink := Catalog.species_color(inputs[i])
		var signum := 1.0 if i else -1.0
		var angle := 0.97 * signum
		var center := radial(angle) * 0.66
		drum(0.82, 0.151, 0.093, NICKEL, center, 24)
		_flange(center, 0.958, 0.136, 0.022, OXIDE, 8)
		match cycle:
			"pressure fed": _bottle(angle, ink)
			"electric pump": _electric(angle, ink)
			"staged combustion": _turbine(angle, ink)
		# The opposite faces carry both marks even when viewed aft.
		for offset in [0.0, PI]:
			arc(0.951, 0.981, 0.968, 0.968, offset + signum * 0.527, 0.48, ink, 12)
		var rear := angle + PI
		_pipe([radial(rear) * 0.84 + Vector3.UP * 0.943,
			radial(rear) * 0.75 + Vector3.UP * 0.828,
			radial(rear + signum * 0.19) * 0.64 + Vector3.UP * (h + 0.09),
			radial(rear + signum * 0.35) * (chamber - 0.02) + Vector3.UP * (h + 0.06)], 0.054, NICKEL)


func _bottle(angle: float, tint: Color) -> void:
	var n := radial(angle)
	var center := n * 0.642
	drum(0.546, 0.366, 0.106, NICKEL, center, 24)
	ring(0.558, 0.106, 0.59, 0.193, INOX, center, 24)
	ring(0.59, 0.193, 0.842, 0.193, NICKEL, center, 24)
	ring(0.842, 0.193, 0.893, 0.106, INOX, center, 24)
	ring(0.653, 0.195, 0.685, 0.195, tint, center, 24)
	for y in [0.616, 0.8]:
		ring(y, 0.2, y + 0.019, 0.2, CARBON, center, 24)
	_pipe([center + Vector3.UP * 0.571, center + Vector3.UP * 0.508,
		n * 0.514 + Vector3.UP * 0.47, n * 0.29 + Vector3.UP * 0.47], 0.06, BRONZE)


func _electric(angle: float, tint: Color) -> void:
	var n := radial(angle)
	var center := n * 0.661
	drum(0.602, 0.314, 0.149, OXIDE, center, 24)
	drum(0.633, 0.181, 0.186, NICKEL, center, 24)
	for i in 4:
		var y := 0.65 + 0.042 * i
		ring(y, 0.19, y + 0.014, 0.19, CARBON, center, 24)
	drum(0.827, 0.021, 0.203, tint, center, 24)
	detail(angle, 0.717, 0.846, Vector3(0.184, 0.128, 0.088), CARBON)
	detail(angle, 0.716, 0.899, Vector3(0.122, 0.082, 0.034), tint)
	for side in [-1, 1]:
		var duct := radial(angle + side * 0.318)
		_pipe([n * 0.798 + Vector3.UP * 0.859, duct * 0.765 + Vector3.UP * 0.846,
			duct * 0.76 + Vector3.UP * 0.641, n * 0.596 + Vector3.UP * 0.586,
			n * 0.27 + Vector3.UP * 0.578], 0.041, NICKEL if side == 1 else INOX)


func _turbine(angle: float, tint: Color) -> void:
	var n := radial(angle)
	var center := n * 0.603
	drum(0.683, 0.231, 0.157, NICKEL, center, 24)
	drum(0.778, 0.029, 0.216, tint, center, 24)
	drum(0.865, 0.038, 0.193, CARBON, center, 24)
	# Outward-facing impeller cover and a separate return duct.
	var point := Vector3.UP * 0.808
	_cover(point + n * 0.734, n, 0.097, 0.13, NICKEL)
	_cover(point + n * 0.86, n, 0.076, 0.036, CARBON)
	_cover(point + n * 0.886, n, 0.043, 0.032, BRONZE, 8)
	var outside := radial(angle + signf(angle) * 0.39)
	var inside := radial(angle * 0.485)
	_pipe([center + point, outside * 0.73 + point, outside * 0.764 + Vector3.UP * 0.712,
		n * 0.681 + Vector3.UP * 0.642, n * 0.19 + Vector3.UP * 0.69], 0.06, BRONZE)
	_pipe([center + point, inside * 0.81 + point, inside * 0.685 + Vector3.UP * 0.72,
		inside * 0.18 + Vector3.UP * 0.715], 0.053, NICKEL)


func _pump(theta: float, base: float, r: float, mark: Color, split: bool) -> void:
	var axis := radial(theta)
	var center := axis * 0.61
	var crown := 0.879
	var middle := lerpf(base, crown, 0.57)
	var inlet := axis * 0.671
	var neck := r * 0.61
	# Each inlet is continuous from the upper coupling to the pump housing.
	_pipe([center + Vector3.UP * middle, center + Vector3.UP * crown,
		inlet + Vector3.UP * 0.926, inlet + Vector3.UP * 0.992], neck, INOX, 20)
	_flange(inlet, 0.979, neck * 1.43, 0.034, NICKEL, 8, neck * 0.98)
	ring(0.988, neck * 0.86, 0.992, neck, NICKEL, inlet, 24)
	ring(0.988, neck * 0.86, 0.935, neck * 0.86, CARBON, inlet, 24)
	ring(0.935, neck * 0.86, 0.935, 0, OXIDE, inlet, 24)
	# Paint is confined to the coupling and identification bands.
	ring(0.932, neck * 1.1, 0.953, neck * 1.1, mark, inlet, 24)
	arc(0.954, 0.981, 0.968, 0.968, theta, 0.42, mark, 12)
	arc(0.954, 0.981, 0.968, 0.968, -theta + PI, 0.42, mark, 12)
	drum(base, crown - base, r * 0.72, OXIDE, center, 24)
	ring(base, r * 0.72, base + 0.025, r, NICKEL, center, 32)
	ring(base + 0.025, r, middle, r, INOX, center, 32)
	ring(middle, r, crown - 0.02, r * 0.85, NICKEL, center, 32)
	ring(crown - 0.02, r * 0.85, crown, r * 0.72, INOX, center, 32)
	_flange(center, middle, r * 1.13, 0.028, OXIDE, 10)
	_flange(center, base + 0.023, r * 1.07, 0.02, NICKEL)
	ring(middle + 0.012, r, middle + 0.026, r, mark, center, 32)
	# Bearing covers, tie rods and discharge manifold.
	var cover := center + axis * r + Vector3.UP * (middle - 0.034)
	_cover(cover - axis * 0.061, axis, r * 0.49, 0.087, OXIDE)
	_cover(cover + axis * 0.024, axis, r * 0.415, 0.016, INOX)
	_cover(cover + axis * 0.039, axis, r * 0.186, 0.018, OXIDE, 6)
	for i in 6:
		var angle := TAU * i / 6.0
		var offset := axis.cross(Vector3.UP) * sin(angle) + Vector3.UP * _aspect * cos(angle)
		_cover(cover + axis * 0.038 + offset * r * 0.315, axis, r * 0.047, 0.009, NICKEL, 6)
	for i in 8:
		var rod := center + radial(theta + (i + 0.5) * TAU / 8.0) * r * 1.012
		drum(base + 0.025, middle - base - 0.02, 0.008, NICKEL, rod, 8)
	var side := signf(theta)
	var injector := 0.819
	var elbow := radial(theta + side * 0.57)
	# One sweeping discharge bend. A vertical dogleg here would be shorter
	# than the line diameter on the larger expander and split-flow motors.
	_pipe([center + Vector3.UP * middle, elbow * 0.65 + Vector3.UP * middle,
		elbow * 0.18 + Vector3.UP * injector], 0.063, NICKEL, 16)
	var front := radial(theta - side * 0.52)
	_pipe([center + Vector3.UP * (base + 0.036), front * 0.696 + Vector3.UP * (base + 0.036),
		front * 0.64 + Vector3.UP * 0.91, front * 0.19 + Vector3.UP * 0.836], 0.031, INOX)
	if split:
		# Compact parallel preburner, feeding the turbine through an elbow.
		var burner := elbow * 0.666
		drum(base - 0.038, middle - base + 0.036, 0.091, OXIDE, burner, 24)
		_flange(burner, base - 0.018, 0.119, 0.032, NICKEL, 8)
		_pipe([burner + Vector3.UP * (base + 0.064), burner + Vector3.UP * (base - 0.104),
			center + Vector3.UP * (base - 0.104), center + Vector3.UP * (base + 0.01)], 0.065, NICKEL, 16)
		_pipe([front * 0.186 + Vector3.UP * 0.61, front * 0.663 + Vector3.UP * 0.61,
			front * 0.679 + Vector3.UP * middle, center + Vector3.UP * middle], 0.045, OXIDE)


# A long carbon extension leaves the expander cooling loop visible above
# the joint. The shorter methane chamber carries a full-length metal jacket.
func _cryogenic(h: float, throat: float, split: bool) -> void:
	var r := mouth(part)
	var chamber := throat * 1.5
	var inputs: Array = part.engine.feeds.keys()
	_bell(h, r, throat, JACKET if split else LINER, not split, 96)
	_frame(h, chamber)
	_chamber(h, chamber, not split)
	var sensor := _contour(0.128, h * 0.87, r * 0.991, throat)
	_hoop(sensor, 0.021, 0.009, NICKEL, 64)
	for i in inputs.size():
		var side := 1.0 if i else -1.0
		var theta := 1.02 * side
		var base := (0.621 if split else 0.691) + i * 0.027
		var tint := Catalog.species_color(inputs[i])
		_pump(theta, base, 0.194 - 0.046 * i, tint, split)
		var port := radial(theta)
		var back := radial(theta + side * 1.11)
		var bend := radial(theta + side * 0.82)
		var exit := _contour(0.89 if split else 0.46, 0.87 * h, 0.991 * r, throat)
		# The fuel leg descends to the coolant inlet. The oxidizer line
		# returns directly to the injector on the opposite side.
		if i == 0:
			_hoop(exit, 0.075, 0.042, OXIDE, 96)
			var elbow := port * 0.486 + Vector3.UP * (base - 0.145)
			# Turn the coupling to meet the jacket squarely. A radial pipe
			# would cut through the liner at the lower edge of the joint.
			var jacket := port * exit.x + Vector3.UP * exit.y
			var axis := (port + Vector3.UP * exit.z * _aspect).normalized()
			axis.y *= _aspect
			var seat := jacket + axis * 0.132
			_pipe([port * 0.61 + Vector3.UP * (base + 0.05), port * 0.61 + Vector3.UP * (base - 0.076),
				elbow, seat, jacket + axis * 0.024], 0.041, INOX, 16)
			for t in [0.30, 0.74]:
				_pipe([elbow.lerp(seat, t - 0.035), elbow.lerp(seat, t + 0.035)], 0.048, OXIDE, 16)
				_pipe([elbow.lerp(seat, t - 0.012), elbow.lerp(seat, t + 0.012)], 0.05, NICKEL, 16)
			_cover(jacket - axis * 0.005, axis, 0.063, 0.076, NICKEL, 16)
		else:
			_pipe([port * 0.61 + Vector3.UP * (base + 0.05), port * 0.61 + Vector3.UP * (base - 0.093),
				port * 0.434 + Vector3.UP * (base - 0.094), port * 0.276 + Vector3.UP * 0.816], 0.069, INOX, 16)
		_pipe([back * chamber + Vector3.UP * (h + 0.028), back * 0.668 + Vector3.UP * (h + 0.028),
			bend * 0.766 + Vector3.UP * (base + 0.02), port * 0.596 + Vector3.UP * (base + 0.047)], 0.046, NICKEL)
		# A terminal block links the three sensor leads to the thrust frame.
		var bracket := theta - side * 0.468
		detail(bracket, 0.954, 0.759, Vector3(0.126, 0.037, 0.177), OXIDE)
		detail(bracket, 0.933, 0.708, Vector3(0.117, 0.013, 0.062), NICKEL)
		for j in 3:
			var tube := radial(theta - side * (0.42 + j * 0.048))
			drum(0.914, 0.017, 0.015, CARBON, tube * 0.705, 10)
			_pipe([tube * 0.703 + Vector3.UP * 0.956, tube * 0.72 + Vector3.UP * 0.822,
				tube * 0.737 + Vector3.UP * (base - 0.006), tube * 0.65 + Vector3.UP * (base - 0.088),
				tube * (sensor.x + 0.054) + Vector3.UP * sensor.y, tube * sensor.x + Vector3.UP * sensor.y],
				0.011, BRONZE if j == 0 else INOX, 8)


# Wrap the game's own type outlines around the centre belt. The resulting
# triangles are part of the tank mesh and scale with it at every distance.
func _stencil(code: String) -> void:
	var letters := TextMesh.new()
	letters.font = ThemeDB.fallback_font
	letters.font_size = 96
	letters.depth = 0.0
	letters.curve_step = 1.0
	letters.text = code
	var bounds := letters.get_aabb()
	var arrays := letters.get_mesh_arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	# The outline of the digit 2 can repeat a point at its closing seam.
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var ink_faces := PackedInt32Array()
	for i in range(0, indices.size(), 3):
		var a := points[indices[i]]
		var b := points[indices[i + 1]]
		var c := points[indices[i + 2]]
		if a != b and b != c and c != a:
			ink_faces.append_array(indices.slice(i, i + 3))
	var ink := Color("161a1c")
	for i in 4:
		var theta := 0.18 + i * PI * 0.5
		for index in ink_faces:
			var p := (points[index] - bounds.get_center()) * (0.25 / bounds.size.y)
			var n := radial(theta + p.x)
			_vertex(n * 0.974 + Vector3.UP * (0.5 + p.y * _aspect), n, Vector2.ZERO, ink)


# Recess the dome and coupling between the attachment faces so the visible
# feed never changes the length, picking bounds or stacking of a tank.
func _endcap(top: bool) -> void:
	var y := 1.0 if top else 0.0
	var depth := -_aspect if top else _aspect
	var points := [
		[0.0, 1.0], [0.011, 0.987, INOX], [0.011, 0.824, NICKEL], [0.022, 0.806, OXIDE], [0.145, 0.806, CARBON],
		[0.145, 0.783, NICKEL], [0.092, 0.564, OXIDE], [0.063, 0.352, NICKEL],
		[0.052, 0.216, NICKEL], [0.038, 0.201, INOX], [0.038, 0.152, OXIDE],
		[0.018, 0.138, INOX], [0.018, 0.091, NICKEL], [0.086, 0.091, CARBON], [0.086, 0.0, OXIDE]]
	for i in range(1, points.size()):
		var pair := [points[i - 1], points[i]] if top else [points[i], points[i - 1]]
		ring(y + depth * pair[0][0], pair[0][1], y + depth * pair[1][0], pair[1][1],
			points[i][2], Vector3.ZERO, 80)
	for i in 20:
		var theta := TAU * i / 20
		var point := radial(theta) * 0.908
		drum(y - _aspect * 0.014 if top else 0.0, _aspect * 0.014, 0.026, OXIDE, point, 6)
		detail(theta, y + depth * 0.077, 0.973, Vector3(0.06, 0.05 * _aspect, 0.023), NICKEL)


func _tank() -> void:
	var code: String = MARKS[part.propellant]
	var oxidizer: bool = Catalog.PROPELLANTS[part.propellant].role == "oxidizer"
	var hull := Color("b9c3c4") if oxidizer else Color("cacbc4")
	var end := _aspect * 0.145
	var gap := _aspect * 0.215
	_endcap(false)
	_endcap(true)
	profile([[0.0, 1.0], [end * 0.19, 1.0, NICKEL], [end * 0.26, 0.976, OXIDE],
		[end * 0.69, 0.976, CARBON], [end * 0.8, 0.981, trim], [end, 0.959, OXIDE],
		[0.5 - 1.19 * gap, 0.959, hull], [0.5 - gap, 0.959, OXIDE],
		[0.5 - 0.86 * gap, 0.965, trim], [0.5 + 0.86 * gap, 0.965, Color("c3c6c3", 0.75)],
		[0.5 + gap, 0.959, trim], [0.5 + 1.19 * gap, 0.959, OXIDE],
		[1.0 - end, 0.959, hull], [1.0 - end * 0.8, 0.981, OXIDE],
		[1.0 - end * 0.69, 0.976, trim], [1.0 - end * 0.26, 0.976, CARBON],
		[1.0 - end * 0.19, 1.0, INOX], [1.0, 1.0, NICKEL]], 96)
	# A double line distinguishes the oxidizer even without colour.
	if oxidizer:
		for side in [-1, 1]:
			var y: float = 0.5 + side * gap * 1.39
			ring(y - gap * 0.065, 0.964, y + gap * 0.065, 0.964, trim, Vector3.ZERO, 80)
	if part.tank.insulation_m > 0.0:
		_blanket(end, gap * (1.63 if oxidizer else 1.25))
	elif size_m.y > size_m.x:
		for h in [0.22, 0.78]:
			ring(h - _aspect * 0.011, 0.966, h + _aspect * 0.011, 0.966, NICKEL, Vector3.ZERO, 80)
	_stencil(code)
	for i in 4:
		var theta := 0.18 + i * PI * 0.5
		var rail := theta + PI * 0.25
		var line := radial(rail) * 0.976
		ring(end * 0.55, 0.023, 1.0 - end * 0.55, 0.023, INOX, line, 16)
		for y in [end, 0.5, 1.0 - end]:
			detail(rail, y, 0.973, Vector3(0.126, 0.063 * _aspect, 0.046), OXIDE)
			detail(rail, y, 0.995, Vector3(0.089, 0.036 * _aspect, 0.009), trim)
		for y in [end * 0.53, 1.0 - end * 0.53]:
			detail(rail, y, 0.973, Vector3(0.16, end * 0.39, 0.047), NICKEL)
			detail(theta, y, 0.982, Vector3(0.162, end * 0.404, 0.022), OXIDE)
			detail(theta, y, 0.996, Vector3(0.095, end * 0.158, 0.007), BRONZE)


# Offset seams on insulation panels, with a warmer foil for liquid hydrogen.
func _blanket(end: float, edge: float) -> void:
	var colors: Array = {
		"methane": [Color("505960", 0.75), Color("555f67", 0.75)],
		"hydrogen": [Color("b89b6e", 0.75), Color("c3a778", 0.75)],
		"oxygen": [Color("a7b2b8", 0.75), Color("aeb8bf", 0.75)],
	}[part.propellant]
	for span in [[end, 0.5 - edge], [0.5 + edge, 1.0 - end]]:
		var lo: float = span[0]
		var hi: float = span[1]
		for i in 12:
			var angle := TAU * i / 12.0
			arc(lo, hi, 0.968, 0.968, angle, TAU / 12.0 - 0.009, colors[i % 2], 8)
		for h in [lo, hi]:
			ring(h - _aspect * 0.008, 0.973, h + _aspect * 0.008, 0.973, NICKEL, Vector3.ZERO, 96)
		if part.propellant == "hydrogen":
			for j in [0.335, 0.665]:
				var y := lerpf(lo, hi, j)
				ring(y - _aspect * 0.008, 0.973, y + _aspect * 0.008, 0.973, BRONZE, Vector3.ZERO, 96)
