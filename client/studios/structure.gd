extends "res://client/studios/skin.gd"
## Structural parts are open at their specified bore. Picking through the
## negative space reaches the engine, tank, or attachment on the far side.


func build() -> void:
	match part.shape:
		"ring", "decoupler", "port": _collar()
		"truss": _truss()
		"beam", "rack": _frame()
		"strut": _stay()
		"adapter": _adapter()
		"cone", "fairing": _ogive()


func _collar() -> void:
	var release: bool = part.shape == "decoupler"
	var port: bool = part.shape == "port"
	var avionics: bool = part.family == "Remote avionics"
	var bore: float = part.specs.get("bore_m", size_m.x*0.762) / size_m.x
	if avionics:
		drum(0.106, 0.798, 0.816, NAVY, Vector3.ZERO, 12)
	tube(0.0, 0.169, 1, bore, STEEL)
	tube(0.169, 0.831, 0.943, bore, NAVY if release or port else shell)
	tube(0.831, 1, 1, bore, HONEY if release else SHINE)
	if port:
		tube(0.736, 0.926, bore, bore-0.084, INK)
		tube(0.866, 0.937, bore-0.068, bore-0.097, LAMP)
	for i in 12:
		var t := TAU*i/12.0
		if avionics:
			detail(t, 0.5, 0.935, Vector3(0.411, 0.599, 0.096), NAVY)
			detail(t, 0.426, 0.982, Vector3(0.285, 0.356, 0.062), BRASS if i % 2 else TEAL)
			detail(t, 0.696, 0.991, Vector3(0.206, 0.052, 0.033), LAMP)
		elif port:
			detail(t, 0.55, 0.938, Vector3(0.19, 0.51, 0.074), ICE)
			drum(0.979, 0.071, 0.048, LAMP if i % 3 == 0 else INK, radial(t)*0.84, 8)
		elif release:
			detail(t, 0.5, 0.951, Vector3(0.193, 0.67, 0.093), DARK)
			detail(t, 0.472, 0.987, Vector3(0.145, 0.381, 0.054), HONEY)
			detail(t+0.263, 0.406, 0.964, Vector3(0.259, 0.18, 0.061), ICE)
		else:
			detail(t, 0.5, 0.951, Vector3(0.098, 0.741, 0.084), INK)
			drum(0.99, 0.039, 0.051, DARK, radial(t)*0.909, 6)


func _truss() -> void:
	var bore: float = part.specs.bore_m / size_m.x
	var low := 0.042
	var high := 0.958
	tube(0, low, 1, bore, SHINE)
	tube(high, 1, 1, bore, STEEL)
	tube(0.483, 0.517, 0.99, bore+0.021, ORANGE)
	for i in 10:
		var a := radial(i * TAU / 10.0) * 0.955
		var b := radial((i + 1) * TAU / 10.0) * 0.955
		strut(a + Vector3.UP*low, a + Vector3.UP*high, 0.064, shell)
		strut(a + Vector3.UP*low, b + Vector3.UP*0.5, 0.038, TITANIUM)
		strut(b + Vector3.UP*0.5, a + Vector3.UP*high, 0.038, TITANIUM)
		if i % 2 == 0:
			drum(low, high-low, 0.047, BRASS, a * 0.939, 8)


func _frame() -> void:
	var rack: bool = part.shape == "rack"
	var steps := maxi(2, roundi(size_m.y / size_m.x * 0.923))
	var edge := 0.163 if rack else 0.292
	var height := 1.0 / steps
	for i in 4:
		var basis := Basis(Vector3.UP, PI*i/2)
		var a := basis * Vector3(-1, 0, 1)
		var b := basis * Vector3(1, 0, 1)
		box(a + Vector3.UP*0.5, Vector3(edge, 1.0, edge), shell)
		for j in steps + 1:
			var y := height*j
			var start := a + Vector3.UP*y
			var end := b + Vector3.UP*y
			strut(start, end, height*0.085, NAVY)
			box(start, Vector3(edge*1.33, height*0.123, edge*1.33), HONEY if rack else TITANIUM)
			if j < steps and (not rack or i % 2 == 1):
				strut(start, end + Vector3.UP*height, height*0.061, STEEL)
				if not rack:
					strut(end, start + Vector3.UP*height, height*0.061, STEEL)
	if rack:
		for i in 4:
			box(Vector3(0.461*i-0.692, 0.025, 0), Vector3(0.38, 0.038, 1.947), TITANIUM)


func _stay() -> void:
	drum(0, 1, 0.448, INK, Vector3.ZERO, 12)
	for base in [0.0, 0.938]:
		drum(base, 0.062, 0.822, STEEL, Vector3.ZERO, 8)
		drum(base+0.012, 0.032, 1, HONEY, Vector3.ZERO, 8)
	drum(0.432, 0.136, 0.695, SHINE, Vector3.ZERO, 6)


func _adapter() -> void:
	var top: float = part.specs.top_radius_m / part.radius_m
	tube(0, 0.078, 1, 0.892, NAVY)
	ring(0.078, 1.0, 0.89, top, shell)
	ring(0.89, top*0.91, 0.078, 0.904, DARK)
	tube(0.89, 1, top, top*0.89, TITANIUM)
	tube(0.891, 0.94, top*1.023, top*0.96, ORANGE)
	for i in 16:
		var t := TAU*i/16
		var low := radial(t) + Vector3.UP * 0.075
		var high := radial(t)*top + Vector3.UP * 0.901
		strut(low, high, 0.027, STEEL)
		if i % 4 == 0:
			strut(low, high, 0.039, NAVY)


func _ogive() -> void:
	var fair: bool = part.shape == "fairing"
	var top: float = part.specs.top_radius_m / part.radius_m
	var start := 0.527 if fair else 0.085
	tube(0.0, 0.044, 1, 0.89, TITANIUM)
	tube(0.044, start, 1, 0.913, ICE if fair else ORANGE)
	seam(0.061, 1.008, NAVY, 0.038)
	if fair:
		for signum in [0, 1]:
			detail(PI*signum, start*0.53, 1.007, Vector3(0.039, start*0.93, 0.027), STEEL)
			detail(PI*signum + PI/2, 0.254, 1.003, Vector3(0.252,0.052,0.023), TEAL)
	for i in 12:
		var a := float(i) / 12
		var b := float(i+1) / 12
		var x := lerpf(start, 1.0, a)
		var y := lerpf(start, 1.0, b)
		var r := lerpf(top, 1, pow(1.0 - a*a, 0.731))
		var s := lerpf(top, 1, pow(1.0 - b*b, 0.731))
		var color := ICE if fair else shell
		if i > 9:
			color = ORANGE
		ring(x, r, y, s, color)
		ring(y, s*0.947, x, r*0.947, DARK)
	if top > 0:
		ring(1.0, top, 1.0, top*0.947, STEEL)
