extends "res://client/studios/nozzle.gd"
## Powerplants keep open nozzle throats, gimbal yokes and exposed feed
## manifolds. Liquid, solid and cryogenic tanks use separate shell patterns.


func build() -> void:
	match part.shape:
		"tank": _tank()
		"sphere": _sphere()
		"booster": _booster()
		"engine": _engine()
		"thruster": _thruster()
	_mesh.index()


# Small monopropellant thruster. A valve pack and a short catalyst bed
# replace the pump machinery of the two-propellant engines.
func _thruster() -> void:
	var h := 0.486
	var r := 0.119
	_bell(h, 0.93, r, NICKEL, false, 96)
	# Inlet, thermal standoff and heater jacket.
	profile([[h, 1.5 * r], [h, 0.254, BRONZE], [0.512, 0.319, NICKEL],
		[0.522, 0.319, INOX], [0.528, 0.294, OXIDE], [0.665, 0.294, OXIDE],
		[0.681, 0.335, NICKEL], [0.699, 0.335, INOX], [0.699, 0.203, OXIDE],
		[0.736, 0.203, NICKEL], [0.757, 0.126, INOX], [0.977, 0.126, OXIDE]], 64)
	_flange(Vector3.ZERO, 0.507, 0.35, 0.035, NICKEL, 10)
	_flange(Vector3.ZERO, 0.686, 0.385, 0.047, OXIDE, 10)
	for i in 11:
		var y := 0.535 + 0.011 * i
		ring(y, 0.299, y + 0.007, 0.299, BRONZE, Vector3.ZERO, 48)
	# Four mounting ears and a machined plate with a through-fitting.
	profile([[0.936, 0.097], [0.936, 0.617, OXIDE], [0.948, 0.69, NICKEL],
		[0.97, 0.69, INOX], [0.97, 0.193, NICKEL], [0.98, 0.167, INOX],
		[1.0, 0.167, OXIDE], [1.0, 0.097, INOX], [0.936, 0.097, CARBON]], 64)
	for i in 4:
		var theta := TAU * i / 4
		var point := radial(theta)
		var pin := point * 0.854
		detail(theta, 0.954, 0.706, Vector3(0.292, 0.032, 0.302), NICKEL)
		drum(0.938, 0.032, 0.146, NICKEL, pin, 32)
		drum(0.918, 0.059, 0.081, OXIDE, pin, 24)
		drum(0.906, 0.084, 0.059, INOX, pin, 6)
		var mount := point * 0.57 + Vector3.UP * 0.94
		var end := point * 0.286 + Vector3.UP * 0.691
		_pipe([mount, end], 0.034, INOX)
		_pipe([mount, mount.lerp(end, 0.25)], 0.06, OXIDE)
	for side in [-1, 1]:
		var stem := radial(side * 1.24) * 0.326
		drum(0.747, 0.182, 0.115, NICKEL, stem, 24)
		drum(0.765, 0.126, 0.155, CARBON, stem, 32)
		drum(0.774, 0.094, 0.16, OXIDE, stem, 32)
		_flange(stem, 0.892, 0.158, 0.031, INOX)
		_flange(stem, 0.76, 0.148, 0.025, INOX)
		_pipe([Vector3.UP * 0.923, stem + Vector3.UP * 0.919, stem + Vector3.UP * 0.873], 0.054, NICKEL)
		_pipe([stem + Vector3.UP * 0.758, stem + Vector3.UP * 0.719, Vector3.UP * 0.714], 0.044, INOX)
		var bend := radial(side * 0.68) * 0.556
		for i in 2:
			var wire := bend + Vector3.BACK * (0.044 * i)
			_pipe([wire + Vector3.UP * 0.94, wire + Vector3.UP * 0.756,
				wire * 0.868 + Vector3.UP * 0.683, wire * 0.813 + Vector3.UP * 0.571,
				wire * 0.397 + Vector3.UP * 0.565], 0.018, BRONZE if i else CARBON, 8)
			drum(0.908, 0.043, 0.029, INOX, wire, 12)


