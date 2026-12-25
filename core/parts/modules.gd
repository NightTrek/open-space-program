extends RefCounted
## Crew and service modules reserve interior volume. Ratings describe the
## empty structure. No occupants, freight or delivered value are conjured.

const F = preload("res://core/parts/factory.gd")


static func populate(book: F) -> void:
	# Crew shell diameter, length, dry kg, seats, usable pressurized m³,
	# docking tunnel radius, nominal hotel load W.
	for r in [
		["Bunk", 1.25, 2.55, 353, 1, 1.18, 0.29, 68],
		["Berth", 1.6, 2.49, 513, 1, 2.08, 0.36, 83],
		["Cuddy", 1.92, 2.96, 803, 2, 3.32, 0.40, 139],
		["Watchhouse", 2.25, 3.71, 1358, 3, 5.84, 0.56, 205],
		["Citadel", 3.20, 3.57, 2242, 4, 10.1, 0.63, 326],
		["Bastion", 3.60, 4.12, 3095, 6, 15.26, 0.8, 459],
		["Pavilion", 4.80, 5.44, 5765, 9, 33.25, 1.125, 693],
	]:
		book.add(r[0].to_lower(), r[0], "Command", "Reentry capsule", "capsule", F.axial(r[1], r[2]),
			r[3], "titanium", {"seats": r[4], "pressurized_m3": r[5], "top_radius_m": r[6],
			"power_w": r[7], "bottom_radius_m": r[1] * 0.5}, "", 0.0, 0.28)
	for r in [
		["Hatch", 1.25, 1.64, 183, 1, 1.29, 31],
		["Bivouac", 1.60, 2.83, 382, 2, 3.81, 69],
		["Hostel", 2.25, 2.59, 690, 3, 7.47, 105],
		["Lodge", 2.25, 4.65, 1108, 5, 13.42, 170],
		["Terrace", 3.20, 3.14, 1473, 6, 18.53, 244],
		["Arcade", 3.20, 6.62, 2413, 10, 40.14, 371],
		["Atrium", 3.60, 8.29, 3298, 14, 62.86, 519],
		["Gallery", 4.80, 7.31, 4381, 20, 101.16, 753],
		["Orchard", 6.40, 8.64, 6719, 32, 219.35, 1622],
	]:
		book.add(r[0].to_lower(), r[0], "Crew", "Pressure cabin", "cabin", F.axial(r[1], r[2]),
			r[3], "lithium alloy", {"seats": r[4], "pressurized_m3": r[5], "power_w": r[6],
			"pressure_pa": 83500.0}, "", 0.0, 0.051)
	_buses(book)
	_freight(book)


static func _buses(book: F) -> void:
	# Autonomy package diameter, thickness, kg, watts, peak wheel torque Nm,
	# storage per axis Nms, hold-up energy kJ.
	for r in [
		["Pin", 0.18, 0.13, 1.22, 3.5, 0.011, 0.027, 28],
		["Needlework", 0.40, 0.19, 5.8, 6.0, 0.27, 0.88, 91],
		["Thimble", 0.60, 0.25, 12.5, 8.4, 1.3, 4.8, 163],
		["Shuttlecock", 0.80, 0.37, 24.3, 12.3, 4.8, 16, 376],
		["Bobbinet", 1.25, 0.49, 56.9, 20.0, 14.5, 48, 839],
		["Cambric", 1.60, 0.55, 91.8, 33.0, 26.4, 113, 1491],
		["Damask", 2.25, 0.61, 156.5, 49.0, 49.6, 223, 2836],
	]:
		book.add(r[0].to_lower(), r[0], "Command", "Remote avionics", "ring", F.axial(r[1], r[2]), r[3],
			"aluminum", {"power_w": r[4], "torque_nm": r[5], "momentum_nms": r[6],
			"capacity_j": 1000.0 * r[7], "seats": 0}, "", 0.0, 0.057)
	# Combined attitude-propellant reservoir, battery and vehicle service bus.
	for r in [
		["Lifeline", 0.80, 0.74, 47.8, 68, 3.1, 450],
		["Foothold", 1.25, 1.16, 106, 283, 8.3, 1370],
		["Camp", 1.60, 1.48, 183, 641, 16.4, 2410],
		["Shelter", 2.25, 1.97, 334, 1575, 35, 4320],
		["Refuge", 3.20, 2.33, 609, 3462, 76, 7640],
		["Sanctuary", 3.60, 2.73, 820, 5308, 110, 9640],
	]:
		book.add(r[0].to_lower(), r[0], "Service", "Utility bus", "cabin", F.axial(r[1], r[2]), r[3],
			"titanium", {"capacity_j": r[5] * 1.0e6, "power_w": r[6], "pressure_pa": 2.15e6},
			"mono", r[4], 0.068)


static func _freight(book: F) -> void:
	# Open load rack. Capacity values are descriptive reference loads only.
	for r in [
		["Case", 0.45, 0.36, 0.34, 3.6, 25],
		["Parcel", 0.77, 0.63, 0.45, 9.1, 100],
		["Sling", 0.95, 0.75, 0.61, 14.4, 200],
		["Pallet", 1.17, 1.31, 0.78, 35, 500],
		["Cradle", 1.41, 1.98, 1.09, 74, 1400],
		["Cage", 1.88, 2.86, 1.45, 141, 3200],
		["Containers", 2.32, 4.24, 2.03, 296, 6700],
		["Hold", 3.05, 5.43, 2.55, 532, 12500],
		["Raft", 4.18, 6.71, 3.60, 928, 23700],
	]:
		book.add(r[0].to_lower(), r[0], "Freight", "Load rack", "rack", Vector3(r[1], r[2], r[3]), r[4],
			"aluminum", {"payload_kg": r[5], "bay_m3": r[1] * r[2] * r[3] * 0.81}, "", 0.0, 0.43)
	for r in [
		["Flint", 0.40, 0.53, 12.6, 18, 8],
		["Talc", 0.80, 0.94, 43.5, 148, 29],
		["Calcite", 1.25, 1.37, 95.1, 651, 84],
		["Basalt", 1.60, 1.93, 184, 1594, 154],
		["Granite", 2.25, 2.68, 342, 4490, 287],
	]:
		book.add(r[0].to_lower(), r[0], "Freight", "Cold storage", "cabin", F.axial(r[1], r[2]), r[3],
			"lithium alloy", {"payload_kg": r[4], "power_w": r[5], "insulation_m": 0.045,
			"bay_m3": r[1] * r[1] * r[2] * 0.43}, "", 0.0, 0.073)
