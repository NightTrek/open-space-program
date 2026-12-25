extends RefCounted
## Matching structural hardware. Nominal diameter labels are centimetres.
## Open frameworks and tapered shells use different skins and attachment radii.

const F = preload("res://core/parts/factory.gd")
const SIZES := [0.40, 0.80, 1.25, 1.60, 2.25, 3.20, 3.60, 4.80, 6.40]


static func populate(book: F) -> void:
	for d in SIZES:
		_interfaces(book, d)
		_shells(book, d)
	for ends in [
		[0.4, 0.8], [0.8, 1.25], [0.8, 1.6], [1.25, 1.6], [1.25, 2.25], [1.6, 2.25],
		[1.6, 3.2], [2.25, 3.2], [2.25, 3.6], [3.2, 3.6], [3.2, 4.8], [3.6, 4.8], [4.8, 6.4],
	]:
		_transition(book, ends[0], ends[1])
	_radial(book)
	_frames(book)


static func _interfaces(book: F, d: float) -> void:
	var n := roundi(d * 100.0)
	var area := d * d * PI * 0.25
	# Existing 160 cm release ring is also the vertical studio fixture.
	if n != 160:
		book.add("split_%d" % n, "Fallow %d" % n, "Separation", "Stack release", "decoupler",
			F.axial(d, 0.09 + 0.10 * d), snappedf(3.35 + 13.25 * area, 0.01), "aluminum",
			{"release_ns": roundf(40.0 + 159.0 * area), "crossfeed": false, "axial_n": area * 1950000.0})
	book.add("keel_%d" % n, "Keel %d" % n, "Structure", "Load transfer ring", "ring",
		F.axial(d, 0.085 + 0.07 * d), snappedf(1.31 + 9.4 * area, 0.01), "titanium",
		{"bore_m": 0.81 * d, "axial_n": area * 3100000.0, "crossfeed": true}, "", 0.0, 0.051)
	if d <= 3.2:
		book.add("haven_%d" % n, "Haven %d" % n, "Service", "Docking collar", "port",
			F.axial(d, 0.18 + 0.12 * d), snappedf(6.7 + 34.0 * area, 0.01), "stainless steel",
			{"bore_m": 0.69 * d, "capture_m": 0.065 * d, "axial_n": area * 330000.0,
			"crossfeed": true}, "", 0.0, 0.15)
	# Average cross section of a lattice bus. Fuel line fitted separately.
	book.add("spine_%d" % n, "Spine %d" % n, "Structure", "Lattice interstage", "truss",
		F.axial(d, d * 1.4), snappedf(3.8 + 17.6 * d * d, 0.01), "carbon composite",
		{"axial_n": 850000.0 * area, "bore_m": 0.88 * d, "crossfeed": false}, "", 0.0, 0.142)


static func _shells(book: F, d: float) -> void:
	var n := roundi(d * 100.0)
	var rise := 1.15 * d
	var skin := PI * 0.5 * d * sqrt(0.25 * d * d + rise * rise)
	book.add("needle_%d" % n, "Needle %d" % n, "Aerodynamics", "Ogive nose", "cone",
		F.axial(d, rise), snappedf(0.84 + skin * 2.03, 0.01), "carbon composite",
		{"top_radius_m": 0.0, "bottom_radius_m": d * 0.5, "nose_radius_m": d * 0.028}, "", 0.0, 0.093)
	if d >= 0.8:
		var length := d * 2.55
		book.add("cowl_%d" % n, "Cowl %d" % n, "Aerodynamics", "Payload fairing", "fairing",
			F.axial(d, length), snappedf(8.7 + PI * d * length * 2.76, 0.01), "carbon composite",
			{"top_radius_m": d * 0.08, "bottom_radius_m": d * 0.5, "clearance_m": d * 0.92,
			"bay_m3": PI * pow(d * 0.46, 2.0) * length * 0.64}, "", 0.0, 0.137)


static func _transition(book: F, top: float, base: float) -> void:
	var a := roundi(top * 100.0)
	var b := roundi(base * 100.0)
	var length := 0.24 + 0.88 * (base - top)
	var slant := sqrt(length * length + pow(0.5 * (base - top), 2))
	var skin := 0.5 * PI * (base + top) * slant
	book.add("scarf_%d_%d" % [a, b], "Scarf %d / %d" % [a, b], "Structure", "Tapered adapter", "adapter",
		F.axial(base, length), snappedf(2.4 + skin * 5.85 + base * top * 2.35, 0.01), "lithium alloy",
		{"top_radius_m": top * 0.5, "bottom_radius_m": base * 0.5, "crossfeed": true,
		"axial_n": 785000.0 * top * top}, "", 0.0, 0.11)


static func _radial(book: F) -> void:
	# Standoff, length, rail width, kg, separation N s, shear N.
	for row in [
		["Buckle", 0.09, 0.34, 0.16, 5.8, 32, 21500],
		["Shackle", 0.13, 0.62, 0.25, 15, 127, 77000],
		["Hasp", 0.21, 0.94, 0.36, 31, 370, 168000],
		["Davit", 0.35, 1.76, 0.45, 70, 1140, 587000],
		["Gantry", 0.48, 2.75, 0.62, 144, 3260, 1400000],
	]:
		var p := book.add(row[0].to_lower(), row[0], "Separation", "Radial release", "box",
			Vector3(row[1], row[2], row[3]), row[4], "titanium",
			{"release_ns": row[5], "shear_n": row[6], "crossfeed": false})
		p.mounts = [F.mount("root", Vector3.LEFT * row[1] * 0.5, Vector3.LEFT, row[3] * 0.5, "radial"),
			F.mount("tip", Vector3.RIGHT * row[1] * 0.5, Vector3.RIGHT, row[3] * 0.5, "radial")]


static func _frames(book: F) -> void:
	for length in [0.25, 0.50, 1.0, 2.0, 3.0, 5.0, 8.0]:
		var n := roundi(length * 100.0)
		var d: float = 0.063 + length * 0.044
		book.add("spar_%d" % n, "Spar %d" % n, "Structure", "Square frame", "beam",
			Vector3(d, length, d), snappedf(0.52 + length * d * 12.5, 0.01), "aluminum",
			{"axial_n": 1200000.0 * d * d, "crossfeed": false}, "", 0.0, 0.76)
		var tube: float = 0.024 + length * 0.013
		book.add("stay_%d" % n, "Stay %d" % n, "Structure", "Tension brace", "strut",
			F.axial(tube, length), snappedf(0.19 + length * tube * 4.25, 0.01), "carbon composite",
			{"tension_n": 5900000.0 * tube * tube, "crossfeed": false}, "", 0.0, 0.55)
