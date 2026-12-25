extends RefCounted
## Earliest change of gravitational primary on an unpowered 3D conic.
## Input p,v are local to primary at absolute range epoch_s. Output p,v
## belong to the destination at the event itself. No craft state is mutated.
const System = preload("res://core/astrodynamics/system.gd")
const Repetition = preload("res://core/astrodynamics/repetition.gd")
const Coast = preload("res://core/projection/coast.gd")
const F = System.F
const BODIES := System.BODIES


static func _event(p: Array, v: Array, source: String, destination: String, start: float, t: float) -> Dictionary:
	var result := System.convert(p, v, source, destination, start + t)
	if result:
		result.merge({"source": source, "destination": destination, "epoch_s": start + t, "time_s": t})
	return result


static func arc(p: Array, v: Array, primary: String, epoch_s: float) -> Coast:
	var c := Coast.new()
	var env := System.environment(primary)
	if not env or not c.read({"position_m": p, "velocity_mps": v, "environment": env, "elapsed_s": epoch_s}):
		return null
	return c


static func after(event: Dictionary, seconds: float) -> Dictionary:
	if not is_finite(seconds) or seconds < 0.0 or not event.has_all(["position_m", "velocity_mps", "destination", "epoch_s"]):
		return {}
	var c := arc(event.position_m, event.velocity_mps, event.destination, event.epoch_s)
	return c.at(seconds) if c else {}


static func first(p: Array, v: Array, primary: String, epoch_s: float, span_s: float) -> Dictionary:
	if not is_finite(span_s + epoch_s) or span_s < 0.0:
		return {}
	var destination := System.destination(p, v, primary, epoch_s)
	if not destination:
		return {}
	if destination != primary:
		return _event(p, v, primary, destination, epoch_s, 0.0)
	if span_s == 0.0 or not _reachable(p, v, primary, span_s):
		return {}
	var c := arc(p, v, primary, epoch_s)
	return next(c, primary, epoch_s, span_s) if c else {}


# A small advance in low orbit normally cannot reach any influence edge.
# Bound travel by energy conservation at the surface and, when bound, the
# apocentre. The common case then needs no conic, samples or root solve.
static func _reachable(p: Array, v: Array, primary: String, span_s: float) -> bool:
	var b: Dictionary = BODIES[primary]
	var r := F.norm(p)
	if r <= 0.0:
		return false
	var alpha: float = 2.0 / r - F.dot(v, v) / b.mu
	var reach := span_s * sqrt(maxf(0.0, b.mu * (2.0 / b.radius_m - alpha)))
	var far := r + reach
	if alpha * r > 8.0 * System.EPS:
		# 2a also bounds the apocentre of a radial orbit.
		far = minf(far, 2.0 / alpha)
	if far >= System.sphere(primary):
		return true
	for id in BODIES:
		if BODIES[id].parent == primary:
			var radius: float = BODIES[id].orbit_m
			var edge := System.sphere(id)
			if far >= radius - edge and r - reach <= radius + edge:
				return true
	return false


static func next(c: Coast, primary: String, epoch_s: float, span_s: float) -> Dictionary:
	if c.kind in ["", "Grounded", "Linear"] or not BODIES.has(primary) or span_s <= 0:
		return {}
	var end := c.horizon(span_s)
	var hit := INF
	var target := ""
	var parent: String = BODIES[primary].parent
	if parent and (c.apo_m == null or c.apo_m + c.radius_m > System.sphere(primary) + System.uncertainty(primary)):
		var exit_s := c.crossing_time(System.sphere(primary), true)
		if exit_s <= end:
			hit = exit_s
			target = parent
	for id in BODIES:
		if BODIES[id].parent != primary:
			continue
		var limit := System.sphere(id)
		var r: float = BODIES[id].orbit_m
		var slack := System.uncertainty(id)
		if c.peri_m + c.radius_m >= r + limit - slack or (c.apo_m != null and c.apo_m + c.radius_m <= r - limit + slack):
			continue
		var enter := _sweep(c, id, epoch_s, minf(end, hit))
		if enter < hit:
			hit = enter
			target = id
	if not target:
		return {}
	var row := c.at(hit)
	return _event(row.position_m, row.velocity_mps, primary, target, epoch_s, hit)


static func _relative(c: Coast, id: String, epoch_s: float, t: float) -> Dictionary:
	var value := c.at(t)
	var peer := System.local(id, epoch_s + t)
	var p := F.add(value.position_m, peer.position_m, -1.0)
	var v := F.add(value.velocity_mps, peer.velocity_mps, -1.0)
	return {"p": p, "r": F.norm(p), "v": F.norm(v), "slope": F.dot(p, v), "t": t}


# At stellar distances subtraction of two positions can invert the last
# few bits of the separation error. Align each bisection to the coarsest
# dyadic grid inside the bracket. Independent coast spans then sample
# the same last bits of time on their way to the ingress root.
static func _split(a: float, b: float) -> float:
	var middle := a + (b - a) * 0.5
	if middle == a or middle == b:
		return b
	var step := 2.0 * pow(2.0, floorf(log(b - a) / log(2.0)))
	while step > 0.0 and is_finite(step):
		var grid := (floorf(a / step) + 1.0) * step
		if grid <= a:
			break
		if grid < b:
			return grid
		step *= 0.5
	return middle


