extends "res://client/flight_art/geometry.gd"
## Individual serviceable parts, +Y toward the capsule. Face normals and
## colours are baked into each mesh, leaving one draw per rigid part.

const Capsule = preload("res://client/flight_art/vehicle.gd")
const Diagram = preload("res://client/yard/hull.gd")
const IVORY := Color("fbf5e1")
const BONE := Color("e6e9e4")
const BLUE := Color("185977")
const TURQUOISE := Color("29aaae")
const BRASS := Color("ce8949")
const COPPER := Color("a55d42")
const TANK_COAT := {"flask": TURQUOISE, "drum": BLUE, "cask": ORANGE, "cistern": COPPER}
const CARGO_COAT := {"filters": TURQUOISE, "survey": GOLD, "relay": BLUE, "empty": DARK}


func _bolts(y: float, radius: float, color: Color, count := 24) -> void:
	for i in count:
		detail(i * TAU / count, y, radius, Vector3(0.055, 0.079, 0.045), color)


func _bell(at: Vector3, r: float, h: float, coat: Color) -> void:
	# Two-sided expansion bell, injector housing and copper cooling ribs.
	ring(0, r, h * 0.37, r * 0.79, DARK, at, 32)
	ring(h * 0.37, r * 0.79, h * 0.63, r * 0.48, STEEL, at, 32)
	ring(h * 0.63, r * 0.48, h * 0.71, r * 0.41, COPPER, at, 32)
	ring(h * 0.71, r * 0.373, 0, r * 0.926, GASKET, at, 32)
	ring(0, r * 0.926, 0, r, BRASS, at, 32)
	drum(h * 0.714, h * 0.18, r * 0.52, DARK, at, 24)
	drum(h * 0.738, h * 0.076, r * 0.548, coat, at, 24)
	for i in 6:
		var s := 0.021 + i * 0.067
		var rib_r := r * (1.021 - s * 0.558)
		ring(h * s, rib_r, h * (s + 0.027), rib_r - r * 0.014, METAL if i % 2 else BRASS, at, 32)
	for i in 8:
		var radial_point := radial(TAU * i / 8.0) * r
		strut(at + Vector3.UP * h * 0.326 + radial_point * 0.83,
			at + Vector3.UP * h * 0.762 + radial_point * 0.497, 0.03, STEEL)


func engine(p: Dictionary) -> void:
	var r: float = p.radius_m
	var h: float = p.height_m
	var bells: int = Diagram.BELLS[p.id]
	var coat: Color = {"wren": GOLD, "kite": AQUA, "towline": ORANGE, "anchor": BRASS}[p.id]
	if bells == 1:
		_bell(Vector3.ZERO, r * (0.54 if p.id == "wren" else 0.719), h, coat)
	elif bells == 3:
		for i in 3:
			_bell(radial(TAU * i / 3 + PI) * (r * 0.525), r * 0.421, h, coat)
	else:
		_bell(Vector3.ZERO, r * 0.269, h, coat)
		for i in 4:
			_bell(radial(TAU * i / 4 + PI / 4) * (r * 0.617), r * 0.318, h, coat)
	drum(h * 0.83, h * 0.17, r * 0.971, GASKET)
	drum(h * 0.89, h * 0.067, r, coat)
	drum(h * 0.966, h * 0.033, r * 1.009, METAL)
	_bolts(0.862 * h, 0.986 * r, WHITE, 18)
	if p.index > 0:
		# Transfer the upper mount load into the thrust plate around the
		# nozzle bells. The open truss preserves access to the gimbals.
		ring(0, r * 0.912, 0, r * 1.014, DARK)
		ring(0, r * 1.014, 0.097, r * 1.014, STEEL)
		ring(0.097, r * 1.014, 0.097, r * 0.912, GOLD)
		ring(0.097, r * 0.912, 0, r * 0.912, GASKET)
		for j in 8:
			var bottom := radial(TAU * j / 8.0) * r * 0.98
			var upper := bottom + Vector3.UP * h * 0.877
			strut(bottom, upper, 0.067, IVORY)
			var next := radial(TAU * (j + 1) / 8.0) * r * 0.98
			strut(next, upper, 0.038, STEEL)
			box(bottom + Vector3.UP * 0.1, Vector3(0.134, 0.167, 0.128), ORANGE)
	for i in 12:
		var a := TAU * i / 12
		var out := radial(a) * r
		var b := out * 0.837 + Vector3.UP * h * 0.61
		strut(out * 0.986 + Vector3.UP * h * 0.857, b, 0.071, STEEL)
		strut(b, out * 0.359 + Vector3.UP * h * 0.824, 0.055, BRASS)
		if i % 2 == 0:
			drum(0.57 * h, 0.23 * h, 0.085 * r, coat, out * 0.835, 12)
			drum(0.637 * h, 0.068 * h, 0.093 * r, METAL, out * 0.835, 12)
			detail(a, 0.789 * h, 0.97 * r, Vector3(0.173, 0.14, 0.144), DARK)
			detail(a, 0.79 * h, 1.022 * r, Vector3(0.106, 0.058, 0.06), LAMP)


