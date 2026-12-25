extends RefCounted
## Compare the active body with an ephemeris ID or an independent craft.
## The two published ticks can differ by a fraction of a range step.
const Forecast = preload("res://core/astrodynamics/forecast.gd")
const System = Forecast.System
const F = System.F
const ROUND_OFF := 64.0 * System.EPS


static func _reading(row: Dictionary, target: Variant, origin_s: float) -> Dictionary:
	if not row:
		return {}
	var p: Array = row.get("local_position_m", row.position_m)
	var u: Array = row.get("local_velocity_mps", row.velocity_mps)
	var peer := {}
	if target is String:
		peer = System.state(target, row.epoch_s, row.primary)
	elif target is Forecast:
		var lag: float = target.world_s - origin_s
		if row.time_s < lag or row.time_s > lag + target.end_s:
			return {}
		peer = target.at(clampf(row.time_s - lag, 0.0, target.end_s), row.primary)
	if not peer:
		return {}
	var d := F.add(peer.position_m, p, -1.0)
	var v := F.add(peer.velocity_mps, u, -1.0)
	var r := F.norm(d)
	var speed := F.norm(v)
	var closure := -F.dot(d, v) / r if r else 0.0
	# Bound cancellation in the subtractions and dot product. With
	# constant separation there is no isolated closest approach.
	var uncertainty := ROUND_OFF * (F.norm(peer.position_m) + F.norm(p))
	var tolerance := ROUND_OFF * (F.norm(peer.velocity_mps) + F.norm(u))
	if absf(closure) * r <= uncertainty * speed + tolerance * r:
		closure = 0.0
	return {"time_s": row.time_s, "epoch_s": row.epoch_s, "primary": row.primary, "distance_m": r,
		"speed_mps": speed, "closure_mps": closure, "uncertainty_m": uncertainty, "interior": false}


static func read(path: Forecast, target: Variant, seconds: float) -> Dictionary:
	return _reading(path.at(seconds), target, path.world_s)


static func _minimum(path: Forecast, target: Variant, a: float, b: float) -> Dictionary:
	var best := {}
	while true:
		var t := a + (b - a) * 0.5
		if t == a or t == b:
			break
		best = read(path, target, t)
		if not best or best.closure_mps == 0.0:
			break
		if best.closure_mps > 0.0:
			a = t
		else:
			b = t
	if best:
		best.interior = true
	return best


static func _closer(best: Dictionary, candidate: Dictionary) -> Dictionary:
	if not candidate:
		return best
	if not best or candidate.distance_m < best.distance_m - candidate.uncertainty_m - best.uncertainty_m:
		return candidate
	return best


# When the target is itself a primary, the only interior minimum on
# an unpowered conic is its periapsis. This also handles circular paths
# without numerical sign changes masquerading as an encounter.
static func _primary(path: Forecast, series: Dictionary) -> Dictionary:
	var leg: Dictionary = path.legs[series.leg]
	var first: float = series.points.front().time_s
	var last := minf(path.end_s, series.points.back().time_s)
	var best := _closer(read(path, series.primary, first), read(path, series.primary, last))
	if leg.coast.events.has("PE"):
		var t: float = leg.start_s + leg.coast.events.PE.time_s
		if series.lap:
			t += series.lap * leg.coast.period_s
		if first < t and t < last:
			var low := read(path, series.primary, t)
			low.interior = true
			best = _closer(best, low)
	return best


# Any point in a different patch must be outside this inner radius.
# For Vela the first reachable boundary is Skein's nearest limb of
# influence. For Orra it is the outer edge of the planet's own sphere.
static func _inside(id: String) -> float:
	var distance := System.sphere(id)
	for child in System.BODIES:
		var b: Dictionary = System.BODIES[child]
		if b.parent == id:
			distance = minf(distance, b.orbit_m - System.sphere(child))
	return distance


## Closest pass on the displayed arcs. Samples only identify brackets.
## Re-evaluate the exact physical trajectories to locate the zero of r·v.
## A minimum at an arc endpoint is a range reading, not a proven flyby.
static func closest(path: Forecast, target: Variant, curves: Array) -> Dictionary:
	var first := 0.0
	var last := path.end_s
	if target is Forecast:
		var lag: float = target.world_s - path.world_s
		first = maxf(first, lag)
		last = minf(last, lag + target.end_s)
	if last < first:
		return {}
	var best := {}
	var remaining := []
	for series in curves:
		if series.points and target is String and target == series.primary and series.has("leg") \
				and path.legs[series.leg].coast.kind != "Firing":
			best = _closer(best, _primary(path, series))
		else:
			remaining.append(series)
	var inner := _inside(target) if target is String and System.BODIES.has(target) else 0.0
	for series in remaining:
		if best and best.distance_m < inner and series.primary != target:
			continue
		if not series.points or series.points.front().time_s > last or series.points.back().time_s < first:
			continue
		var previous := {}
		for point in series.points:
			# Include the exact limits of the common time interval, even
			# for a peer that lands before the second display sample.
			var t := clampf(point.time_s, first, last)
			if previous and t <= previous.time_s:
				continue
			var local: bool = t == point.time_s and (point.primary == point.frame or point.has("local_position_m"))
			var now := _reading(point, target, path.world_s) if local else read(path, target, t)
			if not now:
				previous = {}
				continue
			if previous and previous.closure_mps > 0.0 and now.closure_mps <= 0.0:
				best = _closer(best, _minimum(path, target, previous.time_s, now.time_s))
			if not previous:
				best = _closer(best, now)
			previous = now
		best = _closer(best, previous)
	return best
