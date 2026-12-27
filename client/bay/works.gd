extends "res://client/flight_art/geometry.gd"
## Vela's fabrication hall. Three bulkheads share a mesh. The fourth
## has a clear span between two braced lifting towers.

const PLATE := Color("818183")
const PILLAR := Color("a4a39c")
const INSET := Color("3a4249")
const SEAM := Color("242c32")
const RUST := Color("b74727")
const YELLOW := Color("f5b336")
const LIGHT := Color("b2ffff")
const BULB := Color("ffbf64")
const BLUE := Color("38758b")


func _walkway(start: float, y: float, width: float, z: float) -> void:
	var center := Vector3(start + width * 0.5, y, z)
	box(center, Vector3(width, 0.26, 1.97), STEEL)
	box(center + Vector3(0, -0.24, 0.88), Vector3(width, 0.26, 0.28), INSET)
	for dy in [0.61, 1.11]:
		box(center + Vector3(0, dy, 0.89), Vector3(width, 0.058, 0.064), YELLOW)
	var posts := ceili(width / 1.2)
	for i in posts + 1:
		var at := Vector3(start + width * i / posts, y, z + 0.88)
		box(at + Vector3.UP * 0.58, Vector3(0.065, 1.17, 0.066), YELLOW)
		if i % 2 == 0:
			strut(at, at + Vector3(0, -1.05, -1.59), 0.129, PILLAR)
			box(at - Vector3.UP * 0.25, Vector3(0.626, 0.071, 0.228), LIGHT)


func _wall_frame(x: float, height: float) -> void:
	var c := Vector3(x, height / 2.0, 0.55)
	box(c, Vector3(0.523, height, 0.73), INSET)
	box(c + Vector3.BACK * 0.355, Vector3(0.3, height, 0.034), PLATE)
	for signum in [-1, 1]:
		box(c + Vector3(signum * 0.27, 0, 0.316), Vector3(0.148, height, 0.17), PILLAR)
	for i in 6:
		var base := Vector3(x, 0.35 + i * 4.1, 0.922)
		box(base, Vector3(0.891, 0.212, 0.206), STEEL)
		box(base + Vector3.UP * 0.236, Vector3(0.771, 0.275, 0.123), RUST)
		box(base + Vector3.UP * 2.22, Vector3(0.144, 2.82, 0.084), LIGHT)


func _well() -> void:
	# Continue down into the below-deck engine service well. When the
	# turntable is cut away the camera can inspect the nozzle interiors.
	box(Vector3(0, -13.3, -0.5), Vector3(34, 24.7, 0.93), SEAM)
	for k in 6:
		var x := (k - 2.5) * 5.42
		box(Vector3(x, -7.08, 0.18), Vector3(4.839, 12.22, 0.32), INSET)
		strut(Vector3(x - 2.32, -1.02, 0.447), Vector3(x + 2.32, -7.88, 0.447), 0.327, PILLAR)
		box(Vector3(x, -1.231, 0.594), Vector3(4.54, 0.103, 0.12), BULB)
	for y in [-1.12, -4.64, -8.13]:
		box(Vector3(0, y, 0.741), Vector3(33.83, 0.32, 1.07), PILLAR)
		box(Vector3(0, y, 1.32), Vector3(33.83, 0.094, 0.18), BLUE)


func gate() -> void:
	_well()
	for side in [-1, 1]:
		var x: float = 13.62 * side
		box(Vector3(x, 11.95, -0.78), Vector3(6.76, 26.1, 1.01), INSET)
		for beam in [10.24, 16.55]:
			_wall_frame(beam * side, 24)
		for level in 5:
			var a := Vector3(x - 2.74, level * 4.74 - 0.77, 0.42)
			var b := a + Vector3(5.48, 4.54, 0.0)
			strut(a, b, 0.235, PILLAR)
			a.z += 0.25
			b.z += 0.25
			strut(Vector3(a.x, b.y, a.z), Vector3(b.x, a.y, b.z), 0.235, PILLAR)
			box(Vector3(x, b.y, 0.35), Vector3(5.83, 0.32, 1.37), STEEL)
		if side < 0:
			box(Vector3(-13.35, 7.91, 1.115), Vector3(5.18, 3.92, 0.224), DARK)
		for y in [3.82, 13.3, 18.04]:
			box(Vector3(x, y, 1.05), Vector3(2.1, 0.106, 0.14), LIGHT)
		var rail := Vector3(9.92 * side, 9.18, 1.22)
		box(rail, Vector3(0.45, 20.14, 0.54), GASKET)
		for j in 21:
			var stripe := Vector3(rail.x, j * 0.94 - 0.35, 1.53)
			box(stripe, Vector3(0.39, 0.35, 0.04), YELLOW, Basis(Vector3.BACK, 0.37 * side))
	# Raised lifting shutter and its bottom seal.
	box(Vector3(0, 22.14, -0.23), Vector3(21, 5.86, 0.71), INSET)
	for i in 9:
		box(Vector3(0, 19.63 + i * 0.58, 0.31), Vector3(19.95, 0.51, 0.4), PLATE)
	box(Vector3(0, 19.21, 0.612), Vector3(20.62, 0.271, 0.56), YELLOW)


