extends RefCounted
## A Lambert arc supplies a departure guess. Each correction is measured by
## actually flying a fresh pair of isolated rigid bodies to the second cutoff.
const Craft = preload("res://core/rigid/craft.gd")
const F = Craft.F
const G = preload("res://core/maneuvers/geometry.gd")
const Drive = preload("res://core/maneuvers/drive.gd")
const Estimate = preload("res://core/maneuvers/estimate.gd")
const Lambert = preload("res://core/maneuvers/lambert.gd")
const Coast = preload("res://core/projection/coast.gd")
const POSITION_M := 1.0
const MATCH_MPS := 0.003


static func _forecast(craft: Craft, dt: float) -> Dictionary:
	var seconds: float = dt + craft.state.partial_tick / float(craft.state.hz)
	if craft.reference:
		return craft.reference.after(craft.state, seconds)
	var orbit := Coast.new()
	if not orbit.read(craft.state):
		return {}
	var point := orbit.at(seconds)
	if point:
		point.environment = craft.state.environment
	return point


static func _seed(initial: Dictionary, goal: Dictionary, when: float,
		span: float, drive: Dictionary) -> Dictionary:
	var p: Array = initial.position_m
	var v: Array = initial.velocity_mps
	var transfer := Lambert.solve(p, v, goal.position_m, span, initial.environment.mu)
	if transfer.is_empty():
		return G.reject("No single-arc solution at this transfer time.")
	var dv0 := F.add(transfer.launch, v, -1.0)
	var dv1 := F.add(goal.velocity_mps, transfer.arrival, -1.0)
	var launch := G.terms(G.axes(p, v), when, dv0)
	var capture := G.terms(G.axes(goal.position_m, transfer.arrival), when + span, dv1)
	var cost := F.norm(dv0) + F.norm(dv1)
	if cost > drive.available_mps:
		return G.reject("This transfer needs %.2f m/s. Active propulsion offers %.2f m/s." % [cost, drive.available_mps])
	var path := Coast.new()
	if not path.read({"position_m": p, "velocity_mps": transfer.launch, "environment": initial.environment}):
		return G.reject("Unable to propagate the transfer arc.")
	if path.events.has("CONTACT") and path.events.CONTACT.time_s < span:
		return G.reject("This transfer intersects the surface before arrival.")
	return {"ok": true, "nodes": [launch, capture]}


static func _trial(source, craft: Craft, companion: Craft, plan: Array, cancel: Callable,
		endpoint: Callable) -> Dictionary:
	var actor := Drive.clone(craft)
	var visitor := Drive.clone(companion)
	var pilot = source.get_script().new()
	if not actor or not visitor or not pilot.command(actor, "replace", {"nodes": plan}) or not pilot.command(actor, "arm"):
		return G.reject("Unable to prepare a rehearsal for this pair.")
	var end := {}
	var arrival: float = plan[1].epoch_s
	var mark := func(kind: String, when: float):
		if kind.begins_with("Maneuver complete"):
			if endpoint.is_valid() and end.has("epoch_s"):
				# The queue can finish inside an advance. Sample the physical
				# cutoff, independent of how much of that batch remains.
				end.actor = Drive.clone(actor)
			end.epoch_s = when
			end.p = actor.state.position_m.duplicate()
			end.v = actor.state.velocity_mps.duplicate()
			end.environment = actor.state.environment
	while pilot.active():
		if cancel.is_valid() and cancel.call():
			return G.reject("Cancelled")
		var span: float = arrival - actor.state.elapsed_s
		if span <= 0.0:
			span = 1.0
		if cancel.is_valid():
			span = minf(span, 512.0 / actor.state.hz)
		if not pilot.advance(actor, span, mark):
			return G.reject(pilot.reason)
		if actor.state.phase in ["secured", "runway", "pad"]:
			return G.reject("The trial reached the surface before matching velocities.")
	var log: Array = pilot.snapshot().history
	if log.size() != 2 or pilot.status != "Maneuver complete":
		return G.reject("Finite transfer interrupted • " + pilot.status)
	if endpoint.is_valid():
		if not end.get("actor"):
			return G.reject("Unable to capture the final maneuver state.")
		var result: Dictionary = endpoint.call(end.actor, visitor, end.epoch_s, true)
		if not result.ok:
			return result
		result.merge({"nodes": plan, "history": log,
			"fuel_kg": end.actor.state.burned_kg - craft.state.burned_kg,
			"distance_m": F.norm(result.correction_m), "speed_mps": F.norm(result.correction_mps)})
		return result
	if not visitor.advance(end.epoch_s - craft.state.elapsed_s):
		return G.reject(visitor.reason)
	# A finite burn can cross a moving sphere even when the impulsive
	# departure and arrival shared one primary. Compare in the actor frame.
	var peer: Dictionary = visitor.state
	if peer.environment != end.environment:
		var frame := visitor.reference.in_frame(peer, end.environment) if visitor.reference else {}
		if not frame:
			return G.reject("Unable to compare the vehicles in a common gravity frame.")
		if frame.has("position_m"):
			peer = frame
	var dp := F.add(peer.position_m, end.p, -1.0)
	var dv := F.add(peer.velocity_mps, end.v, -1.0)
	return {"ok": true, "reason": "", "epoch_s": end.epoch_s, "nodes": plan,
		"distance_m": F.norm(dp), "speed_mps": F.norm(dv), "correction_m": dp, "correction_mps": dv,
		"fuel_kg": actor.state.burned_kg - craft.state.burned_kg, "history": log}


