extends RefCounted
## Simultaneous demands in one connected region. The caller owns the stores.
## Every line points at the same live tank records used by the mass solver.
const Mixtures := preload("res://core/propellants/mixtures.gd")


# A motor missing any component cannot reserve the others. Combine the active
# requests for each species before finding a cutoff, independent of motor order.
static func couple(groups: Dictionary, region: int, candidates: Array) -> void:
	var prefix := str(region) + "/"
	var lines := {}
	var active := []
	var blocked := []
	for motor in candidates:
		var feeds: Dictionary = motor.a.d.engine.feeds
		var ready := true
		for species in feeds:
			if not groups.has(prefix + species):
				ready = false
				break
		if not ready:
			blocked.append(motor)
			continue
		active.append(motor)
		for species in feeds:
			if not lines.has(species):
				var source: Dictionary = groups[prefix + species]
				lines[species] = {"stock": source.stock, "tanks": source.tanks, "requests": [],
					"flow_kg_s": 0.0, "species": species}
			var rate: float = feeds[species] * motor.perf.flow_kg_s
			lines[species].requests.append({"motor": motor, "rate": rate})
			lines[species].flow_kg_s += rate
	if blocked:
		groups[prefix + "missing"] = {"motors": blocked, "stock": 0.0, "tanks": []}
	if active:
		for species in lines:
			groups.erase(prefix + species)
		groups[prefix + "separate"] = {"motors": active, "lines": lines.values(),
			"stock": _usable(lines, active), "tanks": []}


# Rated usable mass for a maneuver preview. When two different blends draw
# from one line, keep running the others after the first mixture runs out.
# The live integrator resolves the actual transient in draw() instead.
static func _usable(lines: Dictionary, active: Array) -> float:
	var first: Dictionary = active[0].a.d.engine.feeds
	if lines.size() == first.size() and active.all(func(m): return m.a.d.engine.feeds == first):
		var capacity := INF
		for species in first:
			capacity = minf(capacity, lines[species].stock / first[species])
		return capacity
	var stock := {}
	for species in lines:
		stock[species] = lines[species].stock
	var kg := 0.0
	while active:
		var rates := {}
		for motor in active:
			var feeds: Dictionary = motor.a.d.engine.feeds
			for species in feeds:
				rates[species] = rates.get(species, 0.0) + feeds[species] * motor.perf.flow_kg_s
		var limiting: String = rates.keys()[0]
		var cutoff := INF
		for species in rates:
			var seconds: float = stock[species] / rates[species]
			if seconds < cutoff:
				cutoff = seconds
				limiting = species
		for species in rates:
			var consumed := minf(stock[species], rates[species] * cutoff)
			kg += consumed
			stock[species] -= consumed
		active = active.filter(func(m): return not m.a.d.engine.feeds.has(limiting))
	return kg


static func demand_kg(line: Dictionary, dt: float) -> float:
	var kg := 0.0
	for request in line.requests:
		kg += request.rate * Mixtures.flow_seconds(request.motor, dt)
	return kg


# Consume before updating a single spool. This preserves the same start-of-
# interval solution in the duration search and in every tank debit.
static func draw(lines: Array, dt: float, out: Dictionary) -> void:
	for line in lines:
		var spent := minf(line.stock, demand_kg(line, dt))
		var left: float = line.stock - spent
		for tank in line.tanks:
			tank.fuel_kg *= left / line.stock
		out.used += spent
		if left == 0.0:
			out.depleted = true


# Editor and instruments use the steady, full-command time to first depletion.
# Other feeds may continue after this event in flight.
static func first_cutoff(groups: Dictionary) -> float:
	var seconds := INF
	for group in groups.values():
		if group.stock <= 0.0 or group.motors.is_empty():
			continue
		if group.has("lines"):
			for line in group.lines:
				seconds = minf(seconds, line.stock / line.flow_kg_s)
		else:
			var rate := 0.0
			for m in group.motors:
				rate += m.perf.flow_kg_s
			seconds = minf(seconds, group.stock / rate)
	return seconds if is_finite(seconds) else 0.0
