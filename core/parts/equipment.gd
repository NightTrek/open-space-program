extends RefCounted
## Scale the stores and work surfaces from actual envelope geometry.
## Values are hardware ratings for use by operations, in SI base units.

const F = preload("res://core/parts/factory.gd")


static func populate(book: F) -> void:
	_power(book)
	_guidance(book)
	_instruments(book)
	_recovery(book)


static func _power(book: F) -> void:
	# Cell pack envelope metres, installed kg, available MJ, bus supply kW.
	for r in [
		["Firefly", 0.18, 0.12, 0.10, 1.65, 0.63, 0.16],
		["Glowworm", 0.26, 0.17, 0.13, 3.8, 1.68, 0.42],
		["Sconce", 0.36, 0.22, 0.16, 8.6, 4.12, 1.05],
		["Wick", 0.41, 0.29, 0.21, 17.4, 8.74, 2.25],
		["Taper", 0.53, 0.38, 0.25, 34.8, 18.62, 3.70],
		["Torch", 0.68, 0.49, 0.32, 71.2, 39.16, 6.95],
		["Flare", 0.86, 0.61, 0.39, 139.8, 80.53, 12.24],
		["Aurora", 1.07, 0.77, 0.51, 291.4, 175.16, 19.87],
	]:
		book.add(r[0].to_lower(), r[0], "Power", "Battery bank", "box", Vector3(r[1], r[2], r[3]), r[4],
			"aluminum", {"capacity_j": 1.0e6 * r[5], "power_w": 1000.0 * r[6]}, "", 0.0, 0.48)
	# Deployed apertures. Reference flux at Vela is an illustrative 1,260 W/m².
	for r in [
		["Dawn", 0.42, 0.29, 0.024, 0.241],
		["Gleam", 0.84, 0.38, 0.031, 0.249],
		["Halo", 1.4, 0.59, 0.034, 0.254],
		["Daybreak", 2.25, 0.87, 0.043, 0.262],
		["Morning", 3.54, 1.11, 0.048, 0.269],
		["Meridian", 4.62, 1.75, 0.052, 0.278],
		["Noon", 6.87, 2.38, 0.064, 0.282],
		["Sunrise", 9.63, 3.47, 0.081, 0.29],
	]:
		var area: float = r[1] * r[2] * 0.92
		var mass := snappedf(0.76 + 3.2 * area + 0.4 * r[1], 0.01)
		var watts := snappedf(area * r[4] * 1260.0, 0.1)
		book.add(r[0].to_lower(), r[0], "Power", "Solar array", "panel", Vector3(r[1], r[2], r[3]),
			mass, "silicon", {"area_m2": area, "efficiency": r[4], "generation_w": watts}, "", 0.0, 0.64)
	for r in [
		["Breeze", 0.52, 0.45, 0.046, 313],
		["Mist", 0.88, 0.68, 0.058, 324],
		["Fog", 1.43, 0.97, 0.069, 335],
		["Vapor", 2.36, 1.32, 0.081, 347],
		["Cumulus", 3.94, 1.91, 0.096, 358],
		["Stratus", 6.72, 2.65, 0.115, 370],
	]:
		# Two emitting faces in deep space at the quoted coolant temperature.
		var area: float = 2.0 * r[1] * r[2]
		var watts := 0.84 * 5.670374419e-8 * area * pow(r[4], 4)
		book.add(r[0].to_lower(), r[0], "Service", "Thermal radiator", "panel", Vector3(r[1], r[2], r[3]),
			snappedf(1.38 + 2.25 * area, 0.01), "aluminum",
			{"area_m2": area, "coolant_k": r[4], "emissivity": 0.84, "rejection_w": watts}, "", 0.0, 0.74)


static func _guidance(book: F) -> void:
	# Flywheel diameter, thickness, kg, Nm, angular momentum Nms, power W.
	for r in [
		["Spindle", 0.17, 0.09, 1.45, 0.089, 0.63, 8.4],
		["Whorlwheel", 0.26, 0.13, 3.4, 0.49, 3.2, 22.5],
		["Capstan", 0.39, 0.18, 8.3, 2.25, 12.4, 73],
		["Crank", 0.62, 0.23, 21.9, 8.2, 37.6, 151],
		["Turntable", 0.85, 0.31, 46.7, 27.1, 171, 413],
		["Carousel", 1.23, 0.43, 123, 84.6, 589, 1210],
	]:
		book.add(r[0].to_lower(), r[0], "Control", "Reaction wheel", "wheel", F.axial(r[1], r[2]), r[3],
			"stainless steel", {"torque_nm": r[4], "momentum_nms": r[5], "power_w": r[6]}, "", 0.0, 0.095)
	for r in [
		["Echo", 0.25, 0.47, 2.65, 7.5, 550000, 64],
		["Chorus", 0.44, 0.61, 6.34, 16, 2400000, 192],
		["Sonnet", 0.76, 0.89, 15.9, 39, 8100000, 384],
		["Cadence", 1.26, 1.22, 34.7, 82, 33000000, 1024],
		["Refrain", 1.93, 1.66, 75.4, 187, 165000000, 3072],
		["Ballad", 3.04, 2.38, 187, 539, 1500000000, 8192],
		["Epic", 4.67, 3.42, 382, 1300, 62000000000, 16384],
	]:
		book.add(r[0].to_lower(), r[0], "Science", "Relay dish", "dish", F.axial(r[1], r[2]), r[3],
			"carbon composite", {"power_w": r[4], "range_m": r[5], "bit_rate_s": r[6] * 1000}, "", 0.0, 0.85)


