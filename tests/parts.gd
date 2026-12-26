extends SceneTree
# Data invariants apply to every newly added part. Report each failing ID, so
# one malformed entry does not hide problems in other families.
const Yard = preload("res://core/yard/yard.gd")
const Catalog = preload("res://core/parts/catalog.gd")
const F = Catalog.Factory
const FIXTURE := ["pod", "towline", "drum", "sprit", "split_160", "veil_400", "swift_cockpit",
	"swift_fuselage", "swift_intake", "swift_engine", "swift_wing", "swift_gear"]
var count := 0
var failed := false
var problems := {}


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	failed = failed or not ok
	count += 1
	print("CASE ", JSON.stringify({"id": "PARTS." + id, "ok": ok, "actual": actual, "expected": expected}))


func require(key: String, id: String, condition: bool) -> void:
	if not problems.has(key):
		problems[key] = []
	if not condition and id not in problems[key]:
		problems[key].append(id)


func _initialize() -> void:
	var book := Catalog.all()
	check("available", not book.is_empty(), true)
	check("frozen", book.is_read_only(), true)
	for id in FIXTURE:
		check("fixture." + id, book.has(id), true)
	if not failed:
		_all(book)
		_legacy()
		_search(book)
		_engineering()
		for key in problems:
			check("all." + key, problems[key], [])
	print("DONE ", count)
	quit(1 if failed else 0)


func _all(book: Dictionary) -> void:
	var labels := {}
	var physical := {}
	var motors := []
	var tanks := []
	for id in book:
		var p: Dictionary = book[id]
		require("identity", id, id == p.id and id == id.to_snake_case() and not id.is_empty()
				and p.namespace == "vela" and p.revision == 1 and Catalog.get_part(id) == p)
		require("label", id, not p.name.is_empty() and not labels.has(p.name.to_lower()))
		labels[p.name.to_lower()] = id
		# Distinguish variants by physical characteristics, independent of paint,
		# labels or price. Use SI fields directly, never a rounded display label.
		var fingerprint := [p.dry_kg, p.fuel_kg, p.size_m, p.aero.cd, p.aero.area_m2, p.specs,
			p.engine, p.surfaces, p.gear]
		require("physical_variant", id, not physical.has(fingerprint))
		physical[fingerprint] = id
		require("immutable", id, p.is_read_only() and p.mounts.is_read_only() and p.aero.is_read_only()
				and p.engine.is_read_only() and p.specs.is_read_only() and p.gear.is_read_only()
				and p.inertia_m2.is_read_only() and p.surfaces.is_read_only())
		require("material", id, F.MATERIALS.has(p.material) and p.temperature_k > 0.0 and p.cost_mcr > 0
				and p.dry_kg <= p.density_kg_m3 * p.size_m.x * p.size_m.y * p.size_m.z)
		require("mass", id, p.dry_kg > 0.0 and p.fuel_kg >= 0.0 and is_finite(p.wet_kg)
				and p.wet_kg == p.dry_kg + p.fuel_kg)
		require("category", id, p.category in Catalog.categories() and not p.family.is_empty())
		require("shape", id, p.shape in F.ROUND or p.shape in ["wing", "fin", "control", "gear", "leg",
			"float", "panel", "dish", "box", "beam", "rack", "strut", "sensor", "thruster"])
		_geometry(p)
		_specialty(p)
		if p.engine:
			motors.append(p)
			_motor(p)
		if p.fuel_kg > 0.0:
			tanks.append(p)
			_tank(p)
		else:
			require("no_phantom_tank", id, p.tank.is_empty() and Catalog.contents_kg(p).is_empty())
	for engine in motors:
		# Older motors consume exactly their sealed resource. A separate-feed
		# motor needs a tank for every constituent, including its oxidizer.
		var feeds: Array = engine.engine.mixture.keys() if engine.engine.has("feeds") else [engine.propellant]
		var missing := feeds.duplicate()
		for tank in tanks:
			var same: bool = tank.propellant in feeds
			require("feed_matrix", tank.id + "/" + engine.id, Catalog.compatible(tank, engine) == same)
			if same:
				missing.erase(tank.propellant)
		require("supply_exists", engine.id, missing.is_empty())
	for tank in tanks:
		require("consumer_exists", tank.id, motors.any(func(e): return Catalog.compatible(tank, e)))