func wall() -> void:
	_well()
	box(Vector3(0, 11.95, -0.28), Vector3(34, 26.1, 0.54), INSET)
	for i in 24:
		var x := (i - 11.5) * 1.409
		box(Vector3(x, 7.27, 0.031), Vector3(1.379, 17.021, 0.131), PLATE)
		for y in [2.78, 8.44, 14.72]:
			box(Vector3(x, y, 0.109), Vector3(1.101, 2.88, 0.06), PILLAR)
			box(Vector3(x, y - 1.278, 0.182), Vector3(1.101, 0.08, 0.043), SEAM)
	for x in [-16, -11, -6, 6, 11, 16]:
		_wall_frame(x, 24.0)
	for signum in [-1, 1]:
		# Travelling blast shutter and its amber feed chain.
		var cx: float = 2.834 * signum
		box(Vector3(cx, 6.873, 0.267), Vector3(5.52, 15.92, 0.391), INSET)
		for j in 17:
			var p := Vector3(cx, j * 0.936 - 0.576, 0.532)
			box(p, Vector3(5.346, 0.897, 0.131), PLATE if j < 11 else PILLAR)
			box(p - Vector3.UP * 0.28, Vector3(5.346, 0.027, 0.147), INSET)
			if j in [2, 8, 15]:
				box(p, Vector3(5.343, 0.18, 0.179), BLUE)
		box(Vector3(signum * 5.28, 6.89, 0.65), Vector3(0.268, 15.9, 0.126), SEAM)
		for j in 28:
			var p := Vector3(signum * 5.264, j * 0.543 - 0.53, 0.729)
			box(p, Vector3(0.223, 0.219, 0.054), YELLOW, Basis(Vector3.BACK, signum * 0.357))
		for y in [2.59, 8.12, 14.28]:
			_walkway(-16.75 if signum < 0 else 6.3, y, 10.46, 1.187)
		# Bundled conduit risers.
		for j in 4:
			var at := Vector3(signum * (12.016 + j * 0.316), 0.02, 0.37)
			drum(0, 15.76, 0.118, RUST if j == 0 else DARK, at, 10)
			for y in [1.32, 6.13, 11.21]:
				drum(y, 0.137, 0.164, STEEL, at, 10)
		for y in [3.89, 9.41]:
			var pos := Vector3(signum * 8.37, y, 0.436)
			box(pos, Vector3(3.381, 2.632, 0.403), DARK)
			box(pos, Vector3(3.089, 2.491, 0.433), BLUE)
			box(pos + Vector3.UP * 1.322, Vector3(3.125, 0.146, 0.702), LIGHT)
			box(pos, Vector3(0.106, 2.353, 0.486), STEEL)
			for s in [-1, 1]:
				box(pos + Vector3(s * 0.78, 0.377, 0.231), Vector3(1.155, 0.732, 0.04), GLASS)
	box(Vector3(0, 15.367, 0.81), Vector3(33.81, 0.642, 1.49), STEEL)
	box(Vector3(0, 15.2, 1.613), Vector3(29.76, 0.102, 0.129), LIGHT)
	for j in 27:
		var x := (j - 13) * 1.196
		box(Vector3(x, 18.912, 0.207), Vector3(1.046, 5.673, 0.079), LIGHT)
		box(Vector3(x, 18.09, 0.379), Vector3(1.047, 2.15, 0.057), Color("5899b6"))
	for y in [16.95, 18.10, 19.243, 20.48, 21.64]:
		box(Vector3(0, y, 0.552), Vector3(33.6, 0.103, 0.179), DARK)
	for k in 6:
		var x := (k - 2.5) * 5.42
		strut(Vector3(x - 2.53, 16, 0.706), Vector3(x + 2.53, 21.905, 0.706), 0.233, DARK)
		strut(Vector3(x + 2.53, 16, 0.741), Vector3(x - 2.53, 21.905, 0.741), 0.233, DARK)
	_walkway(-16.57, 22.06, 33.14, 1.317)


func roof() -> void:
	box(Vector3(0, 24.57, 0), Vector3(34, 0.29, 34), INSET)
	for j in 7:
		var x := (j - 3) * 5.24
		box(Vector3(x, 23.951, 0), Vector3(0.263, 0.818, 34), PILLAR)
		box(Vector3(0, 23.137, x), Vector3(34.0, 0.381, 0.371), DARK)
		for i in 6:
			var z := (i - 2.5) * 5.06
			box(Vector3(x, 23.476, z), Vector3(0.18, 0.127, 3.5), LIGHT)


