extends RefCounted
## Local axes +Y nose, +Z dorsal, +X starboard. SI throughout. Build once,
## then share read-only definitions across both studios and flight instances.

const P0 := 101325.0
const PROPELLANTS := {
	"kerolox": {"name": "Kerosene and oxygen", "density_kg_m3": 1025.0, "mixture": {"kerosene": 1.0, "oxygen": 2.6}},
	"methalox": {"name": "Methane and oxygen", "density_kg_m3": 825.0, "mixture": {"methane": 1.0, "oxygen": 3.5}},
	"hydrolox": {"name": "Hydrogen and oxygen", "density_kg_m3": 355.0, "mixture": {"hydrogen": 1.0, "oxygen": 5.6}},
	"mono": {"name": "Storable monopropellant", "density_kg_m3": 1240.0, "mixture": {"mono": 1.0}},
	"solid": {"name": "Composite grain", "density_kg_m3": 1720.0, "mixture": {"grain": 1.0}},
	"jet": {"name": "Jet fuel", "density_kg_m3": 795.0, "mixture": {"kerosene": 1.0}},
}
const MATERIALS := {
	# Density kg/m³, representative service temperature K, indicative mcr/kg, finish.
	"aluminum": [2700.0, 445.0, 180, "dce6e5"],
	"lithium alloy": [2570.0, 415.0, 310, "c4d6dc"],
	"stainless steel": [7900.0, 890.0, 135, "a9b5ba"],
	"titanium": [4510.0, 790.0, 650, "879ba5"],
	"nickel alloy": [8240.0, 1330.0, 730, "627381"],
	"carbon composite": [1570.0, 465.0, 415, "4c606d"],
	"aramid": [1440.0, 500.0, 255, "f0d7a3"],
	"ceramic": [2450.0, 1875.0, 535, "e3dfd1"],
	"carbon phenolic": [1450.0, 2780.0, 980, "7b5140"],
	"silicon": [2329.0, 395.0, 460, "425982"],
}
const TINT := {
	"Engines": "fb9960", "Tanks": "65d3ca", "Boosters": "e2714c", "Structure": "c0bd9b",
	"Separation": "f1b859", "Aerodynamics": "94b9d1", "Command": "cc6a45", "Crew": "8ed4c2",
	"Freight": "da9961", "Service": "6daaba", "Power": "dfba69", "Science": "a999c9",
	"Recovery": "e3855b", "Landing": "c7a364", "Wings": "74b5d2", "Control": "91bec8",
	"Jets": "50a6b0", "Intakes": "91b5bd", "Fuselages": "78bbce",
}
const ROUND := ["engine", "booster", "jet", "intake", "tank", "sphere", "fuselage", "ring",
	"decoupler", "adapter", "truss", "cone", "fairing", "capsule", "cockpit", "cabin", "shield", "chute", "port", "wheel"]
var parts := {}


static func axial(diameter: float, length: float) -> Vector3:
	return Vector3(diameter, length, diameter)


static func mount(id: String, position: Vector3, normal: Vector3, radius: float, kind := "stack") -> Dictionary:
	return {"id": id, "position": position, "normal": normal, "radius_m": radius, "kind": kind}


# Diagonal moments divided by kg in the local principal frame. Use doubles
# throughout to match the rigid solver. Fill shares the shell envelope.
static func _diagonal(size: Vector3, shape: String, r: float) -> Array:
	var rr := r * r
	if shape == "sphere":
		return [0.4 * rr, 0.4 * rr, 0.4 * rr]
	var yy := size.y * size.y
	if shape in ROUND:
		var transverse := (3.0 * rr + yy) / 12.0
		return [transverse, 0.5 * rr, transverse]
	var xx := size.x * size.x
	var zz := size.z * size.z
	return [(yy + zz) / 12.0, (xx + zz) / 12.0, (xx + yy) / 12.0]


