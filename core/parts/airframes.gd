extends RefCounted
## Turbine engines, inlets and airframes for horizontal construction.
## Jet exhaust_mps is specific thrust per unit fuel flow, excluding ingested air.

const F = preload("res://core/parts/factory.gd")


static func populate(book: F) -> void:
	# Name, diameter, length, kg, static kN, effective exhaust m/s,
	# intake demand m², spool s, bypass ratio.
	_jets(book, "Coast", "high-bypass turbofan",
		[[0.0, 1.0], [0.35, 0.89], [0.68, 0.81], [0.84, 0.79], [1.12, 0.36], [1.42, 0.0]], [
			["Murre", 0.75, 1.37, 91, 4.1, 56700, 0.18, 0.83, 4.8],
			["Whimbrel", 1.04, 1.76, 158, 9.8, 58900, 0.36, 0.94, 5.2],
			["Ibis", 1.45, 2.26, 373, 27.1, 61000, 0.70, 1.09, 6.1],
			["Swan", 1.93, 2.99, 842, 66, 63500, 1.35, 1.33, 7.3],
			["Pelican", 2.58, 3.85, 1910, 167, 66500, 2.74, 1.66, 8.6],
			["Albatross", 3.31, 4.52, 3820, 308, 68900, 4.89, 2.13, 10.1],
		])
	_jets(book, "Strait", "low-bypass turbofan",
		[[0.0, 1.0], [0.55, 0.89], [0.92, 0.82], [1.12, 0.86], [1.65, 0.95], [2.4, 0.58], [2.86, 0.0]], [
			["Pipit", 0.48, 1.36, 64, 3.9, 38200, 0.078, 0.36, 0.68],
			["Plover", 0.68, 1.91, 175, 12.2, 39600, 0.163, 0.47, 0.76],
			["Skua", 0.88, 2.65, 323, 27.7, 41500, 0.282, 0.53, 0.84],
			["Harrier", 1.06, 3.37, 590, 52.4, 42700, 0.433, 0.65, 0.94],
			["Kestrel fan", 1.33, 3.91, 936, 88.4, 44100, 0.717, 0.82, 1.12],
		])
	_jets(book, "Squall", "turbojet",
		[[0.0, 1.0], [0.5, 0.95], [1.0, 0.97], [1.45, 1.17], [2.15, 1.31], [2.74, 0.83], [3.39, 0.0]], [
			["Drizzle", 0.25, 0.75, 13.8, 0.72, 25400, 0.022, 0.26, 0.0],
			["Cloudburst", 0.43, 1.46, 65, 4.2, 26800, 0.066, 0.31, 0.0],
			["Sirocco", 0.62, 2.05, 165, 12.7, 28500, 0.131, 0.37, 0.0],
			["Gale", 0.82, 2.86, 328, 26.4, 29700, 0.241, 0.44, 0.0],
			["Tempest", 1.12, 3.67, 706, 54.9, 31300, 0.478, 0.58, 0.0],
		])
	_intakes(book)
	_bodies(book)
	_landing(book)


static func _jets(book: F, family: String, cycle: String, curve: Array, rows: Array) -> void:
	for r in rows:
		var jet := book.add(r[0].to_snake_case(), r[0], "Jets", family, "jet",
			F.axial(r[1], r[2]), r[3], "nickel alloy", {"cycle": cycle, "bypass_ratio": r[8],
			"intake_m2": r[6]}, "jet", 0.0, 0.042)
		F.motor(jet, "jet", r[4] * 1000.0, r[5], 0.0, 0.0, r[7])
		jet.engine.mach_curve = curve


static func _intakes(book: F) -> void:
	# Inlet family, diameter, length, kg, throat area m², pressure recovery, design Mach.
	for r in [
		["Scoop", 0.24, 0.30, 2.3, 0.036, 0.961, 0.28],
		["Flute", 0.40, 0.48, 5.6, 0.098, 0.967, 0.34],
		["Gulp", 0.80, 0.95, 21, 0.415, 0.98, 0.53],
		["Cavern", 1.25, 1.48, 53, 1.051, 0.983, 0.66],
		["Vault", 1.60, 1.61, 81, 1.71, 0.986, 0.72],
		["Sieve", 2.25, 2.10, 161, 3.45, 0.99, 0.76],
		["Grotto", 3.20, 2.89, 336, 6.93, 0.989, 0.81],
		["Spear", 0.39, 0.87, 8.7, 0.069, 0.956, 1.39],
		["Lance", 0.58, 1.24, 17.1, 0.152, 0.946, 1.67],
		["Javelin", 0.84, 1.75, 39.4, 0.325, 0.935, 1.94],
		["Trident", 1.16, 2.23, 72.3, 0.661, 0.92, 2.37],
	]:
		var speed: bool = r[6] > 1.0
		book.add(r[0].to_lower(), r[0], "Intakes", "Shock cone" if speed else "Pitot inlet", "intake",
			F.axial(r[1], r[2]), r[3], "titanium" if speed else "aluminum",
			{"intake_m2": r[4], "recovery": r[5], "design_mach": r[6]}, "", 0.0, 0.074 if speed else 0.096)


