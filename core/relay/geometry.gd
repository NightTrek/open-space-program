extends RefCounted
## Ephemerides and occultations for a read-only radio and power projection.
## Positions use scalar doubles in non-rotating axes.

const Paths = preload("res://core/routes/paths.gd")
const BODIES := Paths.BODIES
const C := 299792458.0


static func circle(body: String, radius: float, angle: float, omega: float, epoch: float) -> Dictionary:
	return {"primary": body, "radius_m": radius, "angle_rad": angle, "omega": omega,
		"start_s": epoch, "end_s": -1.0, "arc": {}}


static func craft(vehicle, epoch: float) -> Array:
	var s: Dictionary = vehicle.state
	var radius: float = BODIES.vela.radius_m + s.altitude_m
	return [circle("vela", radius, s.angle_rad, s.horizontal_mps / radius, epoch)]


static func parked(orbit: Dictionary) -> Dictionary:
	var n := Paths.mean_motion(BODIES[orbit.primary].mu, orbit.radius_m)
	return circle(orbit.primary, orbit.radius_m, orbit.angle_rad, n, orbit.epoch_s)


static func track(vehicle, route, epoch: float) -> Array:
	if route == null or not route.active():
		return craft(vehicle, epoch)
	var s: Dictionary = route.state
	if s.phase not in ["waiting", "transfer"]:
		return [parked(s.park)]
	var arcs := []
	for leg in s.plan.segments:
		if leg.end_s <= epoch:
			continue
		var n := Paths.mean_motion(BODIES[leg.primary].mu, leg.a_m)
		var arc := circle(leg.primary, leg.a_m, leg.argument_rad + leg.mean0_rad, n, leg.start_s)
		arc.end_s = leg.end_s
		arc.arc = leg.duplicate()
		# The phasing ellipse can contain many thousands of periods. Use its
		# mean longitude for the repetitive light model, exact conic for radio.
		if leg.kind not in ["wait", "phasing"] and leg.primary != "star":
			arc.contacts = _contacts(arc)
		arcs.append(arc)
	arcs.append(parked(s.plan.end_orbit))
	return arcs


static func segment(arcs: Array, epoch: float) -> Dictionary:
	for item in arcs:
		if item.end_s < 0 or epoch < item.end_s:
			return item
	return arcs.back()


static func position(arcs: Array, epoch: float, frame := "vela") -> Dictionary:
	var arc := segment(arcs, epoch)
	if not arc.arc.is_empty():
		return Paths.on_leg(arc.arc, epoch, frame)
	var angle: float = arc.angle_rad + arc.omega * (epoch - arc.start_s)
	var local := Paths.polar(arc.radius_m, angle, 0.0, arc.radius_m * arc.omega)
	return Paths.project(local, arc.primary, epoch, frame)


static func _sun_parent(primary: String) -> String:
	return "vela" if primary == "skein" else primary


static func _dark(arc: Dictionary, epoch: float) -> bool:
	var p := Paths.conic(arc.arc, epoch)
	var delta: float = p.angle_rad - Paths.longitude(_sun_parent(arc.primary), epoch)
	return cos(delta) > 0.0 and absf(p.radius_m * sin(delta)) < BODIES[arc.primary].radius_m


# A non-repeating escape, approach or half ellipse spans under half a turn.
# Bracket contacts along that arc, then refine each change of visibility.
static func _contacts(arc: Dictionary) -> Array:
	var contacts := []
	var start: float = arc.start_s
	var previous := _dark(arc, start)
	var e: float = arc.arc.e
	var mu: float = BODIES[arc.primary].mu
	var peri: float = arc.arc.a_m * absf(1.0 - e)
	var peak := sqrt(mu * (1.0 + e) / peri) / peri
	var count := maxi(1, ceili((arc.end_s - start) * peak * 16.0 / PI))
	for i in count:
		var end: float = arc.start_s + (arc.end_s - arc.start_s) * (i + 1.0) / count
		var current := _dark(arc, end)
		if current != previous:
			var lo := start
			var hi := end
			while hi - lo > 1e-8:
				var mid := 0.5 * (hi + lo)
				if mid == lo or mid == hi:
					break
				if _dark(arc, mid) == previous:
					lo = mid
				else:
					hi = mid
			contacts.append(hi)
		start = end
		previous = current
	return contacts


# Phase zero is ingress. Report remaining seconds to the next physical
# lighting transition. The collimated stellar ray points toward the star.
static func light(arc: Dictionary, epoch: float) -> Dictionary:
	var body: String = arc.primary
	if body == "star":
		return {"shadow": false, "next_s": INF, "period_s": INF}
	if arc.has("contacts"):
		var dark := _dark(arc, arc.start_s)
		for edge in arc.contacts:
			if epoch < edge:
				return {"shadow": dark, "next_s": edge - epoch, "period_s": INF}
			dark = not dark
		return {"shadow": dark, "next_s": INF, "period_s": INF}
	var parent := _sun_parent(body)
	var rate: float = arc.omega - Paths.rate(parent)
	var theta: float = arc.angle_rad + arc.omega * (epoch - arc.start_s) - Paths.longitude(parent, epoch)
	var half := asin(clampf(BODIES[body].radius_m / arc.radius_m, 0.0, 1.0))
	if rate == 0.0:
		return {"shadow": cos(theta) > cos(half), "next_s": INF, "period_s": INF}
	var phase := fposmod(theta * signf(rate) + half, TAU)
	var dark := phase < 2 * half
	var change := ((2 * half if dark else TAU) - phase) / absf(rate)
	return {"shadow": dark, "next_s": change, "period_s": TAU / absf(rate),
		"dark_s": 2.0 * half / absf(rate), "light_s": (TAU - 2.0 * half) / absf(rate)}


