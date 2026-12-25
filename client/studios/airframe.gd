extends "res://client/studios/skin.gd"
## A common noseward axis lets these pieces work in either assembly hall.
## +Z is dorsal. A wing is built from its root at -X to its tip at +X.


func build() -> void:
	match part.shape:
		"wing", "control", "fin": _foil()
		"gear": _gear()
		"float": _float()
		"cockpit": _canopy()
		"fuselage": _body()
		"intake": _inlet()
		"jet": _fan()


func _foil_point(s: float, chord: float, side: float) -> Vector3:
	var foil: Dictionary = part.surfaces[0]
	var lateral: float = (s - 0.5) * foil.span_m
	var width: float = lerpf(foil.root_m, foil.tip_m, s)
	var aft: float = -s * tan(foil.sweep_rad) * foil.span_m
	var y := (chord - 1.0) * width + aft
	# Rounded leading edge and a finite, thin trailing edge. The mirrored
	# variant retains equal upper and lower profiles.
	var offset := 0.046 + pow(1.0 - chord, 0.48) * pow(chord, 0.86)
	var z: float = side * width * offset
	return Vector3(-z, y, lateral) if part.shape == "fin" else Vector3(lateral, y, z)


func _foil() -> void:
	var blade: bool = part.shape == "control"
	var tail: bool = part.shape == "fin"
	var spans := [0.0, 0.022, 0.234, 0.239, 0.49, 0.495, 0.68, 0.685, 0.743, 0.755, 0.798, 0.916, 0.969, 1.0]
	var chords := [0.0, 0.07, 0.215, 0.23, 0.394, 0.615, 0.776, 0.868, 0.949, 0.984, 1.0]
	for i in spans.size() - 1:
		var s: float = spans[i]
		var t: float = spans[i + 1]
		for j in chords.size() - 1:
			var a: float = chords[j]
			var b: float = chords[j + 1]
			var color := shell
			if tail:
				color = BLUE if s > 0.22 else ICE
			if blade:
				color = shell.lerp(BLUE, 0.19)
			if i in [2, 4, 6] or j == 2:
				color = TITANIUM
			if i in [7, 9] and j in range(1, 7):
				color = ORANGE if i == 7 else (ICE if tail else NAVY)
			if i == 12 or i == 0:
				color = ORANGE if i else STEEL
			if j >= 7:
				color = DARK if j == 7 else (SHINE if j == 9 else TITANIUM)
			if j == 0:
				color = NAVY if blade or tail else STEEL
			quad(_foil_point(s, a, 1), _foil_point(t, a, 1), _foil_point(t, b, 1), _foil_point(s, b, 1), color)
			quad(_foil_point(s, b, -1), _foil_point(t, b, -1), _foil_point(t, a, -1), _foil_point(s, a, -1), color)
			if i == 0:
				quad(_foil_point(s, a, -1), _foil_point(s, a, 1), _foil_point(s, b, 1), _foil_point(s, b, -1), DARK)
			if i == spans.size() - 2:
				var tip := LAMP if j in [5, 6] else ORANGE
				quad(_foil_point(t, a, 1), _foil_point(t, a, -1), _foil_point(t, b, -1), _foil_point(t, b, 1), tip)
		quad(_foil_point(s, 0, 1), _foil_point(s, 0, -1), _foil_point(t, 0, -1), _foil_point(t, 0, 1), DARK)
		quad(_foil_point(s, 1, -1), _foil_point(s, 1, 1), _foil_point(t, 1, 1), _foil_point(t, 1, -1), TITANIUM)


	if part.family == "Swift" and part.id == "swift_wing":
		# Two actuator brackets per hinged surface, plus the continuous
		# aft spar. Their outer faces meet the control's leading edge.
		var edge: float = -part.surfaces[0].root_m
		var span: float = part.surfaces[0].span_m
		box(Vector3(0, edge+0.03, 0), Vector3(span,0.06,0.201), NAVY)
		for face in [-1.0,1.0]:
			var left := _foil_point(0.0, 0.048, face)
			var right := _foil_point(1.0, 0.048, face)
			var a := Vector3(-0.5*span,edge+0.031,face*0.114)
			var b := Vector3(0.5*span,edge+0.031,face*0.114)
			if face > 0:
				quad(a,b,right,left,STEEL)
			else:
				quad(left,right,b,a,STEEL)
		quad(Vector3(0.5*span,edge+0.031,0.114),Vector3(0.5*span,edge+0.031,-0.114),
			_foil_point(1.0,0.048,-1),_foil_point(1.0,0.048,1),ORANGE)
		for s in [0.09,0.294,0.45,0.582,0.752,0.91]:
			var pin := _foil_point(s, 0, 0)
			var foot := Vector3(pin.x,edge+0.033,0)
			strut(foot, pin+Vector3.UP*0.069, 0.079, TITANIUM)
			box(foot,Vector3(0.092,0.064,0.229),ORANGE)


