extends "res://client/flight_art/geometry.gd"
## Brine Cut expedition hardware. Rigid assemblies share vertex-painted meshes.
const CREAM := Color("f6ede0")
const BRASS := Color("c38143")
const DEEP := Color("133747")
const TILE := Color("cfdbda")
const VISOR := Color("fa9e36")


func sphere(center: Vector3, radii: Vector3, color: Color, sides := 20) -> void:
	var start := -PI * 0.5
	for i in 12:
		var end := (i + 1) * PI / 12 - PI * 0.5
		ring(sin(start) * radii.y, maxf(0, cos(start) * radii.x),
			sin(end) * radii.y, maxf(0, cos(end) * radii.x), color, center, sides)
		start = end


func lander() -> void:
	# Expansion bell and a replaceable service bay below the pressure shell.
	ring(0.33, 0.47, 1.07, 0.20, DARK)
	for i in 5:
		band(0.35 + i * 0.13, 0.038, 0.485 - i * 0.047, BRASS)
	drum(0.94, 0.36, 1.27, GASKET, Vector3.ZERO, 12)
	drum(1.02, 0.14, 1.32, BRASS, Vector3.ZERO, 12)
	drum(1.26, 0.58, 1.33, DARK, Vector3.ZERO, 12)
	drum(1.76, 0.10, 1.38, AQUA, Vector3.ZERO, 12)
	drum(1.88, 1.16, 1.25, CREAM, Vector3.ZERO, 12)
	ring(3.04, 1.25, 3.51, 0.89, TILE, Vector3.ZERO, 12)
	drum(3.48, 0.17, 0.90, DARK, Vector3.ZERO, 12)
	drum(3.65, 0.075, 0.83, ORANGE, Vector3.ZERO, 12)
	drum(3.72, 0.12, 0.59, WHITE, Vector3.ZERO, 12)
	drum(3.84, 0.04, 0.39, GASKET)
	for i in 12:
		var a := (i + 0.5) * TAU / 12
		detail(a, 2.45, 1.213, Vector3(0.562, 1.01, 0.042), CREAM if i % 3 else TILE)
		detail(a, 2.05, 1.247, Vector3(0.56, 0.135, 0.045), ORANGE if i % 3 else DEEP)
		detail(a, 2.69, 1.268, Vector3(0.508, 0.45, 0.071), DARK)
		detail(a, 2.69, 1.310, Vector3(0.436, 0.35, 0.037), GLASS)
		detail(a, 2.79, 1.337, Vector3(0.398, 0.047, 0.018), AQUA)
		for edge in [-0.235, 0.235]:
			box(radial(a) * 1.26 + Vector3.UP * 2.25 + radial(a + PI / 2) * edge,
				Vector3(0.027, 0.057, 0.024), STEEL, Basis(Vector3.UP, a))
		detail(a, 1.55, 1.312, Vector3(0.48, 0.36, 0.13), STEEL)
		for j in 4:
			detail(a, 1.43 + j * 0.075, 1.39, Vector3(0.385, 0.035, 0.036), GASKET)
	for i in 4:
		var a := TAU * i / 4.0
		var d := radial(a)
		var side := radial(a + PI * 0.5)
		var knee := d * 1.90 + Vector3.UP * 1.16
		var foot := d * 2.56 + Vector3.UP * 0.14
		drum(0.0, 0.10, 0.315, STEEL, foot - Vector3.UP * 0.14, 10)
		ring(0.10, 0.288, 0.20, 0.10, BRASS, foot - Vector3.UP * 0.14, 10)
		strut(foot, knee, 0.166, DARK)
		strut(foot.lerp(knee, 0.2), foot.lerp(knee, 0.75), 0.175, CREAM)
		strut(foot.lerp(knee, 0.3), foot.lerp(knee, 0.43), 0.183, ORANGE)
		for signum in [-1, 1]:
			var bracket: Vector3 = d * 1.08 + side * signum * 0.55 + Vector3.UP * 1.66
			strut(bracket, knee, 0.13, ORANGE)
			strut(bracket - Vector3.UP * 0.48, foot.lerp(knee, 0.32), 0.071, METAL)
		sphere(knee, Vector3(0.14, 0.14, 0.14), BRASS, 12)
		var tank := radial(a + PI * 0.25) * 1.44
		sphere(tank + Vector3.UP * 1.39, Vector3(0.326, 0.40, 0.326), BRASS)
		drum(1.39, 0.68, 0.326, ORANGE, tank)
		sphere(tank + Vector3.UP * 2.07, Vector3(0.327, 0.30, 0.327), TILE)
		for h in [1.46, 1.88]:
			drum(h, 0.085, 0.348, DEEP, tank)
		detail(a, 1.84, 1.38, Vector3(0.23, 0.064, 0.092), LAMP)
	# Sliding hatch, lit sill, handrails and individual tread plates.
	var hatch := 0.55
	var out := radial(hatch)
	var across := radial(hatch + PI / 2)
	detail(hatch, 2.48, 1.37, Vector3(0.92, 1.23, 0.17), DEEP)
	detail(hatch, 2.46, 1.475, Vector3(0.76, 1.10, 0.057), CREAM)
	detail(hatch, 2.65, 1.512, Vector3(0.42, 0.32, 0.067), GLASS)
	detail(hatch, 2.23, 1.512, Vector3(0.29, 0.07, 0.058), ORANGE)
	detail(hatch, 3.08, 1.49, Vector3(0.72, 0.048, 0.042), LAMP)
	for signum in [-1, 1]:
		var sill: Vector3 = out * 1.67 + Vector3.UP * 1.89 + across * (0.32 * signum)
		strut(sill, sill + out * 0.92 - Vector3.UP * 1.79, 0.05, STEEL)
		strut(sill, sill + Vector3.UP * 0.99, 0.041, GOLD)
	for j in 9:
		detail(hatch, 1.87 - 0.21 * j, 1.67 + j * 0.106, Vector3(0.67, 0.044, 0.15), TILE)
	# Survey aerial and two banks of sun tracking cells.
	var base := Vector3(-0.49, 0, 0.12)
	drum(3.69, 0.98, 0.043, METAL, base)
	drum(4.50, 0.11, 0.092, RED, base)
	ring(4.41, 0.098, 4.57, 0.34, CREAM, base)
	drum(4.57, 0.018, 0.34, STEEL, base)
	drum(4.57, 0.17, 0.027, GASKET, base)
	drum(3.72, 0.71, 0.048, AQUA, -base)
	drum(4.43, 0.09, 0.074, LAMP, -base)
	for signum in [-1, 1]:
		var panel := Vector3(1.99 * signum, 3.32, -0.22)
		strut(Vector3(0, 3.37, -0.22), panel, 0.088, BRASS)
		_cells(panel, Vector2(1.43, 0.86))


