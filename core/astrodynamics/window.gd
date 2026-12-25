extends RefCounted
## Impulsive estimate between moving primary frames. Solve the
## arrival point on its sphere of influence, then replay both local vectors
## through the real conics before reporting an altitude or capture residual.
const Ejection = preload("res://core/astrodynamics/ejection.gd")
const Interplanetary = preload("res://core/astrodynamics/interplanetary.gd")
const Forecast = preload("res://core/astrodynamics/forecast.gd")
const Elements = preload("res://core/astrodynamics/elements.gd")
const Patch = Forecast.Patch
const System = Forecast.System
const Coast = Forecast.Coast
const G = Forecast.G
const F = System.F


# Choose the departure phase using an ellipse that starts at periapsis.
# Arriving one apparent influence-radius short of the opposite meridian
# avoids the undefined Lambert plane for collinear endpoints. This is a
# starting guess only. The actual departure can be eccentric and inclined.
static func _seed(r: float, destination: String, peri: float) -> Dictionary:
	var b: Dictionary = System.BODIES[destination]
	var mu: float = System.BODIES[b.parent].mu
	var radius := System.sphere(destination)
	var angle := PI - asin(radius / b.orbit_m)
	var moon := [0.0, b.orbit_m, 0.0]
	var q := [0.0, 0.0, -radius]
	var east := sqrt(mu / b.orbit_m)
	for iteration in 64:
		var y := F.add(moon, q)
		var d := F.norm(y)
		var e := (d - r) / (r - d * cos(angle))
		if e <= 0.0 or e >= 1.0:
			return {}
		var along := G.unit(F.cross(Elements.NORTH, y))
		var v := F.scale(F.add(F.scale(y, e * sin(angle) / d), along, 1.0 + e * cos(angle)), sqrt(mu / (r * (1.0 + e))))
		var next := Ejection.offset(F.add(v, [0.0, 0.0, east]), radius, peri, b.mu)
		if not next:
			return {}
		if F.norm(F.add(q, next, -1.0)) <= System.uncertainty(destination):
			var a := r / (1.0 - e)
			var E := atan2(sqrt(1.0 - e * e) * sin(angle), e + cos(angle))
			return {"dt": (E - e * sin(E)) * sqrt(a * a * a / mu), "q": next,
				"offset": atan2(-y[2], y[1]) - angle}
		q = next
	return {}


static func _target(from: Dictionary, epoch_s: float, destination: String, peri: float, seed: Dictionary) -> Dictionary:
	var moon := System.local(destination, epoch_s + seed.dt)
	var angle := atan2(-moon.position_m[2], moon.position_m[1])
	var q := F.rotate(F.spin(F.IDENTITY, Elements.NORTH, angle), seed.q)
	return Interplanetary.aim(from.position_m, from.velocity_mps, epoch_s, epoch_s + seed.dt, destination, peri, q)