func _body() -> void:
	profile([[0, 0], [0, 1, STEEL], [0.025, 1, NAVY], [0.051, 1, ORANGE], [0.98, 1, shell],
		[1, 1, STEEL], [1, 0, DARK]])
	for side in [-1, 1]:
		var a: float = PI * 0.5 * side
		arc(0.054, 0.978, 1.003, 1.003, a + 0.09 * side, 0.42, BLUE, 10)
		arc(0.054, 0.978, 1.004, 1.004, a - 0.181 * side, 0.072, ORANGE)
		for y in [0.17, 0.36, 0.55, 0.74]:
			var center: float = a - side * 0.434
			arc(y, y + 0.106, 1.004, 1.004, center, 0.305, INK)
			arc(y+0.009, y+0.098, 1.009, 1.009, center, 0.256, GLASS)
			arc(y+0.018, y+0.089, 1.013, 1.013, center - 0.09*side, 0.031, TEAL)
		for y in [0.094, 0.921]:
			detail(a, y, 1.012, Vector3(0.21, 0.046, 0.033), NAVY)
			detail(a, y, 1.037, Vector3(0.037, 0.032, 0.008), HONEY)
	for y in [0.108, 0.46, 0.908]:
		seam(y, 1.004, TITANIUM, 0.003)
	for a in [0.0, PI]:
		arc(0.135, 0.871, 1.006, 1.006, a, 0.38, STEEL)
		arc(0.141, 0.865, 1.009, 1.009, a, 0.344, shell)
		for y in [0.194, 0.807]:
			detail(a, y, 1.015, Vector3(0.166, 0.013, 0.012), DARK)


func _canopy() -> void:
	var nose: float = part.specs.get("top_radius_m", part.radius_m*0.12) / part.radius_m
	var rows := [[0.0, 1.0], [0.047, 1.0], [0.176, 0.997], [0.452, 0.932],
		[0.614, 0.818], [0.698, 0.742], [0.866, 0.511], [0.941, 0.371], [1.0, nose]]
	ring(0, 0, 0, 1, DARK)
	for i in rows.size() - 1:
		var a: float = rows[i][0]
		var b: float = rows[i+1][0]
		var r: float = rows[i][1]
		var s: float = rows[i+1][1]
		ring(a, r, b, s, NAVY if i >= 6 else (TITANIUM if i == 0 else shell))
		if i >= 6:
			continue
		for side in [-1, 1]:
			arc(a, b, r*1.003, s*1.003, 1.661 * side, 0.42 if i < 4 else 0.186, BLUE, 10)
			arc(a, b, r*1.007, s*1.007, 1.389 * side, 0.074, ORANGE)
			if i not in [1, 2, 3, 4]:
				continue
			var width := 1.191 if i != 4 else 0.908
			var angle: float = side * (0.601 if i != 4 else 0.46)
			arc(a, b, r*1.013, s*1.013, angle, width, INK, 17)
			arc(a+0.004, b-0.004, r*1.023, s*1.023, angle, width-0.096,
				Color("104565") if i < 3 else Color("185973"), 16)
			arc(a+0.008, b-0.01, r*1.031, s*1.032, 0.319*side, 0.047, Color("5397a8"))
	ring(1.0, nose, 1, 0.0, STEEL)
	seam(0.047, 1.028, NAVY, 0.017)
	seam(0.052, 1.03, HONEY, 0.007)
	for i in 3:
		detail(PI, 0.172 + 0.059*i, 0.988, Vector3(0.421, 0.022, 0.074), NAVY)


func _blades(y: float, count: int) -> void:
	drum(y - 0.073, 0.054, 0.87, INK)
	for i in count:
		var t := i * TAU / count
		var m := Vector3.UP * y
		var edge := m + Vector3.UP * 0.021
		quad(m + radial(t)*0.113, m + radial(t + 0.156)*0.808,
			edge + radial(t + 0.323)*0.807, edge + radial(t + 0.161)*0.113, STEEL if i % 2 else TITANIUM)
	ring(y, 0.21, y+0.037, 0.136, SHINE)
	ring(y+0.037, 0.136, y+0.056, 0.0, NAVY)