func _geometry(p: Dictionary) -> void:
	var size: Vector3 = p.size_m
	require("dimensions", p.id, size.is_finite() and minf(size.x, minf(size.y, size.z)) > 0.0
			and size.y == p.length_m and p.radius_m == 0.5 * maxf(size.x, size.z))
	require("aero", p.id, p.aero.area_m2 > 0 and p.aero.cd >= 0 and is_finite(p.aero.area_m2 * p.aero.cd))
	var moments: Array = p.inertia_m2
	for axis in 3:
		require("principal_moments", p.id, moments.size() == 3 and is_finite(moments[axis])
				and moments[axis] > 0.0 and moments[axis] <= moments[(axis + 1) % 3] + moments[(axis + 2) % 3])
	var nodes := {}
	for m in p.mounts:
		require("mount_name", p.id, m.is_read_only() and m.id != "" and not nodes.has(m.id)
				and m.kind in ["stack", "radial", "hinge"] and Catalog.mount(p, m.id) == m)
		nodes[m.id] = true
		require("mount_normal", p.id, m.normal.is_normalized() and m.position.is_finite()
				and m.normal.dot(m.position) > 0.0 and m.radius_m > 0)
		for axis in 3:
			require("mount_envelope", p.id, absf(m.position[axis]) <= 0.5 * size[axis] + 1e-6)
	require("mounts", p.id, not p.mounts.is_empty())
	for s in p.surfaces:
		require("planform", p.id, absf(s.area_m2 - s.span_m * (s.root_m + s.tip_m) * 0.5) < 1e-10
				and s.root_m <= size.y + 1e-6 and s.tip_m + s.span_m * tan(s.sweep_rad) <= size.y + 1e-6)
		require("axis", p.id, s.chord == Vector3.UP and s.normal == (Vector3.RIGHT if p.shape == "fin" else Vector3.BACK)
				and absf(s.span_m - (size.z if p.shape == "fin" else size.x)) < 1e-6)
		require("control", p.id, s.control in ["", "pitch", "roll", "yaw", "flap", "elevon"]
				and (s.deflect_rad == 0.0) == (s.control == "") and s.cl_alpha > 0 and s.cl_max > 0
				and s.aspect > 0 and s.cd0 > 0)
	if p.gear:
		var g: Dictionary = p.gear
		var point := Vector3.DOWN * size.y * 0.5 if p.shape == "leg" else Vector3.FORWARD * size.z * 0.5
		require("gear", p.id, g.point_m == point and g.spring_n_m > 0 and g.damper_ns_m > 0
				and g.lateral_mu > 0 and g.brake_mu >= g.rolling_mu and g.rolling_mu > 0)
		require("gear_support", p.id, absf(g.spring_n_m * g.stroke_m * 0.5 - g.rated_kg * Yard.GRAVITY) < 1e-7)


func _specialty(p: Dictionary) -> void:
	var s: Dictionary = p.specs
	var volume: float = p.aero.area_m2 * p.length_m
	for field in ["bay_m3", "pressurized_m3", "displaced_m3"]:
		if s.has(field):
			require("interior_volume", p.id, s[field] > 0.0 and s[field] <= volume)
	require("release", p.id, (p.category == "Separation") == s.has("release_ns")
			and (not s.has("release_ns") or (s.release_ns > 0.0 and s.crossfeed == (p.family == "Crossfeed release"))))
	if p.shape == "chute":
		require("canopy", p.id, s.area_m2 > p.aero.area_m2 and s.cd > 0.0 and s.inflate_s > 0.0)
	if p.shape == "shield":
		require("ablator", p.id, s.ablator_kg < p.dry_kg and s.ablation_j_kg > 0.0)
	if p.shape == "intake":
		require("intake", p.id, s.intake_m2 > 0.0 and s.intake_m2 <= p.aero.area_m2
				and s.recovery > 0.0 and s.recovery <= 1.0)
	if s.has("generation_w"):
		require("panel", p.id, absf(s.generation_w - s.area_m2 * s.efficiency * 1260.0) <= 0.050001)
	if s.has("torque_nm"):
		require("wheel", p.id, s.torque_nm > 0 and s.momentum_nms > 0 and s.power_w > 0)
	for value in s.values():
		if value is float or value is int:
			require("specs", p.id, is_finite(value) and value >= 0)


