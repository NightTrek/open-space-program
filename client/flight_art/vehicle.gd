extends "res://client/flight_art/geometry.gd"
## Vela workboat family. Dimensions are expressed in local tank radii.

func build_stage(h: float, next_radius: float, booster: bool, index: int, interstage: bool) -> void:
	# A dark-bell nozzle, gimbal housing and exposed cooling jacket.
	ring(0, 0.65, 0.28, 0.53, GASKET)
	ring(0.28, 0.53, 0.55, 0.32, STEEL)
	ring(0.55, 0.32, 0.75, 0.48, DARK)
	ring(0.55, 0.3, 0, 0.61, GASKET)
	ring(0, 0.61, 0, 0.65, METAL)
	for i in 5:
		var y := 0.045 + i * 0.05
		ring(y, 0.67 - y * 0.425, y + 0.022, 0.66 - y * 0.425, STEEL)
	ring(0.63, 0.0, 0.63, 0.86, DARK)
	ring(0.63, 0.86, 0.82, 1, METAL)
	band(0.82, 0.36, 1, GASKET)
	drum(0.87, 0.13, 1.035, ORANGE)
	for i in 24:
		detail(i * TAU / 24, 1.08, 1, Vector3(0.065, 0.14, 0.045), STEEL)
	# Fuel tank shell. Deep marine stripe, collar bands and distinct stage markings.
	var shoulder := h - 0.72
	band(1.18, shoulder - 1.18, 1, WHITE)
	band(1.19, 0.15, 1.006, STEEL)
	band(1.41, 0.20, 1.006, ORANGE)
	band(1.67, 0.05, 1.006, GOLD)
	band(shoulder - 0.59, 0.53, 1.01, DARK)
	band(shoulder - 0.63, 0.05, 1.012, GASKET)
	for i in 12:
		var angle := TAU * i / 12
		if i % 2 == 0:
			ring(shoulder - 0.59, 1.014, shoulder - 0.06, 1.014, WHITE, Vector3.ZERO, 4,
				angle, TAU / 12)
		detail(angle, 0.72, 0.87, Vector3(0.055, 0.24, 0.1), GASKET)
	# The hull's vertical maintenance spine and two smaller feed pipes.
	for i in 4:
		var angle := 0.86 + TAU * i / 4
		var m := 0.5 * (1.0 + shoulder)
		detail(angle, m, 1.035, Vector3(0.15, shoulder - 1.08, 0.12), METAL)
		detail(angle, m, 1.103, Vector3(0.07, shoulder - 1.12, 0.025), WHITE)
		for y in [1.32, m, shoulder - 0.26]:
			detail(angle, y, 1.1, Vector3(0.23, 0.095, 0.07), GASKET)
		var pipe := radial(angle - 0.18) * 1.025
		drum(1.33, shoulder - 1.52, 0.042, DARK, pipe, 8)
	for i in 2:
		var angle := PI * i + 0.12
		var m := lerpf(1.7, shoulder - 0.6, 0.62)
		ring(1.72, 1.009, shoulder - 0.65, 1.009, ORANGE, Vector3.ZERO, 8, angle - 0.19, 0.38)
		for j in 3:
			detail(angle, m - 0.19 * j, 1.019, Vector3(0.29, 0.08, 0.024), WHITE)
		for j in index + 1:
			detail(angle + 0.41, shoulder - 0.83 - 0.15 * j,
				1.006, Vector3(0.2, 0.075, 0.02), DARK)
	if booster:
		for i in 4:
			_fin(i * TAU / 4 + 0.02)
		for i in 2:
			_fairing(1.55 + PI * i, h * 0.67)
	# The next nozzle rests inside the taper. The collar is intentionally open.
	var neck := next_radius * 0.93
	ring(shoulder, 1, h - 0.29, neck, METAL)
	ring(shoulder + 0.02, 1.005, h - 0.31, neck + 0.025, DARK)
	band(h - 0.29, 0.29, neck, GASKET)
	band(h - 0.25, 0.13, neck + 0.018, ORANGE)
	for i in 16:
		var d := radial(i * TAU / 16)
		strut(d * 1.0 + Vector3.UP * shoulder, d * neck + Vector3.UP * (h - 0.29), 0.045, STEEL)

	if interstage:
		# An expendable shroud wraps the upper bell up to its gimbal.
		var lip := h + 0.73 * next_radius
		band(h, lip - h, neck, DARK)
		band(lip - next_radius * 0.15, next_radius * 0.1, neck + 0.01, METAL)
		for j in 16:
			detail(j * TAU / 16, 0.5 * (h + lip), neck, Vector3(0.048, lip - h, 0.045), STEEL)


