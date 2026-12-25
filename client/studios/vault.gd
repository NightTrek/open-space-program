extends "res://client/flight_art/geometry.gd"
## Sea-level aircraft shop. Service equipment and each cutaway are batched
## separately so they can be hidden behind the camera during inspection.

const FRAME := Color("587289")
const GIRDER := Color("374c60")
const PANEL := Color("667f93")
const INSET := Color("192c3c")
const BLUE := Color("147197")
const LIGHT := Color("a3ffff")
const HONEY := Color("eda442")
const CHERRY := Color("c44824")
const DECK := Color("455968")
const BULB := Color("ffba60")


func side() -> void:
	box(Vector3(0,2.7,-0.244),Vector3(40,5.4,0.46),GIRDER)
	box(Vector3(0,0.253,0.126),Vector3(40,0.506,0.316),INSET)
	box(Vector3(0,5.16,0.187),Vector3(40,0.494,0.643),BLUE)
	box(Vector3(0,8.487,0.187),Vector3(40,0.429,0.643),FRAME)
	for i in 8:
		var x := 5.0*i - 17.5
		box(Vector3(x,2.974,0.037),Vector3(4.553,3.763,0.094),PANEL)
		for j in 8:
			box(Vector3(x,1.215 + j*0.497,0.112),Vector3(4.497,0.423,0.104),FRAME)
		box(Vector3(x,0.753,0.12),Vector3(4.592,0.513,0.127),INSET)
		if i % 3 == 0:
			box(Vector3(x,1.7,0.273),Vector3(3.21,3.25,0.284),INSET)
			for s in [-1,1]:
				box(Vector3(x+s*0.721,1.616,0.469),Vector3(1.349,3.081,0.082),BLUE)
				box(Vector3(x+s*0.721,2.273,0.517),Vector3(0.729,0.814,0.04),GLASS)
			box(Vector3(x,3.408,0.524),Vector3(1.631,0.129,0.14),LIGHT)
		else:
			for t in [-1,1]:
				strut(Vector3(x-2.279,2.681-1.955*t,0.235),Vector3(x+2.279,2.681+1.955*t,0.235),0.182,GIRDER)
		for j in 3:
			box(Vector3(x+(j-1)*1.481,6.84,0.2),Vector3(0.094,3.083,0.167),INSET)
		box(Vector3(x,6.93,0.182),Vector3(5,0.156,0.238),GIRDER)
		box(Vector3(x,4.682,0.432),Vector3(3.51,0.084,0.16),LIGHT)
	for i in 9:
		var x := i*5.0-20.0
		box(Vector3(x,4.28,0.391),Vector3(0.414,8.56,0.661),INSET)
		box(Vector3(x,4.28,0.691),Vector3(0.327,8.56,0.157),FRAME)
		box(Vector3(x,0.465,0.496),Vector3(0.673,0.93,0.943),HONEY)
		box(Vector3(x,0.702,0.516),Vector3(0.682,0.249,0.957),INSET)
		box(Vector3(x,4.68,0.857),Vector3(0.951,0.901,0.231),BLUE)
		box(Vector3(x,4.164,0.894),Vector3(0.958,0.096,0.153),BULB)


func _arch(a: float, z: float, depth: float) -> Vector3:
	return Vector3(19.72*sin(a), 8.19+7.204*cos(a)-depth,z)


