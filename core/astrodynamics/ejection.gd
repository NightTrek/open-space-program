extends RefCounted
## Analytic departure from a local orbit through a moving sphere. The
## initial geometry specifies a branch. Only a propagated pass is accepted.
const Patch = preload("res://core/astrodynamics/patch.gd")
const G = preload("res://core/maneuvers/geometry.gd")
const NORTH = preload("res://core/astrodynamics/elements.gd").NORTH
const System = Patch.System
const Coast = Patch.Coast
const F = System.F


static func longitude(v: Array) -> float:
	return atan2(-v[2], v[1])


# At the finite sphere, the incoming or outgoing relative speed and the
# chosen periapsis determine the impact parameter. Select the prograde side.
static func offset(speed: Array, radius: float, peri: float, mu: float, outgoing := false) -> Array:
	var vv := F.dot(speed, speed)
	if vv == 0.0:
		return []
	var tangent2 := peri * peri * (1.0 + 2.0 * mu * (1.0 / peri - 1.0 / radius) / vv)
	if tangent2 >= radius * radius:
		return []
	var side := G.unit(F.cross(speed, NORTH))
	if side == F.ZERO:
		return []
	var along := sqrt((radius * radius - tangent2) / vv)
	return F.add(F.scale(speed, along if outgoing else -along), side, sqrt(tangent2))


# At an assumed apsis of the central ellipse, resolve the finite sphere's
# location and recover the actual local periapsis by time reversal.
static func endpoint(body: String, local_peri: float, central_radius: float, outgoing: bool) -> Dictionary:
	var b: Dictionary = System.BODIES[body]
	var mu: float = System.BODIES[b.parent].mu
	var velocity := [0.0, 0.0, -sqrt(mu / b.orbit_m)]
	var radius := System.sphere(body)
	var center := [0.0, b.orbit_m, 0.0]
	var q := [0.0, radius, 0.0]
	for iteration in 64:
		var join := F.add(center, q)
		var r := F.norm(join)
		var speed := sqrt((2.0 * mu * central_radius) / (r * (r + central_radius)))
		var tangent := G.unit(F.cross(NORTH, join))
		var v := F.add(F.scale(tangent, speed), velocity, -1.0)
		var next := offset(v, radius, local_peri, b.mu, outgoing)
		if not next:
			return {}
		if F.norm(F.add(q, next, -1.0)) <= System.uncertainty(body):
			var leg := Patch.arc(next, F.scale(v, -1.0) if outgoing else v, body, 0.0)
			if not leg or not leg.events.has("PE"):
				return {}
			var low: Dictionary = leg.events.PE
			return {"dt": low.time_s, "peri": low.position_m, "speed": low.speed_mps,
				"outward": v, "radius": r, "offset": longitude(join)}
		q = next
	return {}


static func guess(c: Coast, source: String, epoch: float, need: float, earliest: float,
		seed: Dictionary) -> Dictionary:
	var rate: float = -signf(c.normal[0]) * TAU / c.period_s - System.rate(source)
	if rate == 0.0:
		return {}
	var delay := maxf(earliest, need)
	var previous := INF
	var best := {}
	for iteration in 64:
		var at := c.at(delay)
		if not at:
			return {}
		var body := System.local(source, epoch + delay + seed.dt)
		var angle := longitude(body.position_m)
		var miss := wrapf(angle + longitude(seed.peri) - longitude(at.position_m), -PI, PI)
		var dt := miss / rate
		if delay + dt < earliest:
			dt += TAU / absf(rate)
		if absf(dt) >= previous:
			break
		previous = absf(dt)
		var outgoing := F.rotate(F.spin(F.IDENTITY, NORTH, angle), seed.outward)
		var normal := G.unit(F.cross(at.position_m, outgoing))
		if normal == F.ZERO:
			return {}
		best = {"time_s": delay, "initial": at,
			"velocity_mps": F.scale(G.unit(F.cross(normal, at.position_m)), seed.speed)}
		if delay + dt == delay:
			break
		delay += dt
	return best


## Propagate to an actual egress, including any earlier interceptions.
static func escape(p: Array, v: Array, source: String, epoch_s: float) -> Dictionary:
	var orbit := Patch.arc(p, v, source, epoch_s)
	if not orbit:
		return {}
	var exit_s := orbit.crossing_time(System.sphere(source), true)
	if not is_finite(exit_s):
		return {}
	var hit := Patch.next(orbit, source, epoch_s, exit_s)
	if hit.get("destination") != System.BODIES[source].parent:
		return {}
	var c := Patch.arc(hit.position_m, hit.velocity_mps, hit.destination, hit.epoch_s)
	return {"hit": hit, "coast": c} if c else {}


static func homeward(c: Coast, source: String, epoch: float, earliest: float, peri: float) -> Dictionary:
	var state := c.at(earliest)
	if not state:
		return {}
	var branch := endpoint(source, F.norm(state.position_m), peri, true)
	if not branch:
		return {}
	var start := guess(c, source, epoch, earliest, earliest, branch)
	if not start or Patch.next(c, source, epoch, start.time_s):
		return {}
	var launch: float = epoch + start.time_s
	var p: Array = start.initial.position_m
	var v: Array = start.velocity_mps
	var axis := G.unit(v)
	var step := sqrt(System.EPS) * F.norm(v)
	var previous := INF
	# Correct the ejection magnitude for the real local orbital plane and
	# radius. The propagated parent periapsis is the independent residual.
	while true:
		var trial := escape(p, v, source, launch)
		if not trial:
			return {}
		var miss: float = trial.coast.peri_m + trial.coast.radius_m - peri
		if absf(miss) <= 1e-4:
			if not trial.coast.events.has("PE"):
				return {}
			start.velocity_mps = v
			start.merge(trial)
			return start
		if absf(miss) >= previous:
			return {}
		previous = absf(miss)
		var shifted := escape(p, F.add(v, axis, step), source, launch)
		if not shifted or shifted.coast.peri_m == trial.coast.peri_m:
			return {}
		v = F.add(v, axis, -miss * step / (shifted.coast.peri_m - trial.coast.peri_m))
	return {}
