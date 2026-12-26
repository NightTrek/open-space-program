extends RefCounted
## Adapt the atlas forecast to the burn planner. A path has one plotting
## origin. At every burn the orbital axes and altitude are local to its
## actual primary, even when the path spans several changes of gravity.
const Forecast = preload("res://core/astrodynamics/forecast.gd")
const Queue = preload("res://core/maneuvers/queue.gd")
const System = Forecast.System
const G = Forecast.G


static func _row(value: Dictionary, path: Forecast) -> Dictionary:
	var row := value.duplicate()
	if row.get("frame", row.primary) != path.primary:
		var epoch := path.world_s + float(row.time_s)
		row.merge(System.convert(row.position_m, row.velocity_mps, row.primary, path.primary, epoch), true)
	row.frame = path.primary
	row.epoch_s = path.elapsed_s + row.time_s
	return row


static func _times(path: Forecast, steps: int) -> Array:
	var times := {0.0: true}
	times[path.end_s] = true
	for i in range(1, steps):
		times[path.end_s * (float(i) / steps)] = true
	for event in path.events:
		times[event.time_s] = true
	var ordered := times.keys()
	ordered.sort()
	return ordered


static func _orbit(path: Forecast) -> Dictionary:
	var local := path.at(path.end_s)
	local.environment = System.environment(local.primary)
	var result := G.orbit(local)
	result.primary = local.primary
	return result


static func predict(craft, nodes: Array, span_s: float, steps: int, companion,
		progress: Dictionary, offer: Dictionary, launch_epoch_s: float) -> Dictionary:
	var error := Queue.Estimate.settings(craft, span_s, steps, companion)
	if error:
		return G.reject(error)
	var path := Forecast.new()
	var clock: float = launch_epoch_s + craft.state.elapsed_s
	var measured: bool = offer.get("finite", false) and offer.has("firings")
	if measured:
		var trial := offer.duplicate()
		trial.nodes = nodes
		if not path.rehearse(craft.state, clock, span_s, trial):
			return G.reject(path.reason)
	elif not path.build(craft.state, clock, span_s, nodes, progress):
		return G.reject(path.reason)
	if path.primary == "local":
		return Queue.Estimate.predict(craft, nodes, span_s, steps, companion, progress)
	var target := Forecast.new()
	if companion and not target.build(companion.state, clock, span_s):
		return G.reject(target.reason)
	var out := G.trace("Measured transfer" if measured else "Impulsive estimate")
	out.measured = measured
	for t in _times(path, steps):
		var value := path.at(t, path.primary)
		if not value:
			return G.reject("No orbital solution at this time.")
		var point := _row(value, path)
		out.points.append(point)
		if companion and out.companion.size() == out.points.size() - 1:
			var elapsed: float = t + (path.world_s - target.world_s)
			var other := target.at(elapsed, path.primary)
			if not other and elapsed < 0 and not target.legs.is_empty():
				# The companion's latest completed tick is fractionally newer.
				var local: Dictionary = target.legs.front().coast.at(elapsed)
				if local:
					other = local
					other.primary = target.primary
			if other:
				other.time_s = t
				out.companion.append(_row(other, path))
	for event in path.events:
		if event.kind != "BURN":
			out.events.append(_row(event, path))
	for burn in path.burns:
		out.nodes.append(_row(burn, path))
	out.orbit = _orbit(path)
	var drive := Queue.Drive.read(craft)
	out.fuel_kg = offer.fuel_kg if measured else Queue.Drive.cost(craft.state.mass_kg, path.total_delta_mps, drive.exhaust_mps)
	if path.total_delta_mps > drive.available_mps:
		out.status = "Estimate exceeds active stage capability"
	if companion:
		out.closest = Queue.Rehearsal.Encounter.closest(out.points, out.companion)
	return out
