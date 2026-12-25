extends RefCounted
## Existing Yard dimensions and a matched set of aircraft components for the
## first horizontal assembly. These are parts, independent of flight presets.

const F = preload("res://core/parts/factory.gd")
const Yard = preload("res://core/yard/yard.gd")
const Assembly = Yard.Assembly


static func populate(book: F) -> void:
	for id in Yard.TANKS:
		var old: Dictionary = Yard.TANKS[id]
		var d := {"tank_id": id}
		var tank := book.add(id, old.name, "Tanks", "Sea deck", "tank",
			F.axial(2.0 * Assembly.core_radius(d), Assembly.tank_height(d)), old.kg, "aluminum",
			{"insulation_m": 0.012}, "kerolox", old.fuel_kg, 0.048)
		tank.aero.area_m2 = old.area_m2
	for id in Yard.ENGINES:
		var old: Dictionary = Yard.ENGINES[id]
		var d: float = {"wren": 1.17, "kite": 1.62, "towline": 2.45, "anchor": 2.88}[id]
		var engine := book.add(id, old.name, "Engines", "Sea deck", "engine",
			F.axial(d, Assembly.ENGINE_LENGTH[id]), old.kg, "nickel alloy", {"cycle": "gas generator"}, "kerolox")
		F.motor(engine, "rocket", old.thrust_n, old.exhaust_mps,
			{"wren": 0.21, "kite": 0.16, "towline": 0.092, "anchor": 0.065}[id], 5.0, 0.19)
	book.add("pod", "Wayfinder", "Command", "Sea deck", "capsule",
		F.axial(2.0 * Assembly.POD_RADIUS, Assembly.POD_HEIGHT), Yard.POD_KG, "aluminum",
		{"top_radius_m": 0.35, "seats": 1, "pressurized_m3": 3.14}, "", 0.0, 0.24)
	for id in Assembly.PARTS:
		var old: Dictionary = Assembly.PARTS[id]
		var extra: Array = {
			"sprit": ["Boosters", "booster", {}], "manta": ["Boosters", "booster", {}],
			"bottle": ["Tanks", "tank", {"insulation_m": 0.01}],
			"cell": ["Power", "box", {"capacity_j": 54000000.0, "power_w": 4500.0}],
			"radio": ["Science", "dish", {"power_w": 90.0, "range_m": 25000000.0}],
			"sonar": ["Science", "sensor", {"power_w": 160.0, "range_m": 4000.0}],
			"weight": ["Structure", "box", {"ballast_kg": 100.0}]}[id]
		var p := book.add(id, old.name, extra[0], "Outboard", extra[1],
			F.axial(2.0 * old.radius_m, old.height_m), old.dry_kg, "aluminum", extra[2],
			"kerolox" if old.fuel_kg else "", old.fuel_kg)
		p.aero.area_m2 = old.area_m2
		if old.thrust_n:
			F.motor(p, "rocket", old.thrust_n, old.exhaust_mps, 0.08, 3.0, 0.17)
	book.add("split_160", "Fallow 160", "Separation", "Stack release", "decoupler", F.axial(1.6, 0.25),
		30.0, "aluminum", {"release_ns": 360.0, "crossfeed": false})
	book.add("veil_400", "Veil 400", "Recovery", "Main canopy", "chute", F.axial(0.8, 0.51),
		48.0, "aramid", {"area_m2": 400.0, "cd": 1.25, "inflate_s": 3.8})
	_aircraft(book)


static func _aircraft(book: F) -> void:
	book.add("swift_cockpit", "Swift canopy", "Command", "Swift", "cockpit", F.axial(1.6, 2.5), 420.0,
		"aluminum", {"top_radius_m": 0.14, "seats": 2, "pressurized_m3": 2.3}, "", 0.0, 0.12)
	book.add("swift_fuselage", "Swift centrebody", "Fuselages", "Swift", "fuselage", F.axial(1.6, 4.0),
		330.0, "aluminum", {"bay_m3": 3.4}, "jet", 500.0, 0.038)
	var jet := book.add("swift_engine", "Swift fan", "Jets", "Swift", "jet", F.axial(1.6, 2.0),
		230.0, "nickel alloy", {"cycle": "turbofan", "intake_m2": 0.38}, "jet", 0.0, 0.046)
	F.motor(jet, "jet", 14000.0, 46000.0, 0.0, 0.0, 0.76)
	jet.engine.mach_curve = [[0.0, 1.0], [0.6, 0.88], [1.0, 0.73], [1.65, 0.0]]
	book.add("swift_intake", "Swift inlet", "Intakes", "Swift", "intake", F.axial(0.6, 1.0),
		22.0, "carbon composite", {"intake_m2": 0.215, "recovery": 0.965}, "", 0.0, 0.08)
	F.undercarriage(book.add("swift_gear", "Swift main gear", "Landing", "Swift", "gear",
		Vector3(0.36, 0.55, 1.1), 38.0, "stainless steel", {"wheel_radius_m": 0.25}),
		1175.0, 0.16, 0.68, 0.018, 0.68, 0.93)
	for item in [
		["wing", "wing", Vector3(6, 3, 0.28), 160, 1.45, 6, 3, 2.1, 5, "", 0],
		["tail", "wing", Vector3(2.5, 1.35, 0.17), 37, 1.3, 2.5, 1.35, 0.82, 10, "pitch", 19],
		["fin", "fin", Vector3(0.18, 1.9, 1.65), 24, 1.21, 1.65, 1.9, 0.93, 25, "yaw", 27],
		["aileron", "control", Vector3(3, 0.48, 0.09), 18, 1.2, 3, 0.48, 0.42, 0, "roll", 22],
		["flap", "control", Vector3(2, 0.5, 0.1), 15, 1.55, 2, 0.5, 0.5, 0, "flap", 36],
	]:
		var surface := book.add("swift_" + item[0], "Swift " + item[0],
			"Wings" if item[9] == "" else "Control", "Swift", item[1], item[2], item[3], "aluminum",
			{}, "", 0.0, 0.012)
		F.surface(surface, item[5], item[6], item[7], item[8], item[4], 0.015, item[9], item[10], item[1] == "fin")
