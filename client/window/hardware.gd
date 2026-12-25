extends "res://client/flight_art/geometry.gd"
## Meridian pressure structures, radiators, sun collectors and lander.
## Longitudinal axis +Y. One mesh for each rigid assembly.

const IVORY := Color("f6efdb")
const BERYL := Color("87d4d7")
const COPPER := Color("a44f35")
const CELL := Color("273870")
const WAFER := Color("3c578b")
const BRASS := Color("e49d42")


func cap(center: Vector3, radius: float, color: Color) -> void:
	for i in 8:
		var a := PI * (i / 8.0 - 0.5)
		var b := a + PI / 8
		ring(radius * sin(a), maxf(0.0, radius * cos(a)), radius * sin(b),
			maxf(0.0, radius * cos(b)), color, center, 16)


func dish(center: Vector3, radius: float) -> void:
	drum(0, 0.48 * radius, 0.105 * radius, GASKET, center, 12)
	for i in 4:
		var a := 0.25 * i
		var b := a + 0.25
		var z0 := radius * (0.45 + 0.4 * a * a)
		var z1 := radius * (0.45 + 0.4 * b * b)
		ring(z0, a * radius, z1, b * radius, IVORY, center, 24)
		ring(z1, b * radius, z0, a * radius, WHITE, center + Vector3.UP * 0.015, 24)
	for i in 6:
		strut(center + radial(i * TAU / 6) * radius * 0.83 + Vector3.UP * radius * 0.78,
			center + Vector3.UP * radius * 1.21, 0.018, STEEL)
	drum(radius * 1.17, radius * 0.14, 0.099 * radius, GOLD, center, 12)


func dock() -> void:
	drum(-0.25, 0.16, 0.91, GASKET)
	drum(-0.09, 0.095, 0.86, STEEL)
	drum(0.0, 0.022, 0.71, AQUA)
	drum(0.021, 0.028, 0.6, DARK)
	drum(0.047, 0.117, 0.53, METAL)
	drum(0.164, 0.142, 0.482, GASKET)
	for i in 12:
		detail(i * TAU / 12, -0.02, 0.89, Vector3(0.087, 0.16, 0.106), BRASS)
		strut(radial(i * TAU / 12) * 0.86 - Vector3.UP * 0.19,
			radial(i * TAU / 12) * 0.4 - Vector3.UP * 0.68, 0.069, WHITE)


func bus() -> void:
	drum(-1.77, 3.4, 1.12, IVORY, Vector3.ZERO, 24)
	drum(-1.65, 0.22, 1.146, BERYL, Vector3.ZERO, 24)
	drum(-0.44, 0.88, 1.22, DARK, Vector3.ZERO, 24)
	drum(-0.37, 0.14, 1.24, BRASS, Vector3.ZERO, 24)
	drum(1.43, 0.23, 1.15, ORANGE, Vector3.ZERO, 24)
	for i in 16:
		var a := i * TAU / 16.0
		detail(a, 0.89, 1.102, Vector3(0.317, 0.713, 0.09), STEEL)
		detail(a, 0.91, 1.156, Vector3(0.267, 0.626, 0.034), IVORY)
		detail(a, -0.92, 1.133, Vector3(0.266, 0.62, 0.068), DARK)
		for j in 5:
			detail(a, -1.12 + j * 0.092, 1.182, Vector3(0.232, 0.033, 0.049), METAL)
		if i % 4 == 0:
			detail(a, 0.14, 1.229, Vector3(0.131, 0.142, 0.092), LAMP)
	for i in 4:
		var a := TAU * i / 4.0 + 0.54
		var at := radial(a) * 1.35
		cap(at - Vector3.UP * 1.02, 0.263, COPPER)
		drum(-1.02, 2.15, 0.262, BRASS, at, 16)
		cap(at + Vector3.UP * 1.13, 0.262, IVORY)
		for y in [-0.93, -0.34, 0.42, 0.99]:
			drum(y, 0.08, 0.278, DARK, at, 16)
		drum(-1.45, 2.92, 0.047, STEEL, at * 1.19, 8)
	for side in [-1, 1]:
		var root := Vector3(side * 1.01, 0, 0)
		strut(root, root * 2.12, 0.37, GASKET)
		strut(root * 1.38, root * 1.7, 0.415, ORANGE)
		for dy in [-1.23, 1.29]:
			strut(root + Vector3.UP * dy, root * 2.05, 0.086, STEEL)
		var rail := Vector3(0, 0, side * 1.39)
		box(rail, Vector3(0.811, 1.57, 0.334), IVORY)
		for j in 7:
			box(rail + Vector3(0, -0.594 + j * 0.19, side * 0.184), Vector3(0.59, 0.071, 0.044), STEEL)
	dish(Vector3(0, 0.88, 1.62), 0.81)
	strut(Vector3(0, 0.89, 1.21), Vector3(0, 0.89, 1.71), 0.176, STEEL)
	drum(0.2, 2.32, 0.036, METAL, Vector3(0, 0, -1.46), 8)
	drum(2.42, 0.158, 0.07, RED, Vector3(0, 0, -1.46), 8)