static func distance(a: Dictionary, b: Dictionary) -> float:
	var x: float = b.x_m - a.x_m
	var y: float = b.y_m - a.y_m
	return sqrt(x * x + y * y)


# Upper bound on the craft's speed in a Vela-centred frame during this
# arc. Adding orbital speed magnitudes is conservative for nested orbits.
static func relative_speed(arc: Dictionary) -> float:
	var speed: float = absf(arc.omega) * arc.radius_m
	if not arc.arc.is_empty():
		var e: float = arc.arc.e
		var peri: float = arc.radius_m * absf(1.0 - e)
		speed = sqrt(BODIES[arc.primary].mu * (1.0 + e) / peri)
	match arc.primary:
		"vela": return speed
		"skein": return speed + BODIES.skein.orbit_m * Paths.rate("skein")
		"orra": speed += BODIES.orra.orbit_m * Paths.rate("orra")
	return speed + BODIES.vela.orbit_m * Paths.rate("vela")


# Find the closest point of the *segment* to each possible occulting body.
# Endpoints on a ground antenna's own surface remain visible at tangency.
static func blocked(a: Dictionary, b: Dictionary, epoch: float) -> String:
	var dx: float = b.x_m - a.x_m
	var dy: float = b.y_m - a.y_m
	var d2 := dx * dx + dy * dy
	if d2 == 0:
		return ""
	for body in BODIES:
		var c := Paths.ephemeris(body, epoch, "vela")
		var x: float = c.x_m - a.x_m
		var y: float = c.y_m - a.y_m
		var radius: float = BODIES[body].radius_m
		# A surface antenna switches at zero elevation. Test the signed
		# elevation directly because the squared tangent distance changes
		# quadratically and loses precision near the horizon.
		var r2 := radius * radius
		var bx: float = c.x_m - b.x_m
		var by: float = c.y_m - b.y_m
		if absf(x * x + y * y - r2) <= r2 * 1e-13 and dx * x + dy * y > sqrt(d2) * radius * 1e-13:
			return body
		if absf(bx * bx + by * by - r2) <= r2 * 1e-13 and dx * bx + dy * by < -sqrt(d2) * radius * 1e-13:
			return body
		var t := clampf((dx * x + dy * y) / d2, 0.0, 1.0)
		var east := x - t * dx
		var north := y - t * dy
		if east * east + north * north < r2 * (1.0 - 1e-13):
			return body
	return ""


static func _visible(a: Dictionary, b: Dictionary, epoch: float, reach: float) -> bool:
	var here := position([a], epoch)
	var there := position([b], epoch)
	return distance(here, there) <= reach and blocked(here, there, epoch).is_empty()


# Closed-form contact boundaries for two circular tracks sharing a primary.
# Other edges bracket each transition and refine to the forward side before
# charging airtime. Never send past a known event on another edge.
static func contact_in(a: Dictionary, b: Dictionary, epoch: float, reach: float, horizon: float) -> float:
	if a.primary != b.primary or not a.arc.is_empty() or not b.arc.is_empty():
		var speed := maxf(absf(a.omega), absf(b.omega))
		for q in [a, b]:
			if not q.arc.is_empty():
				var p := Paths.conic(q.arc, epoch)
				speed = maxf(speed, absf(p.horizontal_mps / p.radius_m))
				horizon = minf(horizon, q.end_s - epoch)
			speed = maxf(speed, Paths.rate(q.primary))
		if speed <= 0.0:
			return horizon
		var step := minf(PI / (32.0 * speed), horizon)
		if step <= 0.0:
			return 0.0
		var lo := epoch
		var hi := epoch + step
		var was := _visible(a, b, lo, reach)
		if _visible(a, b, hi, reach) == was:
			return step
		while hi - lo > 1e-8:
			var mid := 0.5 * (hi + lo)
			if mid == lo or mid == hi:
				break
			if _visible(a, b, mid, reach) == was:
				lo = mid
			else:
				hi = mid
		return hi - epoch
	var body: float = BODIES[a.primary].radius_m
	var ra: float = a.radius_m
	var rb: float = b.radius_m
	var delta: float = a.omega - b.omega
	if delta == 0.0 or reach <= absf(ra - rb):
		return INF
	var limit := acos(clampf(body / ra, -1.0, 1.0)) + acos(clampf(body / rb, -1.0, 1.0))
	if reach < ra + rb:
		limit = minf(limit, acos(clampf((ra * ra + rb * rb - reach * reach) / (2 * ra * rb), -1.0, 1.0)))
	var angle: float = a.angle_rad + a.omega * (epoch - a.start_s) - b.angle_rad - b.omega * (epoch - b.start_s)
	var phase := fposmod(angle * signf(delta) + limit, TAU)
	return ((2.0 * limit if phase < 2.0 * limit else TAU) - phase) / absf(delta)
