extends RefCounted
## A disposable guidance queue and cloned rigid body. Flight and rehearsal
## both use the same impulse accounting, pointing and physical tick rate.
const Queue = preload("res://core/maneuvers/queue.gd")
const Forecast = preload("res://core/astrodynamics/forecast.gd")
const System = Forecast.System
const Patch = Forecast.Patch
const Coast = Forecast.Coast
const G = Forecast.G
const F = System.F
const Drive = Queue.Drive
const Craft = Queue.Craft


static func interrupted(cancel: Callable) -> bool:
	return cancel.is_valid() and cancel.call()


# A changing-mass engine supplies more acceleration at cutoff. Estimate the
# impulse centroid by integrating t * T / (m - t·flow) over the firing time.
static func lead(s: Dictionary, drive: Dictionary, dv: float) -> float:
	var x: float = dv / drive.exhaust_mps
	var duration: float = Drive.cost(s.mass_kg, dv, drive.exhaust_mps) / drive.flow_kg_s
	var fraction := 0.5 + x / 12.0 if x < 0.001 else 1.0 / (1.0 - exp(-x)) - 1.0 / x
	return drive.spool_s + duration * fraction


static func _tick(trace: Array, s: Dictionary) -> void:
	var age: float = s.tick / float(s.hz)
	if trace and trace.back().epoch_s == age:
		return
	trace.append({"primary": System.primary(s.environment), "epoch_s": age,
		"position_m": s.position_m.duplicate(), "velocity_mps": s.velocity_mps.duplicate()})


# A passive centre of mass can coast analytically while its attitude
# still needs one gyroscopic solve per tick. Keep those waits interruptible
# using the same worker polling interval as maneuver rehearsals.
static func _numerical_from(s: Dictionary, drive: Dictionary) -> float:
	if drive.solid or s.contact_count > 0 or s.environment.mu == 0.0 \
			or F.free_turn(s.attitude_q, s.angular_rps, s.inertia_kg_m2, s.wheel_nms, 0.0).is_empty():
		return s.elapsed_s
	if s.environment.density_kg_m3 <= 0.0 or s.periapsis_m >= Coast.ATMOSPHERE_M:
		return INF
	if s.altitude_m <= Coast.ATMOSPHERE_M:
		return s.elapsed_s
	var c := Coast.new()
	if c.read(s) and c.events.has("ENTRY"):
		return c.epoch_s + c.events.ENTRY.time_s
	return INF


static func ignite(source: Craft, node: Dictionary, deadline: float, cancel: Callable,
		incoming_entry_s := INF) -> Dictionary:
	if interrupted(cancel):
		return G.reject("Cancelled")
	var actor := Drive.clone(source)
	if not actor:
		return G.reject("Could not isolate this flight.")
	var orders := Queue.new()
	if not orders.command(actor, "add", node) or not orders.command(actor, "arm"):
		return G.reject(orders.reason)
	var drive := Drive.read(actor)
	var turn: float = node.epoch_s - Queue.Pilot.lead(actor.state, drive)
	var poll_from := minf(incoming_entry_s, _numerical_from(actor.state, drive)) if cancel.is_valid() else INF
	var trace := []
	var cutoffs := []
	var trigger := ceili(node.epoch_s * actor.state.hz)
	var observe := func(kind: String, _time: float):
		if kind.begins_with("Maneuver complete"):
			_tick(trace, actor.state)
			# Retain the exact instant before the coasting tail of this
			# advance. A later guidance queue neutralizes its controls and
			# takes a fresh analytical anchor from this state.
			cutoffs.append(Drive.clone(actor))
	while orders.active():
		if interrupted(cancel):
			return G.reject("Cancelled")
		var age: float = actor.state.elapsed_s
		if age >= deadline:
			return G.reject("The engine is still firing at the next orbital event.")
		# Keep analytical coasts in one request. Poll between batches
		# of numerical work without changing the rigid or guidance tick.
		var step := minf(deadline - age, maxf(1.0, turn - age))
		if age < turn:
			step = minf(step, maxf(poll_from - age, 512.0 / actor.state.hz))
		# The queue can finish within the last batch. Record the exact
		# trigger tick here and the actual cutoff tick in its observer.
		if actor.state.tick >= trigger:
			_tick(trace, actor.state)
		else:
			step = minf(step, (trigger - actor.state.tick - actor.state.partial_tick) / float(actor.state.hz))
		if not orders.advance(actor, step, observe):
			return G.reject(orders.reason)
		if actor.state.elapsed_s == age:
			return G.reject("The clock cannot represent this firing interval.")
	if orders.status != "Maneuver complete":
		return G.reject("Rehearsal stopped. " + orders.status)
	if trace.size() < 2 or not cutoffs or not cutoffs.front():
		return G.reject("No physical firing interval was recorded.")
	trace.front().command = node.duplicate()
	return {"ok": true, "actor": actor, "cutoff": cutoffs.front(), "node": node.duplicate(),
		"trace": trace, "record": orders.snapshot().history.back()}