## Optional endpoint(actor, visitor, age_s, measured) receives isolated
## vehicles. Return a seed position, velocity and environment on first call,
## then the measured position and velocity corrections at each trial cutoff.
static func solve(source, craft: Craft, companion: Craft, departure: float, span: float, cancel: Callable,
		endpoint := Callable()) -> Dictionary:
	if not companion or not is_finite(departure) or span <= 0.0:
		return G.reject("Choose a companion, departure epoch and positive transfer time.")
	var error := Estimate.settings(craft, departure + span, 1, companion)
	if error:
		return G.reject(error)
	if cancel.is_valid() and cancel.call():
		return G.reject("Cancelled")
	var delay: float = departure - craft.state.elapsed_s
	if delay < 0:
		return G.reject("Choose a departure at or after this flight's current time.")
	var initial := _forecast(craft, delay)
	var goal: Dictionary
	if endpoint.is_valid():
		goal = endpoint.call(Drive.clone(craft), Drive.clone(companion), departure + span, false)
		if not goal.ok:
			return goal
	else:
		goal = _forecast(companion, delay + span)
	if not initial or not goal:
		return G.reject("A coasting trajectory does not reach this encounter epoch.")
	if initial.environment.mu != goal.environment.mu or initial.environment.radius_m != goal.environment.radius_m:
		return G.reject("The endpoints have different gravity centres. Inspect the encounter in Atlas first.")
	var drive := Drive.read(craft)
	var best := {}
	var score := INF
	var attempts := 0
	while true:
		var plan := _seed(initial, goal, departure, span, drive)
		if not plan.ok:
			return plan if best.is_empty() else best
		var trial := _trial(source, craft, companion, plan.nodes, cancel, endpoint)
		if not trial.ok:
			return trial if trial.reason == "Cancelled" or not best else best
		attempts += 1
		trial.trials = attempts
		var miss := maxf(trial.distance_m / POSITION_M, trial.speed_mps / MATCH_MPS)
		trial.converged = miss <= 1.0
		if miss >= score:
			break
		best = trial
		if trial.converged:
			break
		# The ideal endpoint has unit sensitivity to its assigned position
		# and velocity. Feed the observed finite-arc residual back into both.
		var p := F.add(goal.position_m, trial.correction_m)
		var v := F.add(goal.velocity_mps, trial.correction_mps)
		if p == goal.position_m and v == goal.velocity_mps:
			break
		goal = {"position_m": p, "velocity_mps": v}
		score = miss
	return best
