extends RefCounted
## Opt-in comparison of final burns on a three-command physical transfer.
## The source craft, impulse estimate and existing finite solver stay intact.
const Finite = preload("res://core/astrodynamics/finite.gd")
const Trial = Finite.Trial
const Craft = Trial.Craft
const System = Trial.System
const Coast = Trial.Coast
const G = Trial.G
const F = Trial.F


static func _residual(state: Dictionary) -> Array:
	var axes := G.axes(state.position_m, state.velocity_mps)
	var circular := sqrt(state.environment.mu / F.norm(state.position_m))
	return F.add(F.scale(axes.forward, circular), state.velocity_mps, -1.0)


static func _measure(trial: Dictionary, target_m: float, scale: float) -> Dictionary:
	var cut: Dictionary = trial.cutoff.state
	var speed := F.norm(_residual(cut))
	var distance := maxf(absf(cut.periapsis_m - target_m), absf(cut.apoapsis_m - target_m))
	return {"ok": true, "scale": scale, "speed_mps": speed, "distance_m": distance,
		"periapsis_m": cut.periapsis_m, "apoapsis_m": cut.apoapsis_m,
		"capture_mps": trial.record.spent_mps, "used_kg": trial.record.used_kg,
		"score": maxf(speed / Finite.MATCH_MPS, distance / Finite.AIM_M)}


static func _inspect(trial: Dictionary, destination: String, target_m: float, scale: float) -> Dictionary:
	if not trial.ok:
		return {"ok": false, "scale": scale, "reason": trial.reason}
	var s: Dictionary = trial.cutoff.state
	if System.primary(s.environment) != destination or trial.trace.any(func(point): return point.primary != destination):
		return {"ok": false, "scale": scale, "reason": "The burn did not stay at the target."}
	if not F.number(s.apoapsis_m) or not F.number(s.periapsis_m) or s.periapsis_m <= 0.0 \
			or s.apoapsis_m + s.environment.radius_m >= System.sphere(destination):
		return {"ok": false, "scale": scale, "reason": "The orbit crosses the surface or leaves the sphere."}
	return _measure(trial, target_m, scale)


# Every scale uses the same measured cutoff error in inertial axes and
# the same command axes at the actual ignition tick. A failed trial must
# never become the initial state, direction, or epoch of a later trial.
static func _compare(inbound: Dictionary, epoch_s: float, base: Dictionary, target_m: float,
		scales: PackedFloat64Array, cancel: Callable) -> Dictionary:
	var source: Craft = inbound.cutoff
	var selected := _measure(base, target_m, 0.0)
	var report := {"baseline": selected, "attempts": [], "selected_scale": 0.0, "improved": false}
	var best := base.duplicate()
	if selected.score <= 1.0:
		best.capture_search = report
		return best
	var coast: Coast = inbound.coast
	var destination: String = inbound.hit.destination
	var entry: float = inbound.hit.epoch_s - (epoch_s - source.state.elapsed_s)
	var exit_s := coast.crossing_time(System.sphere(destination), true)
	var deadline: float = entry + (exit_s if is_finite(exit_s) else coast.period_s)
	var atmosphere: float = entry + coast.events.ENTRY.time_s if coast.events.has("ENTRY") else INF
	var start: Dictionary = base.trace.front()
	var axes := G.axes(start.position_m, start.velocity_mps)
	var correction := _residual(base.cutoff.state)
	var available: float = Trial.Drive.read(source).available_mps
	var trials: int = base.trials
	var seen := {0.0: true}
	for scale in scales:
		if Trial.interrupted(cancel):
			return G.reject("Cancelled")
		if seen.has(scale):
			continue
		seen[scale] = true
		var vector := F.add(base.record.target_mps, correction, scale)
		var speed := F.norm(vector)
		if not is_finite(speed) or speed > available:
			report.attempts.append({"ok": false, "scale": scale, "reason": "The burn exceeds this stage's budget."})
			continue
		var node := G.terms(axes, base.node.epoch_s, vector)
		var trial := Trial.ignite(source, node, deadline, cancel, atmosphere)
		if trial.get("reason") == "Cancelled" or Trial.interrupted(cancel):
			return G.reject("Cancelled")
		trials += 1
		var metric := _inspect(trial, destination, target_m, scale)
		report.attempts.append(metric)
		if not metric.ok or metric.score >= selected.score:
			continue
		selected = metric
		best = trial
		best.approach_mps = base.approach_mps
		for field in ["speed_mps", "distance_m", "periapsis_m", "apoapsis_m"]:
			best[field] = metric[field]
		report.selected_scale = scale
		report.improved = true
		if metric.score <= 1.0:
			break
	best.capture_search = report
	best.trials = trials
	return best


## Empty scales and other routes use ordinary refinement. A caller that
## opts in supplies an ordered list of dimensionless residual fractions.
## Only detached traces and scalar measurements leave this function.
static func refine(craft: Craft, clock_s: float, offer: Dictionary, scales: PackedFloat64Array,
		cancel := Callable()) -> Dictionary:
	if scales.is_empty() or offer.get("escape_s") == null or offer.get("nodes", []).size() != 3:
		return Finite.refine(craft, clock_s, offer, cancel)
	if Trial.interrupted(cancel):
		return G.reject("Cancelled")
	for scale in scales:
		if not is_finite(scale):
			return G.reject("Capture scales must be finite.")
	var inbound := Finite.Cruise.rehearse(craft, clock_s, offer, Finite.AIM_M, cancel)
	if not inbound.ok:
		return inbound
	var epoch: float = clock_s + inbound.cutoff.state.elapsed_s - craft.state.elapsed_s
	var base := Finite.capture(inbound.cutoff, epoch, inbound, offer.target_altitude_m, cancel)
	if not base.ok:
		return base
	var selected := _compare(inbound, epoch, base, offer.target_altitude_m, scales, cancel)
	if not selected.ok:
		return selected
	if Trial.interrupted(cancel):
		return G.reject("Cancelled")
	var result := Trial.deliver(craft, clock_s, offer, [inbound.departure, inbound, selected])
	result.converged = result.speed_mps <= Finite.MATCH_MPS and result.distance_m <= Finite.AIM_M
	result.capture_search = selected.capture_search
	return result
