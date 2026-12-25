extends "res://client/flight_art/geometry.gd"
## Seven outboard assemblies. Keep the stalk and feed lines in the same
## rigid mesh so that a flight can carry exactly the part seen in the bay.

const BLUE := Color("244268")
const COPPER := Color("a75631")
const PALE := Color("e6eded")
const AMBER := Color("f49434")
const SOLAR := Color("274b88")
const SEA := Color("1aa394")


func fit(p: Dictionary) -> void:
	var r: float = p.radius_m
	var h: float = p.height_m
	var hand := -1.0 if p.mirror else 1.0
	_bracket(r, h, p.stand_off_m, p.fuel_kg > 0)
	match p.part_id:
		"sprit", "manta", "bottle": _cylinder(r, h, p.part_id, hand)
		"cell": _battery(r, h, hand)
		"radio": _antenna(r, h, hand)
		"sonar": _survey(r, h, hand)
		"weight": _trim(r, h)


func _bracket(r: float, h: float, offset: float, fuel: bool) -> void:
	var foot := -r - offset
	var width := r * 0.79
	var height := minf(0.784, 0.66 * h)
	box(Vector3(0, 0, foot), Vector3(width, height, 0.127), GASKET)
	box(Vector3(0, 0, foot + 0.074), Vector3(width * 0.72, height * 0.82, 0.091), AMBER)
	for side in [-1, 1]:
		var pin := Vector3(0, side * height * 0.364, foot + 0.119)
		strut(pin, Vector3(0, side * height * 0.25, -0.624 * r), 0.099, STEEL)
		strut(pin, Vector3(side * 0.24 * r, 0, -0.655 * r), 0.06, METAL)
		if fuel:
			strut(Vector3(side * 0.185 * r, 0, foot), Vector3(side * 0.185 * r, 0, -0.43 * r), 0.063, COPPER)


func _cylinder(r: float, h: float, code: String, handed: float) -> void:
	var jet := code != "bottle"
	var colour := AMBER if code == "manta" else (SEA if code == "bottle" else ORANGE)
	var bottom := -0.5 * h
	var mid := bottom + (0.214 if jet else 0.074) * h
	var shoulder := h * (0.334 if jet else 0.377)
	drum(mid, shoulder - mid, r, PALE, Vector3.ZERO, 32)
	for y in [mid, shoulder - 0.22]:
		band(y, 0.169, r * 1.022, DARK)
		band(y + 0.076, 0.096, r * 1.03, colour)
	for i in 12:
		var a := i * TAU / 12
		detail(a, shoulder - 0.178, r + 0.011, Vector3(0.067, 0.097, 0.041), STEEL)
		if i % 3 == 0:
			detail(a, (mid + shoulder) * 0.5, r + 0.007,
				Vector3(0.059, shoulder - mid - 0.31, 0.039), colour)
	detail(handed * 0.447, 0.17, r + 0.026, Vector3(0.215, 0.441, 0.049), BLUE)
	for i in 4:
		detail(handed * 0.447, 0.039 + i * 0.093, r + 0.055, Vector3(0.148, 0.04, 0.024), WHITE)
	drum(shoulder - 0.045, 0.129, r * 0.987, STEEL)
	ring(shoulder + 0.073, r * 0.986, 0.438 * h, r * 0.7, colour)
	ring(0.438 * h, r * 0.7, 0.496 * h, r * 0.203, WHITE)
	drum(0.496 * h, 0.004 * h, r * 0.206, GASKET)
	if jet:
		var nozzles := 2 if code == "manta" else 1
		for i in nozzles:
			var at := Vector3((i - 0.5 * (nozzles - 1)) * r * 0.807, 0, 0)
			var wide := r * (0.375 if nozzles == 2 else 0.744)
			ring(bottom, wide, bottom + 0.141 * h, wide * 0.489, DARK, at, 24)
			ring(bottom + 0.141 * h, wide * 0.446, bottom, wide * 0.891, GASKET, at, 24)
			ring(bottom, wide * 0.891, bottom, wide, METAL, at, 24)
			for j in 4:
				var s := 0.007 + j * 0.019
				ring(bottom + s * h, wide * (1.016 - 3.61 * s), bottom + (s + 0.007) * h,
					wide * (0.991 - 3.61 * s), STEEL if j % 2 else COPPER, at, 24)
			drum(bottom + h * 0.141, h * 0.09, wide * 0.535, COPPER, at, 16)
		for i in 6:
			var d := radial(i * TAU / 6) * r
			strut(d * 0.93 + Vector3.UP * mid, d * 0.49 + Vector3.UP * (mid - 0.064 * h), 0.065, STEEL)
	else:
		ring(bottom + 0.062, r * 0.352, mid, r, SEA)
		drum(bottom, 0.074, r * 0.362, STEEL)


func _battery(r: float, h: float, handed: float) -> void:
	box(Vector3.ZERO, Vector3(r * 1.531, h, r * 1.426), BLUE)
	for i in 3:
		var y := (i - 1) * h * 0.303
		box(Vector3(0, y, 0), Vector3(r * 1.608, h * 0.292, r * 1.539), METAL)
		box(Vector3(0, y, r * 0.79), Vector3(r * 1.402, h * 0.26, 0.023), GASKET)
		for j in 5:
			box(Vector3(handed * (j - 2) * 0.067, y, r * 0.826), Vector3(0.039, 0.224, 0.027),
				SEA if j < 4 else AMBER)


func _antenna(r: float, h: float, handed: float) -> void:
	drum(-0.49 * h, 0.701 * h, r * 0.684, PALE, Vector3.ZERO, 12)
	for i in 5:
		drum(-0.419 * h + i * h * 0.126, 0.127, r * 0.728, SOLAR, Vector3.ZERO, 12)
	drum(0.194 * h, 0.203, r * 0.79, GASKET, Vector3.ZERO, 12)
	ring(0.29 * h, 0, 0.376 * h, r, AMBER)
	ring(0.389 * h, r, 0.301 * h, 0, PALE)
	drum(0.292 * h, 0.191 * h, 0.021, STEEL)
	drum(0.471 * h, 0.029 * h, 0.051, LAMP)
	drum(-0.24 * h, h * 0.681, 0.024, METAL, Vector3(0.902 * r * handed, 0, 0))


func _survey(r: float, h: float, handed: float) -> void:
	drum(-0.401 * h, 0.818 * h, r, SEA, Vector3.ZERO, 8)
	for y in [-0.419 * h, 0.35 * h]:
		drum(y, h * 0.098, r * 1.029, GASKET, Vector3.ZERO, 8)
	drum(-0.491 * h, 0.113, r * 0.74, AMBER)
	drum(-0.5 * h, 0.016, r * 0.514, GLASS)
	box(Vector3(0.032 * handed, 0, r), Vector3(0.372, 0.524, 0.129), WHITE)
	box(Vector3(0.032 * handed, 0, r + 0.08), Vector3(0.31, 0.372, 0.09), GLASS)
	box(Vector3(0.032 * handed, 0.082, r + 0.141), Vector3(0.24, 0.04, 0.04), LAMP)


func _trim(r: float, h: float) -> void:
	drum(-0.5 * h, h, r, DARK, Vector3.ZERO, 8)
	for i in 4:
		drum(-0.46 * h + i * h * 0.246, 0.087, r * 1.036, STEEL, Vector3.ZERO, 8)
	for signum in [-1, 1]:
		detail(signum * 0.432, 0, r * 1.05, Vector3(0.071, h * 0.8, 0.056), GOLD)
