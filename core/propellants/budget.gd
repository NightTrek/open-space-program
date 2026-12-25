extends RefCounted
## A stage ends when all of its viable feeds run dry. Keep each release and
## active outlet on a private copy of the resolved assembly. No time steps,
## command changes or second set of persistent tank balances are involved.
const Mixtures := preload("res://core/propellants/mixtures.gd")


# Both the deck inspection and the vacuum projection follow this schedule.
# The current group includes ignited motors even during coasts. An already
# released collar can be the root of a different craft, never another event.
static func sequence(rows: Dictionary, children: Callable) -> Array:
	var pending := {}
	var current := -1
	for a in rows.values():
		if not a.r.enabled:
			continue
		var motor: bool = not a.d.engine.is_empty()
		var collar: bool = a.d.specs.has("release_ns") and a.r.parent != 0 and not a.r.released
		if motor and a.r.lit:
			current = maxi(current, a.r.stage)
		elif motor or collar:
			if not pending.has(a.r.stage):
				pending[a.r.stage] = []
			pending[a.r.stage].append(a.r.id)
	var steps := pending.keys()
	steps.sort()
	var result := []
	if current >= 0:
		result.append({"index": current, "current": true, "ignite": [], "drop": {}})
	var remaining := rows.duplicate()
	for index in steps:
		var event := {"index": index, "current": false, "ignite": [], "drop": {}}
		for id in pending[index]:
			if not remaining.has(id):
				continue
			if remaining[id].d.specs.has("release_ns"):
				for part in children.call(remaining, id):
					event.drop[part] = true
			else:
				event.ignite.append(id)
		for id in event.drop:
			remaining.erase(id)
			event.ignite.erase(id)
		if event.ignite or event.drop:
			result.append(event)
	return result


static func _add_amount(totals: Dictionary, profile: String, kg: float) -> void:
	if kg <= 0.0:
		return
	var stock := Mixtures.components(profile, kg)
	for species in stock:
		totals[species] = totals.get(species, 0.0) + stock[species]


# A tank left behind is charged exactly once, at the end of the last stage
# carrying it. A later stage's supply never appears as lower-stage waste.
static func _residual(stage: Dictionary, a: Dictionary) -> void:
	stage.trapped_kg += a.r.fuel_kg
	_add_amount(stage.residual_kg, a.d.propellant, a.r.fuel_kg)


static func _burn(stage: Dictionary, rows: Dictionary, interval: Callable) -> void:
	var initial := {}
	for a in rows.values():
		if a.r.fuel_kg > 0.0:
			initial[a.r.id] = a.r.fuel_kg
		stage.mass_kg += a.d.dry_kg + a.r.fuel_kg
		if a.r.lit and a.r.enabled:
			if stage.current or a.r.stage == stage.index:
				stage.motors[a.r.id] = a.d.name
			a.r.spool = 1.0
	if stage.motors.is_empty():
		return
	var mass: float = stage.mass_kg
	var delta := [0.0, 0.0, 0.0]
	while true:
		var burn: Dictionary = interval.call(rows)
		if burn.is_empty():
			break
		# Hold the attitude for this event. Accumulate *vectors*, including
		# after a shared feed cuts out and the resultant changes direction.
		var after: float = mass - burn.used
		var scale: float = log(mass / after) / burn.flow
		for i in 3:
			delta[i] += burn.body[i] * scale
		stage.usable_kg += burn.used
		stage.burn_s += burn.seconds
		mass = after
	for id in initial:
		var tank: Dictionary = rows[id]
		_add_amount(stage.consumed_kg, tank.d.propellant, initial[id] - tank.r.fuel_kg)
	stage.dv_mps = sqrt(delta[0] * delta[0] + delta[1] * delta[1] + delta[2] * delta[2])


static func project(source: Dictionary, events: Array, interval: Callable) -> Dictionary:
	var result := {"dv_mps": 0.0, "usable_kg": 0.0, "trapped_kg": 0.0, "stages": []}
	var rows := {}
	for id in source:
		var a: Dictionary = source[id]
		# The solver writes only scalar fields in r. Geometry and catalogue
		# definitions are read-only and can be shared.
		rows[id] = a.duplicate()
		rows[id].r = a.r.duplicate()
	for event in events:
		var stage := {"index": event.index, "current": event.current, "motors": {},
			"mass_kg": 0.0, "usable_kg": 0.0, "trapped_kg": 0.0,
			"consumed_kg": {}, "residual_kg": {},
			"burn_s": 0.0, "dv_mps": 0.0}
		for id in event.drop:
			_residual(result.stages.back() if result.stages else stage, rows[id])
			rows.erase(id)
		for id in event.ignite:
			rows[id].r.lit = true
		_burn(stage, rows, interval)
		result.stages.append(stage)
		result.dv_mps += stage.dv_mps
		result.usable_kg += stage.usable_kg
	for a in rows.values():
		if result.stages:
			_residual(result.stages.back(), a)
		else:
			result.trapped_kg += a.r.fuel_kg
	for stage in result.stages:
		result.trapped_kg += stage.trapped_kg
	return result
