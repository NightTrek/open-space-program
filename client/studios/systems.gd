extends "res://client/studios/skin.gd"
## Crew shells, cargo, scientific instruments and other service hardware.


func build() -> void:
	match part.shape:
		"capsule": _capsule()
		"cabin": _cabin()
		"shield": _shield()
		"chute": _chute()
		"leg": _leg()
		"wheel": _wheel()
		"panel": _array()
		"dish": _dish()
		"sensor": _sensor()
		"box": _case()


func _capsule() -> void:
	var nose: float = part.specs.top_radius_m / part.radius_m
	profile([[0, 0], [0, 0.838, INK], [0.053, 1, Color("714430")], [0.106, 1, DARK],
		[0.144, 0.989, TITANIUM], [0.183, 0.983, ORANGE], [0.338, 0.946, ICE],
		[0.572, 0.819, ICE], [0.62, 0.79, NAVY], [0.795, 0.628, INK],
		[0.838, 0.589, NAVY], [0.932, nose+0.032, ICE], [0.955, nose, ORANGE],
		[1, nose, STEEL], [1, 0, DARK]])
	for i in 8:
		var t := TAU*i/8.0
		arc(0.624, 0.789, 0.799, 0.646, t, 0.625, STEEL)
		arc(0.643, 0.773, 0.786, 0.664, t, 0.542, GLASS)
		arc(0.734, 0.768, 0.702, 0.676, t, 0.492, BLUE)
		arc(0.655, 0.765, 0.781, 0.678, t+0.176, 0.049, AQUA)
		detail(t + PI/8.0, 0.23, 0.977, Vector3(0.111, 0.049, 0.043), DARK)
	for t in [0.0, PI]:
		var tilt := Basis(Vector3.UP, t) * Basis(Vector3.RIGHT, -0.417)
		var p := radial(t) * 0.912 + Vector3.UP*0.401
		box(p, Vector3(0.426, 0.361, 0.054), NAVY, tilt)
		box(p + tilt.z*0.041, Vector3(0.391, 0.334, 0.036), shell, tilt)
		box(p + tilt.z*0.063 + tilt.y*0.065, Vector3(0.252,0.082,0.019), GLASS, tilt)
		box(p + tilt.z*0.068 - tilt.y*0.107, Vector3(0.147,0.021,0.012), ORANGE, tilt)
	studs(0.104, 0.999, 16, 0.046, STEEL)


func _cabin() -> void:
	var crew: bool = part.specs.has("seats")
	profile([[0, 0], [0, 0.867, INK], [0.064, 1, TITANIUM], [0.117, 1, trim],
		[0.144, 0.97, NAVY], [0.856, 0.97, shell], [0.883, 1, NAVY],
		[0.936, 1, trim], [1, 0.867, STEEL], [1, 0, DARK]])
	for i in 12:
		var t := TAU*i/12.0
		detail(t+PI/12, 0.5, 0.974, Vector3(0.043, 0.733, 0.047), TITANIUM)
		if crew:
			for y in [0.339,0.649]:
				detail(t, y, 0.966, Vector3(0.335,0.157,0.063), STEEL)
				detail(t, y, 0.996, Vector3(0.261,0.128,0.035), GLASS)
				detail(t, y+0.031, 1.019, Vector3(0.22,0.018,0.017), BLUE)
		else:
			detail(t, 0.5, 0.974, Vector3(0.388,0.532,0.023), NAVY)
			for k in 6:
				detail(t, 0.281+k*0.083, 0.989, Vector3(0.352,0.047,0.014), STEEL if i%2 else BRASS)
	seam(0.5, 0.991, NAVY, 0.034)


func _shield() -> void:
	profile([[0, 0], [0.065, 0.346, shell], [0.241, 0.697, shell], [0.541, 0.951, shell],
		[0.734, 1, shell], [0.836, 1, INK], [0.947, 0.983, STEEL], [1.0, 0.923, NAVY], [1.0, 0, DARK]])
	for i in 18:
		var t := i * TAU / 18
		arc(0.235, 0.535, 0.692, 0.953, t, 0.011, INK, 1)
		arc(0.532, 0.727, 0.954, 1.005, t, 0.011, INK, 1)
	studs(0.816,1,16,0.093,TITANIUM)


func _chute() -> void:
	profile([[0, 0], [0, 1, DARK], [0.126, 1, STEEL], [0.186, 0.945, NAVY],
		[0.61, 0.945, ICE], [0.741, 0.862, ORANGE], [0.929, 0.556, ORANGE],
		[1, 0.245, SHINE], [1, 0, DARK]])
	for i in 8:
		var t := i*TAU/8
		detail(t, 0.396, 0.945, Vector3(0.118, 0.419, 0.043), NAVY)
		arc(0.618, 0.739, 0.954, 0.873, t, 0.134, STEEL)
		arc(0.739, 0.933, 0.872, 0.562, t, 0.134, INK)