static func _bodies(book: F) -> void:
	# Streamlined cockpits, different crew arrangements and interior volumes.
	for r in [
		["Snipe", 1.00, 2.12, 191, 1, 0.97, 0.064],
		["Spindrift", 1.25, 2.64, 269, 1, 1.59, 0.082],
		["Petrel", 1.60, 3.41, 525, 2, 3.01, 0.11],
		["Fulmar", 1.84, 2.88, 605, 2, 3.67, 0.157],
		["Gannet", 2.25, 3.67, 1050, 3, 6.71, 0.185],
		["Cormorant", 3.20, 4.72, 1890, 4, 15.18, 0.246],
	]:
		book.add(r[0].to_lower(), r[0], "Command", "Flight deck", "cockpit", F.axial(r[1], r[2]),
			r[3], "aluminum", {"top_radius_m": r[6], "seats": r[4], "pressurized_m3": r[5]}, "", 0.0, 0.122)
	# Semi-monocoque airframe sections. A short frame favours internal space,
	# a long one contains a deep fuel cell for range.
	for d in [0.8, 1.0, 1.25, 1.6, 1.84, 2.25, 3.2]:
		var n := roundi(d * 100.0)
		for long_body in [false, true]:
			var length: float = d * (3.15 if long_body else 1.18)
			var volume: float = PI * 0.25 * d * d * length
			var fuel: float = snappedf(volume * (0.27 if long_body else 0.065) * F.PROPELLANTS.jet.density_kg_m3, 0.1)
			var kg: float = 6.2 + PI * d * length * 9.47 + d * d * 18.5 + 0.068 * fuel
			var model := "Marathon" if long_body else "Shuttle"
			book.add(model.to_lower() + "_%d" % n, model + " %d" % n, "Fuselages",
				"Range extension" if long_body else "Freight bay", "fuselage", F.axial(d, length),
				snappedf(kg, 0.1), "aluminum", {"bay_m3": volume * (0.34 if long_body else 0.61)},
				"jet", fuel, 0.037 if long_body else 0.024)


static func _landing(book: F) -> void:
	# Wheel track width, bogie length, door-to-ground distance, kg,
	# distributed support kg, stroke m, damping ratio, wheel radius m.
	for r in [
		["Caster", 0.14, 0.24, 0.34, 3.8, 108, 0.052, 0.71, 0.103],
		["Paddle", 0.17, 0.31, 0.48, 6.3, 178, 0.087, 0.69, 0.133],
		["Tiller", 0.20, 0.35, 0.64, 9.8, 289, 0.103, 0.68, 0.153],
		["Rudderpost", 0.23, 0.41, 0.78, 16.4, 472, 0.126, 0.68, 0.184],
		["Scull", 0.30, 0.51, 0.91, 25.9, 812, 0.152, 0.67, 0.225],
		["Pintle", 0.43, 0.64, 1.23, 53.8, 1862, 0.211, 0.69, 0.28],
		["Roller", 0.63, 0.75, 1.55, 99.3, 3925, 0.281, 0.67, 0.33],
		["Tandem", 0.73, 1.67, 1.92, 176, 7850, 0.347, 0.65, 0.37],
		["Bogie", 0.96, 2.05, 2.43, 318, 14400, 0.432, 0.62, 0.46],
	]:
		var gear := book.add(r[0].to_lower(), r[0], "Landing", "Runway gear", "gear",
			Vector3(r[1], r[2], r[3]), r[4], "stainless steel", {"wheel_radius_m": r[8]}, "", 0.0, 0.5)
		F.undercarriage(gear, r[5], r[6], r[7], 0.019, 0.67, 0.94)
	for r in [
		["Mudflat", 0.24, 0.61, 5.2, 235, 0.061],
		["Dune", 0.38, 0.83, 11.6, 594, 0.094],
		["Crag", 0.55, 1.12, 25.2, 1355, 0.143],
		["Mesa", 0.74, 1.58, 57, 3100, 0.23],
		["Peak", 1.05, 2.16, 125, 7750, 0.34],
		["Summit", 1.39, 2.94, 263, 17800, 0.46],
	]:
		var leg := book.add(r[0].to_lower(), r[0], "Landing", "Touchdown strut", "leg",
			F.axial(r[1], r[2]), r[3], "titanium", {"foot_area_m2": PI * r[1] * r[1] * 0.25}, "", 0.0, 0.49)
		F.undercarriage(leg, r[4], r[5], 0.79, 0.49, 0.69, 0.81, true)
