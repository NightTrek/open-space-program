extends "res://client/studios/skin.gd"
## Powerplants keep open nozzle throats, gimbal yokes and exposed feed
## manifolds. Liquid, solid and cryogenic tanks use separate shell patterns.


func build() -> void:
	match part.shape:
		"tank": _tank()
		"sphere": _sphere()
		"booster": _booster()
		"engine", "thruster": _engine()


func _bell(height: float, mouth: float, throat: float) -> void:
	var r := mouth
	var h := height
	# Trace the chamber's interior from the dark throat down to the
	# polished lip and return along the diverging exterior.
	profile([[h, 0.0], [h, throat * 0.84, INK], [0.83*h, throat * 0.78, INK],
		[0.57*h, r*0.56, Color("351e17")], [0.24*h, r*0.84, Color("5e3020")],
		[0.0, r*0.97, Color("793922")], [0.0, r, BRASS], [0.05*h, r, TITANIUM],
		[0.26*h, r*0.87, NAVY], [0.56*h, r*0.61, DARK], [0.76*h, throat, STEEL],
		[0.89*h, throat, BRASS], [h, throat*1.31, COPPER]])
	for row in [[0.08, 0.985], [0.146, 0.943], [0.268, 0.875], [0.34, 0.81],
			[0.415, 0.75], [0.49, 0.685], [0.566, 0.623]]:
		var y: float = row[0]*h
		var radius: float = row[1]*r
		tube(y - h*0.009, y + h*0.009, radius, radius - r*0.058, STEEL if row[0] < 0.45 else BRASS)
	for i in 12:
		var angle := i * TAU / 12
		var n := radial(angle)
		var a := n * r * 0.963 + Vector3.UP * h * 0.12
		var b := n * r * 0.622 + Vector3.UP * h * 0.562
		var c := n * throat * 1.075 + Vector3.UP * h * 0.758
		strut(a, b, 0.016*r, BRASS if i % 3 == 0 else STEEL)
		strut(b, c, 0.016*r, BRASS)


func _engine() -> void:
	var steering: bool = part.shape == "thruster"
	var long_skirt: bool = part.family in ["Snowline", "Lumen"]
	var h := 0.72 if long_skirt else 0.618
	var core := 0.232 if long_skirt else 0.325
	_bell(h, 0.94, core)
	tube(0.934, 1, 1, 0.46, shell)
	tube(0.918, 0.939, 0.957, 0.752, paint)
	drum(h, 0.95 - h, 0.369, TITANIUM, Vector3.ZERO, 16)
	drum(h + 0.023, 0.063, 0.408, COPPER, Vector3.ZERO, 16)
	drum(0.849, 0.055, 0.48, DARK)
	for i in 6:
		var n := radial((i + 0.5) * TAU / 6)
		var b := n * 0.81 + Vector3.UP * 0.941
		var a := n * 0.278 + Vector3.UP * (h + 0.077)
		strut(b, a, 0.083, SHINE)
		strut(b, b.lerp(a, 0.55), 0.117, NAVY)
		detail(i * TAU / 6, 0.971, 0.965, Vector3(0.193, 0.049, 0.092), GASKET)
	if steering:
		drum(0.737, 0.103, 0.479, HONEY, Vector3.ZERO, 8)
		return
	var pumps := 3 if part.family in ["Crown", "Kiln", "Sound"] else 2
	for i in pumps:
		var angle := i * TAU / pumps + 0.23
		var center := radial(angle) * 0.594
		drum(0.674, 0.248, 0.16, STEEL, center, 16)
		drum(0.686, 0.053, 0.185, paint, center, 16)
		drum(0.855, 0.058, 0.189, INK, center, 16)
		drum(0.704, 0.18, 0.046, HONEY, center * 1.31, 8)
		var a := radial(angle) * 0.57 + Vector3.UP * 0.71
		var b := radial(angle + 0.375) * 0.465 + Vector3.UP * 0.56
		strut(a, b, 0.086, BRASS)
		strut(b, radial(angle + 0.81) * 0.38 + Vector3.UP * 0.575, 0.082, BRASS)


