extends RefCounted
## Adapt the atlas forecast to the burn planner. A path has one plotting
## origin. At every burn the orbital axes and altitude are local to its
## actual primary, even when the path spans several changes of gravity.
const Forecast = preload("res://core/astrodynamics/forecast.gd")
const Queue = preload("res://core/maneuvers/queue.gd")
const System = Forecast.System
const G = Forecast.G


static func _row(value: Dictionary, path: Forecast, capture := -1.0) -> Dictionary:
	var row := value.duplicate()
	if row.get("frame", row.primary) != path.primary:
		var epoch := path.world_s + float(row.time_s)
		row.merge(System.convert(row.position_m, row.velocity_mps, row.primary, path.primary, epoch), true)
	row.frame = path.primary
	row.epoch_s = capture if capture >= 0.0 and row.time_s == capture - path.elapsed_s else path.elapsed_s + row.time_s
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


# A desk offer adds temporary IDs to the two commands. The original
# rendezvous must still describe both impulses, including their ages.
static func _capture(state: Dictionary, peer: Dictionary, nodes: Array, span: float, offer: Dictionary) -> float:
	if not offer.get("ok", false) or not offer.has_all(["trials", "distance_m", "speed_mps"]) \
			or not offer.get("nodes") is Array or offer.nodes.size() != 2 or nodes.size() != 2:
		return -1.0
	for i in nodes.size():
		if not nodes[i] is Dictionary or not offer.nodes[i] is Dictionary:
			return -1.0
		for field in ["epoch_s", "forward_mps", "outward_mps", "normal_mps"]:
			if not is_same(nodes[i].get(field), offer.nodes[i].get(field)):
				return -1.0
	# Departure is relative to the displayed age, including the
	# pending fraction. An expired offer is just an ordinary node list.
	if not G.F.number(nodes.front().get("epoch_s")) or not G.F.number(nodes.back().get("epoch_s")) \
			or nodes.front().epoch_s < state.elapsed_s or not System.primary(state.environment):
		return -1.0
	# Compare the requested interval with the displayed age. A manual
	# stop even one representable instant before arrival stays earlier.
	var age: float = nodes.back().epoch_s
	if span < age - state.elapsed_s:
		return -1.0
	# At the same range clock, matching rates and pending fractions put
	# both poses on the same grid even if the flights launched apart.
	# A longer preview then uses the ordinary two-node path.
	if span > age - state.tick / float(state.hz) and state.hz == peer.hz \
			and state.partial_tick == peer.partial_tick:
		return -1.0
	return age


static func predict(craft, nodes: Array, span_s: float, steps: int, companion,
		progress: Dictionary, offer: Dictionary, launch_epoch_s: float) -> Dictionary:
	var error := Queue.Estimate.settings(craft, span_s, steps, companion)
	if error:
		return G.reject(error)
	var path := Forecast.new()
	var clock: float = launch_epoch_s + craft.state.elapsed_s
	var measured: bool = offer.get("finite", false) and offer.has("firings")
	var capture := -1.0
	# A command outside the window must not change the current coast.
	# Pair empty drafts and remaining impulses on that clock too.
	# Measured and interplanetary offers retain their own paths.
	var paired: bool = companion and not offer.has("firings") \
		and not offer.has("arrival_s") and not offer.has("destination") \
		and companion.state.has_all(["tick", "hz", "partial_tick", "elapsed_s"])
	if paired:
		if not progress:
			capture = _capture(craft.state, companion.state, nodes, span_s, offer)
		if capture >= 0.0:
			# The first point is the last solved tick. Include the capture
			# without shortening a longer forecast.
			span_s = maxf(span_s, capture - craft.state.tick / float(craft.state.hz))
		if not path.build_pair(craft.state, clock, span_s, nodes, capture >= 0.0, progress):
			return G.reject(path.reason)
		if path.burns.size() != nodes.size():
			capture = -1.0 # Contact cut the coast short.
	elif measured:
		var trial := offer.duplicate()
		trial.nodes = nodes
		if not path.rehearse(craft.state, clock, span_s, trial):
			return G.reject(path.reason)
	elif not path.build(craft.state, clock, span_s, nodes, progress):
		return G.reject(path.reason)
	if path.primary == "local":
		return Queue.Estimate.predict(craft, nodes, span_s, steps, companion, progress)
	var target := Forecast.new()
	var offset := 0.0
	var peer_span := span_s
	var peer_capture := -1.0
	if companion:
		# Either craft can have the older pose. Build through the same
		# instant we will sample, even at different simulation rates.
		if paired:
			var peer: Dictionary = companion.state
			if not G.F.number(peer.partial_tick) or not G.F.number(peer.hz) or peer.hz <= 0.0:
				return G.reject("Invalid solver phase.")
			var pending: float = peer.partial_tick / peer.hz
			offset = pending - path.pending_s
			peer_span = maxf(span_s, path.end_s) + offset
			if capture >= 0.0:
				# Evaluate the command from its age, even when it is now
				# inside the forecast. Shifting the rounded actor time can
				# move this sample by a representable step.
				if peer.elapsed_s == craft.state.elapsed_s:
					peer_capture = capture - peer.tick / float(peer.hz)
				else:
					peer_capture = (capture - craft.state.elapsed_s) + pending
				peer_span = maxf(peer_capture, peer_span)
			if not target.build_pair(peer, clock, maxf(0.0, peer_span), [], false):
				return G.reject(target.reason)
		else:
			if not target.build(companion.state, clock, span_s):
				return G.reject(target.reason)
			offset = path.world_s - target.world_s
	var out := G.trace("Measured transfer" if measured else "Impulsive estimate")
	out.measured = measured
	for t in _times(path, steps):
		var value := path.at(t, path.primary)
		if not value:
			return G.reject("No orbital solution at this time.")
		if paired:
			# Re-adding the leg start can move the actor's time by one
			# representable step. Both points came from this grid time.
			value.time_s = t
		var point := _row(value, path, capture)
		out.points.append(point)
		if companion and out.companion.size() == out.points.size() - 1:
			var elapsed: float = t + offset
			if capture >= 0.0 and t == capture - path.elapsed_s:
				elapsed = peer_capture
			var other := target.at(elapsed, path.primary)
			if not other and elapsed < 0 and not target.legs.is_empty():
				# The companion's latest completed tick is fractionally newer.
				var local: Dictionary = target.legs.front().coast.at(elapsed)
				if local:
					other = local
					other.primary = target.primary
			if other:
				other.time_s = t
				out.companion.append(_row(other, path, capture))
	for event in path.events:
		if event.kind != "BURN":
			out.events.append(_row(event, path))
	for burn in path.burns:
		out.nodes.append(_row(burn, path, capture))
	out.orbit = _orbit(path)
	var drive := Queue.Drive.read(craft)
	out.fuel_kg = offer.fuel_kg if measured else Queue.Drive.cost(craft.state.mass_kg, path.total_delta_mps, drive.exhaust_mps)
	if path.total_delta_mps > drive.available_mps:
		out.status = "Estimate exceeds active stage capability"
	if companion:
		out.closest = Queue.Rehearsal.Encounter.closest(out.points, out.companion)
	return out
