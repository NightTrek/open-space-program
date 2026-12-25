extends "res://client/flight_art/geometry.gd"
## Sea launch deck and service gantry in units of assembled vehicle height.

const HULL := Color("344655")
const FOG := Color("bbc3c2")
const SUN := Color("fff3c9")


func build() -> void:
	# Sunk outer pontoons, steel grid, yellow tow points, perimeter lifelines.
	box(Vector3(0, -0.176, 0), Vector3(1.84, 0.079, 1.16), DARK)
	box(Vector3(0, -0.128, 0), Vector3(1.88, 0.026, 1.20), HULL)
	box(Vector3(0, -0.146, 0), Vector3(1.87, 0.009, 1.18), ORANGE)
	for i in 19:
		var x := i * 0.1 - 0.90
		box(Vector3(x, -0.114, 0), Vector3(0.096, 0.006, 1.16), STEEL)
		for s in [-1, 1]:
			box(Vector3(x, -0.175, 0.584 * s), Vector3(0.014, 0.06, 0.014), GASKET)
			box(Vector3(x, -0.133, 0.6 * s), Vector3(0.023, 0.008, 0.008), LAMP)
			box(Vector3(x, -0.087, 0.572 * s), Vector3(0.004, 0.05, 0.004), GOLD)
			if i % 3 == 0:
				drum(-0.109, 0.027, 0.016, GOLD, Vector3(x, 0, 0.51 * s), 10)
				drum(-0.082, 0.01, 0.022, GASKET, Vector3(x, 0, 0.51 * s), 10)
	for s in [-1, 1]:
		for y in [-0.059, -0.086]:
			box(Vector3(0, y, 0.572 * s), Vector3(1.81, 0.003, 0.003), GOLD)
		box(Vector3(0, -0.109, 0.426 * s), Vector3(1.79, 0.003, 0.009), WHITE)
		box(Vector3(0, -0.108, 0.442 * s), Vector3(1.79, 0.003, 0.005), GOLD)
		for i in 8:
			box(Vector3(s * 0.42, -0.11, 0.05 + i * 0.048), Vector3(0.072, 0.005, 0.018), WHITE)
	# Flame trench, segmented hazard stripes and four pneumatic support arms.
	drum(-0.109, 0.032, 0.31, DARK, Vector3.ZERO, 12)
	drum(-0.077, 0.006, 0.272, HULL)
	drum(-0.071, 0.005, 0.229, GASKET)
	for i in 48:
		var a := i * TAU / 48
		ring(-0.065, 0.218, -0.065, 0.181, GOLD if i % 2 else GASKET, Vector3.ZERO, 2, a, TAU / 48)
		ring(-0.11, 0.366, -0.11, 0.358, WHITE, Vector3.ZERO, 2, a, TAU / 54)
		detail(a, -0.063, 0.247, Vector3(0.016, 0.011, 0.011), METAL)
	for i in 4:
		var a := i * PI / 2 + PI / 4
		var d := radial(a)
		detail(a, -0.035, 0.130, Vector3(0.056, 0.065, 0.050), STEEL)
		strut(d * 0.18 + Vector3.DOWN * 0.055, d * 0.073 + Vector3.UP * 0.034, 0.022, ORANGE)
		detail(a, 0.025, 0.087, Vector3(0.067, 0.015, 0.054), GASKET)
		detail(a, -0.014, 0.157, Vector3(0.023, 0.008, 0.008), LAMP)
	_tower()
	_controls()