func _tank() -> void:
	if part.propellant == "jet":
		profile([[0, 0], [0, 0.19, METAL], [0.15, 0.72, DARK], [0.29, 0.97, shell],
			[0.36, 1, shell], [0.716, 1, shell], [0.817, 0.92, trim], [0.916, 0.67, shell],
			[0.983, 0.32, shell], [1, 0, NAVY]])
		seam(0.42, 1.007, BLUE, 0.026)
		return
	var insulation: bool = part.propellant == "hydrolox"
	var hull := Color("bd6333") if insulation else shell
	var y := minf(0.119, 0.251 * part.radius_m / size_m.y)
	profile([[0, 0], [0, 0.85, DARK], [0, 1, TITANIUM], [y*0.32, 1, NAVY],
		[y*0.41, 0.986, STEEL], [y*0.77, 0.986, ICE], [y, 0.986, paint],
		[1-y*1.36, 0.986, hull], [1-y*1.23, 0.986, NAVY], [1-y, 0.986, ICE],
		[1-y*0.43, 0.986, paint], [1-y*0.24, 1, SHINE], [1, 1, NAVY],
		[1, 0.85, STEEL], [1, 0, DARK]])
	for i in 12:
		var angle := TAU * float(i) / 12
		if i % 2 == 0:
			arc(1.0 - y*1.346, 1.0 - y*0.432, 0.99, 0.99, angle, PI / 6.05, NAVY)
		detail(angle, y*0.407, 0.993, Vector3(0.122, 0.456*y, 0.034), TITANIUM)
	var ribs := maxi(2, roundi(size_m.y / size_m.x * 2.85))
	for j in range(1, ribs):
		var h := (1.0 - 3.0*y) * j / ribs + 1.34*y
		seam(h, 0.989, Color("94441d") if insulation else TITANIUM, 0.034*y)
	for i in 3:
		var t := 0.752 + TAU * i / 3.0
		detail(t, 0.495, 0.993, Vector3(0.071, 1.0 - 2.0*y, 0.039), SHINE if insulation else STEEL)
		detail(t, 0.495, 1.019, Vector3(0.034, 1.0 - 2.1*y, 0.027), DARK)
		for y0 in [0.174, 0.474, 0.826]:
			detail(t, y0, 1.019, Vector3(0.092, 0.192*y, 0.069), NAVY)
	for a in [0.0, PI]:
		detail(a, 0.395, 0.988, Vector3(0.135, 0.93*y, 0.019), NAVY)
		detail(a, 0.388, 1.002, Vector3(0.094, 0.539*y, 0.008), HONEY)
		# Hull stencil and coloured registration stripe.
		arc(0.65, 0.65 + y * 0.41, 0.991, 0.991, a, 0.493, INK)
		arc(0.65 + y * 0.52, 0.65 + y * 0.77, 0.991, 0.991, a, 0.493, paint)


func _booster() -> void:
	var solid: bool = part.propellant == "solid"
	var h := minf(0.22, size_m.x * 0.79 / size_m.y)
	_bell(h, 0.71, 0.29)
	profile([[h, 0], [h, 0.57, COPPER], [1.046*h, 0.721, STEEL], [1.142*h, 1, NAVY],
		[1.235*h, 1, TITANIUM], [1.27*h, 0.973, DARK], [1.461*h, 0.973, paint],
		[1.0 - h * 0.889, 0.973, ICE if solid else shell], [1.0 - h * 0.796, 1, DARK],
		[1.0 - h * 0.725, 1, SHINE], [1.0 - h * 0.49, 0.931, paint],
		[1.0 - h * 0.27, 0.76, paint], [1.0 - h * 0.095, 0.46, ICE],
		[1, 0.17, NAVY], [1, 0, TITANIUM]])
	var sections := maxi(1, roundi(size_m.y / size_m.x * 0.68))
	for i in range(1, sections):
		var y := lerpf(1.5*h, 1.0 - h, float(i) / sections)
		seam(y, 0.984, NAVY if solid else TITANIUM, h*0.062)
		seam(y + h*0.04, 0.984, SHINE, h*0.017)
	for i in 4:
		var t := i * PI * 0.5 + 0.93
		detail(t, 0.5 + h*0.213, 0.98, Vector3(0.101, 1.0 - 2.32*h, 0.076), TITANIUM)
		detail(t, 0.52 + h*0.21, 1.02, Vector3(0.068, 1.0 - 2.61*h, 0.009), paint)
		arc(1.0 - h*1.38, 1.0 - h*0.925, 0.98, 0.98, t + PI/4.0, 0.425, NAVY)


func _sphere() -> void:
	for i in 16:
		var t1 := PI * i / 16
		var t2 := PI * (i + 1) / 16
		ring(0.5 - cos(t1)*0.46, sin(t1), 0.5 - cos(t2)*0.46, sin(t2),
			trim if i in [3, 12] else shell, Vector3.ZERO, 24)
	tube(0.46, 0.54, 1.015, 0.94, NAVY)
	studs(0.5, 1.007, 10, 0.107, HONEY)
	for i in [0.0, 0.909]:
		drum(i, 0.091, 0.39, DARK, Vector3.ZERO, 10)
		drum(i + 0.03, 0.031, 0.42, BRASS, Vector3.ZERO, 10)
