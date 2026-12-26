extends "res://client/flightline/oriel/optics.gd"
## The telescope tilts about the trunnion. The bridge and plinth carry
## the mass through an azimuth bearing and three adjustable feet.
const TILT := -0.10
const HEAD := Transform3D(Basis(Vector3.RIGHT, TILT), Vector3(0, 269, 0))


func assemble() -> void:
	_plinth()
	_bridge()
	for side in [-1, 1]:
		_arm(side)
	frame = HEAD
	_head()
	telescope()
	finder()
	_handle()


func _plinth() -> void:
	for i in 3:
		var az := Basis(Vector3.UP, TAU * i / 3.0 + 1.12)
		frame = Transform3D(az * UP, az.z * 90)
		rim(Vector3.ZERO, 24, 9.0, RUBBER, BLACK, 2.5)
		rim(FACE * 8, 20, 7, STEEL, METAL, 1.0)
		rim(FACE * 13, 16, 19, GOLD, BRONZE, 0.8)
		rim(FACE * 15, 23, 12, GRAPHITE, KNURL, 1.0)
		rim(FACE * 26, 19, 3, RIM)
	frame = Transform3D(UP, Vector3.ZERO)
	rim(FACE * 29, 118, 13, INK, BLACK, 3.0, 0, 72)
	rim(FACE * 37, 120, 14, TEAL, PAINT, 3.0, 0, 72)
	rim(FACE * 50, 112, 6, STEEL, METAL, 1.2, 0, 72)
	rim(FACE * 55, 107, 28, GRAPHITE, METAL, 2.0, 0, 72)
	rim(FACE * 56, 111, 4, GOLD, BRONZE, 0.9, 0, 72)
	rim(FACE * 78, 111, 6, GOLD, BRONZE, 0.9, 0, 72)
	rim(FACE * 83, 115, 11, INK, BLACK, 2, 0, 72)
	rim(FACE * 88, 106, 20, BLUE, PAINT, 3, 0, 72)
	for i in 120:
		var az := Basis(FACE, TAU * i / 120)
		var length := 12.0 if i % 10 == 0 else (8.5 if i % 5 == 0 else 4.5)
		stud(az.y * 107.45 + FACE * (76.0 - length * 0.5), Vector3(1.1, 0.9, length), STEEL, METAL, az)
	frame = Transform3D.IDENTITY
	shell(Vector3(0, 82, 110), Vector3(17, 15, 7), 2, 1, ORANGE)
	stud(Vector3(0, 82, 113.8), Vector3(2.4, 12, 1), IVORY, PAINT)


func _bridge() -> void:
	frame = Transform3D.IDENTITY
	shell(Vector3(0, 127, 0), Vector3(258, 72, 152), 31, 20, BLUE)
	shell(Vector3(0, 154, 0), Vector3(246, 30, 138), 14, 11, TEAL)
	shell(Vector3(0, 162, 0), Vector3(211, 27, 112), 13, 9, INK, BLACK)
	for x in [-1, 1]:
		frame = Transform3D(UP, Vector3(x * 47, 166, 0))
		rim(Vector3.ZERO, 35, 18, STEEL, METAL, 1.8)
		for j in 4:
			rim(FACE * (5 + j * 5.5), 33, 5, RUBBER, BLACK, 1.6)
	frame = Transform3D(Basis.IDENTITY, Vector3(-3, 123, 76))
	plaque()
	for i in 4:
		shell(Vector3(-89 + 6.5 * i, 1, 0), Vector3(4, 21, 3), 2, 0.65, INK, BLACK, 2)
	frame = frame.translated_local(Vector3(86, 0, -0.75))
	rim(Vector3.ZERO, 16, 6, INK, BLACK, 1.1)
	rim(FACE * 4, 13.5, 8, STEEL, KNURL, 0.8)
	rim(FACE * 11, 12, 3, ORANGE, PAINT)
	stud(Vector3(0, 5, 14), Vector3(2.5, 8, 1), IVORY, PAINT)
	frame = Transform3D.IDENTITY