func _motor(p: Dictionary) -> void:
	var e: Dictionary = p.engine
	require("motor_mount", p.id, e.direction == Vector3.UP and e.point_m == Vector3.DOWN * p.length_m * 0.5
			and e.spool_s >= 0.0 and e.gimbal_rad >= 0.0 and e.exit_area_m2 <= p.aero.area_m2)
	require("motor_resources", p.id, e.propellant == p.propellant and e.mixture == Catalog.PROPELLANTS[p.propellant].mixture
			and e.mixture.is_read_only() and e.throttle_min <= e.throttle_max)
	var previous := -1.0
	for sample in e.curve:
		var point := Catalog.performance(p, sample.pressure_pa)
		require("pressure_curve", p.id, sample.pressure_pa > previous
				and absf(point.thrust_n - sample.thrust_n) < 1e-7
				and absf(point.exhaust_mps - sample.exhaust_mps) < 1e-7)
		previous = sample.pressure_pa
	require("off", p.id, Catalog.performance(p, Catalog.P0, 0).flow_kg_s == 0)
	var vac := Catalog.performance(p, 0.0)
	var sea := Catalog.performance(p, Catalog.P0)
	var sample := Catalog.performance(p, Catalog.P0 * 0.67, 0.5)
	require("momentum", p.id, sample.thrust_n > 0 and sample.flow_kg_s > 0
			and absf(sample.thrust_n - sample.flow_kg_s * sample.exhaust_mps) < 1e-7)
	if e.kind == "jet":
		require("air", p.id, vac.thrust_n == 0.0 and sea.thrust_n == e.thrust_n
				and Catalog.performance(p, Catalog.P0, 1, 0, 0.0).flow_kg_s == 0.0)
		for entry in e.mach_curve:
			require("mach_curve", p.id, absf(Catalog.performance(p, Catalog.P0, 1.0, entry[0]).thrust_n
					- e.thrust_n * entry[1]) < 1e-7)
	else:
		require("rocket", p.id, vac.thrust_n == e.thrust_n and sea.thrust_n < vac.thrust_n
				and absf(vac.flow_kg_s - sea.flow_kg_s) < 1e-8)
		var reference: float = e.thrust_n - (Catalog.P0 * 0.67) * e.exit_area_m2
		require("pressure_loss", p.id, absf(sample.thrust_n - reference * 0.5) < 1e-7)
	if p.specs.has("burn_s"):
		require("integral_burn", p.id, absf(p.specs.burn_s * vac.flow_kg_s - p.fuel_kg) < 1e-7)


func _tank(p: Dictionary) -> void:
	var prop: Dictionary = Catalog.PROPELLANTS[p.propellant]
	var tank: Dictionary = p.tank
	require("capacity", p.id, tank.capacity_kg == p.fuel_kg and tank.propellant == p.propellant
			and absf(tank.volume_m3 * prop.density_kg_m3 - p.fuel_kg) < 1e-7)
	require("envelope", p.id, tank.volume_m3 <= p.length_m * p.aero.area_m2)
	if p.specs.has("internal_m3"):
		var usable: float = p.specs.internal_m3 * (1.0 - p.specs.ullage_fraction)
		require("ullage", p.id, tank.volume_m3 < p.specs.internal_m3
				and absf(usable * prop.density_kg_m3 - p.fuel_kg) <= 0.005001)
	var mix := Catalog.contents_kg(p, 0.39)
	var total := 0.0
	for key in mix:
		total += mix[key]
	require("contents", p.id, absf(total - p.fuel_kg * 0.39) < 1e-7 and mix.keys() == prop.mixture.keys())


