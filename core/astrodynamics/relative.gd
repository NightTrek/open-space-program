extends RefCounted
## Compare the active body with an ephemeris ID or an independent craft.
## The two published ticks can differ by a fraction of a range step.
const Forecast = preload("res://core/astrodynamics/forecast.gd")
const CoOrbital = preload("res://core/astrodynamics/coorbital.gd")
const Powered = preload("res://core/astrodynamics/powered_pass.gd")
const Hermite = preload("res://core/astrodynamics/hermite.gd")
const Phase = preload("res://core/astrodynamics/phase_windows.gd")
const System = Forecast.System
const F = System.F
const ROUND_OFF := 64.0 * System.EPS


static func _reading(row: Dictionary, target: Variant, origin_s: float, endpoint := {}, details := false) -> Dictionary:
	if not row:
		return {}
	var p: Array = row.get("local_position_m", row.position_m)
	var u: Array = row.get("local_velocity_mps", row.velocity_mps)
	var peer := endpoint
	if target is String:
		peer = System.state(target, row.epoch_s, row.primary)
	elif target is Forecast and not peer:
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
	var result := {"time_s": row.time_s, "epoch_s": row.epoch_s, "primary": row.primary, "distance_m": r,
		"speed_mps": speed, "closure_mps": closure, "uncertainty_m": uncertainty, "interior": false}
	if details:
		result.relative = {"position_m": d, "velocity_mps": v, "uncertainty_mps": tolerance}
	return result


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


# Two circular paths in one plane reach the same bearing once per
# synodic period. At equal mean motion even two different planes have
# an exact solution: p·q = C + A cos(2nt) + B sin(2nt).
static func _circular(a: Dictionary, b: Dictionary, p: Array, q: Array, span_s: float) -> float:
	var alignment := F.dot(a.normal, b.normal)
	if F.norm(F.cross(a.normal, b.normal)) <= ROUND_OFF:
		var drift: float = a.rate - signf(alignment) * b.rate
		if absf(drift) * span_s <= ROUND_OFF:
			return INF
		var phase := atan2(F.dot(a.normal, F.cross(p, q)), F.dot(p, q))
		return fposmod(phase * signf(drift), TAU) / absf(drift)
	if absf(a.rate - b.rate) * span_s > ROUND_OFF:
		return NAN
	var u := F.cross(a.normal, p)
	var v := F.cross(b.normal, q)
	var x := F.dot(p, q) - F.dot(u, v)
	var y := F.dot(p, v) + F.dot(u, q)
	return fposmod(atan2(y, x), TAU) / (2.0 * a.rate)


static func _motion(leg: Dictionary) -> Dictionary:
	var c: Forecast.Coast = leg.coast
	if c.kind in ["Linear", "Firing"]:
		return {"coast": c, "start_s": leg.start_s, "duration_s": leg.duration_s,
			"primary": leg.primary, "polynomial": true}
	if c.kind == "Grounded" or not System.BODIES.has(leg.primary):
		return {}
	var radius := maxf(c.radius_m, c.peri_m + c.radius_m)
	var out := {"coast": c, "start_s": leg.start_s, "duration_s": leg.duration_s, "primary": leg.primary,
		"radius": radius, "mu": System.BODIES[leg.primary].mu,
		"normal": c.normal, "rate": TAU / c.period_s if c.kind == "Circular" else 0.0}
	if c.period_s != null and c.events.has("PE"):
		out.peri_s = leg.start_s + c.events.PE.time_s
	return out


static func _satellite(primary: String, target: String) -> Dictionary:
	if not System.BODIES.has(primary) or not System.BODIES.has(target):
		return {}
	var id := target if System.BODIES[target].parent == primary else primary
	if id == primary and System.BODIES[primary].parent != target:
		return {}
	var b: Dictionary = System.BODIES[id]
	return {"primary": primary, "satellite": target, "radius": b.orbit_m, "mu": System.BODIES[b.parent].mu,
		"normal": [-1.0, 0.0, 0.0], "rate": System.rate(id)}


