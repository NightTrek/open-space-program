extends RefCounted
## Families have different cycles, mixture, back-pressure response and mounts.
## Ratings here are provisional engineering examples, not measured engines.

const F = preload("res://core/parts/factory.gd")


static func populate(book: F) -> void:
	# Model, diameter m, length m, kg, vacuum kN, vacuum m/s,
	# sea-level thrust loss fraction, gimbal deg, spool s.
	_liquid(book, "Trawl", "kerolox", "gas generator", 0.28, 4, [
		["Bobbin", 0.40, 0.54, 29, 6.8, 2980, 0.081, 7.5, 0.07],
		["Weft", 0.80, 0.97, 82, 27, 3090, 0.085, 6.5, 0.11],
		["Seine", 1.25, 1.3, 184, 82, 3160, 0.089, 5, 0.15],
		["Trawler", 1.60, 1.72, 405, 198, 3210, 0.092, 4.5, 0.19],
		["Dragnet", 2.25, 2.16, 968, 522, 3230, 0.076, 4, 0.27],
		["Windlass", 3.20, 2.79, 2120, 1290, 3250, 0.072, 5, 0.38],
		["Breakwater", 4.80, 3.63, 4890, 3210, 3240, 0.067, 3.5, 0.55],
	])
	_liquid(book, "Crown", "kerolox", "oxygen-rich staged combustion", 0.34, 9, [
		["Laurel", 0.80, 1.18, 102, 61, 3360, 0.084, 8, 0.14],
		["Miter", 1.25, 1.62, 241, 150, 3410, 0.081, 6, 0.22],
		["Coronet", 1.60, 1.81, 402, 295, 3440, 0.075, 7, 0.26],
		["Circlet", 2.25, 2.43, 912, 710, 3450, 0.074, 5, 0.35],
		["Consort", 3.20, 3.25, 2050, 1720, 3470, 0.076, 4, 0.46],
		["Sovereign", 4.80, 3.88, 4875, 4190, 3460, 0.073, 4, 0.57],
	])
	_liquid(book, "Snowline", "methalox", "closed expander", 0.08, 32, [
		["Frazil", 0.40, 0.59, 18, 3.6, 3490, 0.14, 14, 0.08],
		["Rime", 0.80, 1.04, 52, 16, 3630, 0.155, 11, 0.17],
		["Neve", 1.25, 1.69, 163, 63, 3730, 0.175, 9, 0.22],
		["Firn", 1.60, 2.03, 282, 106, 3780, 0.19, 8, 0.29],
		["Serac", 2.25, 2.51, 625, 220, 3820, 0.235, 7.5, 0.4],
		["Moraine", 3.20, 3.26, 1370, 510, 3860, 0.268, 7, 0.52],
	])
	_liquid(book, "Kiln", "methalox", "full-flow staged combustion", 0.23, 18, [
		["Frit", 0.80, 1.16, 103, 53, 3430, 0.083, 8, 0.14],
		["Terracotta", 1.25, 1.48, 263, 168, 3490, 0.086, 6, 0.19],
		["Gres", 1.60, 1.99, 478, 340, 3510, 0.08, 7, 0.25],
		["Porcelain", 2.25, 2.48, 970, 805, 3550, 0.074, 6, 0.32],
		["Fireclay", 3.20, 3.14, 2070, 1830, 3575, 0.071, 5, 0.43],
		["Crucible", 4.80, 4.12, 4450, 3820, 3590, 0.066, 4.5, 0.53],
	])
	_liquid(book, "Lumen", "hydrolox", "expander bleed", 0.15, 21, [
		["Glimmer", 0.80, 1.48, 83, 14, 4210, 0.24, 10, 0.3],
		["Candle", 1.25, 1.94, 158, 37, 4310, 0.285, 9.5, 0.41],
		["Beacon", 1.60, 2.55, 267, 72, 4380, 0.33, 8, 0.53],
		["Lantern", 2.25, 3.28, 518, 148, 4450, 0.39, 7, 0.64],
		["Brazier", 3.20, 4.42, 999, 292, 4490, 0.45, 6, 0.82],
		["Lighthouse", 4.80, 5.86, 2190, 630, 4520, 0.49, 5, 0.97],
	])
	_liquid(book, "Sound", "hydrolox", "fuel-rich staged combustion", 0.37, 3, [
		["Ferry", 1.25, 1.83, 322, 128, 3920, 0.126, 8, 0.32],
		["Channel", 1.60, 2.16, 536, 239, 4030, 0.121, 7.5, 0.38],
		["Estuary", 2.25, 2.81, 1018, 491, 4090, 0.118, 7, 0.47],
		["Narrows", 3.20, 3.43, 1970, 1030, 4140, 0.116, 6, 0.64],
		["Fjord", 4.80, 4.95, 4160, 2240, 4180, 0.11, 5, 0.86],
	])
	_liquid(book, "Tidepool", "mono", "catalytic decomposition", 0.02, 250, [
		["Krill", 0.10, 0.15, 0.67, 0.026, 2050, 0.24, 0, 0.014],
		["Darter", 0.16, 0.23, 1.63, 0.095, 2110, 0.21, 0, 0.018],
		["Minnow", 0.22, 0.32, 3.92, 0.32, 2200, 0.19, 0, 0.021],
		["Smelt", 0.32, 0.44, 8.5, 0.92, 2270, 0.16, 3, 0.023],
		["Tench", 0.40, 0.52, 14.2, 1.74, 2310, 0.14, 7, 0.028],
		["Bream", 0.60, 0.71, 34.0, 5.4, 2360, 0.12, 10, 0.043],
		["Lamprey", 0.80, 0.93, 72.0, 12.5, 2390, 0.115, 9, 0.069],
	])
	_boosters(book)