func wing(side: int) -> void:
	box(Vector3(3.21 * side, 0, 0), Vector3(6.7, 0.114, 0.18), STEEL)
	for j in 3:
		for half in [-1, 1]:
			var center := Vector3((1.079 + 2.254 * j) * side, half * 0.894, 0)
			box(center, Vector3(2.147, 1.65, 0.059), BRASS)
			box(center, Vector3(2.082, 1.574, 0.067), GASKET)
			for ix in 8:
				for iy in 5:
					var v := center + Vector3((ix - 3.5) * 0.251, (iy - 2) * 0.301, 0)
					box(v, Vector3(0.235, 0.285, 0.081), CELL if (ix + iy) % 4 else WAFER)
			box(center + Vector3(0, half * 0.857, 0), Vector3(2.213, 0.051, 0.087), IVORY)
			box(center + Vector3(side * 1.1, 0, 0), Vector3(0.08, 0.915, 0.089), METAL)
	box(Vector3(side * 6.76, 0, 0), Vector3(0.09, 0.121, 0.194), LAMP if side > 0 else RED)


func lander() -> void:
	# Brine Cut service bay and pressurized survey cabin, centered at its belt.
	ring(-1.92, 0.465, -1.02, 0.236, GASKET)
	ring(-1.908, 0.422, -1.92, 0.465, STEEL)
	for j in 6:
		drum(-1.89 + 0.14 * j, 0.036, 0.472 - j * 0.036, COPPER)
	drum(-1.23, 0.92, 1.302, DARK, Vector3.ZERO, 12)
	drum(-1.15, 0.133, 1.34, BRASS, Vector3.ZERO, 12)
	drum(-0.49, 0.114, 1.36, AQUA, Vector3.ZERO, 12)
	drum(-0.34, 1.204, 1.241, IVORY, Vector3.ZERO, 12)
	ring(0.855, 1.241, 1.34, 0.882, METAL, Vector3.ZERO, 12)
	drum(1.33, 0.12, 0.891, GASKET, Vector3.ZERO, 12)
	drum(1.45, 0.071, 0.824, ORANGE, Vector3.ZERO, 12)
	drum(1.51, 0.11, 0.566, WHITE, Vector3.ZERO, 12)
	for i in 12:
		var a := (i + 0.5) * TAU / 12
		detail(a, 0.28, 1.217, Vector3(0.544, 1.02, 0.036), IVORY if i % 3 else WHITE)
		detail(a, 0.54, 1.251, Vector3(0.52, 0.448, 0.053), DARK)
		detail(a, 0.54, 1.28, Vector3(0.438, 0.335, 0.034), GLASS)
		detail(a, 0.629, 1.308, Vector3(0.379, 0.049, 0.018), AQUA)
		detail(a, -0.137, 1.268, Vector3(0.537, 0.119, 0.045), ORANGE if i % 3 else DARK)
		detail(a, -0.761, 1.293, Vector3(0.587, 0.368, 0.071), STEEL)
		for j in 4:
			detail(a, -0.881 + 0.078 * j, 1.342, Vector3(0.524, 0.031, 0.044), GASKET)
	for i in 4:
		var a := TAU * i / 4.0
		var knee := radial(a) * 1.87 - Vector3.UP * 1.045
		var foot := radial(a) * 2.56 - Vector3.UP * 2.08
		drum(-0.14, 0.095, 0.331, STEEL, foot, 10)
		ring(-0.045, 0.321, 0.046, 0.136, BRASS, foot, 10)
		strut(knee, foot, 0.17, DARK)
		strut(knee.lerp(foot, 0.25), knee.lerp(foot, 0.8), 0.177, IVORY)
		strut(knee.lerp(foot, 0.52), knee.lerp(foot, 0.68), 0.182, ORANGE)
		for signum in [-1, 1]:
			var pin: Vector3 = radial(a) * 1.14 + radial(a + PI / 2) * signum * 0.58 - Vector3.UP * 0.52
			strut(pin, knee, 0.132, ORANGE)
			strut(pin - Vector3.UP * 0.45, knee.lerp(foot, 0.72), 0.079, METAL)
		cap(knee, 0.154, GOLD)
		var tank := radial(a + PI / 4) * 1.452
		cap(tank - Vector3.UP * 0.81, 0.328, BRASS)
		drum(-0.81, 0.69, 0.324, ORANGE, tank, 18)
		cap(tank - Vector3.UP * 0.12, 0.325, WHITE)
		for k in [-0.73, -0.32]:
			drum(k, 0.089, 0.354, DARK, tank, 18)
		detail(a, -0.42, 1.36, Vector3(0.181, 0.119, 0.121), LAMP)
	dish(Vector3(-0.49, 1.48, 0.12), 0.531)
	for side in [-1, 1]:
		var pos := Vector3(1.99 * side, 1.13, -0.22)
		var tilt := Basis(Vector3.RIGHT, 0.46)
		strut(Vector3(0, 1.17, -0.22), pos, 0.087, BRASS)
		box(pos, Vector3(1.44, 0.054, 0.873), STEEL, tilt)
		for ix in 6:
			for iz in 3:
				var p := pos + tilt * Vector3((ix - 2.5) * 0.235, 0, (iz - 1) * 0.283)
				box(p, Vector3(0.215, 0.081, 0.26), CELL, tilt)