static func approach(s: Dictionary, v: Array, epoch_s: float, destination: String, span_s: float) -> Dictionary:
	var hit := Patch.first(s.position_m, v, System.primary(s.environment), epoch_s, span_s)
	if hit.get("destination") != destination:
		return {}
	var c := Patch.arc(hit.position_m, hit.velocity_mps, destination, hit.epoch_s)
	return {"hit": hit, "coast": c} if c else {}


static func prepare(craft: Craft, clock_s: float, offer: Dictionary, cancel := Callable()) -> Dictionary:
	if interrupted(cancel):
		return G.reject("Cancelled")
	if not craft or craft.state.is_empty() or not offer.get("ok", false) or not is_finite(clock_s):
		return G.reject("Prepare a transfer estimate first.")
	var drive := Drive.read(craft)
	if drive.thrust_n <= 0.0 or drive.exhaust_mps <= 0.0:
		return G.reject("No available thrust on the active stage.")
	if offer.required_mps > drive.available_mps:
		return G.reject("The active stage is short by %.1f m/s." % (offer.required_mps - drive.available_mps))
	var s := craft.state
	var age: float = s.tick / float(s.hz)
	var launch_epoch: float = clock_s - s.elapsed_s
	var coast := Coast.new()
	if not coast.read(s):
		return G.reject("Cannot project the current departure state.")
	var impulse: Dictionary = offer.nodes.front()
	var instant := coast.at(impulse.epoch_s - age)
	if not instant or impulse.epoch_s < s.elapsed_s:
		return G.reject("The proposed departure is in the past or beyond contact.")
	var vector := G.vector(G.axes(instant.position_m, instant.velocity_mps), impulse)
	var trigger: float = maxf(s.elapsed_s, impulse.epoch_s - lead(s, drive, F.norm(vector)))
	var ignition: float = ceili(trigger * s.hz) / float(s.hz)
	var start := coast.at(ignition - age)
	var axes := G.axes(start.position_m, start.velocity_mps)
	var node := G.terms(axes, trigger, vector)
	return {"ok": true, "node": node, "vector": vector, "instant": instant,
		"launch_epoch": launch_epoch, "axes": axes}


static func deliver(craft: Craft, clock_s: float, offer: Dictionary, attempts: Array) -> Dictionary:
	var result := offer.duplicate(true)
	result.nodes = []
	result.firings = []
	result.trials = 0
	result.required_mps = 0.0
	for trial in attempts:
		result.nodes.append(trial.node)
		result.firings.append(trial.trace)
		result.trials += trial.trials
		result.required_mps += trial.record.spent_mps
	var last: Dictionary = attempts.back()
	var launch_epoch: float = clock_s - craft.state.elapsed_s
	result.encounter_s = attempts[-2].hit.epoch_s - launch_epoch
	if attempts.size() == 3:
		result.escape_s = attempts.front().hit.epoch_s - launch_epoch
	result.arrival_s = last.record.ended_s
	result.finite = true
	result.fuel_kg = last.actor.state.burned_kg - craft.state.burned_kg
	for key in ["periapsis_m", "apoapsis_m", "approach_mps", "distance_m", "speed_mps"]:
		result[key] = last[key]
	return result