static func solve(state: Dictionary, clock_s: float, destination: String, altitude_m: float,
		earliest_s := 0.0, drive := {}) -> Dictionary:
	var orbit := Coast.new()
	if not System.BODIES.has(destination) or not is_finite(altitude_m + earliest_s + clock_s) or earliest_s < 0.0:
		return G.reject("Choose a destination, altitude and earliest departure.")
	var b: Dictionary = System.BODIES[destination]
	if not orbit.read(state) or orbit.period_s == null or orbit.inclination_deg == null:
		return G.reject("This transfer starts on a bound orbit.")
	var source := System.primary(state.environment)
	if not source or source == destination or not b.parent:
		return G.reject("Choose another moon or planet in this system.")
	var peri: float = b.radius_m + altitude_m
	if peri <= b.radius_m or peri >= System.sphere(destination):
		return G.reject("The requested circular orbit intersects the surface or leaves the target sphere.")
	var epoch: float = clock_s - state.get("partial_tick", 0.0) / float(state.get("hz", 1.0))
	if System.BODIES[source].parent == destination:
		var escape := Ejection.homeward(orbit, source, epoch, earliest_s, peri)
		if not escape:
			return G.reject("No outward crossing to that parking orbit on this pass.")
		return _proposal(state, clock_s, orbit, destination, altitude_m, drive, escape)
	if b.parent == System.BODIES[source].parent:
		var sibling := Interplanetary.solve(orbit, source, destination, epoch, earliest_s, peri)
		if not sibling:
			return G.reject("No continuous planetary transfer on this alignment. Try a later window.")
		return _proposal(state, clock_s, orbit, destination, altitude_m, drive, sibling)
	if b.parent != source:
		return G.reject("Return to the parent body before starting this transfer.")
	var first := orbit.at(earliest_s)
	if not first:
		return G.reject("The current coast ends before that departure.")
	var seed := _seed(F.norm(first.position_m), destination, peri)
	if not seed:
		return G.reject("A direct outward transfer did not converge at this radius.")
	var moon := System.local(destination, epoch + earliest_s + seed.dt)
	var speed := System.rate(destination)
	var relative: float = signf(-orbit.normal[0]) * TAU / orbit.period_s - speed
	if relative == 0.0:
		return G.reject("No change of phase on these co-rotating orbits.")
	var target_angle := atan2(-moon.position_m[2], moon.position_m[1])
	var angle := atan2(-first.position_m[2], first.position_m[1])
	var delay := earliest_s + fposmod((target_angle + seed.offset - angle) * signf(relative), TAU) / absf(relative)
	var initial := orbit.at(delay)
	if not initial or Patch.next(orbit, b.parent, epoch, delay):
		return G.reject("The current coast changes primary or reaches the surface before departure.")
	seed = _seed(F.norm(initial.position_m), destination, peri)
	if not seed:
		return G.reject("Could not place an arrival on that orbit.")
	var transfer := _target(initial, epoch + delay, destination, peri, seed)
	if not transfer:
		return G.reject("No converged arrival on this pass. Try a different altitude or later departure.")
	var hit := Patch.first(initial.position_m, transfer.launch, b.parent, epoch + delay, seed.dt + System.sphere(destination) / speed / b.orbit_m)
	if hit.get("destination") != destination:
		return G.reject("The transfer did not reach the selected sphere.")
	var local := Patch.arc(hit.position_m, hit.velocity_mps, destination, hit.epoch_s)
	if not local or not local.events.has("PE"):
		return G.reject("The approach intersects the selected body or misses periapsis.")
	return _proposal(state, clock_s, orbit, destination, altitude_m, drive, {"initial": initial,
		"time_s": delay, "velocity_mps": transfer.launch, "coast": local, "hit": hit})


static func _proposal(state: Dictionary, clock_s: float, orbit: Coast, destination: String, altitude_m: float,
		drive: Dictionary, transfer: Dictionary) -> Dictionary:
	var initial: Dictionary = transfer.initial
	var dv := F.add(transfer.velocity_mps, initial.velocity_mps, -1.0)
	var depart := G.terms(G.axes(initial.position_m, initial.velocity_mps), orbit.epoch_s + transfer.time_s, dv)
	var low: Dictionary = transfer.coast.events.PE
	var arrival: float = depart.epoch_s + transfer.hit.time_s + low.time_s
	var circular := sqrt(System.BODIES[destination].mu / F.norm(low.position_m))
	var capture := G.terms(G.axes(low.position_m, low.velocity_mps), arrival, F.scale(low.velocity_mps, circular / low.speed_mps - 1.0))
	var total: float = F.norm(dv) + absf(circular - low.speed_mps) + transfer.get("middle_mps", 0.0)
	var exhaust: float = drive.get("exhaust_mps", 0.0)
	var fuel: float = state.get("mass_kg", 0.0) * (1.0 - exp(-total / exhaust)) if exhaust > 0 else 0.0
	var proposal := [depart, capture]
	if transfer.has("middle"):
		proposal.insert(1, transfer.middle)
	var replay := Forecast.new()
	if not replay.build(state, clock_s, arrival - orbit.epoch_s, proposal) or replay.burns.size() != proposal.size() or replay.burns.back().primary != destination:
		return G.reject("Could not replay the departure and capture through the transition.")
	var final := replay.at(replay.end_s)
	var miss: float = absf(final.altitude_m - altitude_m)
	var residual := absf(final.speed_mps - circular)
	return {"ok": true, "reason": "", "destination": destination, "nodes": proposal,
		"arrival_s": arrival, "target_altitude_m": altitude_m, "periapsis_m": low.altitude_m,
		"origin": replay.primary, "encounter_s": depart.epoch_s + transfer.hit.time_s,
		"escape_s": transfer.get("escape_s", null),
		"approach_mps": low.speed_mps, "distance_m": miss, "speed_mps": residual,
		"required_mps": total, "available_mps": drive.get("available_mps", 0.0),
		"fuel_kg": fuel, "converged": miss < 0.01 and residual < 0.001, "finite": false}