func _blade(a: float, r: float, h: float) -> void:
	var d := radial(a) * r
	var v := radial(a + PI / 2.0) * 0.076
	var foot := d * 1.496 - Vector3.UP * 0.58
	var heel := d * 0.97 - Vector3.UP * 0.058
	var end := d * 1.486 - Vector3.UP * 0.143
	var root := d * 0.97 + Vector3.UP * h * 0.276
	quad(foot + v, end + v, root + v, heel + v, BLUE)
	quad(heel - v, root - v, end - v, foot - v, DARK)
	quad(root + v, end + v, end - v, root - v, METAL)
	quad(end + v, foot + v, foot - v, end - v, ORANGE)
	strut(heel, foot, 0.101, ORANGE)


func tank(p: Dictionary, next_radius: float) -> void:
	var r: float = p.radius_m
	var h: float = p.height_m
	var top := h - (0.46 + absf(r - next_radius) * 0.443)
	var neck := next_radius * 0.957
	var coat: Color = TANK_COAT[p.id]
	drum(0, 0.377, r * 0.983, DARK)
	drum(0.018, 0.118, r * 1.012, STEEL)
	_bolts(0.213, r * 0.998, METAL)
	band(0.329, top - 0.329, r, BONE)
	band(0.37, 0.108, r * 1.012, GASKET)
	band(0.486, 0.172, r * 1.012, coat)
	band(0.689, 0.04, r * 1.011, GOLD)
	band(top - 0.4, 0.4, r * 1.005, coat)
	band(top - 0.45, 0.051, r * 1.011, DARK)
	for i in 16:
		var a := i * TAU / 16.0
		if i % 2 == 0:
			ring(top - 0.356, r * 1.019, top, r * 1.019, IVORY, Vector3.ZERO, 4, a, PI / 8)
		var d := radial(a)
		strut(d * r + Vector3.UP * top, d * neck + Vector3.UP * (h - 0.179), 0.068, METAL)
		if p.id == "cistern":
			detail(a, 0.548, 1.022 * r, Vector3(0.068, 0.59, 0.071), IVORY)
	ring(top, r, h - 0.173, neck, DARK)
	drum(h - 0.18, 0.18, neck, STEEL)
	drum(h - 0.15, 0.096, neck + 0.025, ORANGE)
	_bolts(h - 0.043, neck + 0.015, DARK)
	for i in 4:
		var a := TAU * i / 4 + 0.87
		var d := radial(a)
		var mid := 0.5 * (top + 0.366)
		detail(a, mid, r + 0.018, Vector3(0.16, top - 0.35, 0.083), STEEL)
		detail(a, mid, r + 0.062, Vector3(0.091, top - 0.47, 0.032), IVORY)
		drum(0.361, top - 0.356, 0.043, DARK, d.rotated(Vector3.UP, 0.154) * (r + 0.029), 10)
		for y in [0.41, mid, top - 0.28]:
			detail(a, y, r + 0.093, Vector3(0.291, 0.076, 0.09), GASKET)
		if p.index == 0:
			_blade(a, r, h)
	for i in 2:
		var a := PI * i + 1.62
		ring(0.68, r * 1.013, top - 0.412, r * 1.013, coat, Vector3.ZERO, 8, a - 0.2, 0.4)
		for j in 3:
			detail(a, top - 0.63 - 0.127 * j, r * 1.021, Vector3(0.268, 0.066, 0.028), IVORY)
		var door := Vector3(0.57, 0.53, 0.04)
		detail(a + 0.091, 1.051, r * 1.031, door, GASKET)
		detail(a + 0.091, 1.051, r * 1.05, door * 0.86, STEEL)
	for i in 2:
		var a := i * PI + 0.121
		var y := (top + 0.22) * 0.5
		detail(a, y - 0.38, r + 0.023, Vector3(0.603, 0.061, 0.032), coat)
		for signum in [-1, 1]:
			detail(a + 0.442 * signum, y, r + 0.023, Vector3(0.056, 0.62, 0.025), METAL)


func payload(id: String) -> void:
	# The flight capsule seats above a dedicated cargo band. The bay exposes
	# a different service fitting for each variant of the manifest.
	drum(0, 0.62, 1.017, DARK)
	drum(0.063, 0.046, 1.033, ORANGE)
	drum(0.548, 0.065, 1.047, METAL)
	for i in 10:
		var a := i * TAU / 10
		detail(a, 0.33, 1.014, Vector3(0.517, 0.411, 0.068), CARGO_COAT[id])
		match id:
			"survey":
				detail(a, 0.33, 1.067, Vector3(0.407, 0.311, 0.04), GLASS)
				for s in [-1, 1]:
					detail(a + 0.074 * s, 0.33, 1.093, Vector3(0.021, 0.318, 0.023), AQUA)
			"filters":
				for j in 5:
					detail(a, 0.204 + j * 0.064, 1.057, Vector3(0.402, 0.021, 0.045), IVORY)
			"relay":
				detail(a, 0.33, 1.057, Vector3(0.357, 0.194, 0.033), GASKET)
				detail(a, 0.386, 1.084, Vector3(0.221, 0.041, 0.021), LAMP)
			_:
				detail(a, 0.33, 1.057, Vector3(0.411, 0.053, 0.023), STEEL)
	var nose := Capsule.new()
	nose.build_capsule()
	_mesh.append_from(nose._mesh.commit(), 0, Transform3D(Basis.IDENTITY, Vector3.UP * 0.62))