# Forecast.at returns the outgoing state at a maneuver. The right edge
# of a smooth interval needs the incoming velocity for the derivative.
static func _edge(path: Forecast, target: Variant, a: Dictionary, b: Dictionary, t: float, details := false) -> Dictionary:
	var row: Dictionary = a.coast.at(clampf(t - a.start_s, 0.0, a.duration_s))
	if not row:
		return {}
	row.time_s = t
	row.epoch_s = path.world_s + t
	row.primary = a.primary
	var peer := {}
	if target is Forecast:
		var age: float = t - (target.world_s - path.world_s)
		peer = b.coast.at(clampf(age - b.start_s, 0.0, b.duration_s))
		if peer and a.primary != b.primary:
			peer = System.convert(peer.position_m, peer.velocity_mps, b.primary, a.primary, row.epoch_s)
	return _reading(row, target, path.world_s, peer, details)


# Search the physical interval, independent of how many line segments
# the chart drew. For g = |r|²/2, g' = r·v and g'' = |v|² + r·a.
# The same bound on |g''| proves monotonicity and gives a lower bound
# on g between two samples via the linear interpolation remainder.
static func _search(path: Forecast, target: Variant, a: Dictionary, b: Dictionary,
		first: float, last: float, previous: Dictionary, reduced := false) -> Dictionary:
	var left := _edge(path, target, a, b, first)
	var end := _edge(path, target, a, b, last)
	var best := _closer(previous, _closer(left, end))
	if not left or not end or last <= first:
		return best
	if a.rate and b.rate and not reduced:
		var origin := path.at(first)
		var other: Dictionary = System.state(target, origin.epoch_s, origin.primary) if target is String \
			else target.at(clampf(first - (target.world_s - path.world_s), 0.0, target.end_s), origin.primary)
		var t := _circular(a, b, origin.position_m, other.position_m, last - first)
		if not is_nan(t):
			if t > 0.0 and first + t < last:
				var nearest := read(path, target, first + t)
				nearest.interior = true
				best = _closer(best, nearest)
			return best
		var windows := Phase.new()
		var lag: float = target.world_s - path.world_s if target is Forecast else 0.0
		if windows.prepare(a, b, path.world_s, lag, first, last):
			var pair := windows.next()
			while pair:
				best = _search(path, target, a, b, maxf(first, pair[0]), minf(last, pair[1]), best, true)
				pair = windows.next()
			return best
	if a.coast.period_s == null and target is String:
		var exit_s: float = a.start_s + a.coast.crossing_time(b.radius + best.distance_m, true)
		if exit_s <= first:
			return best
		if exit_s < last:
			end = _edge(path, target, a, b, exit_s)
	var limit: float = a.mu / a.radius ** 2 + b.mu / b.radius ** 2
	var tidal: float = 2.0 * a.mu / minf(a.radius, b.radius) ** 3 if a.mu == b.mu else 0.0
	var rotating := CoOrbital.new()
	var shared := rotating.prepare(a, b)
	if shared and target is Forecast:
		var moments := rotating.symmetry(a, b, first, last, target.world_s - path.world_s)
		if moments:
			for t in moments:
				if first < t and t < last:
					var candidate := read(path, target, t)
					candidate.interior = true
					best = _closer(best, candidate)
			return best
	var precision: float = ROUND_OFF * (a.radius + b.radius)
	return _interval(path, target, left, end, best, limit, precision, tidal, rotating if shared else null)


static func _interval(path: Forecast, target: Variant, left: Dictionary, end: Dictionary, best: Dictionary,
		limit: float, precision := 0.0, tidal := 0.0, rotating: CoOrbital = null) -> Dictionary:
	var pending := [end]
	while pending:
		var right: Dictionary = pending.back()
		var dt: float = right.time_s - left.time_s
		var range_max := maxf(left.distance_m, right.distance_m)
		var acceleration := limit
		# When both objects orbit the same mass, |Δa| <= 2μ |Δr| / rmin³.
		# Enclose |Δr| by the chord plus the maximum bend a dt²/8.
		var feedback := tidal * dt * dt * 0.125
		if tidal and feedback < 1.0:
			acceleration = minf(acceleration, tidal * range_max / (1.0 - feedback))
		range_max += acceleration * dt * dt * 0.125
		var speed := minf(left.speed_mps, right.speed_mps) + acceleration * dt
		var change := speed * speed + acceleration * range_max
		if rotating:
			change = minf(change, rotating.curvature(maxf(left.distance_m, right.distance_m), dt))
		var slope := maxf(absf(left.distance_m * left.closure_mps), absf(right.distance_m * right.closure_mps))
		var lower: float = minf(left.distance_m, right.distance_m) ** 2 - 0.25 * dt * dt * change
		var floor_m := maxf(0.0, best.distance_m - best.uncertainty_m - precision)
		if slope <= dt * change and lower < floor_m * floor_m and floor_m > 0.0:
			var bracket: bool = left.closure_mps > 0.0 and right.closure_mps <= 0.0
			if bracket and not (best.interior and left.time_s < best.time_s and best.time_s <= right.time_s):
				best = _closer(best, _minimum(path, target, left.time_s, right.time_s))
			var minimum_speed := maxf(0.0, maxf(left.speed_mps, right.speed_mps) - acceleration * dt)
			var mid: float = left.time_s + dt * 0.5
			if minimum_speed ** 2 <= range_max * acceleration and mid > left.time_s and mid < right.time_s:
				var point := read(path, target, mid)
				if point:
					if point.closure_mps == 0.0:
						point.interior = true
						best = _closer(best, point)
					pending.append(point)
					continue
		left = pending.pop_back()
	return best