static func _instruments(book: F) -> void:
	# Sensor method, envelope, kg, power W, measurement cadence s.
	for r in [
		["Salt", "Conductivity probe", Vector3(0.21, 0.43, 0.17), 3.8, 9.6, 0.5],
		["Prism", "Visible spectrometer", Vector3(0.38, 0.59, 0.31), 10.1, 17, 0.25],
		["Dipole", "Magnetometer", Vector3(0.08, 1.98, 0.08), 2.98, 5.3, 0.02],
		["Aperture", "Survey camera", Vector3(0.48, 0.83, 0.42), 16.3, 24.7, 0.125],
		["Compass", "Star tracker", Vector3(0.15, 0.23, 0.16), 1.67, 4.4, 0.1],
		["Resonance", "Ground radar", Vector3(0.9, 0.71, 0.37), 47, 152, 0.2],
		["Sounding", "Laser altimeter", Vector3(0.46, 0.76, 0.41), 19.4, 58, 0.05],
		["Ember", "Infrared imager", Vector3(0.51, 0.92, 0.47), 24.9, 65, 0.33],
		["Tracer", "Gas analyser", Vector3(0.32, 0.58, 0.23), 11.6, 33, 1.2],
		["Grit", "Dust counter", Vector3(0.34, 0.17, 0.21), 3.3, 6.1, 0.01],
		["Membrane", "Pressure sensor", Vector3(0.09, 0.12, 0.07), 0.48, 0.84, 0.025],
		["Tremor", "Seismometer", Vector3(0.28, 0.23, 0.29), 5.7, 8.2, 0.005],
	]:
		book.add(r[0].to_lower(), r[0], "Science", r[1], "sensor", r[2], r[3], "titanium",
			{"power_w": r[4], "interval_s": r[5]}, "", 0.0, 0.42)


static func _recovery(book: F) -> void:
	# Packed diameter, length, kg and deployed projected area, CD and inflation s.
	for r in [
		["Petal", 0.21, 0.28, 1.8, 8, 0.83, 0.68],
		["Leaf", 0.29, 0.33, 3.6, 19, 0.89, 0.92],
		["Bloom", 0.37, 0.44, 7.8, 45, 0.95, 1.38],
		["Silk", 0.47, 0.49, 13.2, 96, 1.12, 1.81],
		["Linen", 0.59, 0.53, 23.8, 177, 1.17, 2.35],
		["Satin", 0.69, 0.58, 36.2, 284, 1.22, 2.91],
		["Canvas", 0.96, 0.71, 69, 573, 1.26, 4.87],
		["Brocade", 1.21, 0.85, 117, 962, 1.31, 6.35],
		["Tapestry", 1.59, 1.04, 194, 1640, 1.35, 8.51],
	]:
		book.add(r[0].to_lower(), r[0], "Recovery", "Drogue" if r[5] < 1 else "Main canopy", "chute",
			F.axial(r[1], r[2]), r[3], "aramid", {"area_m2": r[4], "cd": r[5], "inflate_s": r[6]})
	for d in [0.8, 1.25, 1.6, 1.92, 2.15, 2.25, 3.2, 3.6, 4.8, 6.4]:
		var n := roundi(d * 100.0)
		var area: float = PI * d * d * 0.25
		var ablator := snappedf(area * 18.5, 0.01)
		book.add("emberguard_%d" % n, "Ember guard %d" % n, "Recovery", "Ablative heat shield", "shield",
			F.axial(d, 0.061 + 0.079 * d), ablator + snappedf(2.9 + 12.8 * area, 0.01), "carbon phenolic",
			{"ablator_kg": ablator, "ablation_j_kg": 16500000.0, "nose_radius_m": d * 0.41}, "", 0.0, 1.32)
	for r in [
		["Buoy", 0.27, 0.81, 4.8],
		["Fender", 0.36, 1.52, 9.5],
		["Bobber", 0.48, 2.72, 18.3],
		["Pontoon", 0.73, 4.31, 38.8],
		["Outrigger", 1.15, 6.42, 86.9],
	]:
		var volume: float = PI * r[1] * r[1] * 0.25 * (r[2] - r[1] / 3.0)
		book.add(r[0].to_lower(), r[0], "Recovery", "Flotation bag", "float", F.axial(r[1], r[2]),
			r[3], "aramid", {"displaced_m3": volume, "pressure_pa": 28000.0}, "", 0.0, 0.31)