func cabin() -> void:
	# Splayed window reveal, retaining rails and screw heads around the pilot eye.
	var edges := [
		Vector3(-0.385, 0.308, -1.05), Vector3(0.385, 0.308, -1.05),
		Vector3(0.608, 0.118, -1.05), Vector3(0.608, -0.113, -1.05),
		Vector3(0.356, -0.264, -1.05), Vector3(-0.356, -0.264, -1.05),
		Vector3(-0.608, -0.113, -1.05), Vector3(-0.608, 0.118, -1.05)]
	for i in edges.size():
		var a: Vector3 = edges[i]
		var b: Vector3 = edges[(i + 1) % edges.size()]
		quad(a, b, b * Vector3(2, 2, 1), a * Vector3(2, 2, 1), GASKET)
		strut(a, b, 0.078, STEEL)
		strut(a + Vector3.BACK * 0.04, b + Vector3.BACK * 0.04, 0.029, DARK)
		var gold := Vector3(0.956, 0.954, 0.941)
		strut(a * gold, b * gold, 0.011, BRASS)
		var inner := Vector3(0.921, 0.915, 0.95)
		strut(a * inner, b * inner, 0.024, GASKET)
		var studs := ceili((b - a).length() / 0.054)
		for j in studs:
			var p := a.lerp(b, (j + 0.5) / studs) + Vector3.BACK * 0.055
			box(p, Vector3(0.012, 0.012, 0.006), METAL)
			box(p, Vector3(0.009, 0.003, 0.007), GASKET)
	# Active two-axis speed readout is attached to this face by the camera.
	box(Vector3(0, -0.336, -1.002), Vector3(1.11, 0.203, 0.156), DARK)
	box(Vector3(0, -0.248, -0.96), Vector3(0.44, 0.084, 0.084), STEEL)
	box(Vector3(0, -0.244, -0.916), Vector3(0.416, 0.066, 0.018), GASKET)
	box(Vector3(0, -0.241, -0.906), Vector3(0.398, 0.05, 0.009), GLASS)
	for side in [-1, 1]:
		var center := Vector3(0.307 * side, -0.266, -0.927)
		box(center, Vector3(0.141, 0.08, 0.041), STEEL)
		box(center + Vector3.BACK * 0.021, Vector3(0.136, 0.064, 0.011), GASKET)
		for i in 8:
			var p := center + Vector3((i - 3.5) * 0.016, 0.018, 0.03)
			box(p, Vector3(0.011, 0.005, 0.012), LAMP if i % 4 else GOLD)
			box(p - Vector3.UP * 0.018, Vector3(0.01, 0.014, 0.01), WHITE)
		var latch := Vector3(0.49 * side, -0.215, -0.94)
		strut(latch, latch - Vector3.UP * 0.118, 0.026, STEEL)
		strut(latch, latch + Vector3.RIGHT * side * 0.1, 0.038, DARK)
		strut(latch, latch + Vector3.RIGHT * side * 0.068, 0.041, ORANGE)
