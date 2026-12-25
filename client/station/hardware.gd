extends "res://client/flight_art/geometry.gd"
## Loom hardware in port coordinates. Local +Y points out of the collar.
const TILE_COLOR := Color("a8b7b9")
const BRASS_COLOR := Color("c78040")
const CORAL := Color("fb6738")
const ENAMEL := Color("dce7e7")
const SILVER := Color("8ba3b0")
const DEEP := Color("102333")
const UV_BLUE := Color("253e86")
const OCEAN := Color("156666")


func ring_face(y: float, inner: float, outer: float, color: Color) -> void:
	ring(y, outer, y, inner, color, Vector3.ZERO, 64)


func arc_face(y: float, inner: float, outer: float, color: Color, start: float, width: float) -> void:
	ring(y, outer, y, inner, color, Vector3.ZERO, 8, start, width)


func collar() -> void:
	# A recessed pressure seal and the striped inner capture rim.
	drum(-0.88, 0.53, 1.62, DARK)
	ring(-0.35, 1.62, -0.22, 1.52, SILVER)
	ring_face(-0.22, 1.16, 1.52, ENAMEL)
	drum(-0.62, 0.41, 1.18, GASKET)
	ring_face(-0.205, 0.92, 1.06, STEEL)
	ring(-0.205, 0.92, -0.185, 0.84, GASKET)
	ring_face(-0.183, 0.69, 0.84, ORANGE)
	ring(-0.185, 0.69, -0.325, 0.59, DARK)
	drum(-0.38, 0.08, 0.60, DEEP)
	ring_face(-0.175, 0.19, 0.57, DARK)
	drum(-0.23, 0.067, 0.3, GASKET)
	drum(-0.18, 0.042, 0.18, OCEAN)
	for i in 4:
		var a := i * PI / 2
		detail(a, -0.134, 0.397, Vector3(0.047, 0.024, 0.26), WHITE)
		detail(a, -0.158, 0.554, Vector3(0.108, 0.037, 0.04), LAMP)
		# Four separate radial guide shoes, with an axial sight line.
		detail(a, -0.145, 1.35, Vector3(0.31, 0.18, 0.41), GASKET)
		detail(a, -0.038, 1.35, Vector3(0.15, 0.064, 0.34), GOLD)
		detail(a, -0.003, 1.35, Vector3(0.044, 0.012, 0.31), WHITE)
		arc_face(-0.081, 1.47, 1.55, OCEAN, a + 0.125, PI * 0.5 - 0.25)
	for i in 16:
		var a := i * TAU / 16
		arc_face(-0.028, 0.965, 1.042, WHITE if i % 2 else OCEAN, a + 0.008, TAU / 16 - 0.016)
		ring(-0.20, 1.044, -0.028, 1.044, METAL, Vector3.ZERO, 5, a, TAU / 16)
		ring(-0.028, 0.965, -0.20, 0.965, DARK, Vector3.ZERO, 5, a, TAU / 16)
		var pin := radial(a + TAU / 32) * 1.113
		drum(-0.21, 0.082, 0.036, SILVER, pin, 8)
		if i % 4:
			detail(a, -0.184, 1.34, Vector3(0.18, 0.074, 0.21), DARK)
			detail(a, -0.139, 1.34, Vector3(0.139, 0.032, 0.145), CORAL)
	for i in 32:
		var a := i * TAU / 32
		if i % 2:
			arc_face(-0.175, 0.706, 0.832, GASKET, a, TAU / 32)
		drum(-0.22, 0.042, 0.024, STEEL, radial(a) * 1.445, 6)


func lights() -> void:
	# Separate mesh for the guidance lamps. Status follows controller telemetry.
	for i in 12:
		var a := i * TAU / 12
		arc_face(-0.064, 1.506, 1.538, LAMP, a + 0.13, TAU / 12 - 0.26)
		detail(a, -0.11, 0.90, Vector3(0.067, 0.037, 0.035), LAMP)