func _legacy() -> void:
	for id in Yard.TANKS:
		var old: Dictionary = Yard.TANKS[id]
		var tank := Catalog.get_part(id)
		var stage := {"tank_id": id}
		check("tank." + id, tank.name == old.name and tank.dry_kg == old.kg
				and tank.fuel_kg == old.fuel_kg and tank.aero.area_m2 == old.area_m2
				and absf(tank.length_m - Yard.Assembly.tank_height(stage)) < 1e-6
				and absf(tank.radius_m - Yard.Assembly.core_radius(stage)) < 1e-6, true)
	for id in Yard.ENGINES:
		var old: Dictionary = Yard.ENGINES[id]
		var motor := Catalog.get_part(id)
		var vac := Catalog.performance(motor, 0.0)
		check("motor." + id, motor.name == old.name and motor.dry_kg == old.kg
				and vac.thrust_n == old.thrust_n and vac.exhaust_mps == old.exhaust_mps
				and absf(motor.length_m - Yard.Assembly.ENGINE_LENGTH[id]) < 1e-6, true)
	for id in Yard.Assembly.PARTS:
		var old: Dictionary = Yard.Assembly.PARTS[id]
		var part := Catalog.get_part(id)
		check("radial." + id, part.dry_kg == old.dry_kg and part.fuel_kg == old.fuel_kg
				and Catalog.performance(part, 0.0).thrust_n == old.thrust_n and part.aero.area_m2 == old.area_m2
				and absf(part.radius_m - old.radius_m) < 1e-6 and absf(part.length_m - old.height_m) < 1e-6, true)
	check("pod", Catalog.get_part("pod").dry_kg, Yard.POD_KG)
	check("chute", Catalog.get_part("veil_400").specs.area_m2, Yard.CHUTE_M2)


func _search(book: Dictionary) -> void:
	check("missing", Catalog.get_part("not_installed"), {})
	check("missing_mount", Catalog.mount(Catalog.get_part("pod"), "not_installed"), {})
	check("missing_query", Catalog.search("not_installed"), [])
	check("all_parts", Catalog.search().size(), book.size())
	var count_by_category := 0
	for category in Catalog.categories():
		var result := Catalog.search("", category)
		check("category." + category, not result.is_empty() and result.all(func(p): return p.category == category), true)
		count_by_category += result.size()
	check("partition", count_by_category, book.size())
	var found := Catalog.search("  swIFT FAN  ", "jEtS", "JET")
	check("mixed_case", found.map(func(p): return p.id), ["swift_engine"])
	check("wrong_mix", Catalog.search("swift fan", "", "hydrolox").is_empty(), true)
	# Both sealed packs and independent cryogenic feeds have hydrogen engines.
	check("components", Catalog.search("hydrogen engine", "Engines"),
		Catalog.search("", "Engines", "hydrolox") + Catalog.search("", "Engines", "hydrogen_oxygen"))
	for sample in [
		["lh2 lox 2.25 m", ["sundew_225"]], ["LCH4 3.2m", ["juniper_320"]],
		["CH₄ 3.20m", ["juniper_320"]], ["hydrogen 480", ["sundew_480"]],
		["LOX 4.80m", ["sundew_480", "juniper_480"]]
	]:
		check("size." + sample[0], Catalog.search(sample[0], "Engines").map(func(p): return p.id), sample[1])
	check("size.methane_tank", Catalog.search("ch4 3.20m tank").map(func(p): return p.id), ["methane_320"])
	check("size.different_feed", Catalog.search("lh2 2.25m", "", "hydrolox").is_empty(), true)
	check("ordered", Catalog.search("kerosene tank").map(func(p): return p.id),
			Catalog.search("tank kerosene").map(func(p): return p.id))
	check("function", Catalog.search("yaw", "Control").all(func(p): return p.surfaces[0].control == "yaw"), true)
	check("parachute", Catalog.search("parachute").size(), Catalog.search("canopy", "Recovery").size()
			+ Catalog.search("drogue").size())
	found.clear()
	check("independent_search", Catalog.search("swift fan").size(), 1)


