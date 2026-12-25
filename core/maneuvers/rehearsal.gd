extends RefCounted
## Forked execution. All steering, propellant and trajectory integration run
## through the same command path as the flight desk. No display frame input.
const Craft = preload("res://core/rigid/craft.gd")
const Drive = preload("res://core/maneuvers/drive.gd")
const Estimate = preload("res://core/maneuvers/estimate.gd")
const Encounter = preload("res://core/maneuvers/encounter.gd")
const G = preload("res://core/maneuvers/geometry.gd")


static func _grid(nodes: Array, now: float, span: float, steps: int) -> Array:
	var moments := {}
	for i in range(1, steps + 1):
		moments[span * (float(i) / steps)] = true
	for item in nodes:
		if item.epoch_s <= now + span:
			moments[maxf(0.0, item.epoch_s - now)] = true
	var ordered := moments.keys()
	ordered.sort()
	return ordered


static func run(source, craft: Craft, span: float, samples: int, companion: Craft, cancelled: Callable) -> Dictionary:
	var error := Estimate.settings(craft, span, samples, companion)
	if error:
		return G.reject(error)
	if cancelled.is_valid() and cancelled.call():
		return G.reject("Cancelled")
	var actor := Drive.clone(craft)
	var visitor := Drive.clone(companion) if companion else null
	var rehearsal = source.get_script().new()
	var record: Dictionary = source.snapshot()
	if not actor or (companion and not visitor) or not rehearsal.restore(record, actor):
		return G.reject("Unable to fork the maneuver program and its physical vehicle.")
	if not rehearsal.active() and record.nodes:
		if not rehearsal.command(actor, "arm"):
			return G.reject(rehearsal.reason)
	var now: float = craft.state.elapsed_s
	var out := G.trace("Finite rehearsal")
	out.points.append(G.point(actor.state, now))
	if visitor:
		out.companion.append(G.sample(visitor.state.position_m, visitor.state.velocity_mps, now, now))
	var observe := func(kind: String, epoch: float):
		var marker := G.sample(actor.state.position_m, actor.state.velocity_mps, epoch, now)
		marker.kind = kind
		out.events.append(marker)
	var cursor := 0
	var last := 0.0
	for t in _grid(record.nodes, now, span, samples):
		while t > last:
			if cancelled.is_valid() and cancelled.call():
				return G.reject("Cancelled")
			# Bound work between checks on a cancellable background job.
			# The controller still chooses all actual guidance boundaries.
			var dt: float = minf(t - last, 512.0 / actor.state.hz) if cancelled.is_valid() else t - last
			if not rehearsal.advance(actor, dt, observe):
				return G.reject(rehearsal.reason)
			if visitor and not visitor.advance(dt):
				return G.reject(visitor.reason)
			if last + dt == last:
				return G.reject("Insufficient time resolution for the requested forecast.")
			last += dt
		var here := G.point(actor.state, now)
		if t > 0.0:
			out.points.append(here)
			if visitor:
				out.companion.append(G.sample(visitor.state.position_m, visitor.state.velocity_mps, here.epoch_s, now))
		while cursor < record.nodes.size() and record.nodes[cursor].epoch_s - now <= t:
			out.nodes.append(G.marker(record.nodes[cursor], here))
			cursor += 1
	out.orbit = G.orbit(actor.state)
	out.fuel_kg = actor.state.burned_kg - craft.state.burned_kg
	out.impulse_ns = actor.state.impulse_ns - craft.state.impulse_ns
	out.propellants = actor.propellants()
	out.status = rehearsal.status
	out.history = rehearsal.snapshot().history
	out.closest = Encounter.closest(out.points, out.companion)
	return out
