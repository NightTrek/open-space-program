extends RefCounted
## Pure encounter search. The ephemeris and bounds belong to the caller.
## A sample gives the child's inertial position and velocity in its parent
## frame at an absolute epoch. A conic or integrated segment uses offsets.
const Coast = preload("res://core/projection/coast.gd")
const F = Coast.F
const EPS := Coast.Universal.EPS


# Shared chronological root search for the range and supplied ephemerides.
# The path callback is local to the arc. The target callback uses epoch_s.
class Sweep:
	var path: Callable
	var local: Callable
	var epoch_s: float
	var slack: float
	var split: bool

	func _init(trajectory: Callable, at: float, ephemeris: Callable, uncertainty_m: float, two_part := false) -> void:
		path = trajectory
		local = ephemeris
		epoch_s = at
		slack = uncertainty_m
		split = two_part

	func relative(t: float) -> Dictionary:
		var value: Variant = path.call(t)
		var peer: Variant = local.call(epoch_s, t) if split else local.call(epoch_s + t)
		for state in [value, peer]:
			if not state is Dictionary or not F.valid(state.get("position_m")) or not F.valid(state.get("velocity_mps")):
				return {}
		var p := F.add(value.position_m, peer.position_m, -1.0)
		var v := F.add(value.velocity_mps, peer.velocity_mps, -1.0)
		return {"p": p, "r": F.norm(p), "v": F.norm(v), "velocity": v, "slope": F.dot(p, v), "t": t}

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

	func _bisect(a: float, b: float, radius: float) -> float:
		while true:
			var t := _split(a, b)
			if t == a or t == b:
				return b
			var q := relative(t)
			if not q:
				return NAN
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

	# For relative position d and |d''| <= A the distance from the linear
	# interpolant is at most A dt²/8. Discarding a chord with greater
	# clearance is therefore safe for any orbital inclination or eccentricity.
	# Chronological subdivision retains short visits between exterior samples.
	func interval(start: float, end: float, limit: float, acceleration: float, clearance := false) -> float:
		var exterior := start
		var left := relative(start)
		if not left:
			return NAN
		if clearance and left.r <= limit + slack:
			return start
		var pending := [relative(end)]
		while pending:
			var right: Dictionary = pending.back()
			if not right:
				return NAN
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
					return _bisect(exterior, right.t, limit)
				var t: float = left.t + 0.5 * dt
				if not inbound and not outbound:
					if t > left.t and t < right.t and speed * dt > slack:
						pending.append(relative(t))
						continue
					if clearance:
						return left.t
			left = pending.pop_back()
			if left.r > limit:
				exterior = left.t
		return INF


static func _invalid(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason, "event": {}}


static func _valid(body: Dictionary) -> bool:
	for key in ["source", "destination"]:
		if not body.get(key) is String or not body[key]:
			return false
	for key in ["sphere_m", "near_m", "far_m", "acceleration_mps2", "uncertainty_m"]:
		if not F.number(body.get(key)) or body[key] < 0.0:
			return false
	return body.source != body.destination and body.sphere_m > 0.0 and body.near_m <= body.far_m


## Both positions and velocities are SI triples in the same inertial
## axes. Use the same μ that generated the parent-centred vessel conic.
## For a Keplerian child the conservative radial limits are a(1±e)
## and its acceleration never exceeds μ / [a(1-e)]². The supplied
## ephemeris can be any twice differentiable motion meeting its bounds.
## The caller bounds the child's parent-relative radius, acceleration
## magnitude and position uncertainty over the full interval. The sphere
## radius is fixed within that interval. Both interval endpoints belong
## to the search. An invalid ephemeris is distinct from a measured miss.
## When present, split_local(epoch_s, offset_s) replaces local(epoch_s)
## for every sample. This avoids rounding away sub-tick elapsed time.
static func scan(orbit: Coast, mu: float, epoch_s: float, first_s: float, last_s: float,
		body: Dictionary, local: Callable, split_local := Callable()) -> Dictionary:
	if not orbit or orbit.kind in ["", "Linear", "Grounded", "Firing"] or not is_finite(mu) or mu <= 0.0:
		return _invalid("Provide a gravitational coast in the parent frame.")
	if not is_finite(epoch_s + last_s) or not is_finite(first_s) or first_s < 0.0 or last_s < first_s:
		return _invalid("Invalid encounter interval.")
	var reader := split_local if split_local.is_valid() else local
	if not _valid(body) or not reader.is_valid():
		return _invalid("Incomplete moving-body bounds or ephemeris.")
	var miss := {"ok": true, "reason": "", "event": {}}
	# The chart uses zero to choose its default span. A closed physical
	# interval of zero length contains only its actual endpoint.
	var end := orbit.horizon(last_s) if last_s > 0.0 else 0.0
	var radius: float = body.sphere_m
	var slack: float = body.uncertainty_m + 32.0 * EPS * body.far_m
	var peri: float = orbit.radius_m + orbit.peri_m
	if end < first_s or peri > body.far_m + radius + slack \
			or (orbit.apo_m != null and orbit.radius_m + orbit.apo_m < body.near_m - radius - slack):
		return miss
	if orbit.solid:
		peri = maxf(peri, orbit.radius_m)
	if peri <= 0.0:
		# A zero-angular-momentum radius is concave up to contact.
		var left := orbit.at(first_s)
		var right := orbit.at(end)
		if left and right:
			peri = minf(F.norm(left.position_m), F.norm(right.position_m))
	if peri <= 0.0:
		return _invalid("The encounter interval includes a singular radius.")
	var acceleration: float = mu / (peri * peri) + body.acceleration_mps2
	var sweep := Sweep.new(orbit.at, epoch_s, reader, slack, split_local.is_valid())
	var point := sweep.relative(first_s)
	if not point:
		return _invalid("No state at the requested start.")
	var bound: float = point.v ** 2 + point.r * acceleration
	if not Sweep._entered(point, radius, slack, bound):
		if end == first_s:
			return miss
		var time := sweep.interval(first_s, end, radius, acceleration)
		if is_inf(time):
			return miss
		point = sweep.relative(time) if is_finite(time) else {}
		if not point:
			return _invalid("Missing or invalid state within the encounter.")
	var event := {"source": body.source, "destination": body.destination, "time_s": point.t,
		"epoch_s": epoch_s + point.t, "position_m": point.p, "velocity_mps": point.velocity}
	return {"ok": true, "reason": "", "event": event}
