extends RefCounted
## Preflight analysis reuses the same mass, connection, stock and motor data
## as a live craft. Full-throttle estimates are separate from trajectory solves.
const Catalog = preload("res://core/parts/catalog.gd")
const Craft := preload("res://core/rigid/craft.gd")
const Propulsion = preload("res://core/rigid/propulsion.gd")
const Assembly = preload("res://core/rigid/assembly.gd")
const GRAVITY := 9.375


static func inspect(design: Dictionary, pressure_pa := 101325.0, density := 1.225,
		gravity_mps2 := GRAVITY) -> Dictionary:
	var parts := Assembly.resolve(design, Catalog)
	var rows := Assembly.for_review(parts, Catalog)
	var props := Assembly.properties(rows)
	var result := {"mass_kg": 0.0, "dry_kg": 0.0, "fuel_kg": 0.0, "thrust_n": 0.0, "twr": 0.0,
		"com_m": Vector3.ZERO, "force_n": Vector3.ZERO, "torque_nm": Vector3.ZERO, "wing_m2": 0.0,
		"flow_kg_s": 0.0, "dv_mps": 0.0, "burn_s": 0.0, "up_mps2": 0.0, "gear": 0,
		"engines": 0, "cost_mcr": 0, "stages": [], "tanks": {}, "problems": [], "inertia": [], "propellants": {}}
	var events := Craft.Budget.sequence(rows, _release.bind({}))
	result.vacuum = Craft.vacuum_budget(rows, events)
	if gravity_mps2 == 0.0:
		result.twr = null
	if props.is_empty():
		result.problems.append("Place the first part to begin.")
		return result
	result.mass_kg = props.kg
	result.dry_kg = props.kg - props.fuel
	result.fuel_kg = props.fuel
	result.com_m = props.at
	result.inertia = props.tensor.duplicate()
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
	result.propellants = Propulsion.Readings.project(rows, {})
	var departed := {}
	for event in events:
		var step: int = event.index
		for id in event.ignite:
			active[id] = true
		for id in event.drop:
			var tank: Dictionary = rows[id]
			if tank.r.fuel_kg > 0.0:
				departed[tank.d.propellant] = {"id": id, "stage": step}
			rows.erase(id)
			active.erase(id)
		# Ignition alone leaves the starting mass unchanged. Every later
		# event follows a potential burn or a change to the attachment tree.
		if event.drop or result.stages:
			props = Assembly.properties(rows)
		var stage := _performance(rows, props, transforms, active, pressure_pa, density, gravity_mps2, step, departed)
		stage.index = step
		stage.detached = event.drop.size()
		result.stages.append(stage)
		result.dv_mps += stage.dv_mps
		result.burn_s += stage.burn_s
		result.problems.append_array(stage.problems)
		if result.stages.size() == 1:
			for key in ["thrust_n", "force_n", "torque_nm", "flow_kg_s", "twr", "up_mps2", "engines"]:
				result[key] = stage[key]
	if result.engines == 0:
		result.problems.append("No powered engine at the first event.")
	elif design.bay == "vertical" and result.up_mps2 <= 0.0:
		result.problems.append("Initial thrust cannot lift this mass.")
	return result


# The deck and vacuum views consume the same event list. The budget
# owns the union of simultaneous drops. Resolve a child index lazily,
# scoped to this projection, and ignore previously detached branches.
static func _release(rows: Dictionary, root: int, children: Dictionary) -> Array:
	if children.is_empty():
		for id in rows:
			var parent: int = rows[id].r.parent
			if not children.has(parent):
				children[parent] = []
			children[parent].append(id)
	var pending := [root]
	for id in pending:
		if children.has(id):
			for child in children[id]:
				if rows.has(child):
					pending.append(child)
	return pending


static func _performance(rows: Dictionary, props: Dictionary, transforms: Dictionary, active: Dictionary,
		pressure_pa: float, density: float, gravity_mps2: float, step: int, departed: Dictionary) -> Dictionary:
	var result := {"thrust_n": 0.0, "twr": 0.0, "flow_kg_s": 0.0, "engines": 0, "burn_s": 0.0,
		"mass_kg": props.get("kg", 0.0), "up_mps2": -gravity_mps2, "dv_mps": 0.0, "problems": [],
		"torque_nm": Vector3.ZERO, "force_n": Vector3.ZERO}
	if gravity_mps2 == 0.0:
		result.twr = null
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
			# The player still sees the complete stack. If the only suitable
			# tank goes away, name its release instead of claiming it is absent.
			for feed in engine.missing:
				if engine.shortages[feed].cause == "missing" and departed.has(feed):
					var lost: Dictionary = departed[feed]
					engine.shortages[feed] = {"cause": "separated", "tank": lost.id,
						"reason": "%s #%d leaves at stage %d." % [Catalog.species_name(feed), lost.id, lost.stage],
						"remedy": "Keep a tank with this motor."}
			if row.r.stage == step:
				for feed in engine.missing:
					var fault: Dictionary = engine.shortages[feed]
					result.problems.append("%s #%d · %s %s" % [row.d.name, id, fault.reason, fault.remedy])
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
	if gravity_mps2 != 0.0:
		result.twr = result.force_n.y / (props.kg * gravity_mps2)
	result.up_mps2 = result.force_n.y / props.kg - gravity_mps2
	result.burn_s = burn
	result.dv_mps = result.force_n.length() / result.flow_kg_s * log(props.kg / (props.kg - consumed))
	return result
