extends RefCounted
## Preflight analysis reuses the same mass, connection, stock and motor data
## as a live craft. Full-throttle estimates are separate from trajectory solves.
const Catalog = preload("res://core/parts/catalog.gd")
const Propulsion = preload("res://core/rigid/propulsion.gd")
const Assembly = preload("res://core/rigid/assembly.gd")
const GRAVITY := 9.375


static func inspect(design: Dictionary, pressure_pa := 101325.0, density := 1.225) -> Dictionary:
	var parts := Assembly.resolve(design, Catalog)
	var rows := Assembly.bind(parts, Catalog)
	var props := Assembly.properties(rows)
	var result := {"mass_kg": 0.0, "dry_kg": 0.0, "fuel_kg": 0.0, "thrust_n": 0.0, "twr": 0.0,
		"com_m": Vector3.ZERO, "force_n": Vector3.ZERO, "torque_nm": Vector3.ZERO, "wing_m2": 0.0,
		"flow_kg_s": 0.0, "dv_mps": 0.0, "burn_s": 0.0, "up_mps2": 0.0, "gear": 0,
		"engines": 0, "cost_mcr": 0, "stages": [], "tanks": {}, "problems": [], "inertia": [], "propellants": {}}
	if props.is_empty():
		result.problems.append("Place the first part to begin.")
		return result
	result.mass_kg = props.kg
	result.dry_kg = props.kg - props.fuel
	result.fuel_kg = props.fuel
	result.com_m = props.at
	result.inertia = props.tensor.duplicate()
	var order := {}
	var active := {}
	var transforms := {}
	for p in design.parts:
		transforms[p.id] = p.transform
		var cell: Dictionary = rows[p.id]
		var part: Dictionary = cell.d
		result.cost_mcr += int(part.cost_mcr)
		if p.enabled and part.fuel_kg > 0.0:
			result.tanks[cell.pool] = result.tanks.get(cell.pool, 0.0) + cell.r.fuel_kg
		if not part.gear.is_empty():
			result.gear += 1
		for surface in part.surfaces:
			if surface.control != "yaw":
				result.wing_m2 += surface.area_m2
		if not p.enabled or (part.engine.is_empty() and not part.specs.has("release_ns")):
			continue
		if not order.has(p.stage):
			order[p.stage] = []
		order[p.stage].append(p.id)
	var stages := order.keys()
	stages.sort()
	result.propellants = Propulsion.Readings.project(rows, {})
	for step in stages:
		var drops := {}
		for id in order[step]:
			if not rows.has(id):
				continue
			var node: Dictionary = rows[id]
			if node.d.specs.has("release_ns") and node.r.parent != 0:
				for k in Assembly.children(rows, id):
					drops[k] = true
			elif not node.d.engine.is_empty():
				active[id] = true
		for id in drops:
			rows.erase(id)
			active.erase(id)
		var stage := _performance(rows, transforms, active, pressure_pa, density, step)
		stage.index = step
		stage.detached = drops.size()
		result.stages.append(stage)
		result.dv_mps += stage.dv_mps
		result.burn_s += stage.burn_s
		result.problems.append_array(stage.problems)
		if step == stages[0]:
			for key in ["thrust_n", "force_n", "torque_nm", "flow_kg_s", "twr", "up_mps2", "engines"]:
				result[key] = stage[key]
	if result.engines == 0:
		result.problems.append("No powered engine at the first event.")
	elif design.bay == "vertical" and result.up_mps2 <= 0.0:
		result.problems.append("Initial thrust cannot lift this mass.")
	return result


static func _performance(rows: Dictionary, transforms: Dictionary, active: Dictionary,
		pressure_pa: float, density: float, step: int) -> Dictionary:
	var props := Assembly.properties(rows)
	var result := {"thrust_n": 0.0, "twr": 0.0, "flow_kg_s": 0.0, "engines": 0, "burn_s": 0.0,
		"mass_kg": props.get("kg", 0.0), "up_mps2": -GRAVITY, "dv_mps": 0.0, "problems": [],
		"torque_nm": Vector3.ZERO, "force_n": Vector3.ZERO}
	if props.is_empty():
		return result
	# The resolved graph is a working copy. A detached tank cannot continue
	# feeding the next event, even when its release had open crossfeed.
	for id in active:
		rows[id].r.lit = true
		rows[id].r.spool = 1.0
	var air := {"pressure": pressure_pa, "rho": density, "mach": 0.0}
	var groups := Propulsion.demand(rows, {"throttle": 1.0}, air, Catalog)
	var feeds := Propulsion.Readings.project(rows, groups)
	result.propellants = feeds
	for id in active:
		var row: Dictionary = rows[id]
		var engine: Dictionary = feeds.engines[id]
		if not engine.missing.is_empty():
			if row.r.stage == step:
				var names := []
				for feed in engine.missing:
					names.append(Catalog.species_name(feed))
				result.problems.append("%s #%d needs %s." % [row.d.name, id, " and ".join(names)])
			continue
		if engine.thrust_n <= 0.0:
			result.problems.append("%s #%d cannot run here." % [row.d.name, id])
			continue
		var t: Transform3D = transforms[id]
		var force: Vector3 = (t.basis * row.d.engine.direction) * engine.thrust_n
		var arm: Vector3 = t * row.d.engine.point_m - props.at
		result.torque_nm += arm.cross(force)
		result.force_n += force
		result.engines += 1
		result.flow_kg_s += engine.rated_kg_s
		result.thrust_n += engine.thrust_n
	var burn: float = feeds.cutoff_s
	if burn == 0.0:
		return result
	var consumed: float = Propulsion.fire(groups, props, Vector3.ZERO, burn).used
	var after := Propulsion.Readings.project(rows, {})
	for id in active:
		feeds.engines[id].after_kg = after.engines[id].stock_kg
	result.twr = result.force_n.y / (props.kg * GRAVITY)
	result.up_mps2 = result.force_n.y / props.kg - GRAVITY
	result.burn_s = burn
	result.dv_mps = result.force_n.length() / result.flow_kg_s * log(props.kg / (props.kg - consumed))
	return result