func crane() -> void:
	for y in [16.7, 18.06]:
		box(Vector3(0, y, -6.14), Vector3(31.82, 0.398, 1.447), YELLOW)
		box(Vector3(0, y - 0.246, -6.14), Vector3(31.81, 0.141, 1.443), DARK)
	for i in 21:
		var x := (i - 10) * 1.502
		box(Vector3(x, 17.26, -6.14), Vector3(0.121, 1.29, 0.165), RUST)
		if i < 20:
			for z in [-6.73, -5.57]:
				strut(Vector3(x, 16.77, z), Vector3(x + 1.5, 17.96, z), 0.115, ORANGE)
				strut(Vector3(x, 17.96, z), Vector3(x + 1.5, 16.77, z), 0.115, YELLOW)
	for x in [-10.2, 4.67]:
		var cart := Vector3(x, 16.863, -6.06)
		box(cart, Vector3(2.46, 1.983, 2.271), RUST)
		box(cart - Vector3.UP * 0.68, Vector3(2.61, 0.342, 2.357), INSET)
		box(cart + Vector3(0, 0.273, 1.174), Vector3(1.994, 0.783, 0.115), YELLOW)
		for j in 6:
			box(cart + Vector3(j * 0.3 - 0.75, 0.273, 1.254), Vector3(0.14, 0.639, 0.087),
				DARK, Basis(Vector3.BACK, -0.368))
		for signum in [-1, 1]:
			box(Vector3(x + 0.34 * signum, 13.77, -6.14), Vector3(0.048, 5.29, 0.056), GASKET)
			box(cart + Vector3(signum, -0.656, 1.217), Vector3(0.207, 0.186, 0.108), BULB)
		box(Vector3(x, 11.324, -6.14), Vector3(1.089, 0.811, 0.821), YELLOW)
		box(Vector3(x, 11.196, -6.14), Vector3(0.462, 0.851, 0.867), INSET)
		for j in 10:
			var a := PI * (j * 0.166 - 0.5)
			var b := a + PI * 0.166
			strut(Vector3(x + sin(a) * 0.272, 10.592 - cos(a) * 0.399, -6.14),
				Vector3(x + sin(b) * 0.272, 10.592 - cos(b) * 0.399, -6.14), 0.135, METAL)


func equipment() -> void:
	for k in 4:
		var rack := Vector3(-11.25 if k < 2 else 12.76, 0, -10.01 if k % 2 else 10.01)
		for j in 3:
			var pos := rack + Vector3(j * 0.825, 0, 0)
			drum(-0.902, 2.112, 0.364, ORANGE if j == 0 else BLUE, pos, 16)
			for y in [-0.661, -0.022, 1.023]:
				drum(y, 0.115, 0.383, STEEL, pos, 16)
			ring(1.163, 0.364, 1.381, 0.119, METAL, pos, 16)
			drum(1.38, 0.151, 0.102, GOLD, pos, 10)
		for j in 4:
			var crate := rack + Vector3(-1.519 - 1.336 * (j % 2), 0.884 * (j / 2) - 0.48, 0)
			box(crate, Vector3(1.244, 0.844, 1.446), BLUE if j % 3 else RUST)
			for side in [-1, 1]:
				box(crate + Vector3(side * 0.458, 0, 0), Vector3(0.121, 0.88, 1.519), STEEL)
				box(crate + Vector3(0, 0.103, 0.737 * side), Vector3(0.457, 0.194, 0.051), WHITE)


func platform() -> void:
	drum(-0.922, 0.391, 3.296, GASKET)
	drum(-0.776, 0.09, 3.317, GOLD)
	drum(-0.562, 0.122, 3.226, STEEL)
	drum(-0.461, 0.079, 2.478, DARK)
	for i in 24:
		var a := i * TAU / 24
		detail(a, -0.616, 3.24, Vector3(0.41, 0.472, 0.27), DARK)
		detail(a, -0.546, 3.391, Vector3(0.288, 0.085, 0.056), BULB if i % 3 == 0 else STEEL)
		detail(a, -0.398, 2.825, Vector3(0.11, 0.106, 0.62), GASKET)
	drum(-0.409, 0.381, 2.057, PLATE)
	drum(-0.33, 0.117, 2.106, ORANGE)
	drum(-0.076, 0.076, 1.822, GASKET)
	for i in 8:
		var a := TAU * i / 8 + PI / 8
		detail(a, -0.215, 2.041, Vector3(0.352, 0.623, 0.372), INSET)
		detail(a, 0.057, 2.069, Vector3(0.381, 0.126, 0.426), GOLD)
		detail(a, -0.18, 2.263, Vector3(0.217, 0.082, 0.067), LAMP)