func _tower() -> void:
	var base := Vector3(-0.357, 0, -0.146)
	var width := 0.068
	for x in [-width, width]:
		for z in [-width, width]:
			box(base + Vector3(x, 0.403, z), Vector3(0.018, 1.024, 0.018), ORANGE)
			box(base + Vector3(x, 0.18, z), Vector3(0.023, 0.055, 0.023), WHITE)
			box(base + Vector3(x, 0.60, z), Vector3(0.023, 0.055, 0.023), WHITE)
			box(base + Vector3(x, 0.925, z), Vector3(0.014, 0.02, 0.014), RED)
	for i in 7:
		var y := i * 0.141 - 0.088
		var deck := base + Vector3.UP * y
		box(deck, Vector3(0.17, 0.014, 0.17), DARK)
		box(deck + Vector3.UP * 0.006, Vector3(0.171, 0.004, 0.171), FOG)
		for side in 4:
			var face := radial(side * PI / 2)
			var tangent := radial((side + 1) * PI / 2)
			var a := deck + (face - tangent) * width
			var b := deck + (face + tangent) * width
			strut(a, b + Vector3.UP * 0.141, 0.008, ORANGE)
			strut(b, a + Vector3.UP * 0.141, 0.008, ORANGE)
			strut(a + Vector3.UP * 0.04, b + Vector3.UP * 0.04, 0.003, GOLD)
		box(deck + Vector3(0, -0.008, 0.086), Vector3(0.067, 0.005, 0.003), LAMP)
	for i in 3:
		drum(-0.10, 0.97, 0.009, METAL, base + Vector3(-0.022 + 0.024 * i, 0, 0.03), 10)
	for y in [0.24, 0.61, 0.78]:
		var inner := base + Vector3(0.067, y, 0.017)
		var outer := Vector3(-0.081, y, -0.028)
		strut(inner, outer, 0.034, HULL)
		strut(inner + Vector3.DOWN * 0.09, outer, 0.016, GOLD)
		strut(inner + Vector3.UP * 0.038, outer + Vector3.UP * 0.038, 0.004, ORANGE)
		box(outer, Vector3(0.045, 0.053, 0.062), FOG)
		for i in 4:
			strut(inner.lerp(outer, 0.25 * i), inner.lerp(outer, 0.25 * i) + Vector3.UP * 0.038, 0.004, GOLD)
	var top := base + Vector3.UP * 0.915
	box(top, Vector3(0.20, 0.023, 0.17), HULL)
	box(top + Vector3.UP * 0.015, Vector3(0.203, 0.007, 0.175), GOLD)
	drum(0.92, 0.154, 0.005, WHITE, base, 8)
	drum(1.074, 0.013, 0.008, RED, base, 8)
	for s in [-1, 1]:
		strut(base + Vector3(0, 1.04, 0), top + Vector3(width * s, 0, width * s), 0.0025, STEEL)


func _controls() -> void:
	# Tracking cabin, painted service drums and lightning masts.
	var cabin := Vector3(0.60, -0.02, -0.32)
	box(cabin, Vector3(0.41, 0.18, 0.29), HULL)
	box(cabin + Vector3.UP * 0.05, Vector3(0.425, 0.064, 0.301), WHITE)
	for i in 8:
		box(cabin + Vector3(-0.17 + i * 0.048, 0.05, 0.153), Vector3(0.039, 0.037, 0.012), GLASS)
	box(cabin + Vector3.UP * 0.09, Vector3(0.46, 0.015, 0.32), GASKET)
	for x in [0.47, 0.59, 0.71]:
		var p := Vector3(x, 0, -0.028)
		drum(-0.11, 0.13, 0.055, FOG, p, 16)
		drum(-0.072, 0.04, 0.056, ORANGE, p, 16)
		drum(0.02, 0.017, 0.029, STEEL, p, 16)
	for side in [-1, 1]:
		var p := Vector3(0.79 * side, 0, -0.46)
		drum(-0.11, 0.57, 0.007, DARK, p, 10)
		drum(0.46, 0.14, 0.004, WHITE, p, 8)
		drum(0.60, 0.013, 0.008, RED, p, 10)
		for i in 4:
			box(p + Vector3(-0.038 + 0.025 * i, 0.37, 0.017),
				Vector3(0.022, 0.043, 0.012), SUN)
			box(p + Vector3(-0.038 + 0.025 * i, 0.37, 0.025),
				Vector3(0.019, 0.035, 0.005), LAMP)
		strut(p + Vector3.UP * 0.31, p + Vector3(0.118, -0.09, 0), 0.002, STEEL)