# Powered motion is smooth only between recording knots. In one frame
# two such motions have a cubic difference. For mixed motion use the
# segment's actual acceleration bound with the conic or ephemeris bound.
static func _mixed(path: Forecast, target: Variant, a: Dictionary, b: Dictionary,
		first: float, last: float, best: Dictionary) -> Dictionary:
	var lag: float = target.world_s - path.world_s if target is Forecast else 0.0
	var windows := Phase.new()
	if not windows.prepare(a, b, path.world_s, lag, first, last):
		return _piece(path, target, a, b, first, last, lag, best)
	var pair := windows.next()
	while pair:
		best = _piece(path, target, a, b, maxf(first, pair[0]), minf(last, pair[1]), lag, best)
		pair = windows.next()
	if best and first < best.time_s and best.time_s < last and best.closure_mps == 0.0:
		best.interior = true
	return best


static func _piece(path: Forecast, target: Variant, a: Dictionary, b: Dictionary,
		first: float, last: float, lag: float, best: Dictionary) -> Dictionary:
	var left := _edge(path, target, a, b, first, true)
	if not left:
		return best
	best = _closer(best, left)
	var blocks := Powered.intervals(a, b, lag, first, last, best.distance_m)
	for block in blocks:
		if block.end_s <= left.time_s:
			continue
		var right := _edge(path, target, a, b, block.end_s, true)
		if not right:
			break
		if block.polynomial:
			var duration: float = right.time_s - left.time_s
			for fraction in Hermite.stationary(left.relative, right.relative, duration):
				var t: float = left.time_s + fraction * duration
				var candidate := read(path, target, t)
				if candidate:
					candidate.interior = true
					best = _closer(best, candidate)
		else:
			best = _closer(best, right)
			var precision: float = ROUND_OFF * a.get("radius", 0.0)
			best = _interval(path, target, left, right, best, Powered.acceleration(block, left, right), precision)
		if right.time_s < last and right.closure_mps == 0.0:
			right.interior = true
		best = _closer(best, right)
		left = right
	best.erase("relative")
	return best


# Fallback for unregistered local frames or curves without a conic.
static func _sampled(path: Forecast, target: Variant, points: Array, first: float, last: float,
		best: Dictionary) -> Dictionary:
	var previous := {}
	for point in points:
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


## Closest pass on the displayed arcs.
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
		var a := _motion(path.legs[series.leg]) if series.has("leg") else {}
		var start := maxf(first, series.points.front().time_s)
		var finish := minf(last, series.points.back().time_s)
		if a and target is Forecast:
			var lag: float = target.world_s - path.world_s
			for leg in target.legs:
				var entry := maxf(start, lag + leg.start_s)
				var exit_s := minf(finish, lag + leg.finish_s)
				if exit_s < entry:
					continue
				var b := _motion(leg)
				if b and (a.get("polynomial", false) or b.get("polynomial", false) or leg.primary != series.primary):
					best = _mixed(path, target, a, b, entry, exit_s, best)
				elif b:
					best = _search(path, target, a, b, entry, exit_s, best)
				else:
					best = _sampled(path, target, series.points, entry, exit_s, best)
		elif a and target is String and System.BODIES.has(target):
			var b := {} if a.get("polynomial", false) else _satellite(series.primary, target)
			best = _search(path, target, a, b, start, finish, best) if b else \
				_mixed(path, target, a, {"primary": target}, start, finish, best)
		else:
			best = _sampled(path, target, series.points, start, finish, best)
	return best
