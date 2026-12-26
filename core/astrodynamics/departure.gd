extends RefCounted
## Inverse finite-sphere escape in body-centred, nonrotating axes.
## Solve for the launch velocity that leads to a given *velocity* on
## the sphere. No departure longitude, parking plane or hyperbola assumed.
const Transfer = preload("res://core/astrodynamics/moving_transfer.gd")
const F = Transfer.F
const G = Transfer.Aim.G
const EPS := Transfer.Aim.EPS


# In the plane of the launch position p and desired terminal velocity w,
# let s = |h|/(R|w|) and c = p_hat · w_hat. Conservation of the eccentricity
# vector, dotted with p_hat, gives a s² + b s - 1 + c sqrt(1-s²) = 0.
# Use the half squared chord for 1-c near a radial escape.
static func _value(s: float, a: float, b: float, c: float, gap: float) -> float:
	var cosine := sqrt((1.0 - s) * (1.0 + s))
	return s * ((a - c / (1.0 + cosine)) * s + b) - gap


static func _root(left: float, right: float, a: float, b: float, c: float, gap: float) -> float:
	# Negative at left and positive at right, regardless of orientation.
	while true:
		var s := 0.5 * (left + right)
		if s == left or s == right:
			return s
		if _value(s, a, b, c, gap) < 0.0:
			left = s
		else:
			right = s
	return NAN


static func _roots(a: float, b: float, c: float, gap: float) -> Array:
	var end := _value(1.0, a, b, c, gap)
	if end > 0.0:
		return [_root(0.0, 1.0, a, b, c, gap)]
	if c <= 0.0:
		return []
	# A slow elliptic exit can have two solutions on one side. Since
	# f'' = 2a - c/(1-s²)^(3/2), f' decreases after this inflection.
	# Locate its final zero and split the two sides of the maximum.
	var lo := sqrt(maxf(0.0, 1.0 - pow(c / (2.0 * a), 2.0 / 3.0)))
	var hi := 1.0
	while true:
		var s := 0.5 * (lo + hi)
		if s == lo or s == hi:
			break
		if 2.0 * a * s + b > c * s / sqrt((1.0 - s) * (1.0 + s)):
			lo = s
		else:
			hi = s
	if lo == 0.0 or lo == 1.0 or _value(lo, a, b, c, gap) < 0.0:
		return []
	var roots := [_root(0.0, lo, a, b, c, gap)]
	if end < 0.0:
		roots.append(_root(1.0, lo, a, b, c, gap))
	return roots


## Both directions of angular momentum are considered. For a collinear
## endpoint the parking velocity selects the otherwise arbitrary plane.
## These are mathematical candidates. The caller must propagate each
## branch and check for surface contact and earlier encounters.
static func velocities(position: Array, parking_velocity: Array, outgoing: Array,
		sphere_m: float, mu: float) -> Array:
	if not F.valid(position) or not F.valid(parking_velocity) or not F.valid(outgoing) \
			or not is_finite(mu + sphere_m) or mu <= 0.0:
		return []
	var r := F.norm(position)
	var w := F.norm(outgoing)
	if r <= 0.0 or r >= sphere_m or w <= 0.0 or not is_finite(r + w):
		return []
	var radial := G.unit(position)
	var direction := G.unit(outgoing)
	var pole := F.cross(radial, direction)
	var sine := F.norm(pole)
	var cosine := clampf(F.dot(radial, direction), -1.0, 1.0)
	var a := (sphere_m * w) ** 2 / (r * mu)
	if a <= 0.0 or not is_finite(a):
		return []
	var results := []
	if sine <= 32.0 * EPS:
		pole = G.axes(position, parking_velocity).normal
		sine = 0.0
		if cosine > 0.0:
			var speed := sqrt(w * w + 2.0 * mu * (1.0 / r - 1.0 / sphere_m))
			results.append(F.scale(radial, speed))
			# With c = 1 and b = 0 the other radial-endpoint roots
			# require a = 1/(1 + sqrt(1-s²)) for 0 < s < 1.
			if a <= 0.5 or a >= 1.0:
				return results
	else:
		pole = F.scale(pole, 1.0 / sine)
	var tangent := F.cross(pole, radial)
	var gap := 0.5 * F.norm(F.add(radial, direction, -1.0)) ** 2
	for side in [1.0, -1.0]:
		var b: float = side * sine * (1.0 - sphere_m * w * w / mu)
		for root in _roots(a, b, cosine, gap):
			var s: float = side * root
			if s == 0.0 or absf(s) >= 1.0:
				continue
			var h := sphere_m * w * s
			var along := sine * sqrt((1.0 - s) * (1.0 + s)) - cosine * s
			var vr := w * cosine + mu * along / h
			var launch := F.add(F.scale(radial, vr), tangent, h / r)
			if F.valid(launch):
				results.append(launch)
	return results