func _fan() -> void:
	var large: bool = part.family == "Coast"
	profile([[0.207, 0], [0.207, 0.52, DARK], [0, 0.62, INK], [0, 0.66, BRASS], [0.187, 0.756, TITANIUM],
		[0.228, 0.79, DARK], [0.251, 0.811, BRASS], [0.41, 0.937, STEEL], [0.449, 0.964, BLUE],
		[0.487, 0.974, ORANGE], [0.59, 1, ICE], [0.901, 1, ICE], [0.973, 0.977, STEEL],
		[1, 0.931, SHINE], [1, 0.854, STEEL], [0.966, 0.818, SHINE], [0.848, 0.809, INK]])
	_blades(0.863, 22 if large else 16)
	for i in 16:
		arc(0.009, 0.186, 0.665, 0.772, TAU*i/16, 0.343, DARK)
		if i % 4 == 0:
			detail(TAU*i/16, 0.742, 1, Vector3(0.141, 0.316, 0.021), BLUE)
	seam(0.812, 1.003, NAVY, 0.012)


func _inlet() -> void:
	var cone: bool = part.family == "Shock cone"
	var y := 0.788 if cone else 1.0
	profile([[0.14, 0.827], [0, 0.824, INK], [0, 0.96, STEEL], [0.023, 1, TITANIUM],
		[0.106, 1, ORANGE], [y*0.891, 1, ICE], [y, 0.946, SHINE], [y, 0.861, TITANIUM],
		[y*0.965, 0.818, SHINE], [y*0.34, 0.818, DARK]])
	_blades(y*0.37, 14)
	if cone:
		ring(0.306, 0.478, 0.71, 0.438, STEEL)
		ring(0.71, 0.438, 1.0, 0.0, NAVY)
	else:
		for i in 4:
			detail(i*PI*0.5, 0.546, 1, Vector3(0.235, 0.425, 0.027), BLUE)


func _gear() -> void:
	var r: float = part.specs.wheel_radius_m / size_m.z
	var span: float = 0.5 * size_m.y / size_m.z
	var half: float = 0.5 * size_m.x / size_m.z
	var pair := span > r * 2.0
	var z := r
	for y in ([-span+r, span-r] if pair else [0.0]):
		var a := Vector3(0, y, z)
		rim_face(a, Vector3.RIGHT, r*0.87, half*0.73, INK)
		rim_face(a, Vector3.RIGHT, r, half*0.59, TYRE)
		rim_face(a, Vector3.RIGHT, r*0.49, half*0.77, SHINE)
		rim_face(a, Vector3.RIGHT, r*0.34, half*0.79, STEEL)
		rim_face(a, Vector3.RIGHT, r*0.157, half*0.81, HONEY)
		for side in [-1, 1]:
			var arm: Vector3 = a + Vector3.RIGHT * half*0.884*side
			strut(arm, Vector3(arm.x, 0, z+r*1.19), 0.084, STEEL)
	box(Vector3(0, 0, z+r*1.19), Vector3(2*half, 0.094, 0.085), NAVY)
	strut(Vector3(0, 0, z+r), Vector3.BACK, 0.086, SHINE)
	strut(Vector3(0, 0, 0.72), Vector3.BACK, 0.149, TITANIUM)
	strut(Vector3(0, 0, 0.682), Vector3(0, -span*0.83, 1), 0.057, ORANGE)
	box(Vector3(0, 0, 0.977), Vector3(2 * half, span*2, 0.046), DARK)


func _float() -> void:
	profile([[0, 0], [0, 0.44, NAVY], [0.17, 0.813, BLUE], [0.44, 1, ICE], [0.63, 1, ICE],
		[0.89, 0.85, ICE], [0.95, 0.54, ORANGE], [1, 0, BLUE]])
	for a in [PI/2, -PI/2]:
		arc(0.17, 0.441, 0.822, 1.011, a, 0.269, NAVY)
		arc(0.44, 0.632, 1.011, 1.011, a, 0.269, NAVY)
		arc(0.63, 0.89, 1.011, 0.865, a, 0.269, NAVY)
	for y in [0.31, 0.75]:
		box(Vector3(0,y,0.926), Vector3(0.639,0.118,0.267), TITANIUM)
