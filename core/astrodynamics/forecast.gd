extends RefCounted
## A disposable, read-only prediction. Local burn epochs are craft ages.
## World ephemerides use the range clock at the last integrated tick. The
## partial tick is pending solver time, never an extra coast or an impulse.
const Firing = preload("res://core/astrodynamics/firing.gd")
const Patch = preload("res://core/astrodynamics/patch.gd")
const G = preload("res://core/maneuvers/geometry.gd")
const System = Patch.System
const Origins = preload("res://core/astrodynamics/origins.gd")
const Coast = Patch.Coast
const F = System.F
var reason := ""
var primary := ""
var world_s := 0.0
var pending_s := 0.0
var _range_clock_s := 0.0
var elapsed_s := 0.0
var end_s := 0.0
var total_delta_mps := 0.0
var legs := []
var events := []
var burns := []
var _source_key: Variant


## A range forecast binds the identity it observed. An explicitly empty
## key denotes an isolated trial, even if its field resembles a real body.
## Legacy analytics can still construct an unbound forecast with no input.
func _init(source_key: Variant = null) -> void:
	_source_key = source_key.duplicate() if source_key is Dictionary else source_key


func initial_key() -> Dictionary:
	if not primary or primary == "local":
		return {}
	var key := Origins.HOME.duplicate()
	key.body_id = primary
	return key


## Time of the peer's first point, measured from this trajectory's first
## point. Subtract the range clocks before applying fractional solver lag.
func peer_offset_s(peer: RefCounted) -> float:
	return (peer._range_clock_s - _range_clock_s) + (pending_s - peer.pending_s)


func _reset(error := "") -> bool:
	legs = []
	events = []
	burns = []
	primary = ""
	end_s = 0.0
	total_delta_mps = 0.0
	reason = error
	return false


func build(state: Dictionary, clock_s: float, span_s: float, nodes: Array = [], progress: Dictionary = {}) -> bool:
	return _plan(state, clock_s, span_s, nodes, progress, [])


## Give both tracks the same requested endpoint. Only a matching offer
## can anchor an impulse to the commanded age inside that interval.
func build_pair(state: Dictionary, clock_s: float, span_s: float, nodes: Array,
		capture: bool, progress: Dictionary = {}) -> bool:
	return _plan(state, clock_s, span_s, nodes, progress, [], true, capture)


## Rehearsed commands have a measured duration and do not create an
## instantaneous velocity jump. Their flight ages follow the solver ticks.
func rehearse(state: Dictionary, clock_s: float, span_s: float, offer: Dictionary) -> bool:
	if not offer.get("ok", false) or not offer.get("finite", false) or not offer.get("nodes") is Array \
			or not offer.get("firings") is Array or not offer.nodes or offer.nodes.size() != offer.firings.size():
		return _reset("Choose a completed engine rehearsal.")
	for trace in offer.firings:
		if not trace is Array or not trace or not trace.front() is Dictionary or not F.number(trace.front().get("epoch_s")):
			return _reset("Missing the measured firing interval.")
	return _plan(state, clock_s, span_s, offer.nodes, {}, offer.firings)


