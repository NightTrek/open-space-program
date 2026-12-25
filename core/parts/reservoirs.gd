extends RefCounted
## Diameter and length determine actual usable volume. Cryogenic shells give
## up volume for insulation and carry extra dry mass per square metre.

const F = preload("res://core/parts/factory.gd")


static func populate(book: F) -> void:
	# Propellant, material, wall stress Pa, feed pressure Pa, insulation m,
	# insulation kg/m³, minimum skin m, unfilled volume fraction.
	_series(book, ["kerolox", "lithium alloy", 151e6, 285e3, 0.012, 36.0, 0.00115, 0.042],
		"Harbor", [
			["Mooring", 0.40, 0.52, 1.52],
			["Reef", 0.80, 0.76, 1.86, 3.40],
			["Jetty", 1.25, 1.01, 2.85, 5.26],
			["Quay", 1.60, 1.16, 3.60, 6.87],
			["Slipway", 2.25, 1.63, 4.81, 9.79],
			["Anchorage", 3.20, 2.30, 7.25, 13.85],
			["Mole", 3.60, 2.67, 8.44, 16.2],
			["Harbor", 4.80, 3.23, 11.30, 22.42],
		])
	_series(book, ["methalox", "stainless steel", 242e6, 355e3, 0.023, 42.0, 0.00072, 0.051],
		"Cold stream", [
			["Brooks", 0.40, 0.79, 1.72],
			["Runoff", 0.80, 1.24, 3.61],
			["Rill", 1.25, 1.76, 5.94],
			["Rapids", 1.60, 2.37, 7.74],
			["Cascade", 2.25, 3.45, 10.64],
			["Torrent", 3.20, 4.47, 14.93],
			["Flood", 4.80, 6.92, 23.65],
		])
	_series(book, ["hydrolox", "aluminum", 129e6, 213e3, 0.062, 31.0, 0.00175, 0.069],
		"Deep freeze", [
			["Shard", 0.80, 1.31, 4.12],
			["Drift", 1.25, 2.29, 6.37],
			["Floe", 1.60, 2.86, 8.13],
			["Pack", 2.25, 3.94, 11.35],
			["Berg", 3.20, 5.63, 16.21],
			["Glacier", 4.80, 8.56, 24.62],
			["Icefield", 6.40, 11.10, 32.10],
		])
	_series(book, ["jet", "aluminum", 115e6, 95e3, 0.0, 0.0, 0.001, 0.061],
		"External range", [
			["Pintail", 0.30, 1.18, 1.99],
			["Mallard", 0.46, 1.73, 2.75],
			["Scoter", 0.62, 2.36, 3.67],
		])
	for diameter in [0.18, 0.25, 0.36, 0.49, 0.65, 0.8, 1.15, 1.5]:
		_sphere(book, diameter)


static func _series(book: F, design: Array, family: String, sizes: Array) -> void:
	var prop: String = design[0]
	var material: String = design[1]
	var density: float = F.PROPELLANTS[prop].density_kg_m3
	var insulation: float = design[4]
	var shell_density: float = F.MATERIALS[material][0]
	for row in sizes:
		var diameter: float = row[1]
		var radius := diameter * 0.5
		var wall := maxf(design[6], design[3] * radius / design[2])
		var clear := radius - wall - insulation
		for i in range(2, row.size()):
			var length: float = row[i]
			# Allow for the end frames, two oblate heads and pipework.
			var bore := length - 0.31 * diameter - 2.0 * insulation - 0.046
			var volume := PI * clear * clear * bore
			var capacity := snappedf(volume * (1.0 - design[7]) * density, 0.01)
			var skin := TAU * radius * (length + radius * 0.64)
			var mass: float = skin * (wall * shell_density + insulation * design[5]) * 1.35
			mass += 3.4 + 8.3 * diameter * diameter + 0.013 * capacity
			var variant: String = ["Short", "Long", "Extended"][i - 2]
			var tag: String = row[0].to_lower() + "_" + variant.to_lower()
			var label: String = row[0] + " " + variant
			book.add(tag, label, "Tanks", family, "tank", F.axial(diameter, length),
				snappedf(mass, 0.01), material,
				{"insulation_m": insulation, "wall_m": wall, "internal_m3": volume,
				"pressure_pa": design[3], "ullage_fraction": design[7], "crossfeed": true},
				prop, capacity, 0.051 if prop != "jet" else 0.105)


static func _sphere(book: F, diameter: float) -> void:
	# Titanium attitude-control reservoirs use a spherical membrane stress.
	var radius := diameter * 0.5
	var pressure := 2.15e6
	var wall := maxf(0.00063, pressure * radius / (2.0 * 295e6))
	var volume := 4.0 * PI / 3.0 * pow(radius - wall, 3)
	var capacity := snappedf(0.91 * volume * F.PROPELLANTS.mono.density_kg_m3, 0.01)
	var surface := 4.0 * PI * radius * radius
	var mass := snappedf(0.66 + 1.3 * surface * wall * F.MATERIALS.titanium[0] + 0.016 * capacity, 0.01)
	var n := roundi(diameter * 100.0)
	book.add("droplet_%d" % n, "Droplet %d" % n, "Tanks", "Pressure sphere", "sphere",
		F.axial(diameter, diameter), mass, "titanium",
		{"pressure_pa": pressure, "wall_m": wall, "internal_m3": volume, "ullage_fraction": 0.09},
		"mono", capacity, 0.47)