func _engineering() -> void:
	var tank := Catalog.get_part("drum")
	var motor := Catalog.get_part("kite")
	check("mono_separate", Catalog.compatible(tank, Catalog.get_part("krill")), false)
	check("fuel_required", Catalog.compatible(motor, motor), false)
	check("motor_required", Catalog.compatible(tank, tank), false)
	check("unknown_fuel", Catalog.compatible({}, motor), false)
	check("unknown_motor", Catalog.compatible(tank, {}), false)
	check("overfill", Catalog.contents_kg(tank, 1.01), {})
	check("negative", Catalog.contents_kg(tank, -0.5), {})
	check("nonfinite", Catalog.contents_kg(tank, NAN), {})
	var split := Catalog.contents_kg(tank)
	check("ratio", absf(split.oxygen / split.kerosene - 2.6) < 1e-12, true)
	split.oxygen = 0.0
	check("mixture_copy", Catalog.contents_kg(tank).oxygen > 0.0, true)
	var nozzle := Catalog.performance(motor, 0.0)
	check("mass_flow", nozzle.flow_kg_s, 30.0)
	check("half_thrust", Catalog.performance(motor, 0, 0.5).thrust_n, 52500.0)
	check("density_floor", Catalog.performance(motor, -1), nozzle)
	check("rated_ceiling", Catalog.performance(motor, 2 * Catalog.P0), Catalog.performance(motor, Catalog.P0))
	check("command_floor", Catalog.performance(motor, 0, -0.1).flow_kg_s, 0.0)
	check("command_ceiling", Catalog.performance(motor, 0, 1.8), nozzle)
	check("nonfinite_motor", Catalog.performance(motor, INF).thrust_n, 0.0)
	check("unknown_part", Catalog.performance({}, 0.0).thrust_n, 0.0)
	var jet := Catalog.get_part("swift_engine")
	check("turbine_static", Catalog.performance(jet, Catalog.P0).thrust_n, 14000.0)
	check("turbine_partial", Catalog.performance(jet, Catalog.P0, 0.5, 0.0, 1.225 / 2.0).thrust_n, 3500.0)
	check("turbine_supersonic", Catalog.performance(jet, Catalog.P0, 1, 3.0).thrust_n, 0.0)
	# Adapter normals face apart. A full assembly can rotate both local frames
	# from the vertical stand into a runway attitude without changing the joint.
	var adapter := Catalog.get_part("scarf_80_160")
	var top := Catalog.mount(adapter, "top")
	var base := Catalog.mount(adapter, "bottom")
	check("adapter", [top.radius_m, base.radius_m], [0.4, 0.8])
	check("normal", top.normal.dot(base.normal), -1.0)
	var horizontal := Basis(Vector3.RIGHT, -PI * 0.5)
	check("horizontal", (horizontal * motor.engine.direction).is_equal_approx(Vector3.FORWARD), true)
	check("ground", (horizontal * Catalog.get_part("swift_gear").gear.point_m).normalized().is_equal_approx(Vector3.DOWN), true)
	check("steering", (horizontal * Catalog.get_part("swift_wing").surfaces[0].normal).is_equal_approx(Vector3.UP), true)
	var sphere := Catalog.get_part("droplet_80")
	check("sphere_moment", absf(sphere.inertia_m2[0] - 0.4 * 0.4 * 0.4) < 1e-8, true)
	check("cylinder_moment", absf(tank.inertia_m2[1] - tank.radius_m * tank.radius_m / 2.0) < 1e-10, true)