func _plan(state: Dictionary, clock_s: float, span_s: float, nodes: Array, progress: Dictionary, firings: Array,
		paired := false, capture := false) -> bool:
	_reset()
	var c := Coast.new()
	if not is_finite(clock_s + span_s) or span_s < 0.0:
		return _reset("Check the projection interval and current position.")
	var phase: Variant = state.get("partial_tick", 0.0)
	if not F.number(phase) or phase < 0.0 or phase >= 1.0:
		return _reset("Invalid solver phase.")
	world_s = clock_s
	_range_clock_s = clock_s
	pending_s = 0.0
	if phase > 0.0:
		if not state.has("tick") or not F.number(state.get("hz")) or state.hz <= 0.0:
			return _reset("Invalid solver phase.")
		pending_s = phase / state.hz
		world_s -= pending_s
	if not c.read_at_epoch(state, world_s):
		return _reset("Check the projection interval and current position.")
	elapsed_s = c.epoch_s
	var env := Coast.Orbit.environment(state.environment)
	if _source_key == null:
		primary = System.primary(env)
	elif _source_key is Dictionary and _source_key.is_empty():
		primary = "local"
	else:
		var expected := Origins.frame_environment(_source_key)
		if not expected or expected != env:
			return _reset("The flight and the forecast use different gravity frames.")
		primary = _source_key.body_id
	if not primary:
		primary = "local"
	for i in nodes.size():
		var item = nodes[i]
		if not item is Dictionary or not F.number(item.get("epoch_s")) or not F.valid([
			item.get("forward_mps"), item.get("outward_mps"), item.get("normal_mps")]):
			return _reset("Check each burn time and all three components.")
		if firings:
			var trace: Dictionary = firings[i].front()
			if state.has_all(["tick", "hz"]) and trace.epoch_s != ceilf(item.epoch_s * state.hz) / state.hz:
				return _reset("A burn time changed after the rehearsal.")
			if trace.has("command") and not trace.command.keys().all(func(k): return trace.command[k] == item.get(k)):
				return _reset("A burn changed after the rehearsal.")
	if progress and (not F.number(progress.get("started_s")) or not F.valid(progress.get("target_mps")) \
			or not F.valid(progress.get("delta_mps")) or not progress.get("id") is String):
		return _reset("Invalid remaining impulse.")
	var body := primary
	var index := 0
	while true:
		var trigger := INF
		if index < nodes.size():
			trigger = firings[index].front().epoch_s if firings else nodes[index].epoch_s
		# Adding the span to a solved age may round up to a command
		# whose delay is still one step outside the paired interval.
		var delay := trigger - elapsed_s
		var terminal := capture and index == nodes.size() - 1 and delay <= span_s
		var upcoming := index < nodes.size() and (terminal or trigger <= elapsed_s + span_s) \
			and (not paired or delay <= span_s)
		# A manual command already inside the interval may be its exact
		# endpoint, even if another command is scheduled later.
		terminal = terminal or (paired and upcoming and delay == span_s)
		var stop := maxf(end_s, delay) if upcoming else span_s
		var extent := c.horizon(stop - end_s) if stop > end_s else 0.0
		var transition := {}
		if body != "local" and extent > 0.0:
			transition = Patch.next(c, body, world_s + end_s, extent)
		if transition:
			extent = transition.time_s
		var start := end_s
		# Preserve the requested endpoint when the whole interval
		# was traversed, including an event at its very last instant.
		# Earlier contact or gravity changes keep their physical time.
		if paired and (terminal or not upcoming) and extent == stop - start:
			end_s = stop
		else:
			end_s += extent
		var leg := {"primary": body, "coast": c, "start_s": start, "finish_s": end_s, "duration_s": extent}
		legs.append(leg)
		_mark_events(leg)
		if transition:
			if end_s <= start and legs.size() > 1:
				return _reset("Gravity transition is below the available clock precision.")
			var target: String = transition.destination
			var kind := "ESCAPE" if System.BODIES[body].parent == target else "ENCOUNTER"
			var row := _sample(leg, c.at(extent), "")
			row.merge({"kind": kind, "destination": target})
			events.append(row)
			body = target
			env = System.environment(body)
			c = Patch.arc(transition.position_m, transition.velocity_mps, body, world_s + end_s)
			if not c:
				return _reset("Could not continue in the new gravity frame.")
			continue
		if not upcoming or extent < stop - start or c.kind == "Grounded" or (c.events.has("CONTACT") and c.span_s <= extent):
			break
		var at_burn := c.at(extent)
		if not at_burn:
			return _reset("A singular orbit ends before this maneuver.")
		var age := trigger if terminal else elapsed_s + end_s
		var mark := G.marker(nodes[index], G.sample(at_burn.position_m, at_burn.velocity_mps, age, elapsed_s))
		mark.primary = body
		var dv := G.vector(mark.axes, nodes[index])
		if progress and progress.started_s >= 0.0 and progress.id == nodes[index].get("id"):
			dv = F.add(progress.target_mps, progress.delta_mps, -1.0)
			mark.merge(G.terms(mark.axes, elapsed_s + end_s, dv), true)
		total_delta_mps += F.norm(dv)
		burns.append(mark)
		var event := _sample(leg, at_burn, "")
		if terminal:
			event.time_s = end_s
			event.epoch_s = world_s + end_s
		event.merge({"kind": "BURN", "index": index})
		events.append(event)
		var p_after: Array = mark.position_m
		var v_after := F.add(mark.velocity_mps, dv)
		if firings:
			var firing := Firing.new()
			if trigger < elapsed_s + start or not firing.record(firings[index], body, env, world_s + end_s):
				return _reset("The rehearsal and the coast disagree on time or primary.")
			var cutoff_age: float = firings[index].back().epoch_s
			var finish := minf(span_s, cutoff_age - elapsed_s)
			var burn := {"primary": body, "coast": firing, "start_s": end_s,
				"finish_s": finish, "duration_s": minf(firing.span_s, finish - end_s)}
			legs.append(burn)
			end_s = finish
			if cutoff_age > elapsed_s + span_s:
				break
			var measured := firing.at(firing.span_s)
			p_after = measured.position_m
			v_after = measured.velocity_mps
			var cutoff := _sample(burn, measured, "")
			cutoff.merge({"kind": "CUTOFF", "index": index, "time_s": end_s, "epoch_s": world_s + end_s}, true)
			events.append(cutoff)
		index += 1
		c = Coast.new()
		if not is_finite(total_delta_mps) or not c.read_at_epoch({"position_m": p_after,
				"velocity_mps": v_after, "environment": env, "elapsed_s": elapsed_s + end_s}, world_s + end_s):
			return _reset("The maneuver exceeds the numerical projection.")
	events.sort_custom(func(a, b): return a.time_s < b.time_s)
	return true