func _cells(center: Vector3, span: Vector2) -> void:
	var tilt := Basis(Vector3.RIGHT, 0.43)
	box(center, Vector3(span.x, 0.052, span.y), STEEL, tilt)
	for i in 6:
		for j in 3:
			var p := Vector3((i - 2.5) * span.x / 6, 0.033, (j - 1) * span.y / 3)
			box(center + tilt * p, Vector3(span.x * 0.152, 0.019, span.y * 0.296), Color("29456c"), tilt)


func rover() -> void:
	box(Vector3(0, 0.49, 0), Vector3(1.32, 0.36, 2.16), DARK)
	box(Vector3(0, 0.71, 0), Vector3(1.47, 0.24, 2.39), TILE)
	box(Vector3(0, 0.89, 0.97), Vector3(1.42, 0.28, 0.43), ORANGE)
	box(Vector3(0, 0.83, -0.80), Vector3(1.37, 0.43, 0.68), BRASS)
	box(Vector3(0, 1.18, -0.2), Vector3(0.68, 0.82, 0.11), DEEP)
	for side in [-1, 1]:
		var front := Vector3(0.54 * side, 0.88, 1.22)
		box(front, Vector3(0.29, 0.20, 0.074), GASKET)
		box(front + Vector3.BACK * 0.055, Vector3(0.21, 0.132, 0.056), LAMP)
		for j in 3:
			var wheel := Vector3(0.83 * side, 0.34, 0.86 * (j - 1))
			strut(wheel, wheel + Vector3(-0.38 * side, 0.36, -0.26), 0.14, STEEL)
			strut(wheel, wheel + Vector3(-0.38 * side, 0.36, 0.26), 0.067, GOLD)
		var arch := Vector3(side * 0.61, 1.75, -0.47)
		strut(arch, arch + Vector3.DOWN * 1.12, 0.08, ORANGE)
		strut(arch, arch + Vector3(0.0, -0.89, 1.12), 0.067, ORANGE)
		box(Vector3(side * 0.64, 0.88, -1.17), Vector3(0.14, 0.14, 0.10), RED)
	_cells(Vector3(0, 1.84, -0.63), Vector2(1.51, 0.58))
	var pole := Vector3(-0.55, 0.0, -1.0)
	drum(0.99, 1.46, 0.033, DARK, pole, 8)
	drum(2.42, 0.11, 0.061, LAMP, pole, 8)


# Rotate this assembly about its local Y axle.
func wheel() -> void:
	drum(-0.135, 0.27, 0.307, GASKET, Vector3.ZERO, 22)
	for i in 18:
		detail(i * TAU / 18, 0, 0.312, Vector3(0.061, 0.285, 0.028), DARK)
	for signum in [-1, 1]:
		drum(signum * 0.15 - 0.021, 0.042, 0.201, STEEL, Vector3.ZERO, 12)
		drum(signum * 0.18 - 0.024, 0.048, 0.113, ORANGE, Vector3.ZERO, 12)
		drum(signum * 0.20 - 0.018, 0.036, 0.051, GASKET, Vector3.ZERO, 8)


