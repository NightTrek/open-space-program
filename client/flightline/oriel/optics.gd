extends "res://client/flightline/oriel/portrait_mesh.gd"
## Oriel's face is a co-mounted survey telescope and short finder.
## One circular readback can turn independently of the stationary glass.
const AXLE := Vector3(-26, 5, 68)


func telescope() -> void:
	var cradle := frame
	frame = frame.translated_local(AXLE)
	rim(Vector3.ZERO, 67, 12, INK, BLACK, 2.8, 0, 72)
	rim(FACE * 5, 64.8, 10, STEEL, METAL, 1.6, 61, 72)
	rim(FACE * 8, 63.5, 13, GRAPHITE, KNURL, 1.2, 0, 72)
	rim(FACE * 19, 63.6, 6, GOLD, BRONZE, 0.8, 59, 72)
	rim(FACE * 21, 61.5, 5, RUBBER, BLACK, 0.9, 0, 72)
	rim(FACE * 25, 51.5, 3.2, STEEL, METAL, 0.75, 48, 72)
	rim(FACE * 26, 49.5, 3.8, INK, METAL, 0.8, 44, 72)
	rim(FACE * 27, 45.7, 1.5, MINT, LAMP, 0.3, 44.6, 72)
	# North is at twelve o'clock when looking at the objective.
	for i in 72:
		var rot := Basis(FACE, -TAU * i / 72.0)
		var length := 6.0 if i % 6 == 0 else (3.8 if i % 3 == 0 else 2.3)
		var width := 1.95 if i % 6 == 0 else 1.05
		stud(rot.y * (60.0 - length * 0.5) + FACE * 26.2, Vector3(width, length, 0.6),
			IVORY if i % 6 == 0 else STEEL, PAINT, rot)
	for i in 4:
		var rot := Basis(FACE, TAU * i / 4.0)
		stud(rot.y * 63 + FACE * 24, Vector3(9 if i == 0 else 5, 3.5, 4), MINT if i == 0 else RIM, METAL, rot)
	for i in 6:
		var angle := TAU * (i + 0.5) / 6
		bolt(Vector3(cos(angle) * 47.4, sin(angle) * 47.4, 29.6), 1.5)
	objective(FACE * 27.1, 44.6, 10.1, GLASS)
	frame = cradle


func finder() -> void:
	var cradle := frame
	frame = frame.translated_local(Vector3(61, 21, 67))
	rim(Vector3.ZERO, 25.8, 9.0, RUBBER, BLACK, 2.0)
	rim(FACE * 3, 25, 9.5, BLUE, PAINT, 1.8)
	rim(FACE * 11, 23.8, 7.0, GOLD, BRONZE, 1.25)
	rim(FACE * 16, 21.3, 4, GRAPHITE, METAL, 0.6, 16)
	rim(FACE * 18, 18, 2.2, INK, BLACK, 0.6, 15.8)
	objective(FACE * 18.4, 15.9, 3.75, FINDER)
	frame = cradle


func pointer() -> void:
	# Two feet on the track, a bronze travelling carriage and luminous
	# inlay. The pointer retracts entirely behind the housing when parked.
	for side in [-1, 1]:
		stud(Vector3(side * 5.3, 60, 28.5), Vector3(2.6, 7, 6), INK)
	shell(Vector3(0, 61, 31.2), Vector3(15, 10, 4.8), 2.2, 1.1, GOLD, BRONZE)
	stud(Vector3(0, 56.0, 32.5), Vector3(10, 10, 2.9), BRASS, BRONZE, Basis(FACE, PI * 0.25))
	stud(Vector3(0, 57, 34.0), Vector3(7, 7, 1.0), Color("ff9933"), LAMP, Basis(FACE, PI * 0.25))
	stud(Vector3(0, 63, 33.6), Vector3(12, 3.2, 0.9), Color("ffb64b"), LAMP)


func _stroke(a: Vector2, b: Vector2) -> void:
	var centre := 0.5 * (a + b)
	stud(Vector3(centre.x, centre.y, 3.0), Vector3(a.distance_to(b) + 1.15, 2.7, 1.2),
		IVORY, PAINT, Basis(FACE, (b - a).angle()))


func plaque() -> void:
	# The survey cooperative casts the pilot name into the bridge plate.
	shell(Vector3.ZERO, Vector3(125, 36, 4.5), 6, 1.6, INK, BLACK)
	shell(FACE, Vector3(121, 32, 3.2), 5, 1.2, GOLD, BRONZE)
	shell(FACE * 2.0, Vector3(117, 28, 1.8), 4, 0.8, GRAPHITE, METAL)
	for x in [-52, 52]:
		bolt(Vector3(x, 0, 2.8), 2.6)
	rim(Vector3(-33, 0, 2.7), 9, 0.9, IVORY, PAINT, 0.22, 6.3, 24)
	_stroke(Vector2(-18, -8), Vector2(-18, 8))
	_stroke(Vector2(-18, 8), Vector2(-10, 8))
	_stroke(Vector2(-10, 8), Vector2(-7, 5))
	_stroke(Vector2(-7, 5), Vector2(-7, 2))
	_stroke(Vector2(-7, 2), Vector2(-10, 0))
	_stroke(Vector2(-10, 0), Vector2(-18, 0))
	_stroke(Vector2(-13, 0), Vector2(-7, -8))
	_stroke(Vector2(1, -8), Vector2(1, 8))
	_stroke(Vector2(10, -8), Vector2(10, 8))
	for y in [-8, 0, 8]:
		_stroke(Vector2(10, y), Vector2(20 if y else 18, y))
	_stroke(Vector2(29, 8), Vector2(29, -8))
	_stroke(Vector2(29, -8), Vector2(40, -8))