func spine() -> void:
	# Forward pressure vestibule, station hub and a rear tank.
	ring(-2.44, 2.41, -0.78, 1.52, ENAMEL)
	drum(-9.0, 6.61, 2.445, WHITE)
	drum(-2.93, 0.36, 2.47, CORAL)
	drum(-3.31, 0.17, 2.49, DARK)
	drum(-5.84, 0.49, 2.486, OCEAN)
	drum(-8.90, 0.65, 2.475, METAL)
	drum(-15.8, 6.9, 3.18, GASKET, Vector3.ZERO, 16)
	drum(-14.35, 4.81, 3.24, TILE_COLOR, Vector3.ZERO, 16)
	drum(-15.23, 0.66, 3.24, ORANGE, Vector3.ZERO, 16)
	ring(-9.12, 3.2, -8.34, 2.45, STEEL)
	ring(-18.7, 1.79, -15.75, 3.13, WHITE)
	drum(-23.3, 5.2, 1.82, BRASS_COLOR, Vector3.ZERO, 16)
	for h in [-22.9, -20.5, -18.9]:
		drum(h, 0.19, 1.88, DARK)
	for i in 16:
		var a := TAU * i / 16
		strut(radial(a) * 1.54 - Vector3.UP * 0.83, radial(a) * 2.432 - Vector3.UP * 2.45, 0.093, STEEL)
		detail(a, -4.25, 2.423, Vector3(0.69, 1.02, 0.18), DEEP)
		detail(a, -4.25, 2.526, Vector3(0.54, 0.83, 0.06), GLASS)
		detail(a, -4.00, 2.575, Vector3(0.42, 0.13, 0.036), LAMP)
		detail(a, -7.08, 2.421, Vector3(0.61, 1.84, 0.12), ENAMEL)
		detail(a, -7.67, 2.50, Vector3(0.41, 0.19, 0.08), DEEP)
		if i % 4 == 2:
			detail(a, -2.13, 2.32, Vector3(0.62, 0.41, 0.35), CORAL)
			detail(a, -1.88, 2.32, Vector3(0.42, 0.15, 0.22), LAMP)
			detail(a, -5.86, 2.55, Vector3(0.23, 6.08, 0.23), METAL)
	# Outboard pods, connected by pressure tunnels. Open handrails flank the pods.
	for side in [-1, 1]:
		var here := Vector3(5.35 * side, 0, 0.0)
		strut(Vector3(0, -8.18, 0), here + Vector3(0, -8.18, 0), 1.56, WHITE)
		_pod(here, -4.15, 1.66, CORAL if side > 0 else OCEAN)
		var along := Vector3(0, 0, 4.73 * side)
		strut(Vector3(0, -11.9, 0), along + Vector3(0, -11.9, 0), 1.96, METAL)
		_pod(along, -7.42, 1.45, OCEAN if side > 0 else CORAL)
		var rack := Vector3(side * 4.27, -10.0, -side * 3.74)
		strut(rack, Vector3(0, -11.9, 0), 0.36, STEEL)
		strut(rack + Vector3.RIGHT * side, Vector3(5.35 * side, -11.4, 0), 0.24, METAL)
		box(rack, Vector3(3.21, 1.80, 1.05), DARK)
		for j in 3:
			var seat := rack + Vector3((j - 1) * 1.02, 0, 0)
			box(seat, Vector3(0.94, 1.84, 0.93), ORANGE if j == 1 else ENAMEL)
			box(seat + Vector3.UP * 0.934, Vector3(0.62, 0.037, 0.53), DARK)


func _pod(base: Vector3, top: float, radius: float, stripe: Color) -> void:
	var r := radius
	drum(-15.2, top + 14.54, r, ENAMEL, base, 24)
	ring(top - 0.69, r, top, r * 0.71, WHITE, base, 24)
	drum(top - 0.04, 0.21, r * 0.70, DARK, base, 24)
	drum(top + 0.17, 0.17, r * 0.54, stripe, base, 24)
	drum(top + 0.34, 0.08, r * 0.32, GLASS, base, 24)
	drum(top + 0.42, 0.05, r * 0.14, LAMP, base, 12)
	for h in [top - 1.37, top - 4.32, -14.6]:
		drum(h, 0.32, r + 0.034, stripe, base, 24)
	for i in 8:
		var a := TAU * (i + 0.5) / 8.0
		var point := base + radial(a) * r
		box(point + Vector3.UP * (top - 2.72), Vector3(0.47, 1.12, 0.15), DEEP, Basis(Vector3.UP, a))
		box(point + Vector3.UP * (top - 2.51) + radial(a) * 0.091, Vector3(0.30, 0.42, 0.066), LAMP, Basis(Vector3.UP, a))
		if i % 2:
			strut(point + Vector3.UP * (top - 0.77), point + Vector3.UP * -14.63, 0.10, SILVER)


