extends RefCounted
## Fly detached copies using the flightline's finite-thrust controller. A
## trial ends at the exact control tick of cutoff, before the remainder of
## a batching interval can add another moment of free fall.
const Monitor = preload("res://core/descent/monitor.gd")
const Queue = Monitor.Queue
const Craft = Monitor.Craft
const Ground = Monitor.Ground
const Drive = Queue.Drive
const G = Queue.G


static func cancelled(stop: Callable) -> bool:
	return stop.is_valid() and stop.call()


static func fly(source: Craft, nodes: Array, stop: Callable) -> Dictionary:
	if cancelled(stop):
		return G.reject("Cancelled")
	var actor := Drive.clone(source)
	if not actor:
		return G.reject("The flight could not be copied.")
	var pilot := Queue.new()
	if not pilot.command(actor, "replace", {"nodes": nodes}) or not pilot.command(actor, "arm"):
		return G.reject(pilot.reason)
	var drive := Drive.read(actor)
	if drive.flow_kg_s <= 0.0 or drive.thrust_n <= 0.0:
		return G.reject("No usable thrust for the next burn.")
	var turn := Queue.Pilot.lead(actor.state, drive)
	# Search during this pass. Once past the final trigger, allow a full
	# slew and the entire remaining full-flow firing interval to converge.
	var deadline: float = nodes.back().epoch_s + turn + drive.usable_kg / drive.flow_kg_s
	var state := {"completed": 0, "cut": {}, "early": false}
	var observe := func(kind: String, _time: float):
		if kind == "Touchdown" and not state.cut:
			state.early = true
		elif kind.begins_with("Maneuver complete"):
			state.completed += 1
			if state.completed == nodes.size():
				state.cut = actor.snapshot()
	while pilot.active() and not state.early:
		if cancelled(stop):
			return G.reject("Cancelled")
		var age: float = actor.state.elapsed_s
		var wait: float = nodes[state.completed].epoch_s - turn - age
		# One second is just a cancellation point while the pilot flies.
		# It does not change the controller rate, elapsed ticks or pose.
		var step := minf(deadline - age, maxf(1.0, wait))
		if step <= 0.0:
			return G.reject("Guidance did not settle in the available firing window.")
		if not pilot.advance(actor, step, observe):
			return G.reject(pilot.reason)
		if actor.state.elapsed_s == age:
			return G.reject("The firing interval exceeds clock precision.")
		if actor.state.environment != source.state.environment:
			return G.reject("The proposed trajectory leaves the local gravity field.")
	if state.early:
		return {"ok": false, "early": true, "reason": "Contact before cutoff."}
	if not state.cut:
		return G.reject("Guidance stopped. " + pilot.status)
	if not actor.restore(state.cut):
		return G.reject(actor.reason)
	return {"ok": true, "actor": actor, "history": pilot.snapshot().history}


## Confirm a continuous flight from the original orbit to the first actual
## solver contact. No restraint, fuel transfer or control is added here.
static func confirm(source: Craft, nodes: Array, stop: Callable) -> Dictionary:
	var replay := fly(source, nodes, stop)
	if not replay.ok:
		return replay
	var actor: Craft = replay.actor
	var reading := Monitor.read(actor)
	if not reading.ok or not reading.contact:
		return G.reject("No local surface crossing after cutoff.")
	var contact: Dictionary = reading.contact
	var result := {}
	var observe := func(kind: String, age: float):
		if kind == "Touchdown" and not result:
			result.arrival_s = age
			result.site = Ground.sample(actor.state, actor.state.environment, actor.launch_epoch_s() + age)
			result.impact_mps = actor.state.impact_mps
	if cancelled(stop):
		return G.reject("Cancelled")
	if not actor.advance(contact.delay_s + 2.0/actor.state.hz, observe):
		return G.reject(actor.reason)
	if not result:
		return G.reject("The solver did not confirm the projected contact.")
	result.merge({"ok": true, "reason": "", "nodes": nodes.duplicate(true), "history": replay.history,
		"vertical_mps": contact.track.vertical_mps, "horizontal_mps": contact.track.horizontal_mps,
		"propellant_kg": actor.state.burned_kg - source.state.burned_kg, "remaining_kg": actor.state.fuel_kg})
	return result