enum Status { OK, INVALID, NO_EXIT, CONTACT, ENCOUNTER, PROVIDER_ERROR, INTERRUPTED }


class Release:
	var status := Status.INVALID
	var source: String
	var parent: String
	var wait_s: float
	var duration_s: float
	var anchor_s: float
	var offset_s: float
	var impulse_mps: Array
	var local: Dictionary
	var state: Dictionary
	var radius_error_m: float
	var blocking_body := ""


## Unpowered local arc in the physical departure frame.
static func arc(source: Transfer.Body, start: Dictionary, velocity: Array) -> Transfer.Coast:
	if not source or not is_finite(source.mu + source.radius_m) or source.mu <= 0.0 or source.radius_m <= 0.0:
		return null
	var c := Transfer.Coast.new()
	var env := {"mu": source.mu, "radius_m": source.radius_m, "density_kg_m3": 0.0, "pressure_pa": 0.0}
	if not c.read({"environment": env, "position_m": start.get("position_m"), "velocity_mps": velocity}):
		return null
	return c


## Search moving children during either the parking wait or the ejection.
static func clear_path(c: Transfer.Coast, source: Transfer.Body, anchor: float, shift: float,
		span: float, children: Array, stop: Callable) -> Release:
	var result := Release.new()
	if c.events.has("CONTACT") and c.events.CONTACT.time_s <= span:
		result.status = Status.CONTACT
		return result
	for body in children:
		if not body is Transfer.Body or not body.valid(source.bounds.destination):
			return result
		var sample := func(epoch: float, t: float):
			return {} if stop.is_valid() and stop.call() else body.sample(epoch, shift + t)
		var scan := Transfer.Encounter.scan(c, source.mu, anchor, 0.0, span, body.bounds, body.local, sample)
		if stop.is_valid() and stop.call():
			result.status = Status.INTERRUPTED
			return result
		if not scan.ok:
			result.status = Status.PROVIDER_ERROR
			return result
		if scan.event:
			result.blocking_body = body.bounds.destination
			result.status = Status.ENCOUNTER
			return result
	result.status = Status.OK
	return result


# Error-free addition remainder for a split ephemeris provider.
static func remainder(epoch_s: float, dt: float) -> float:
	var sum := epoch_s + dt
	var part := sum - epoch_s
	return (epoch_s - (sum - part)) + (dt - part)


## Propagate a specific post-burn velocity and change frame at the actual
## first outward crossing. Retain the split epoch for downstream targeting.
static func fly(source: Transfer.Body, start: Dictionary, velocity: Array, epoch_s: float, wait_s: float,
		children := [], stop := Callable()) -> Release:
	var result := Release.new()
	if not source or not source.bounds.get("source") is String or not source.bounds.source \
			or not source.valid(source.bounds.source) or not F.valid(start.get("velocity_mps")) \
			or not is_finite(epoch_s + wait_s) or wait_s < 0.0:
		return result
	var c := arc(source, start, velocity)
	if not c:
		return result
	var radius: float = source.bounds.sphere_m
	var r := F.norm(start.position_m)
	if r <= source.radius_m or r >= radius:
		return result
	var duration := c.crossing_time(radius, true)
	if not is_finite(duration) or (c.apo_m != null and c.apo_m + c.radius_m <= radius * (1.0 + 32.0 * EPS)):
		result.status = Status.CONTACT if c.events.has("CONTACT") else Status.NO_EXIT
		return result
	var anchor := epoch_s + wait_s
	var shift := remainder(epoch_s, wait_s)
	result = clear_path(c, source, anchor, shift, duration, children, stop)
	if result.status != Status.OK:
		return result
	var end := c.at(duration)
	if not end or F.dot(end.position_m, end.velocity_mps) <= 0.0:
		result.status = Status.NO_EXIT
		return result
	var center := source.sample(anchor, shift + duration)
	if not center:
		result.status = Status.PROVIDER_ERROR
		return result
	result.source = source.bounds.destination
	result.parent = source.bounds.source
	result.anchor_s = anchor
	result.offset_s = shift + duration
	result.wait_s = wait_s
	result.duration_s = duration
	result.local = end
	result.radius_error_m = absf(F.norm(end.position_m) - radius)
	result.impulse_mps = F.add(velocity, start.velocity_mps, -1.0)
	result.state = {"position_m": F.add(center.position_m, end.position_m),
		"velocity_mps": F.add(center.velocity_mps, end.velocity_mps),
		"release_mps": F.norm(result.impulse_mps)}
	return result
