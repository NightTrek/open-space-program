extends RefCounted
## Detached projection for design estimates and flight instruments. Individual
## motor budgets describe running that motor alone. Only the aggregate usable
## mass accounts for sharing between different blends.
const Feed := preload("res://core/propellants/feed.gd")
const Mixtures := preload("res://core/propellants/mixtures.gd")


static func _add(target: Dictionary, values: Dictionary) -> void:
	for key in values:
		target[key] = target.get(key, 0.0) + values[key]


static func _stores(rows: Dictionary, out: Dictionary) -> Dictionary:
	var pools := {}
	for a in rows.values():
		if a.d.fuel_kg <= 0.0:
			continue
		var stock := Mixtures.components(a.d.propellant, a.r.fuel_kg)
		var loaded := Mixtures.components(a.d.propellant, a.r.fill * a.d.fuel_kg)
		_add(out.contents_kg, stock)
		_add(out.loaded_kg, loaded)
		out.tanks[a.r.id] = {"name": a.d.name, "region": a.region, "enabled": a.r.enabled,
			"contents_kg": stock, "loaded_kg": loaded, "capacity_kg": a.d.fuel_kg, "profile": a.d.propellant}
		if not a.r.enabled:
			continue
		if not pools.has(a.pool):
			pools[a.pool] = {"stock": 0.0, "loaded": 0.0, "tanks": []}
		pools[a.pool].stock += a.r.fuel_kg
		pools[a.pool].loaded += a.r.fill * a.d.fuel_kg
		pools[a.pool].tanks.append(a.r.id)
	return pools


# Round-off in sequential proportional draws should not turn a matched pair
# into a single warning. This tie is for the display only, never for a debit.
static func _tied(a: float, b: float) -> bool:
	return absf(a - b) <= 1e-10 * maxf(a, b)


static func _engine(a: Dictionary, pools: Dictionary) -> Dictionary:
	var e: Dictionary = a.d.engine
	var feeds: Dictionary = e.get("feeds", {a.d.propellant: 1.0})
	var info := {"name": a.d.name, "region": a.region, "stage": a.r.stage,
		"enabled": a.r.enabled, "lit": a.r.lit, "profile": a.d.propellant,
		"mixture": e.get("mixture", feeds).duplicate(), "separate": e.has("feeds"),
		"available_kg": INF, "limiting": [], "missing": [], "stock_kg": {}, "loaded_kg": {},
		"tanks": [], "thrust_n": 0.0, "flow_kg_s": {}, "rated_kg_s": 0.0}
	var budgets := {}
	for feed in feeds:
		var source: Dictionary = pools.get(str(a.region) + "/" + feed, {})
		var kg: float = source.get("stock", 0.0)
		_add(info.stock_kg, Mixtures.components(feed, kg))
		_add(info.loaded_kg, Mixtures.components(feed, source.get("loaded", 0.0)))
		info.tanks.append_array(source.get("tanks", []))
		if kg == 0.0:
			info.missing.append(feed)
		budgets[feed] = kg / feeds[feed]
		info.available_kg = minf(info.available_kg, budgets[feed])
	for feed in budgets:
		if _tied(budgets[feed], info.available_kg):
			info.limiting.append(feed)
	return info


static func project(rows: Dictionary, groups: Dictionary) -> Dictionary:
	var out := {"contents_kg": {}, "loaded_kg": {}, "flow_kg_s": {}, "missing": [], "engines": {},
		"tanks": {}, "usable_kg": 0.0, "cutoff_s": Feed.first_cutoff(groups), "limiting": []}
	var pools := _stores(rows, out)
	for a in rows.values():
		if not a.d.engine.is_empty():
			var info := _engine(a, pools)
			out.engines[a.r.id] = info
			if a.r.enabled and a.r.lit:
				for feed in info.missing:
					if feed not in out.missing:
						out.missing.append(feed)
	for g in groups.values():
		if g.stock <= 0.0 or g.motors.is_empty():
			continue
		out.usable_kg += g.stock
		var flow := 0.0
		for motor in g.motors:
			var a: Dictionary = motor.a
			var e: Dictionary = a.d.engine
			var info: Dictionary = out.engines[a.r.id]
			var q: float = a.r.spool if e.get("spool_s", 0.0) > 0 else motor.target
			var factor := Mixtures.flow_factor(q, e.get("part_load_loss", 0.0))
			info.rated_kg_s = motor.perf.flow_kg_s
			info.flow_kg_s = Mixtures.components(a.d.propellant, motor.perf.flow_kg_s * factor)
			info.thrust_n = motor.perf.thrust_n * q
			_add(out.flow_kg_s, info.flow_kg_s)
			flow += motor.perf.flow_kg_s
		if g.has("lines"):
			for line in g.lines:
				if _tied(line.stock / line.flow_kg_s, out.cutoff_s) and line.species not in out.limiting:
					out.limiting.append(line.species)
		elif _tied(g.stock / flow, out.cutoff_s):
			var prop: String = g.motors[0].a.d.propellant
			if prop not in out.limiting:
				out.limiting.append(prop)
	return out