func _fin(angle: float) -> void:
	var direction := radial(angle)
	var side := direction.cross(Vector3.UP) * 0.06
	var a := direction * 0.94 + Vector3.UP * 0.63
	var b := direction * 1.63 + Vector3.UP * 0.32
	var c := direction * 1.59 + Vector3.UP * 0.74
	var d := direction * 0.94 + Vector3.UP * 2.03
	quad(a + side, b + side, c + side, d + side, DARK)
	quad(d - side, c - side, b - side, a - side, DARK)
	quad(d + side, c + side, c - side, d - side, METAL)
	quad(c + side, b + side, b - side, c - side, ORANGE)
	quad(b + side, a + side, a - side, b - side, STEEL)


func _fairing(angle: float, height: float) -> void:
	var pos := radial(angle) * 1.12
	ring(1.04, 0.2, 1.4, 0.39, STEEL, pos, 24)
	drum(1.4, height - 1.4, 0.39, WHITE, pos, 24)
	drum(height - 0.32, 0.16, 0.403, ORANGE, pos, 24)
	ring(height, 0.39, height + 0.48, 0.26, WHITE, pos, 24)
	ring(height + 0.48, 0.26, height + 0.79, 0.025, DARK, pos, 24)
	detail(angle, 0.5 * height + 0.67, 1.51, Vector3(0.09, height - 1.46, 0.04), STEEL)


func build_capsule() -> void:
	# Tiled heat shield, service hatch, pressure cabin and recovery canister.
	ring(0, 0, 0, 0.86, GASKET)
	ring(0, 0.86, 0.14, 1.04, GASKET)
	band(0.14, 0.18, 1.04, DARK)
	band(0.20, 0.055, 1.047, GOLD)
	ring(0.32, 1.04, 0.59, 0.96, METAL)
	ring(0.59, 0.96, 1.42, 0.81, WHITE)
	ring(1.42, 0.81, 1.88, 0.64, GASKET)
	ring(1.88, 0.64, 2.25, 0.32, WHITE)
	drum(2.25, 0.09, 0.32, DARK)
	ring(2.34, 0.32, 2.43, 0.22, ORANGE)
	drum(2.43, 0.025, 0.22, STEEL)
	for i in 10:
		var angle := TAU * i / 10
		ring(1.47, 0.807, 1.83, 0.674, AQUA, Vector3.ZERO, 4, angle - 0.22, 0.44)
		ring(1.52, 0.792, 1.79, 0.697, GLASS, Vector3.ZERO, 4, angle - 0.19, 0.38)
		detail(angle, 0.41, 1.027, Vector3(0.18, 0.068, 0.043), GASKET)
		detail(angle, 0.41, 1.056, Vector3(0.09, 0.025, 0.021), LAMP)
	for i in 4:
		var a := PI * i * 0.5
		detail(a, 0.95, 0.896, Vector3(0.46, 0.61, 0.105), STEEL)
		detail(a, 0.93, 0.968, Vector3(0.38, 0.49, 0.048), WHITE)
		detail(a, 0.99, 0.998, Vector3(0.21, 0.07, 0.054), ORANGE)
		detail(a + 0.58, 0.77, 0.924, Vector3(0.15, 0.14, 0.08), DARK)


func build_chute() -> void:
	# Curved gores with raised seams and suspension lines, in canopy radii.
	var gores := 24
	for i in gores:
		var a := TAU * i / gores
		var color := WHITE if i % 3 == 0 else ORANGE
		var seam := radial(a)
		var rim := seam * 0.99
		strut(Vector3.DOWN * 1.48 + seam * 0.09, rim, 0.006, WHITE)
		for j in 7:
			var start := 1.46 * j / 7
			var end := 1.46 * (j + 1) / 7
			var r0 := cos(start)
			var r1 := cos(end)
			var y0 := 0.60 * sin(start)
			var y1 := 0.60 * sin(end)
			var stripe := DARK if j == 0 else color
			ring(y0, r0, y1, r1, stripe, Vector3.ZERO, 4, a, TAU / gores)
			strut(seam * r0 + Vector3.UP * y0, seam * r1 + Vector3.UP * y1, 0.008, WHITE)