func _engine() -> void:
	var extended: bool = part.family in ["Snowline", "Lumen"]
	var staged: bool = part.family in ["Crown", "Kiln", "Sound"]
	var h := 0.72 if extended else 0.59
	var throat := 0.148 if extended else 0.211
	var chamber := 1.5 * throat
	_bell(h, 0.94, throat, JACKET, extended)
	_frame(h, chamber)
	_chamber(h, chamber, not staged)
	# Keep the registration colours of the original sealed-pack families.
	# Supply and discharge run to the injector through separate couplings.
	for i in 2:
		var theta := (-1.0 if i == 0 else 1.0) + (0.25 if staged else 0.0)
		var n := radial(theta)
		var center := n * 0.609
		var r := 0.183 if i == 0 else 0.148
		var foot := h - 0.016 + i * 0.042
		drum(foot, 0.88 - foot, r, NICKEL, center, 24)
		drum(0.86, 0.103, 0.095, OXIDE, center, 20)
		_flange(center, 0.956, 0.14, 0.022, INOX, 6)
		_flange(center, 0.854, r + 0.022, 0.036, OXIDE)
		_flange(center, foot + 0.04, r + 0.019, 0.03, NICKEL, 8)
		ring(0.792, r + 0.004, 0.821, r + 0.004, paint, center, 24)
		arc(0.953, 0.979, 0.967, 0.967, theta, 0.477, paint, 12)
		var inner := radial(theta * 0.53)
		var outer := radial(theta * 1.56)
		_pipe([center + Vector3.UP * 0.761, inner * 0.644 + Vector3.UP * 0.761,
			inner * 0.594 + Vector3.UP * 0.819, inner * chamber + Vector3.UP * 0.819], 0.053, INOX)
		_pipe([center + Vector3.UP * foot, center * 1.12 + Vector3.UP * (foot - 0.099),
			outer * 0.525 + Vector3.UP * (foot - 0.106), outer * 0.488 + Vector3.UP * (h + 0.023),
			outer * chamber + Vector3.UP * (h + 0.02)], 0.047, NICKEL)
		for j in 2:
			var bend := radial(theta * (0.61 + 0.072 * j))
			_pipe([n * 0.844 + Vector3.UP * 0.943, bend * 0.737 + Vector3.UP * 0.905,
				bend * 0.755 + Vector3.UP * (foot - 0.034), bend * chamber + Vector3.UP * (h + 0.013)],
				0.016, BRONZE if j else OXIDE, 8)
	if staged:
		var rear := Vector3.FORWARD * 0.603
		drum(0.626, 0.239, 0.166, OXIDE, rear, 24)
		_flange(rear, 0.646, 0.197, 0.029, INOX, 8)
		_pipe([rear + Vector3.UP * 0.649, rear + Vector3.UP * 0.515,
			rear * 0.6 + Vector3.UP * 0.498, rear * 0.49 + Vector3.UP * 0.62], 0.062, NICKEL)
		_pipe([rear + Vector3.UP * 0.838, rear + Vector3.UP * 0.906, Vector3.UP * 0.824], 0.061, INOX)


func _tank() -> void:
	if part.propellant == "jet":
		profile([[0, 0], [0, 0.19, METAL], [0.15, 0.72, DARK], [0.29, 0.97, shell],
			[0.36, 1, shell], [0.716, 1, shell], [0.817, 0.92, trim], [0.916, 0.67, shell],
			[0.983, 0.32, shell], [1, 0, NAVY]], 80)
		seam(0.42, 1.007, BLUE, 0.026)
		return
	var insulation: bool = part.propellant == "hydrolox"
	var hull := Color("bd6333") if insulation else shell
	var y := minf(0.119, 0.251 * part.radius_m / size_m.y)
	profile([[0, 0], [0, 0.85, DARK], [0, 1, TITANIUM], [y*0.32, 1, NAVY],
		[y*0.41, 0.986, STEEL], [y*0.77, 0.986, ICE], [y, 0.986, paint],
		[1-y*1.36, 0.986, hull], [1-y*1.23, 0.986, NAVY], [1-y, 0.986, ICE],
		[1-y*0.43, 0.986, paint], [1-y*0.24, 1, SHINE], [1, 1, NAVY],
		[1, 0.85, STEEL], [1, 0, DARK]], 80)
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
		[1, 0.17, NAVY], [1, 0, TITANIUM]], 80)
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
	# A spun titanium reservoir with a welded equator. Both poles end
	# inside the machined feed bosses, away from the tangent singularity.
	var last := Vector3.ZERO
	for i in range(1, 40):
		var t := PI * i / 40.0
		var point := Vector3(0.95 * sin(t), 0.5 - 0.475 * cos(t), -2.0 / tan(t))
		if i > 1:
			_wall(last, point, (i - 1) / 40.0, i / 40.0, NICKEL, 80)
		last = point
	profile([[0.468, 0.946], [0.47, 0.969, INOX], [0.48, 0.969, OXIDE],
		[0.48, 0.984, NICKEL], [0.492, 0.984, INOX], [0.492, 0.979, OXIDE],
		[0.508, 0.979, BRONZE], [0.508, 0.984, OXIDE], [0.52, 0.984, INOX],
		[0.52, 0.969, OXIDE], [0.53, 0.969, NICKEL], [0.532, 0.946, INOX]], 80)
	for i in 4:
		var theta := TAU * i / 4.0
		detail(theta, 0.5, 0.971, Vector3(0.156, 0.072, 0.026), OXIDE)
		_cover(radial(theta) * 0.983 + Vector3.UP * 0.5, radial(theta), 0.061, 0.017, INOX, 6)
	for i in [0.0, 0.923]:
		tube(i, i + 0.077, 0.174, 0.096, OXIDE, 48)
		_flange(Vector3.ZERO, i + 0.0385, 0.29, 0.05, INOX, 10, 0.139)
		drum(i + 0.028, 0.021, 0.166, CARBON)
