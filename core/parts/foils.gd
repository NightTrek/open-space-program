extends RefCounted
## Each planform describes one panel. The studio mirrors the transform for
## the opposite side. Span is positive X, except fins which span positive Z.

const F = preload("res://core/parts/factory.gd")


static func populate(book: F) -> void:
	# Name, span, root chord, tip chord, sweep deg, thickness, kg, CL max, CD0.
	_group(book, "River wing", "wing", "", "aluminum", 0, [
		["Sanderling", 1.65, 0.81, 0.64, 4, 0.098, 11.6, 1.51, 0.0146],
		["Sandpiper", 2.45, 1.12, 0.82, 6, 0.145, 24.7, 1.56, 0.0151],
		["Dipper", 3.40, 1.53, 1.08, 7, 0.205, 48, 1.58, 0.0153],
		["Bittern", 4.70, 2.15, 1.63, 5, 0.265, 90.4, 1.63, 0.0162],
		["Egret", 6.50, 2.94, 1.84, 8, 0.35, 179, 1.68, 0.0168],
		["Spoonbill", 9.40, 3.98, 2.36, 9, 0.53, 433, 1.72, 0.0171],
	])
	_group(book, "Soaring wing", "wing", "", "carbon composite", 0, [
		["Updraft", 3.84, 0.94, 0.41, 5, 0.104, 22.1, 1.26, 0.0092],
		["Thermal", 5.79, 1.19, 0.52, 4, 0.136, 43.8, 1.32, 0.0096],
		["Windward", 8.86, 1.62, 0.58, 6, 0.194, 93.4, 1.37, 0.0101],
		["Leeward", 12.62, 2.11, 0.74, 6, 0.246, 202, 1.39, 0.0104],
	])
	_group(book, "Swept wing", "wing", "", "titanium", 0, [
		["Arrow", 1.62, 1.76, 0.35, 38, 0.137, 27.1, 1.16, 0.0109],
		["Barb", 2.34, 2.49, 0.55, 37, 0.19, 49.2, 1.2, 0.0112],
		["Quill", 3.68, 3.88, 0.68, 41, 0.275, 113, 1.12, 0.0107],
		["Flight", 5.45, 5.61, 0.94, 40, 0.381, 267, 1.15, 0.0118],
		["Bolt", 7.30, 7.75, 1.12, 42, 0.51, 499, 1.09, 0.0124],
	])
	_group(book, "Delta elevon", "wing", "elevon", "carbon composite", 23, [
		["Keen", 1.74, 2.87, 0.37, 55, 0.171, 33, 1.19, 0.0144],
		["Ledge", 2.92, 4.76, 0.50, 55, 0.273, 92, 1.22, 0.0149],
		["Facet", 4.15, 6.64, 0.73, 54, 0.367, 183, 1.27, 0.0158],
		["Wedge", 5.71, 8.89, 0.95, 54, 0.47, 372, 1.31, 0.0161],
	])
	_group(book, "Fixed stabilizer", "fin", "", "carbon composite", 0, [
		["Feather", 0.26, 0.42, 0.18, 30, 0.025, 0.82, 0.98, 0.0095],
		["Vane", 0.44, 0.72, 0.28, 33, 0.048, 2.7, 1.04, 0.01],
		["Plume", 0.68, 1.04, 0.39, 35, 0.073, 5.8, 1.1, 0.0106],
		["Crest", 1.09, 1.65, 0.55, 39, 0.107, 11.8, 1.07, 0.0111],
		["Pennant", 1.58, 2.45, 0.88, 41, 0.146, 27.2, 1.06, 0.0118],
	])
	_group(book, "Yaw fin", "fin", "yaw", "aluminum", 26, [
		["Prow", 0.69, 0.83, 0.35, 23, 0.08, 6.4, 1.2, 0.0146],
		["Bow", 1.04, 1.28, 0.62, 24, 0.12, 12.8, 1.23, 0.015],
		["Forecastle", 1.52, 1.97, 0.83, 25, 0.17, 26.4, 1.26, 0.0154],
		["Taffrail", 2.17, 2.89, 1.18, 26, 0.26, 53.1, 1.29, 0.016],
		["Transom", 3.29, 4.31, 1.71, 27, 0.38, 125, 1.33, 0.0165],
	])
	_group(book, "Pitch tail", "wing", "pitch", "aluminum", 21, [
		["Skeg", 0.81, 0.62, 0.31, 13, 0.072, 4.9, 1.21, 0.0132],
		["Fluke", 1.27, 0.98, 0.52, 14, 0.10, 11.8, 1.24, 0.0139],
		["Tern", 1.82, 1.36, 0.73, 15, 0.14, 21.3, 1.27, 0.0145],
		["Hake", 2.73, 1.91, 1.06, 17, 0.21, 46.9, 1.29, 0.0152],
		["Narwhal", 4.07, 2.87, 1.53, 18, 0.32, 102, 1.31, 0.0157],
	])
	_group(book, "Aileron", "control", "roll", "carbon composite", 24, [
		["Reed", 0.62, 0.21, 0.19, 0, 0.036, 1.8, 1.13, 0.0195],
		["Rush", 1.16, 0.29, 0.26, 0, 0.046, 3.4, 1.15, 0.019],
		["Rattan", 1.79, 0.38, 0.33, 0, 0.059, 6.9, 1.17, 0.0186],
		["Cane", 2.68, 0.47, 0.41, 0, 0.077, 12.1, 1.18, 0.0184],
		["Willow", 3.98, 0.63, 0.55, 0, 0.096, 23.8, 1.2, 0.0181],
	])
	_group(book, "Landing flap", "control", "flap", "aluminum", 39, [
		["Wisp", 0.48, 0.22, 0.22, 0, 0.04, 1.3, 1.51, 0.026],
		["Whorl", 0.89, 0.32, 0.32, 0, 0.062, 3.6, 1.55, 0.0257],
		["Spiral", 1.61, 0.47, 0.47, 0, 0.094, 9.8, 1.6, 0.0251],
		["Vortex", 2.34, 0.63, 0.63, 0, 0.13, 19.7, 1.62, 0.0246],
		["Gyre", 3.17, 0.88, 0.88, 0, 0.18, 39.9, 1.65, 0.0242],
	])


static func _group(book: F, family: String, shape: String, control: String, material: String,
		deflect: float, rows: Array) -> void:
	for r in rows:
		var chord := maxf(r[2], r[3] + r[1] * tan(deg_to_rad(r[4])))
		var vertical := shape == "fin"
		var size := Vector3(r[5], chord, r[1]) if vertical else Vector3(r[1], chord, r[5])
		var category := "Wings" if control == "" else "Control"
		var part := book.add(r[0].to_lower(), r[0], category, family, shape, size, r[6], material, {}, "", 0.0, 0.012)
		F.surface(part, r[1], r[2], r[3], r[4], r[7], r[8], control, deflect, vertical)