func roof() -> void:
	var steps := 24
	for i in steps:
		var start := (float(i)/steps-0.5)*PI
		var end := (float(i+1)/steps-0.5)*PI
		if i not in [5,6,17,18]:
			quad(_arch(start,-20,0.0),_arch(end,-20,0.0),_arch(end,20,0.0),_arch(start,20,0.0),
				PANEL if i%2 else FRAME)
		strut(_arch(start,-20,0.041),_arch(start,20,0.041),0.154,GIRDER)
		for j in 9:
			var z := j*5.0-20.0
			for depth in [0.19,1.103]:
				strut(_arch(start,z,depth),_arch(end,z,depth),0.217,GIRDER)
			strut(_arch(start,z,1.103),_arch(end,z,0.19),0.131,STEEL)
			strut(_arch(start,z,0.19),_arch(start,z,1.103),0.143,GIRDER)
			if i in [8,11,15] and j < 8:
				var p := _arch(start,z+2.5,1.22)
				box(p,Vector3(0.513,0.171,3.681),DARK)
				box(p-Vector3.UP*0.09,Vector3(0.425,0.124,3.413),LIGHT)


func door() -> void:
	for side in [-1,1]:
		var x: float = side*16.15
		box(Vector3(x,4.33,0),Vector3(7.68,8.66,0.337),FRAME)
		for i in 12:
			box(Vector3(x,0.362+i*0.698,0.203),Vector3(7.55,0.661,0.212),GIRDER)
		for u in [-1,1]:
			box(Vector3(x+3.624*u,4.336,0.303),Vector3(0.371,8.688,0.527),BLUE)
		for j in 2:
			box(Vector3(x,2.166+j*4.05,0.368),Vector3(7.651,0.217,0.218),BLUE)
		for i in 16:
			box(Vector3(12.31*side,0.483+i*0.481,0.65),Vector3(0.263,0.197,0.167),
				HONEY, Basis(Vector3.BACK,side*0.432))
		box(Vector3(x,5.3,0.474),Vector3(3.781,0.136,0.158),LIGHT)
	box(Vector3(0,8.632,0),Vector3(40,0.886,0.668),BLUE)
	box(Vector3(0,8.043,0.271),Vector3(24.312,0.33,0.887),DARK)
	box(Vector3(0,7.931,0.79),Vector3(24.121,0.114,0.132),LIGHT)
	for i in 12:
		var x := i*2.0-11.0
		box(Vector3(x,8.653,0.351),Vector3(1.931,0.119,0.174),STEEL)


func _trailer(c: Vector3, service: bool) -> void:
	box(c+Vector3.UP*0.433,Vector3(2.871,0.33,1.517),INSET)
	box(c+Vector3.UP*0.632,Vector3(2.835,0.141,1.548),HONEY)
	for x in [-0.91,0.91]:
		for z in [-0.711,0.711]:
			var p := c + Vector3(x,0.327,z)
			box(p,Vector3(0.627,0.631,0.243),GASKET)
			box(p,Vector3(0.384,0.381,0.29),STEEL)
	if service:
		box(c+Vector3(-0.474,1.29,0),Vector3(1.826,1.196,1.406),CHERRY)
		box(c+Vector3(0.957,1.146,0),Vector3(0.834,0.939,1.414),HONEY)
		for i in 5:
			box(c+Vector3(-0.471,0.998+i*0.152,0),Vector3(1.326,0.091,1.433),DARK)
		box(c+Vector3(0.943,1.436,0),Vector3(0.437,0.178,1.461),LIGHT)
	else:
		for i in 3:
			var pos := c + Vector3((i-1)*0.822, 0, 0)
			drum(0.678,1.864,0.362,BLUE if i else CHERRY,pos,12)
			drum(2.54,0.191,0.217,STEEL,pos,12)
			for y in [0.98,2.196]:
				drum(y,0.087,0.375,STEEL,pos,12)


func equipment() -> void:
	for side in [-1,1]:
		for i in 4:
			_trailer(Vector3((i-1.5)*7.149,0.0,15.284*side),i%2 == 0)
		for j in 6:
			var x := j*0.876 - 2.138
			var c := Vector3(x,0.0,12.702*side)
			box(c + Vector3.UP*0.041,Vector3(0.393,0.082,0.393),DARK)
			ring(0.078,0.174,0.678,0.037,ORANGE,c,10)
			ring(0.33,0.123,0.427,0.104,WHITE,c,10)