func _leg() -> void:
	drum(0, 0.033, 1, INK)
	ring(0.033, 1, 0.089, 0.538, STEEL)
	drum(0.071, 0.106, 0.382, TITANIUM)
	drum(0.176, 0.702, 0.188, SHINE)
	drum(0.46, 0.462, 0.299, DARK)
	drum(0.501, 0.097, 0.325, ORANGE)
	drum(0.899, 0.101, 0.698, STEEL, Vector3.ZERO, 8)
	for t in [0.0, PI]:
		strut(radial(t)*0.188 + Vector3.UP*0.279, radial(t)*0.645 + Vector3.UP*0.925, 0.129, STEEL)


func _wheel() -> void:
	drum(0, 1, 0.267, TITANIUM)
	drum(0.231, 0.524, 0.572, DARK)
	tube(0.107, 0.893, 1, 0.649, NAVY)
	tube(0.397, 0.602, 1.017, 0.947, BRASS)
	for i in 8:
		var t := i * TAU / 8
		detail(t, 0.5, 0.578, Vector3(0.141, 0.69, 0.674), STEEL)
		detail(t, 0.908, 0.802, Vector3(0.124, 0.074, 0.195), trim)


func _array() -> void:
	var solar: bool = part.category == "Power"
	box(Vector3.ZERO, Vector3(2, 1, 0.53), NAVY)
	for side in [-1, 1]:
		box(Vector3(0.988*side, 0, 0), Vector3(0.024, 1.0, 0.93), SHINE)
		box(Vector3(0, 0.491*side, 0), Vector3(1.997, 0.021, 0.93), SHINE)
	for j in 3:
		box(Vector3(0, j*0.306-0.306, -0.429), Vector3(1.949, 0.035, 0.545), TITANIUM)
	var columns := 11 if solar else 4
	var width := 1.936 / columns
	for i in columns:
		for j in 6:
			var p := Vector3((i+0.5)*width - 0.968,(j+0.5)*0.156-0.468,0.351)
			var color := Color("244782") if solar else SHINE
			box(p, Vector3(width*0.924, 0.147, 0.193), color if (i+j)%3 else color.lightened(0.107))
			if solar:
				box(p + Vector3.BACK*0.092, Vector3(width*0.026,0.145,0.036), BRASS)
	box(Vector3(-0.967, 0, 0.047),Vector3(0.068,0.174,1.426),TITANIUM)


func _dish() -> void:
	drum(0, 0.076, 0.442, STEEL)
	drum(0.071, 0.301, 0.149, NAVY)
	drum(0.21, 0.104, 0.22, HONEY)
	for i in 6:
		var r := i / 6.0
		var t := (i+1) / 6.0
		var a := 0.366 + 0.302*r*r
		var b := 0.366 + 0.302*t*t
		ring(a-0.031, r, b-0.031, t, TITANIUM)
		ring(b, t, a, r, ICE)
	tube(0.633, 0.681, 1.002, 0.981, NAVY)
	for i in 4:
		strut(radial(PI*i/2)*0.892+Vector3.UP*0.588, Vector3.UP*0.939, 0.029, DARK)
	drum(0.896, 0.064, 0.153, HONEY, Vector3.ZERO, 10)
	drum(0.959, 0.041, 0.104, SHINE, Vector3.ZERO, 10)


func _sensor() -> void:
	box(Vector3(0,0.21,0), Vector3(2,0.42,2), shell)
	for i in 5:
		box(Vector3(0,0.048+0.074*i,0), Vector3(2.07,0.036,2.067), NAVY)
	drum(0.412, 0.264, 0.728, SHINE, Vector3.ZERO, 12)
	drum(0.625, 0.097, 0.856, BRASS, Vector3.ZERO, 12)
	drum(0.702, 0.215, 0.644, NAVY)
	tube(0.882, 1, 0.758, 0.546, INK)
	drum(0.904, 0.049, 0.54, BLUE)
	drum(0.954, 0.017, 0.413, GLASS)


func _case() -> void:
	if part.specs.has("release_ns"):
		for side in [-1, 1]:
			box(Vector3(0.831*side,0,0), Vector3(0.338,1,2), TITANIUM)
			box(Vector3(0.87*side,0,0.996), Vector3(0.237,0.927,0.079), HONEY)
		for y in [-0.366,0.366]:
			rim_face(Vector3(0,y,0), Vector3.RIGHT, 0.156, 0.837, NAVY)
			box(Vector3(0,y,0), Vector3(0.953,0.082,1.64), HONEY)
		return
	box(Vector3.ZERO, Vector3(2,1,2), shell)
	for y in [0.449,-0.449]:
		box(Vector3.UP*y, Vector3(2.087,0.105,2.089), NAVY)
	for i in 4:
		var t := i * PI / 2
		detail(t, 0, 1, Vector3(1.698,0.701,0.047), DARK)
		for j in 6:
			detail(t, 0.238-j*0.094, 1.037, Vector3(1.496,0.047,0.042), trim)