func _mark_events(leg: Dictionary) -> void:
	var c: Coast = leg.coast
	for key in c.events:
		var event: Dictionary = c.events[key]
		if event.time_s <= leg.duration_s:
			var row := _sample(leg, event, "")
			row.kind = key
			events.append(row)


# The displayed altitude and speed always describe the local flight. Only
# the inertial coordinate arrays are translated to the chosen map frame.
func _sample(leg: Dictionary, value: Dictionary, frame: String) -> Dictionary:
	if not value:
		return {}
	var row := value.duplicate()
	# A paired coast can end at the requested instant even when
	# adding its local duration back moves the event one step past it.
	if row.time_s == leg.duration_s and not (leg.coast is Firing):
		row.time_s = leg.finish_s
	else:
		row.time_s += leg.start_s
	row.epoch_s = world_s + row.time_s
	row.primary = leg.primary
	row.frame = frame if frame else leg.primary
	if row.frame != leg.primary:
		var converted := System.convert(row.position_m, row.velocity_mps, row.primary, row.frame, row.epoch_s)
		if not converted:
			return {}
		# Relative readings can use the native values directly, avoiding
		# loss of precision through a distant plotting origin.
		row.local_position_m = row.position_m
		row.local_velocity_mps = row.velocity_mps
		row.merge(converted, true)
	return row


func at(seconds: float, frame := "") -> Dictionary:
	if not is_finite(seconds) or seconds < 0.0 or seconds > end_s:
		return {}
	# At a burn or transition choose the outgoing state.
	for i in range(legs.size() - 1, -1, -1):
		var leg: Dictionary = legs[i]
		if seconds >= leg.start_s:
			var t := minf(leg.duration_s, seconds - leg.start_s)
			return _sample(leg, leg.coast.at(t), frame)
	return {}


# A local closed orbit draws the selected revolution. In a stellar
# overview, show the full translation of a long parking orbit instead.
# Both cases keep the same vertex budget as the time range changes.
func paths(steps: int, frame := "", cursor_s := 0.0, show_transit := false) -> Array:
	var result := []
	for leg in legs:
		var c: Coast = leg.coast
		var end: float = leg.duration_s
		var lap := 0.0
		var rows := []
		if show_transit and frame and frame != leg.primary and c.period_s != null and end > c.period_s and steps > 0:
			for i in range(steps + 1):
				rows.append(c.at(end * (float(i) / steps)))
		else:
			if c.period_s != null and end > c.period_s:
				lap = clampf(floorf((cursor_s - leg.start_s) / c.period_s), 0.0, ceilf(end / c.period_s) - 1.0)
				end = minf(end, (lap + 1.0) * c.period_s)
			rows = c.curve(steps, end, lap) if end > 0.0 else [c.at(0.0)]
		var points := []
		for row in rows:
			var value := _sample(leg, row, frame)
			if value:
				points.append(value)
		result.append({"primary": leg.primary, "points": points, "lap": lap, "leg": result.size()})
	return result