func _arm(side: int) -> void:
	var turn := Basis(Vector3.UP, PI * 0.5 * side)
	frame = Transform3D(turn, Vector3(side * 108, 0, 0))
	shell(Vector3(0, 214, 18), Vector3(109, 211, 32), 48, 10, IVORY)
	shell(Vector3(0, 214, 32), Vector3(88, 202, 7), 40, 2.8, TEAL)
	shell(Vector3(0, 201, 34), Vector3(72, 159, 9), 34, 3.3, BLUE)
	for i in 3:
		shell(Vector3(0, 168 + i * 11, 38), Vector3(48, 6, 3), 3, 1.2, INK, BLACK, 3)
	var centre := Vector3(0, 269, 0)
	rim(centre - FACE * 11, 39, 20, GRAPHITE, BLACK, 3)
	rim(centre + FACE * 30, 47, 10, INK, BLACK, 2)
	rim(centre + FACE * 39, 44, 8, GOLD, BRONZE, 1)
	rim(centre + FACE * 45, 40, 10, STEEL, METAL, 2)
	rim(centre + FACE * 50, 35, 10, GRAPHITE, KNURL, 1.4)
	rim(centre + FACE * 58, 31, 5, BLUE, PAINT, 1.5)
	rim(centre + FACE * 62, 18, 4, INK, BLACK, 1)
	rim(centre + FACE * 64, 15, 6, GOLD, BRONZE, 1.4)
	for i in 6:
		var radial := Basis(FACE, i * TAU / 6.0).y
		bolt(centre + FACE * 63 + radial * 25, 2.4)
	stud(centre + FACE * 69.8, Vector3(18, 4, 1.0), GRAPHITE, BLACK, Basis(FACE, -0.32))
	for y in [135, 211]:
		bolt(Vector3(0, y, 38.3), 3.6)
	# Looms enter steel collars on the face of the yoke.
	frame = Transform3D(Basis.IDENTITY, Vector3(side * 124, 0, 54))
	for y in [171, 224]:
		rim(Vector3(0, y, -4), 10.5, 9, INK, BLACK, 1.4)
		rim(Vector3(0, y, 3), 9, 6, STEEL, METAL, 0.7, 0, 6)
		rim(Vector3(0, y, 8), 6.6, 9, GOLD, BRONZE, 0.9)
	var a := Vector3(0, 171, 15)
	var b := Vector3(0, 171, 55)
	var c := Vector3(0, 224, 55)
	var d := Vector3(0, 224, 15)
	cable(a, b, c, d, 4.8, RUBBER)
	var clamp_frame := frame
	for t in [0.435, 0.565]:
		var collar := a.bezier_interpolate(b, c, d, t)
		var tangent := a.bezier_derivative(b, c, d, t)
		frame = clamp_frame * Transform3D(Basis.looking_at(-tangent, Vector3.RIGHT), collar)
		rim(FACE * -1.9, 6.1, 3.8, GOLD, BRONZE, 0.58, 4.5, 16)
	frame = Transform3D.IDENTITY


func _head() -> void:
	# Two shells meet at a dark compression seal. A separate front plate
	# holds the optics and the recessed transmitting grille.
	shell(Vector3(0, 0, -28), Vector3(211, 161, 90), 40, 25, BLUE)
	shell(Vector3(0, 0, -2), Vector3(212, 165, 46), 40, 8, RUBBER, BLACK)
	shell(Vector3(0, 0, 20), Vector3(216, 170, 100), 41, 18, IVORY)
	shell(Vector3(0, 0, 64), Vector3(201, 149, 16), 36, 6.5, STEEL, METAL)
	shell(Vector3(0, 0, 69), Vector3(197, 145, 12), 34, 4.5, GRAPHITE, METAL)
	for x in [-1, 1]:
		for y in [-1, 1]:
			bolt(Vector3(x * 81, y * 54, 74.7), 3.3)
	for j in 3:
		var w := 40.0 - 4.0 * j
		shell(Vector3(61, -20 - j * 9.5, 75.0), Vector3(w, 6, 3), 3, 0.9, INK, BLACK, 3)
	shell(Vector3(61, -52, 74.5), Vector3(15, 4, 3), 2, 0.9, MINT, LAMP, 3)
	for x in [-1, 1]:
		var original := frame
		frame = frame.translated_local(Vector3(x * 107, 0, 14))
		frame.basis *= Basis(Vector3.UP, x * PI * 0.5)
		for i in 5:
			shell(Vector3(-19 + i * 11, 50, 0), Vector3(6, 23, 3), 3, 0.8, BLUE, PAINT, 3)
		frame = original


func _handle() -> void:
	var head := frame
	# Locking shoes, folding handle, ribbed grip and the short data whip.
	for x in [-1, 1]:
		frame = head.translated_local(Vector3(x * 65, 81, 3))
		shell(Vector3.ZERO, Vector3(31, 13, 47), 5, 4, STEEL, METAL)
		shell(Vector3(0, 4, 0), Vector3(26, 10, 30), 4, 2, INK, BLACK)
		shell(Vector3(0, 15, 0), Vector3(17, 40, 22), 6, 4, GRAPHITE, METAL)
		rim(Vector3(0, 15, 10.1), 6.7, 2.3, RUBBER, BLACK, 0.7, 0, 20)
		bolt(Vector3(0, 15, 12.35), 4.5)
	frame = head.translated_local(Vector3(0, 114, 3))
	shell(Vector3.ZERO, Vector3(147, 16, 22), 7, 4, GRAPHITE, METAL)
	frame *= Transform3D(SIDE, Vector3.ZERO)
	rim(FACE * -49, 14.5, 98, RUBBER, BLACK, 2.5)
	for i in 10:
		rim(FACE * (-42.5 + 9 * i), 15.36, 7.1, ORANGE, PAINT, 0.8, 13, 30)
	for side in [-1, 1]:
		rim(FACE * (-54 if side < 0 else 46), 16.4, 8, RUBBER, BLACK, 1.4)
	frame = head * Transform3D(UP, Vector3(-96, 58, 39))
	rim(Vector3.ZERO, 11, 24, STEEL, METAL, 1.8)
	rim(FACE * 23, 9, 18, RUBBER, KNURL)
	rim(FACE * 36, 4.8, 45, GRAPHITE, METAL)
	rim(FACE * 70, 5.2, 8, GOLD, BRONZE)
	rim(FACE * 78, 4.8, 9, MINT, LAMP, 2.4)
	frame = head