func add(id: String, label: String, category: String, family: String, shape: String, size: Vector3,
		kg: float, material: String, specs := {}, propellant := "", fuel_kg := 0.0, cd := 0.09) -> Dictionary:
	assert(not parts.has(id), "Duplicate part " + id)
	var body: Array = MATERIALS[material]
	var radius := 0.5 * maxf(size.x, size.z)
	var front := PI * radius * radius if shape in ROUND else size.x * size.z
	var top: float = specs.get("top_radius_m", minf(size.x, size.z) * 0.5)
	var base: float = specs.get("bottom_radius_m", minf(size.x, size.z) * 0.5)
	var nodes := []
	if top > 0.0:
		nodes.append(mount("top", Vector3.UP * size.y * 0.5, Vector3.UP, top))
	if base > 0.0:
		nodes.append(mount("bottom", Vector3.DOWN * size.y * 0.5, Vector3.DOWN, base))
	for v in [["starboard", Vector3.RIGHT], ["port", Vector3.LEFT], ["dorsal", Vector3.BACK], ["ventral", Vector3.FORWARD]]:
		var unit: Vector3 = v[1]
		var distance := (top + base) * 0.5 if shape in ROUND else (unit * size).length() * 0.5
		nodes.append(mount(v[0], unit * distance, unit, minf(size.y * 0.25, radius * 0.5), "radial"))
	var tank := {}
	if fuel_kg > 0.0:
		tank = {"capacity_kg": fuel_kg, "volume_m3": fuel_kg / PROPELLANTS[propellant].density_kg_m3,
			"propellant": propellant, "insulation_m": specs.get("insulation_m", 0.0)}
	var p := {"id": id, "name": label, "category": category, "family": family, "shape": shape,
		"namespace": "vela", "revision": 1, "size_m": size, "radius_m": radius, "length_m": size.y,
		"inertia_m2": _diagonal(size, shape, radius),
		"dry_kg": kg, "fuel_kg": fuel_kg, "wet_kg": kg + fuel_kg, "propellant": propellant,
		"material": material, "density_kg_m3": body[0], "temperature_k": body[1],
		"cost_mcr": roundi(kg * body[2]), "finish": Color(body[3]), "accent": Color(TINT[category]),
		"mounts": nodes, "aero": {"area_m2": front, "cd": cd, "cl_alpha": 0.0, "cl_max": 0.0},
		"tank": tank, "engine": {}, "gear": {}, "surfaces": [], "specs": specs}
	parts[id] = p
	return p


# Motor ratings are vacuum for rockets and static sea level for air-breathers.
# Scale pressure losses linearly with ambient back pressure at constant flow.
static func motor(p: Dictionary, kind: String, thrust: float, exhaust: float, loss: float,
		gimbal_deg: float, spool: float, throttle_min := 0.0) -> void:
	var curve := []
	for ratio in [0.0, 0.4, 1.0]:
		var factor: float = ratio if kind == "jet" else 1.0 - ratio * loss
		var speed := exhaust if kind == "jet" and ratio > 0 else exhaust * factor
		curve.append({"pressure_pa": P0 * ratio, "thrust_n": thrust * factor, "exhaust_mps": speed})
	p.engine = {"kind": kind, "direction": Vector3.UP, "point_m": Vector3.DOWN * p.length_m * 0.5,
		"thrust_n": thrust, "exhaust_mps": exhaust, "propellant": p.propellant,
		"gimbal_rad": deg_to_rad(gimbal_deg), "spool_s": spool, "curve": curve,
		"throttle_min": throttle_min, "throttle_max": 1.0, "mixture": PROPELLANTS[p.propellant].mixture,
		"exit_area_m2": thrust * loss / P0}
	p.cost_mcr += roundi(0.55 * thrust)


static func surface(p: Dictionary, span: float, root: float, tip: float, sweep_deg: float,
		lift_max: float, cd0: float, control := "", deflect_deg := 0.0, vertical := false) -> void:
	var area := span * (root + tip) * 0.5
	var aspect := (1.0 if vertical else 2.0) * span * span / area
	var slope := TAU * aspect / (aspect + 2.0)
	var normal := Vector3.RIGHT if vertical else Vector3.BACK
	var radial := Vector3.BACK if vertical else Vector3.RIGHT
	var thickness: float = p.size_m.x if vertical else p.size_m.z
	p.surfaces = [{"area_m2": area, "aspect": aspect, "normal": normal, "chord": Vector3.UP,
		"span_m": span, "root_m": root, "tip_m": tip, "sweep_rad": deg_to_rad(sweep_deg),
		"cl_alpha": slope, "cl_max": lift_max, "cd0": cd0, "control": control,
		"deflect_rad": deg_to_rad(deflect_deg)}]
	p.aero.cl_alpha = slope
	p.aero.cl_max = lift_max
	p.mounts = [mount("root", -radial * span * 0.5, -radial, thickness / 2.0, "radial"),
		mount("tip", radial * span * 0.5, radial, thickness / 2.0, "radial"),
		mount("trailing", Vector3.DOWN * p.length_m * 0.5, Vector3.DOWN, thickness / 2.0, "hinge"),
		mount("leading", Vector3.UP * p.length_m * 0.5, Vector3.UP, thickness / 2.0, "hinge")]


static func undercarriage(p: Dictionary, rated_kg: float, stroke_m: float, damping: float, rolling: float,
		brake: float, lateral: float, leg := false) -> void:
	var spring := 2.0 * rated_kg * 9.375 / stroke_m
	var point: Vector3 = Vector3.DOWN * p.length_m * 0.5 if leg else Vector3.FORWARD * p.size_m.z * 0.5
	p.gear = {"point_m": point, "spring_n_m": spring, "damper_ns_m": 2.0 * damping * sqrt(rated_kg * spring),
		"rolling_mu": rolling, "brake_mu": brake, "lateral_mu": lateral,
		"rated_kg": rated_kg, "stroke_m": stroke_m}
