extends RefCounted
## A departure, a stellar correction and a capture. No parking state is
## imposed at either end. Every patch is rediscovered on the resulting path.
const Ejection = preload("res://core/astrodynamics/ejection.gd")
const Lambert = preload("res://core/maneuvers/lambert.gd")
const Patch = Ejection.Patch
const Coast = Ejection.Coast
const G = Ejection.G
const F = Ejection.F
const System = Ejection.System


# Iterate both finite endpoints together. The central ellipse is a timing
# seed, not a prescribed route. A free stellar correction absorbs the phase
# difference between planetary alignment and this vehicle's actual pass.
static func alignment(source: String, destination: String, start_r: float, peri: float) -> Dictionary:
	var end_r: float = System.BODIES[destination].orbit_m
	var parent: String = System.BODIES[destination].parent
	for iteration in 64:
		var departure := Ejection.endpoint(source, start_r, end_r, true)
		if not departure:
			return {}
		var arrival := Ejection.endpoint(destination, peri, departure.radius, false)
		if not arrival:
			return {}
		if absf(arrival.radius - end_r) <= System.uncertainty(destination):
			var axis: float = (departure.radius + arrival.radius) * 0.5
			var dt := PI * sqrt(axis ** 3 / System.BODIES[parent].mu)
			return {"from": departure, "to": arrival, "duration": dt}
		end_r = arrival.radius
	return {}


static func _departure(seed: Dictionary, epoch: float, source: String, destination: String) -> float:
	var exit_epoch: float = epoch + seed.from.dt
	var p := System.local(source, exit_epoch)
	var q := System.local(destination, exit_epoch + seed.duration)
	var rate := System.rate(destination) - System.rate(source)
	var residual: float = PI + Ejection.longitude(p.position_m) + seed.from.offset \
		- Ejection.longitude(q.position_m) - seed.to.offset
	return fposmod(residual * signf(rate), TAU) / absf(rate)


## At this position and epoch, what velocity would deliver the specified
## periapsis at the moving child? This can also correct a measured cutoff.
static func aim(p: Array, v: Array, epoch: float, meet: float, destination: String, peri: float,
		seed := []) -> Dictionary:
	var b: Dictionary = System.BODIES[destination]
	var body := System.local(destination, meet)
	var q := seed
	for iteration in 64:
		var target: Array = F.add(body.position_m, q) if q else body.position_m
		var ellipse := Lambert.solve(p, v, target, meet - epoch, System.BODIES[b.parent].mu)
		if not ellipse:
			return {}
		var inbound := F.add(ellipse.arrival, body.velocity_mps, -1.0)
		var next := Ejection.offset(inbound, System.sphere(destination), peri, b.mu)
		if not next:
			return {}
		if q and F.norm(F.add(q, next, -1.0)) <= System.uncertainty(destination):
			return ellipse
		q = next
	return {}


static func _shoot(c: Coast, source: String, destination: String, epoch: float, earliest: float,
		peri: float, seed: Dictionary, phase: float) -> Dictionary:
	var departure := Ejection.guess(c, source, epoch, phase, earliest, seed.from)
	if not departure or Patch.next(c, source, epoch, departure.time_s):
		return {}
	var at: Dictionary = departure.initial
	var origin: float = epoch + departure.time_s
	var launch := G.unit(departure.velocity_mps)
	var excess: Array = seed.from.outward
	var energy: float = F.dot(excess, excess) + 2.0 * System.BODIES[source].mu \
		* (1.0 / F.norm(at.position_m) - 1.0 / System.sphere(source))
	departure.velocity_mps = F.scale(launch, sqrt(energy))
	var escape := Ejection.escape(at.position_m, departure.velocity_mps, source, origin)
	if not escape:
		return {}
	var exit_epoch: float = escape.hit.epoch_s
	var central: String = escape.hit.destination
	var meeting: float = exit_epoch + seed.duration
	# Half a central flight keeps Lambert's end away from both collinear
	# singularities. The nominal correction can be very small.
	var dt: float = seed.duration * 0.5
	if Patch.next(escape.coast, central, exit_epoch, dt):
		return {}
	var point: Dictionary = escape.coast.at(dt)
	var time := exit_epoch + dt
	var transfer := aim(point.position_m, point.velocity_mps, time, meeting, destination, peri)
	if not transfer:
		return {}
	var dv := F.add(transfer.launch, point.velocity_mps, -1.0)
	var middle := G.terms(G.axes(point.position_m, point.velocity_mps), c.epoch_s + (time - epoch), dv)
	var margin: float = System.sphere(destination) / (System.rate(destination) * System.BODIES[destination].orbit_m)
	var hit := Patch.first(point.position_m, transfer.launch, central, time, meeting - time + margin)
	if hit.get("destination") != destination:
		return {}
	var approach := Patch.arc(hit.position_m, hit.velocity_mps, destination, hit.epoch_s)
	if not approach or not approach.events.has("PE"):
		return {}
	if Patch.next(approach, destination, hit.epoch_s, approach.events.PE.time_s):
		return {}
	hit.time_s = hit.epoch_s - origin
	departure.merge({"hit": hit, "coast": approach, "middle": middle, "middle_mps": F.norm(dv),
		"escape_s": c.epoch_s + exit_epoch - epoch})
	return departure


static func solve(c: Coast, source: String, destination: String, epoch: float, earliest: float, peri: float) -> Dictionary:
	var initial := c.at(earliest)
	if not initial:
		return {}
	var seed := alignment(source, destination, F.norm(initial.position_m), peri)
	if not seed:
		return {}
	var phase := earliest + _departure(seed, epoch + earliest, source, destination)
	var rate: float = -signf(c.normal[0]) * TAU / c.period_s - System.rate(source)
	if rate == 0.0:
		return {}
	# A moon can intercept a candidate ejection or arrival. Try the
	# adjacent parking passes before reporting this alignment obstructed.
	for branch in [0, -1, 1]:
		var delay: float = phase + TAU / absf(rate) * branch
		if delay < earliest:
			continue
		var transfer := _shoot(c, source, destination, epoch, earliest, peri, seed, delay)
		if transfer:
			return transfer
	return {}