func truss() -> void:
	var centre: Vector3 = Vector3(0, -13.27, 0)
	for side in [-1, 1]:
		var step: Vector3 = Vector3.RIGHT * side * 2.41
		var a := centre
		for i in 14:
			var b: Vector3 = a + step
			for j in 4:
				var p := Vector3(0, sin(PI/4 + j*PI/2), cos(PI/4 + j*PI/2)) * 1.17
				var q := Vector3(0, sin(PI/4 + (j+1)*PI/2), cos(PI/4 + (j+1)*PI/2)) * 1.17
				strut(a + p, b + p, 0.16, METAL)
				strut(b + p, b + q, 0.13, ENAMEL)
				strut(a + p, b + q, 0.119, GOLD if i % 4 == 2 else SILVER)
			if i in [3, 7, 11, 13]:
				box(b, Vector3(0.76, 2.19, 2.24), DARK)
				box(b + step.normalized() * 0.08, Vector3(0.45, 2.26, 2.32), CORAL)
				box(b + Vector3.UP * 1.15, Vector3(0.38, 0.08, 0.78), LAMP)
			a = b
		for x in [9.64, 19.28, 28.92]:
			var hub: Vector3 = centre + Vector3.RIGHT * x * side
			strut(hub - Vector3.BACK * 15.44, hub + Vector3.BACK * 15.44, 0.24, SILVER)
			for upper in [-1, 1]:
				var sign_z: Vector3 = Vector3.BACK * upper
				_wing(hub + sign_z * 8.53, side * 0.28 + upper * 0.1)
				box(hub + sign_z * 15.49, Vector3(0.3, 0.32, 0.22), RED)
		# Offset white radiator sails on an independent rail, aft of the array.
		var fin := Vector3(3.34 * side, -18.35, 8.0 * side)
		strut(Vector3(0, -15.33, 0), fin + Vector3.BACK * 1.5 * side, 0.34, STEEL)
		var roll := Basis(Vector3.BACK, -0.44 * side)
		box(fin, Vector3(3.76, 0.28, 14.9), DARK, roll)
		for i in 12:
			var panel := fin + Vector3.BACK * (i - 5.5) * 1.21
			box(panel + roll.y * 0.16, Vector3(3.59, 0.12, 1.132), ENAMEL, roll)
		box(fin + roll.y * 0.25, Vector3(0.077, 0.08, 14.8), GOLD, roll)
		_dish(Vector3(-3.45 * side, -8.65, 8.89 * side))
		var mast := Vector3(0, -11.5, 6.14 * side)
		strut(mast, mast + Vector3.BACK * 10.11 * side, 0.115, WHITE)
		for i in 6:
			var node: Vector3 = mast + Vector3.BACK * (1.43 * i + 1.28) * side
			var width := Vector3.RIGHT * (0.32 + (6 - i) * 0.16)
			strut(node - width, node + width, 0.084, AQUA)
		drum(-11.48, 0.30, 0.192, RED, Vector3.BACK * 16.25 * side, 8)


func _dish(pos: Vector3) -> void:
	strut(Vector3(0, -12.15, 0), pos, 0.28, GOLD)
	var p := Vector3(pos.x, 0, pos.z)
	ring(pos.y, 0.21, pos.y + 0.98, 1.51, STEEL, p, 24)
	ring(pos.y + 1.01, 1.50, pos.y + 0.13, 0, ENAMEL, p, 24)
	drum(pos.y + 0.07, 1.79, 0.12, DARK, p, 10)
	drum(pos.y + 1.87, 0.19, 0.22, ORANGE, p, 10)
	for j in 3:
		strut(pos + radial(j * TAU / 3) * 1.38 + Vector3.UP * 0.95, pos + Vector3.UP * 1.73, 0.062, METAL)


func _wing(hub: Vector3, angle: float) -> void:
	var tilt := Basis(Vector3.BACK, angle)
	for side in [-1, 1]:
		var base: Vector3 = hub + tilt.x * 2.02 * side
		box(base, Vector3(3.78, 0.14, 13.82), BRASS_COLOR, tilt)
		box(base + tilt.y * 0.077, Vector3(3.60, 0.048, 13.59), SILVER, tilt)
		for j in 12:
			for col in 3:
				var centre: Vector3 = base + tilt * Vector3((col - 1) * 1.19, 0.114, (j - 5.5) * 1.12)
				var tint := UV_BLUE.lerp(Color("3866b0"), 0.58 + 0.38 * sin(j * 1.4 + side + col))
				quad(centre - tilt.x * 0.578 - tilt.z * 0.533, centre - tilt.x * 0.578 + tilt.z * 0.533,
					centre + tilt.x * 0.578 + tilt.z * 0.533, centre + tilt.x * 0.578 - tilt.z * 0.533, tint)
		for j in 5:
			var edge: Vector3 = base + tilt * Vector3(0, 0.155, (j - 2) * 3.36)
			box(edge, Vector3(3.8, 0.062, 0.070), BRASS_COLOR, tilt)