func suit() -> void:
	# Pelvis at local origin. Helmet and backpack remain rigid relative to the torso.
	sphere(Vector3(0, 0.15, 0), Vector3(0.249, 0.25, 0.249), DARK)
	drum(0.14, 0.44, 0.26, CREAM, Vector3.ZERO, 12)
	drum(0.15, 0.078, 0.268, ORANGE, Vector3.ZERO, 12)
	drum(0.59, 0.086, 0.221, DEEP, Vector3.ZERO, 16)
	box(Vector3(0, 0.33, -0.253), Vector3(0.46, 0.60, 0.28), TILE)
	box(Vector3(0, 0.35, -0.40), Vector3(0.36, 0.49, 0.055), DEEP)
	box(Vector3(0, 0.49, -0.435), Vector3(0.252, 0.075, 0.023), LAMP)
	for i in 4:
		box(Vector3(0, 0.22 + i * 0.052, -0.437), Vector3(0.237, 0.022, 0.027), METAL)
	box(Vector3(0, 0.42, 0.24), Vector3(0.31, 0.23, 0.084), DEEP)
	box(Vector3(0, 0.46, 0.289), Vector3(0.22, 0.043, 0.033), LAMP)
	sphere(Vector3(0, 0.83, 0.002), Vector3(0.256, 0.257, 0.256), CREAM)
	sphere(Vector3(0, 0.827, 0.084), Vector3(0.24, 0.205, 0.24), GASKET)
	sphere(Vector3(0, 0.837, 0.122), Vector3(0.22, 0.161, 0.22), VISOR)
	for side in [-1, 1]:
		box(Vector3(side * 0.243, 0.823, 0.0), Vector3(0.068, 0.17, 0.15), ORANGE)
		box(Vector3(side * 0.243, 0.85, 0.085), Vector3(0.055, 0.044, 0.044), LAMP)
		sphere(Vector3(side * 0.245, 0.525, 0), Vector3.ONE * 0.129, TILE, 12)


func limb(arm: bool, lower: bool) -> void:
	var length := 0.31 if arm else 0.385
	var radius := 0.093 if arm else 0.116
	sphere(Vector3.ZERO, Vector3.ONE * radius * 1.01, DARK, 12)
	drum(-length + 0.021, length - 0.061, radius, CREAM, Vector3.ZERO, 12)
	drum(-length + 0.078, 0.046, radius + 0.005, ORANGE, Vector3.ZERO, 12)
	if lower and not arm:
		box(Vector3(0, -length + 0.02, 0.065), Vector3(0.197, 0.16, 0.343), DARK)
		box(Vector3(0, -length + 0.031, 0.139), Vector3(0.21, 0.097, 0.229), TILE)
	if lower and arm:
		sphere(Vector3(0, -length, 0), Vector3(0.076, 0.113, 0.076), TILE, 12)


func beacon() -> void:
	for j in 3:
		var leg := radial(TAU * j / 3) * 0.43
		strut(leg, Vector3.UP * 0.62, 0.058, STEEL)
		drum(0.0, 0.055, 0.082, DARK, leg, 8)
	drum(0.45, 0.55, 0.138, ORANGE, Vector3.ZERO, 10)
	drum(0.98, 1.13, 0.046, METAL, Vector3.ZERO, 8)
	drum(1.39, 0.21, 0.12, LAMP, Vector3.ZERO, 10)
	drum(2.07, 0.12, 0.091, RED, Vector3.ZERO, 10)
	box(Vector3(0.285, 1.85, 0), Vector3(0.55, 0.25, 0.055), AQUA)
	box(Vector3(0.15, 1.85, 0), Vector3(0.068, 0.252, 0.061), CREAM)


func crystal(id: int) -> void:
	var tint: Color = [Color("7dfffd"), Color("7de7ed"), Color("ffc074"), Color("75bcff")][id]
	for i in 9:
		var dir := radial(2.39 * i)
		var base := dir * i * 0.084
		var peak := base + dir * 0.13 + Vector3.UP * (0.67 + 0.5 * cos(i * 1.44))
		var low := base - Vector3.UP * 0.23
		for j in 5:
			var a := radial(TAU * j / 5) * 0.172
			var b := radial(TAU * (j+1) / 5) * 0.172
			var shade := tint.darkened(0.32 if (j % 2) == 1 else 0.07)
			var neck := peak - Vector3.UP * 0.22
			quad(low + a, low + b, neck + b, neck + a, shade)
			quad(neck + a, neck + b, peak + b * 0.02, peak + a * 0.02, tint.lightened(0.18))
