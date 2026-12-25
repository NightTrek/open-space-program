extends RefCounted
## Physical shooting on isolated hardware. Each attempt starts with a fresh
## copy, flies the same guidance queue as the range and measures the residual.
## The tuning tolerances only stop refinement. No burn is committed here.
const Queue = preload("res://core/maneuvers/queue.gd")
const Forecast = preload("res://core/astrodynamics/forecast.gd")
const System = Forecast.System
const Patch = Forecast.Patch
const Coast = Forecast.Coast
const G = Forecast.G
const F = System.F
const Drive = Queue.Drive
const Craft = Queue.Craft
const Trial = preload("res://core/astrodynamics/trial.gd")
const Cruise = preload("res://core/astrodynamics/cruise.gd")
const AIM_M := 50.0
const MATCH_MPS := 0.02


static func departure(craft: Craft, clock_s: float, offer: Dictionary, cancel := Callable()) -> Dictionary:
	var start := Trial.prepare(craft, clock_s, offer, cancel)
	if not start.ok:
		return start
	var axes: Dictionary = start.axes
	var node: Dictionary = start.node
	var launch_epoch: float = start.launch_epoch
	var best := {}
	var error := INF
	var trials := 0
	# Differentiate the osculating pass at cutoff to predict a better
	# along-track impulse. Only a strictly better physical replay can
	# replace the previous attempt. Secant updates include gimbal effects.
	while true:
		var trial := Trial.ignite(craft, node, offer.arrival_s, cancel)
		if not trial.ok:
			return trial
		trials += 1
		var cut: Dictionary = trial.cutoff.state
		var time: float = cut.tick / float(cut.hz)
		var epoch := launch_epoch + time
		var span: float = offer.arrival_s - time
		var measured := Trial.approach(cut, cut.velocity_mps, epoch, offer.destination, span)
		if not measured:
			return best if best else G.reject("The physical departure misses the selected sphere.")
		var miss: float = measured.coast.peri_m - offer.target_altitude_m
		if absf(miss) >= absf(error):
			break
		var slope := 0.0
		if best and node.forward_mps != best.node.forward_mps:
			slope = (miss - error) / (node.forward_mps - best.node.forward_mps)
		best = trial
		best.merge(measured)
		best.trials = trials
		error = miss
		if absf(error) <= AIM_M:
			break
		if slope == 0.0:
			var step := sqrt(System.EPS) * F.norm(cut.velocity_mps)
			var other := Trial.approach(cut, F.add(cut.velocity_mps, axes.forward, step), epoch, offer.destination, span)
			if not other:
				break
			slope = (other.coast.peri_m - measured.coast.peri_m) / step
		if slope == 0.0 or not is_finite(error / slope):
			break
		node.forward_mps -= error / slope
	if not best.coast.events.has("PE"):
		return G.reject("The best physical approach reaches the surface before periapsis.")
	return best


static func capture(craft: Craft, clock_s: float, approach: Dictionary, target_m: float,
		cancel := Callable()) -> Dictionary:
	if Trial.interrupted(cancel):
		return G.reject("Cancelled")
	if not craft or not approach.has_all(["coast", "hit"]) or not is_finite(clock_s + target_m):
		return G.reject("Prepare the incoming trajectory first.")
	var coast: Coast = approach.coast
	var destination: String = approach.hit.destination
	if not coast.events.has("PE"):
		return G.reject("No reachable periapsis on this approach.")
	var drive := Drive.read(craft)
	var low: Dictionary = coast.events.PE
	var mu: float = System.BODIES[destination].mu
	var circular := sqrt(mu / F.norm(low.position_m))
	var vector := F.scale(low.velocity_mps, circular / low.speed_mps - 1.0)
	if drive.thrust_n <= 0.0 or F.norm(vector) > drive.available_mps:
		return G.reject("This stage lacks the thrust or propellant to capture.")
	var s := craft.state
	var entry: float = approach.hit.epoch_s - (clock_s - s.elapsed_s)
	var trigger: float = maxf(s.elapsed_s, entry + low.time_s - Trial.lead(s, drive, F.norm(vector)))
	var ignition: float = ceili(trigger * s.hz) / float(s.hz)
	var start := coast.at(ignition - entry)
	if ignition < entry or not start:
		return G.reject("A centred capture would begin outside the arrival sphere.")
	var axes := G.axes(start.position_m, start.velocity_mps)
	var exit_s := coast.crossing_time(System.sphere(destination), true)
	var deadline: float = entry + (exit_s if is_finite(exit_s) else coast.period_s)
	# The departure conic cannot see atmospheric entry in the new frame.
	# Pass its flight age so worker cancellation resumes before numerical drag.
	var atmosphere: float = entry + coast.events.ENTRY.time_s if coast.events.has("ENTRY") else INF
	var best := {}
	var error := INF
	var trials := 0
	while true:
		var candidate := G.terms(axes, trigger, vector)
		var trial := Trial.ignite(craft, candidate, deadline, cancel, atmosphere)
		if not trial.ok:
			return trial
		trials += 1
		var cut: Dictionary = trial.cutoff.state
		if System.primary(cut.environment) != destination:
			return G.reject("The physical rehearsal did not reach the selected body.")
		var final_axes := G.axes(cut.position_m, cut.velocity_mps)
		var wanted := F.scale(final_axes.forward, sqrt(mu / F.norm(cut.position_m)))
		var residual := F.add(wanted, cut.velocity_mps, -1.0)
		var mismatch := F.norm(residual)
		if mismatch >= error:
			break
		error = mismatch
		best = trial
		best.merge({"speed_mps": mismatch, "trials": trials, "periapsis_m": cut.periapsis_m,
			"apoapsis_m": cut.apoapsis_m, "approach_mps": low.speed_mps})
		if mismatch <= MATCH_MPS:
			break
		vector = F.add(vector, residual)
	if best.apoapsis_m == null or best.periapsis_m <= 0.0 or best.apoapsis_m + coast.radius_m >= System.sphere(destination):
		return G.reject("The rehearsal did not settle into a bound orbit inside this sphere.")
	best.distance_m = maxf(absf(best.periapsis_m - target_m), absf(best.apoapsis_m - target_m))
	return best


## Only compact sampled data leaves the worker. Never hand a flight object
## or an order queue to the UI.
static func refine(craft: Craft, clock_s: float, offer: Dictionary, cancel := Callable()) -> Dictionary:
	var attempts := []
	var inbound: Dictionary
	if offer.get("escape_s") != null and offer.get("nodes", []).size() == 3:
		inbound = Cruise.rehearse(craft, clock_s, offer, AIM_M, cancel)
		if inbound.ok:
			attempts.append(inbound.departure)
	else:
		inbound = departure(craft, clock_s, offer, cancel)
	if not inbound.ok:
		return inbound
	attempts.append(inbound)
	var next_epoch: float = clock_s + inbound.cutoff.state.elapsed_s - craft.state.elapsed_s
	var final := capture(inbound.cutoff, next_epoch, inbound, offer.target_altitude_m, cancel)
	if not final.ok:
		return final
	attempts.append(final)
	var result := Trial.deliver(craft, clock_s, offer, attempts)
	result.converged = result.speed_mps <= MATCH_MPS and result.distance_m <= AIM_M
	return result