static func _liquid(book: F, family: String, prop: String, cycle: String, low: float,
		starts: int, rows: Array) -> void:
	for r in rows:
		var steering := prop == "mono"
		var part := book.add(r[0].to_lower(), r[0], "Engines", family, "thruster" if steering else "engine",
			F.axial(r[1], r[2]), r[3], "titanium" if steering else "nickel alloy",
			{"cycle": cycle, "rated_starts": starts}, prop, 0.0, 0.086)
		F.motor(part, "rocket", r[4] * 1000.0, r[5], r[6], r[7], r[8], low)


static func _boosters(book: F) -> void:
	# Axial motors. Each case encloses both propellant and nozzle.
	# Diameter, length, dry kg, propellant kg, vacuum kN, m/s, loss.
	for r in [
		["Spur", 0.24, 1.18, 13, 36, 7.4, 2110, 0.052],
		["Plectrum", 0.40, 1.06, 21, 86, 25, 2250, 0.062],
		["Mandolin", 0.40, 2.48, 54, 279, 29, 2360, 0.068],
		["Rook", 0.60, 2.73, 110, 683, 42, 2420, 0.069],
		["Bluff", 0.80, 2.35, 185, 989, 115, 2410, 0.055],
		["Ridge", 0.80, 4.12, 296, 2110, 127, 2490, 0.059],
		["Blaze", 0.80, 6.44, 439, 3650, 165, 2560, 0.061],
		["Column", 1.25, 3.7, 540, 4120, 320, 2530, 0.056],
		["Lintel", 1.25, 6.53, 935, 8570, 386, 2610, 0.064],
		["Pillar", 1.25, 9.85, 1420, 13480, 435, 2640, 0.067],
		["Arch", 1.60, 5.06, 1130, 9570, 625, 2540, 0.061],
		["Pier", 1.60, 9.32, 2155, 20100, 832, 2660, 0.063],
		["Buttress", 1.60, 13.61, 3120, 31810, 1040, 2690, 0.064],
		["Girder", 2.25, 8.3, 3980, 35000, 1810, 2650, 0.064],
		["Trestle", 2.25, 15.91, 7320, 75300, 2860, 2720, 0.068],
		["Viaduct", 3.20, 22.17, 20030, 218200, 6370, 2760, 0.071],
	]:
		var part := book.add(r[0].to_lower(), r[0], "Boosters", "Solid motor", "booster",
			F.axial(r[1], r[2]), r[3], "carbon composite", {"cycle": "cast grain", "rated_starts": 1,
			"crossfeed": false, "burn_s": float(r[4]) * r[6] / (r[5] * 1000.0)}, "solid", r[4], 0.155)
		F.motor(part, "solid", r[5] * 1000.0, r[6], r[7], 0.0, 0.045, 1.0)
	# Integral pump and propellant, suitable for throttled strap-on use.
	for r in [
		["Skiff", 0.60, 2.97, 86, 453, 19, 3140, "kerolox"],
		["Lugger", 0.80, 4.21, 201, 1270, 51, 3210, "kerolox"],
		["Dory", 1.25, 5.51, 462, 3860, 142, 3270, "kerolox"],
		["Yawl", 1.60, 7.61, 1082, 9510, 342, 3350, "kerolox"],
		["Ketch", 1.60, 9.24, 1153, 9270, 309, 3520, "methalox"],
		["Schooner", 2.25, 10.77, 2610, 22400, 775, 3530, "methalox"],
		["Clipper", 3.20, 12.31, 5860, 53200, 1630, 3540, "methalox"],
	]:
		var part := book.add(r[0].to_lower(), r[0], "Boosters", "Liquid assist", "booster",
			F.axial(r[1], r[2]), r[3], "lithium alloy", {"cycle": "pump fed", "rated_starts": 5,
			"insulation_m": 0.012, "burn_s": float(r[4]) * r[6] / (r[5] * 1000.0)}, r[7], r[4], 0.135)
		F.motor(part, "rocket", r[5] * 1000.0, r[6], 0.089, 4.0, 0.18, 0.18)
