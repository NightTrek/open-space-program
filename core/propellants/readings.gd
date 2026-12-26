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
			"remaining_kg": a.r.fuel_kg, "contents_kg": stock, "loaded_kg": loaded, "capacity_kg": a.d.fuel_kg, "profile": a.d.propellant}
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


# A pack may contain oxygen but never exports its oxidizer separately. Keep
# the first stable example of each cause so the inspector can name a part.
static func _shortage(a: Dictionary, feed: String, tanks: Dictionary) -> Dictionary:
	var examples := {}
	var label := Mixtures.species_name(feed)
	for id in tanks:
		var tank: Dictionary = tanks[id]
		var cause: String
		if tank.profile != feed:
			if tank.contents_kg.get(feed, 0.0) <= 0.0:
				continue
			cause = "sealed"
		elif tank.remaining_kg == 0.0:
			cause = "empty"
		elif tank.region != a.region:
			cause = "isolated"
		elif not tank.enabled:
			cause = "closed"
		else:
			continue
		if not examples.has(cause):
			examples[cause] = id
	for cause in ["closed", "isolated", "empty", "sealed"]:
		if not examples.has(cause):
			continue
		var id: int = examples[cause]
		var reason := "%s #%d %s." % [label, id, cause]
		var remedy: String
		match cause:
			"closed": remedy = "Enable the tank in Adjust."
			"isolated": remedy = "Move the tank across the collar."
			"empty": remedy = "Increase its fill in Adjust."
			"sealed":
				reason = "%s sealed in pack #%d." % [label, id]
				remedy = "Add a separate tank."
		return {"cause": cause, "tank": id, "reason": reason, "remedy": remedy}
	return {"cause": "missing", "tank": 0, "reason": "Missing %s." % label,
		"remedy": "Add a matching tank."}


static func _engine(a: Dictionary, pools: Dictionary, tanks: Dictionary) -> Dictionary:
	var e: Dictionary = a.d.engine
	var feeds: Dictionary = e.get("feeds", {a.d.propellant: 1.0})
	var info := {"name": a.d.name, "region": a.region, "stage": a.r.stage,
		"enabled": a.r.enabled, "lit": a.r.lit, "profile": a.d.propellant,
		"mixture": e.get("mixture", feeds).duplicate(), "separate": e.has("feeds"),
		"available_kg": INF, "limiting": [], "missing": [], "shortages": {}, "balance": {},
		"stock_kg": {}, "loaded_kg": {},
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
			info.shortages[feed] = _shortage(a, feed, tanks)
		budgets[feed] = kg / feeds[feed]
		info.available_kg = minf(info.available_kg, budgets[feed])
	for feed in budgets:
		if _tied(budgets[feed], info.available_kg):
			info.limiting.append(feed)
	# A fill suggestion is local to this motor. Only the stage projection
	# can assign residual mass when other engines share the same oxygen.
	if info.separate and feeds.size() == 2 and info.missing.is_empty() and info.limiting.size() == 1:
		var need: String = info.limiting.front()
		var surplus: String = feeds.keys()[1] if feeds.keys()[0] == need else feeds.keys()[0]
		var gap: float = budgets[surplus] - budgets[need]
		info.balance = {"need": need, "add_kg": gap * feeds[need],
			"surplus": surplus, "left_kg": gap * feeds[surplus]}
	return info


static func project(rows: Dictionary, groups: Dictionary) -> Dictionary:
	var out := {"contents_kg": {}, "loaded_kg": {}, "flow_kg_s": {}, "missing": [], "engines": {},
		"tanks": {}, "usable_kg": 0.0, "cutoff_s": Feed.first_cutoff(groups), "limiting": []}
	var pools := _stores(rows, out)
	for a in rows.values():
		if not a.d.engine.is_empty():
			var info := _engine(a, pools, out.tanks)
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