static func _bisect(c: Coast, id: String, epoch_s: float, a: float, b: float, radius: float) -> float:
	while true:
		var t := _split(a, b)
		if t == a or t == b:
			return b
		var q := _relative(c, id, epoch_s, t)
		if q.r <= radius:
			b = t
		else:
			a = t
	return b


# A tangency can produce a few roundoff samples just inside the sphere.
# For an endpoint in this band, require enough inward motion to cross
# it before r·v could vanish. With |d(r·v)/dt| <= bound the remaining
# drop in squared distance is at least (r·v)² / bound.
static func _entered(point: Dictionary, radius: float, slack: float, bound: float) -> bool:
	if point.r > radius:
		return false
	if point.r < radius - slack:
		return true
	return point.slope < 0.0 and point.slope * point.slope > 4.0 * radius * slack * bound


# Bound the separation of two curving paths from their relative chord by
# max(|a|) * dt²/8. This rejects distant intervals even for fast passages
# whose *two endpoints* are outside the sphere. Intervals are visited in
# chronological order. Refine the first strictly inbound bracket only.
static func _sweep(c: Coast, id: String, epoch_s: float, end: float) -> float:
	if end <= 0.0:
		return INF
	var b: Dictionary = BODIES[id]
	var limit := System.sphere(id)
	var slack := System.uncertainty(id)
	var peri := maxf(c.radius_m, c.peri_m + c.radius_m)
	var acceleration: float = BODIES[b.parent].mu * (1.0 / (peri * peri) + 1.0 / (b.orbit_m * b.orbit_m))
	if c.kind == "Circular" and absf(c.normal[1]) + absf(c.normal[2]) <= 32.0 * System.EPS:
		# A coplanar circular track may take many turns to overtake a
		# moon. Solve the relative phase at first ingress directly.
		var r := F.norm(c.initial.position_m)
		var residual: float = limit * limit - (r - b.orbit_m) ** 2
		var drift: float = -signf(c.normal[0]) * TAU / c.period_s - System.rate(id)
		if residual <= 0.0 or absf(drift) <= 32.0 * System.EPS * System.rate(id):
			return INF
		var angle := 2.0 * asin(sqrt(residual / (4.0 * r * b.orbit_m)))
		var craft := atan2(-c.initial.position_m[2], c.initial.position_m[1])
		var moon: Array = System.local(id, epoch_s).position_m
		var separation := signf(drift) * (atan2(-moon[2], moon[1]) - craft)
		var delay := fposmod(separation - angle, TAU) / absf(drift)
		return delay if delay <= end else INF
	if c.period_s != null and end > c.period_s:
		if not Repetition.reachable(c, id):
			return INF
		var block := Repetition.envelope(c, id, epoch_s, end)
		if block and is_inf(_interval(c, id, epoch_s, 0.0, block.span_s, limit + block.margin_m, acceleration, true)):
			return INF
	# Truncate a single visit to the outer radial envelope. This also
	# covers a near-parabolic ellipse whose return lies beyond the horizon.
	var start := 0.0
	var outer: float = b.orbit_m + limit + slack
	if c.apo_m == null or c.apo_m + c.radius_m > outer:
		var inbound := c.crossing_time(outer, false)
		if F.norm(c.initial.position_m) > outer or inbound == 0.0:
			start = inbound
			inbound = start + c.period_s if c.period_s != null else INF
		if end <= inbound:
			end = minf(end, c.crossing_time(outer, true))
		if start >= end:
			return INF
	return _interval(c, id, epoch_s, start, end, limit, acceleration)


static func _interval(c: Coast, id: String, epoch_s: float, start: float, end: float,
		limit: float, acceleration: float, clearance := false) -> float:
	var slack := System.uncertainty(id)
	var exterior := start
	var left := _relative(c, id, epoch_s, start)
	if clearance and left.r <= limit + slack:
		return start
	var pending := [_relative(c, id, epoch_s, end)]
	while pending:
		var right: Dictionary = pending.back()
		var dt: float = right.t - left.t
		var chord := F.add(right.p, left.p, -1.0)
		var length2 := F.dot(chord, chord)
		var u := clampf(-F.dot(chord, left.p) / length2, 0.0, 1.0) if length2 else 0.0
		var miss := F.norm(F.add(left.p, chord, u))
		var bend := acceleration * dt * dt * 0.125
		if miss - bend <= limit + slack:
			if clearance and right.r <= limit + slack:
				return right.t
			# Bound d(r·v)/dt = |v|² + r·a on this interval. If its
			# integral cannot reverse the sign, the radius is monotone.
			var speed := minf(left.v, right.v) + acceleration * dt
			var bound := speed * speed + (maxf(left.r, right.r) + bend) * acceleration
			var slope_change := dt * bound
			var inbound: bool = minf(left.slope, right.slope) < -slope_change
			var outbound: bool = maxf(left.slope, right.slope) > slope_change
			if inbound and _entered(right, limit, slack, bound):
				return _bisect(c, id, epoch_s, exterior, right.t, limit)
			var t: float = left.t + 0.5 * dt
			if not inbound and not outbound:
				if t > left.t and t < right.t and speed * dt > slack:
					pending.append(_relative(c, id, epoch_s, t))
					continue
				if clearance:
					return left.t
		left = pending.pop_back()
		if left.r > limit:
			exterior = left.t
	return INF
