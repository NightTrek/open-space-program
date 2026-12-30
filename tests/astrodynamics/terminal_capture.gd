extends SceneTree
## A companion transfer can end exactly at the requested flight age.
## Its capture impulse must appear even with a partially solved tick.
const Runway = preload("res://core/flightline/runway.gd")
const Queue = Runway.BurnQueue
const Coast = Queue.Estimate.Coast
const G = Queue.G
const F = G.F
const DEPART := 75.5
const SAMPLES := 160
# Spacing between adjacent doubles for these ages and durations in [128, 256).
const ULP := 1.0 / 35184372088832.0
var count := 0
var failed := false


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	failed = failed or not ok
	count += 1
	print("CASE ", JSON.stringify({"id": "TERMINAL_CAPTURE." + id, "ok": ok,
		"actual": actual, "expected": expected, "tolerance": 0.0}, "", true, true))


func _bounds(trace: Dictionary, key: String) -> Array:
	var points: Array = trace.get(key, [])
	return [points.front().epoch_s, points.back().epoch_s] if points.size() > 1 else []


func _marks(trace: Dictionary) -> Array:
	return trace.get("nodes", []).map(func(node): return [node.id, node.epoch_s])


func _pose(row: Dictionary) -> Array:
	return [row.position_m, row.velocity_mps] if row else []


func _paired(trace: Dictionary) -> bool:
	var a: Array = trace.get("points", [])
	var b: Array = trace.get("companion", [])
	if a.size() < 2 or a.size() != b.size() or a.front().time_s != 0.0:
		return false
	for i in a.size():
		if a[i].time_s != b[i].time_s or a[i].epoch_s != b[i].epoch_s:
			return false
		if i > 0 and (a[i].time_s <= a[i - 1].time_s or a[i].epoch_s <= a[i - 1].epoch_s):
			return false
	return true


func _state(line: Runway) -> Array:
	return [line.snapshot(), line.active().state.duplicate(true), line.companions()[1].state.duplicate(true)]


func _project(line: Runway, rows: Array, span: float, offer := {}) -> Dictionary:
	return line.burns().project(line.active(), rows, span, SAMPLES, line.companions()[1], {}, offer)


# The same unadopted maneuvers with a longer horizon give an independent
# sample of the incoming state at capture. Apply the requested impulse once.
func _terminal(tag: String, line: Runway, rows: Array, offer: Dictionary, reference: Dictionary,
		origin: float, span: float, custom: bool) -> void:
	var actor = line.active()
	var peer = line.companions()[1]
	var arrival: float = rows[1].epoch_s
	var elapsed := arrival - origin
	var trace := _project(line, rows, span, offer)
	var marks: Array = trace.get("nodes", [])
	var last: Dictionary = trace.points.back() if trace.get("points", []) else {}
	var other: Dictionary = trace.companion.back() if trace.get("companion", []) else {}
	var before: Dictionary = reference.nodes.back() if reference.get("nodes", []).size() == 2 else {}
	check(tag + ".accepted", trace.get("ok", false), true)
	check(tag + ".burns", _marks(trace), [["offer-0", DEPART], ["offer-1", arrival]])
	check(tag + ".actor", _bounds(trace, "points"), [origin, arrival])
	check(tag + ".peer", _bounds(trace, "companion"), [origin, arrival])
	check(tag + ".timeline", _paired(trace) and last.time_s == elapsed, true)
	check(tag + ".incoming", before and marks.size() == 2 and _pose(marks.back()) == _pose(before), true)
	var delta := G.vector(before.axes, rows[1]) if before else []
	var after := F.add(before.velocity_mps, delta) if before else []
	# The local estimator plots the incoming coast. Its orbit and fuel
	# include the impulse. The range forecast samples the outgoing leg.
	check(tag + ".velocity", before and F.norm(delta) > 0.0 and before.velocity_mps != after
		and _pose(last) == [before.position_m, before.velocity_mps if custom else after], true)
	var orbit := {}
	if before:
		orbit = G.orbit({"position_m": before.position_m, "velocity_mps": after, "environment": actor.state.environment})
		if not custom:
			orbit.primary = "vela"
	check(tag + ".outgoing_orbit", not orbit.is_empty() and trace.get("orbit") == orbit, true)
	check(tag + ".impulse_cost", reference.get("fuel_kg", 0.0) > 0.0 and trace.get("fuel_kg") == reference.fuel_kg, true)
	var coast := Coast.new()
	check(tag + ".peer_pose", coast.read(peer.state) and not other.is_empty()
		and _pose(other) == _pose(coast.at(elapsed)), true)
	if custom:
		check(tag + ".fallback", trace == Queue.Estimate.predict(actor, rows, span, SAMPLES, peer), true)


func _controls(tag: String, line: Runway, rows: Array, offer: Dictionary, origin: float, span: float) -> Dictionary:
	var arrival: float = rows[1].epoch_s
	var short := span - ULP
	var earlier := _project(line, rows, short)
	check(tag + ".short", line.clock_s + short == arrival - ULP and _paired(earlier)
		and _marks(earlier) == [["offer-0", DEPART]] and _bounds(earlier, "points") == [origin, origin + short], true)
	check(tag + ".short_offer", _project(line, rows, short, offer) == earlier, true)
	# Ordinary projections keep their own time origin and requested length.
	var bare := _project(line, rows, span)
	var expected := [["offer-0", DEPART]]
	if origin + span >= arrival:
		expected.append(["offer-1", arrival])
	check(tag + ".no_offer", _paired(bare) and _marks(bare) == expected
		and _bounds(bare, "points") == [origin, origin + span], true)
	var longer := _project(line, rows, 240.0)
	var proposed := _project(line, rows, 240.0, offer)
	check(tag + ".manual", _paired(longer) and longer.nodes.size() == 2 and longer == proposed
		and _bounds(longer, "points") == [origin, origin + 240.0], true)
	return longer


# The transfer solver rejects intersecting arcs. Use a real unarmed draft
# to check that surface contact still ends both tracks before the last burn.
func _impact(line: Runway, origin: float, template: Dictionary) -> void:
	var dive := {"epoch_s": DEPART, "forward_mps": 0.0, "outward_mps": -2100.0, "normal_mps": 0.0}
	var late := {"epoch_s": 195.5, "forward_mps": 10.0, "outward_mps": 0.0, "normal_mps": 0.0}
	check("impact.draft", line.burn("replace", {"nodes": [dive, late]}), true)
	var frozen := _state(line)
	var actor = line.active()
	var trace := line.burns().estimate(actor, 195.5 - line.clock_s, SAMPLES, line.companions()[1])
	var coast := Coast.new()
	var lead := DEPART - origin
	var first := coast.at(lead) if coast.read(actor.state) else {}
	var hit := {}
	if first:
		var dv := G.vector(G.axes(first.position_m, first.velocity_mps), dive)
		if coast.read({"position_m": first.position_m, "velocity_mps": F.add(first.velocity_mps, dv),
				"environment": actor.state.environment}):
			hit = coast.events.get("CONTACT", {})
	var end := origin + (lead + float(hit.get("time_s", 0.0)))
	var events: Array = trace.get("events", []).filter(func(row): return row.kind == "CONTACT")
	check("impact.solution", not hit.is_empty() and end > DEPART and end < 195.5, true)
	check("impact.cut", _paired(trace) and _bounds(trace, "points") == [origin, end]
		and _bounds(trace, "companion") == [origin, end], true)
	check("impact.event", events.size() == 1 and events[0].epoch_s == end and _pose(events[0]) == _pose(hit), true)
	check("impact.burns", _marks(trace), [["node-1", DEPART]])
	# A projected draft can also carry offer metadata. Even in that
	# case the trajectory must end at contact, never at the late burn.
	var rows: Array = line.burns().snapshot().nodes
	var related := template.duplicate(true)
	related.nodes = rows.duplicate(true)
	var proposed := _project(line, rows, 195.5 - line.clock_s, related)
	check("impact.offered", _paired(proposed) and _bounds(proposed, "points") == [origin, end]
		and _bounds(proposed, "companion") == [origin, end] and _marks(proposed) == _marks(trace), true)
	check("impact.contact", proposed.get("events", []), trace.events)
	check("impact.passive", frozen == _state(line) and not line.burns().active() and line.control_owner() == "manual", true)


func _pair(tag: String, now: float, tick: int, phase: float, duration: float, arrival: float, custom := false) -> void:
	var line := Runway.new()
	var setup := {"mu": 2.8e13} if custom else {}
	var ready := line.rehearse({}, {}, 0, 0, setup) and line.berth("end") and line.advance(now)
	check(tag + ".setup", ready and line.companions().size() == 2, true)
	if not ready or line.companions().size() != 2:
		return
	var actor = line.active()
	var peer = line.companions()[1]
	var queue := line.burns()
	var mu := 2.8e13 if custom else 2.4e13
	check(tag + ".binding", queue.projector.is_valid() and line.primary_id() == ("" if custom else "vela")
		and actor != peer and actor.state.environment.mu == mu and peer.state.environment.mu == mu, true)
	var clocks := line.companions().map(func(c): return [c.state.elapsed_s, c.state.hz, c.state.tick, c.state.partial_tick])
	check(tag + ".clocks", [line.clock_s, clocks], [now, [[now, 120, tick, phase], [now, 120, tick, phase]]])
	var frozen := _state(line)
	# Use the planner's trial batch size and its temporary marker names.
	var offer := queue.rendezvous(actor, peer, DEPART, duration, func(): return false)
	var rows: Array = offer.get("nodes", []).duplicate(true)
	check(tag + ".offer", offer.get("ok", false) and rows.size() == 2
		and rows.map(func(row): return row.epoch_s) == [DEPART, arrival], true)
	if not offer.get("ok", false) or rows.size() != 2:
		return
	for i in rows.size():
		rows[i].id = "offer-%d" % i
	var inputs := [offer, rows].duplicate(true)
	var origin := now if custom else tick / 120.0
	var span := arrival - now
	check(tag + ".request", now + span, arrival)
	var reference := _controls(tag, line, rows, offer, origin, span)
	_terminal(tag, line, rows, offer, reference, origin, span, custom)
	if tag == "partial":
		# The horizon passes capture by less than the pending tick.
		_terminal("inside", line, rows, offer, reference, origin, 183.47265625, false)
	if tag == "decimal":
		check("decimal.roundtrip", origin + (arrival - origin), arrival - ULP)
	if tag in ["partial", "decimal"]:
		# A caller measuring from the solved pose can also lose the last
		# burn when converting the duration back to a flight age.
		_terminal(tag + ".solved", line, rows, offer, reference, origin, arrival - origin, false)
	check(tag + ".passive", inputs == [offer, rows] and frozen == _state(line)
		and line.active() == actor and line.companions()[1] == peer and queue == line.burns()
		and not queue.active() and queue.snapshot().nodes.is_empty() and line.control_owner() == "manual", true)
	if tag == "partial":
		_impact(line, origin, offer)


# Compare both flights at the same range time. Their launch ages and
# the times of their last solved ticks may differ.
func _peer_samples(trace: Dictionary, coast: Coast, offset: float, endpoint: float) -> bool:
	if not _paired(trace):
		return false
	for i in trace.points.size():
		var t: float = endpoint if i == trace.points.size() - 1 else trace.points[i].time_s + offset
		if _pose(trace.companion[i]) != _pose(coast.at(t)):
			return false
	return true


func _post_burn(state: Dictionary, node: Dictionary, first: float) -> Coast:
	var coast := Coast.new()
	var launch := coast.at(first) if coast.read(state) else {}
	if not launch:
		return null
	var dv := G.vector(G.axes(launch.position_m, launch.velocity_mps), node)
	if not coast.read({"position_m": launch.position_m, "velocity_mps": F.add(launch.velocity_mps, dv),
			"environment": state.environment}):
		return null
	return coast


func _arrival(state: Dictionary, rows: Array, first: float, finish: float) -> Dictionary:
	var coast := _post_burn(state, rows[0], first)
	return coast.at(finish - first) if coast else {}


func _edge(tag: String, hz: int, peer_hz: int, depart: float, duration: float,
		rounding: float, peer_rounding := 0.0) -> void:
	var line := Runway.new()
	var now := 12.03125
	# End Practice before advancing. These are independent flights.
	var ready := line.rehearse({}, {}, 2, 2, {"hz": peer_hz}) and line.berth("end")
	if hz != peer_hz:
		ready = ready and line.rehearse({}, {}, 2, 2, {"hz": hz}) and line.berth("end")
	ready = ready and line.advance_to(now)
	check(tag + ".setup", ready and line.berth_ids().is_empty() and line.control_owner() == "manual", true)
	if not ready:
		return
	var actor = line.active()
	var peer = line.companions()[1]
	var a: Dictionary = actor.state
	var b: Dictionary = peer.state
	var tick := floori(now * hz)
	var peer_tick := floori(now * peer_hz)
	var origin := tick / float(hz)
	var peer_origin := peer_tick / float(peer_hz)
	var offset := (now * peer_hz - peer_tick) / peer_hz - (now * hz - tick) / hz
	check(tag + ".origins", [[a.elapsed_s, a.hz, a.tick, a.partial_tick], [b.elapsed_s, b.hz, b.tick, b.partial_tick]],
		[[now, hz, tick, now * hz - tick], [now, peer_hz, peer_tick, now * peer_hz - peer_tick]])
	var frozen := _state(line)
	var offer := line.burns().rendezvous(actor, peer, depart, duration, func(): return false)
	var rows: Array = offer.get("nodes", []).duplicate(true)
	var arrival := depart + duration
	check(tag + ".offer", offer.get("ok", false) and rows.map(func(row): return row.epoch_s) == [depart, arrival], true)
	if not offer.get("ok", false) or rows.size() != 2:
		return
	for i in rows.size():
		rows[i].id = "offer-%d" % i
	var span := arrival - now
	var first := depart - origin
	var finish := arrival - origin
	check(tag + ".rounding", first + (finish - first) - finish, rounding)
	var trace := _project(line, rows, span, offer)
	check(tag + ".burns", _marks(trace), [["offer-0", depart], ["offer-1", arrival]])
	check(tag + ".actor", _bounds(trace, "points"), [origin, arrival])
	check(tag + ".peer", _bounds(trace, "companion"), [origin, arrival])
	# One outgoing point at capture, even if adding the individual legs
	# would leave a tiny final coast or put the burn past the endpoint.
	check(tag + ".timeline", _paired(trace) and trace.points.back().time_s == finish
		and trace.nodes.size() == 2 and trace.nodes.back().time_s == finish, true)
	var incoming := _arrival(a, rows, first, finish)
	check(tag + ".incoming", incoming and trace.get("nodes", []).size() == 2
		and _pose(trace.nodes.back()) == _pose(incoming), true)
	var kick := G.vector(G.axes(incoming.position_m, incoming.velocity_mps), rows[1]) if incoming else []
	check(tag + ".outgoing", incoming and F.norm(kick) > 0.0 and trace.get("points", [])
		and _pose(trace.points.back()) == [incoming.position_m, F.add(incoming.velocity_mps, kick)], true)
	var coast := Coast.new()
	check(tag + ".peer_pose", coast.read(b) and trace.get("companion", [])
		and _pose(trace.companion.back()) == _pose(coast.at(arrival - peer_origin)), true)
	# With different rates, translating the actor's already rounded
	# endpoint can put the peer one representable step off either way.
	check(tag + ".terminal_grid", finish + offset - (arrival - peer_origin), peer_rounding)
	check(tag + ".peer_samples", _peer_samples(trace, coast, offset, arrival - peer_origin), true)
	# Extend the same offer just past capture. The burn keeps its absolute
	# age inside the grid. The peer must also reach the new last point.
	if tag in ["peer60", "receiver90", "lead90"]:
		var longer := finish + (ULP if tag == "lead90" else 1.0 / 640.0)
		var extended := _project(line, rows, longer, offer)
		var peers: Array = extended.get("companion", [])
		var capture := peers.filter(func(p): return p.time_s == finish and p.epoch_s == arrival)
		check(tag + ".extended_burns", extended.get("ok", false)
			and _marks(extended) == [["offer-0", depart], ["offer-1", arrival]]
			and _bounds(extended, "points") == [origin, origin + longer]
			and extended.points.back().time_s == longer, true)
		check(tag + ".extended_capture", capture.size() == 1
			and _pose(capture[0]) == _pose(coast.at(arrival - peer_origin)), true)
		check(tag + ".extended_end", peers and peers.back().time_s == longer
			and peers.back().epoch_s == origin + longer
			and _pose(peers.back()) == _pose(coast.at(longer + offset)), true)
		check(tag + ".extended_grid", _paired(extended) and peers.all(func(p):
			return p.time_s >= finish or _pose(p) == _pose(coast.at(p.time_s + offset))), true)
	# Matching epochs alone cannot bind an offer to an edited maneuver.
	var changed := rows.duplicate(true)
	changed[1].normal_mps += 0.25
	var plain := _project(line, changed, span)
	check(tag + ".revised", plain.get("ok", false) and _marks(plain) == [["offer-0", depart]]
		and _project(line, changed, span, offer) == plain, true)
	changed = rows.duplicate(true)
	changed[0].epoch_s -= 0.25
	plain = _project(line, changed, span)
	check(tag + ".retimed", plain.get("ok", false) and _marks(plain) == [["offer-0", depart - 0.25]]
		and _project(line, changed, span, offer) == plain, true)
	check(tag + ".passive", frozen == _state(line) and line.active() == actor and line.companions()[1] == peer, true)
	# A caller may retain the old offer while coasting without adopting
	# it. Departure is still valid at equality. One fraction later the
	# solved tick can be identical, but the offer must no longer stretch
	# the ordinary forecast. It must never backdate an expired marker.
	if tag in ["early", "peer60"]:
		check(tag + ".departure", line.advance_to(depart) and actor.state.elapsed_s == depart, true)
		var at_departure := _project(line, rows, arrival - depart, offer)
		check(tag + ".current", _marks(at_departure) == [["offer-0", depart], ["offer-1", arrival]], true)
		var same_tick: int = actor.state.tick
		var later := depart + 1.0 / 1024.0
		check(tag + ".fraction", line.advance_to(later) and actor.state.elapsed_s == later
			and actor.state.tick == same_tick, true)
		var ordinary := _project(line, rows, arrival - later)
		check(tag + ".retained", ordinary.get("ok", false) and ordinary.nodes.size() == 1
			and _project(line, rows, arrival - later, offer) == ordinary, true)
		if tag == "peer60":
			check(tag + ".after", line.advance_to(arrival + 0.5), true)
			var expired := _project(line, rows, 1.0, offer)
			check(tag + ".expired", expired.get("ok", false) and expired.nodes.size() == 2
				and expired.nodes.all(func(mark): return mark.time_s >= 0.0)
				and expired == _project(line, rows, 1.0), true)


# A longer ordinary forecast can reconstruct an interior impulse one
# step late. Preserve that existing marker, but sample the actor and
# target at a single ordered set of instants all the way to the end.
func _manual_grid(tag: String, line: Runway, rows: Array, offer: Dictionary, horizon: float) -> void:
	var actor = line.active()
	var peer = line.companions()[1]
	var origin: float = actor.state.tick / float(actor.state.hz)
	var first: float = rows[0].epoch_s - origin
	var second: float = rows[1].epoch_s - origin
	var marks := [["offer-0", rows[0].epoch_s], ["offer-1", origin + (first + (second - first))]]
	var plain := _project(line, rows, horizon)
	var trace := _project(line, rows, horizon, offer)
	check(tag + ".ordinary", plain.get("ok", false) and _paired(plain) and _marks(plain) == marks, true)
	check(tag + ".trace", trace == plain, true)
	check(tag + ".paired", _paired(trace), true)
	var points: Array = trace.get("points", [])
	var others: Array = trace.get("companion", [])
	check(tag + ".end", points and others and points.back().time_s == horizon and others.back().time_s == horizon
		and points.back().epoch_s == origin + horizon and others.back().epoch_s == origin + horizon, true)
	var coast := Coast.new()
	check(tag + ".peer", others and coast.read(peer.state) and _pose(others.back()) == _pose(coast.at(horizon)), true)


# One step short can round up to the burn age. Check the ordinary
# and offered fuel budgets against the single in-window command.
func _rounded_age() -> void:
	var line := Runway.new()
	var origin := 1982.0 / 120.0
	var ready := line.rehearse({}, {}, 0, 0) and line.berth("end") and line.advance_to(origin)
	check("short.setup", ready and line.companions().size() == 2 and line.active().state.tick == 1982
		and line.active().state.partial_tick == 0.0, true)
	if not ready or line.companions().size() != 2:
		return
	var frozen := _state(line)
	var offer := line.burns().rendezvous(line.active(), line.companions()[1], DEPART, 120.0, func(): return false)
	var rows: Array = offer.get("nodes", []).duplicate(true)
	var span := (195.5 - origin) - ULP
	check("short.rounding", offer.get("ok", false) and rows.size() == 2 and rows[1].epoch_s == 195.5
		and origin + span == 195.5 and span < 195.5 - origin, true)
	if rows.size() != 2:
		return
	for i in rows.size():
		rows[i].id = "offer-%d" % i
	var first := _project(line, rows.slice(0, 1), span)
	var earlier := _project(line, rows, span, offer)
	check("short.control", _paired(first) and first.points.back().time_s == span
		and _marks(first) == [["offer-0", DEPART]], true)
	check("short.ordinary", _project(line, rows, span) == first, true)
	check("short.fuel", earlier.get("fuel_kg", -1), first.get("fuel_kg", -2))
	check("short.offered", earlier == first, true)
	check("short.passive", _state(line) == frozen, true)
	_waiting(line, offer.nodes, span)


# While armed but waiting, editing a third burn on the planner sends
# the live progress dictionary. It must not move an earlier cutoff.
func _waiting(line: Runway, nodes: Array, span: float) -> void:
	var actor = line.active()
	var peer = line.companions()[1]
	var queue := line.burns()
	var armed := line.burn("replace", {"nodes": nodes}) and line.burn("arm")
	var view := queue.view(actor)
	check("waiting.armed", armed and view.armed and view.progress.get("started_s") == -1.0
		and view.nodes.size() == 2, true)
	if not armed or view.nodes.size() != 2:
		return
	var frozen := _state(line)
	var rows: Array = view.nodes.duplicate()
	rows.append({"id": "draft", "epoch_s": 240.0, "forward_mps": 0.5, "outward_mps": 0.0, "normal_mps": 0.0})
	var first := _project(line, view.nodes.slice(0, 1), span)
	var preview := queue.project(actor, rows, span, SAMPLES, peer, view.progress)
	check("waiting.control", _paired(first) and _marks(first) == [["node-1", DEPART]]
		and first.points.back().time_s == span and first.fuel_kg > 0.0, true)
	check("waiting.committed", queue.estimate(actor, span, SAMPLES, peer) == first, true)
	check("waiting.fuel", preview.get("fuel_kg", -1), first.get("fuel_kg", -2))
	check("waiting.preview", preview == first, true)
	var exact := queue.project(actor, rows, span + ULP, SAMPLES, peer, view.progress)
	check("waiting.exact", _marks(exact) == [["node-1", DEPART], ["node-2", 195.5]]
		and exact == queue.estimate(actor, span + ULP, SAMPLES, peer), true)
	var invalid: Dictionary = view.progress.duplicate(true)
	invalid.erase("delta_mps")
	check("waiting.invalid", queue.project(actor, rows, span, SAMPLES, peer, invalid),
		{"ok": false, "reason": "Invalid remaining impulse."})
	check("waiting.passive", frozen == _state(line) and view == queue.view(actor), true)
	check("waiting.cancel", line.burn("cancel") and not queue.active()
		and queue.project(actor, rows, span, SAMPLES, peer, queue.view(actor).progress) == first, true)


# A contact can exactly fill the post-burn leg, even when adding
# the two durations would put it one step beyond the requested end.
func _contact_end(line: Runway) -> void:
	var origin := 1203.0 / 120.0
	var start := 76.08 - origin
	var dive := {"id": "node-1", "epoch_s": 76.08, "forward_mps": 0.0, "outward_mps": -1300.0, "normal_mps": 0.0}
	var coast := _post_burn(line.active().state, dive, start)
	var hit: Dictionary = coast.events.get("CONTACT", {}) if coast else {}
	check("boundary.contact", hit and hit.time_s > 128.0 and hit.time_s < 180.0, true)
	if not hit:
		return
	var event_s: float = start + hit.time_s
	for i in [-2, -1, 0, 1]:
		var tag := "boundary.%d" % (i + 2)
		var span: float = event_s + i * ULP
		var local := span - start
		var finish := event_s if local > hit.time_s else span
		var trace := _project(line, [dive], span)
		var marks: Array = trace.get("events", []).filter(func(row): return row.kind == "CONTACT")
		check(tag + ".end", _paired(trace) and trace.points.back().time_s == finish, true)
		if local < hit.time_s:
			check(tag + ".event", marks.is_empty(), true)
		else:
			check(tag + ".event", marks.size() == 1 and marks[0].time_s == finish
				and _pose(marks[0]) == _pose(hit) and _pose(trace.points.back()) == _pose(hit), true)


# Local tick counts differ by two seconds, but these independent launches
# have the same pending fraction at the same range clock. A wider forecast
# must keep the ordinary interior samples and closest approach unchanged.
func _shared_grid() -> void:
	var line := Runway.new()
	var ready := line.rehearse({}, {}, 2, 2) and line.berth("end") and line.advance_to(2.0) \
		and line.rehearse({}, {}, 2, 2) and line.berth("end") and line.advance_to(12.03125)
	check("shared.setup", ready and line.companions().size() == 4 and line.berth_ids().is_empty(), true)
	if not ready or line.companions().size() != 4:
		return
	var actor = line.active()
	var peer = line.companions()[1]
	var clocks := [actor, peer].map(func(c): return [c.launch_epoch_s(), c.state.elapsed_s,
		c.state.hz, c.state.tick, c.state.partial_tick])
	check("shared.clocks", clocks, [[2.0, 10.03125, 120, 1203, 0.75], [0.0, 12.03125, 120, 1443, 0.75]])
	var frozen := _state(line)
	_manual_end("shared", line, 0.0)
	_contact_end(line)
	var depart := 76.08
	for duration in [128.03, 129.24]:
		var tag := "shared.%d" % roundi(duration * 100)
		var offer := line.burns().rendezvous(actor, peer, depart, duration, func(): return false)
		var rows: Array = offer.get("nodes", []).duplicate(true)
		var arrival: float = depart + duration
		check(tag + ".offer", offer.get("ok", false)
			and rows.map(func(row): return row.epoch_s) == [depart, arrival], true)
		if not offer.get("ok", false) or rows.size() != 2:
			continue
		for i in rows.size():
			rows[i].id = "offer-%d" % i
		var inputs := [rows, offer].duplicate(true)
		var plain := _project(line, rows, 240.0)
		check(tag + ".ordinary", plain.get("ok", false) and _paired(plain) and plain.nodes.size() == 2
			and plain.points.back().time_s == 240.0 and plain.companion.back().time_s == 240.0, true)
		var longer := _project(line, rows, 240.0, offer)
		check(tag + ".markers", _marks(longer), _marks(plain))
		check(tag + ".trace", longer == plain, true)
		# One grid point is adjacent to a burn in the first case. In
		# the second, adding the last leg can overshoot the peer coast.
		_manual_grid(tag + ".wide", line, rows, offer, 204.3 if duration == 128.03 else 707.4)
		var end: float = arrival - actor.state.tick / float(actor.state.hz)
		_manual_grid(tag + ".next", line, rows, offer, end + ULP)
		# At the offered horizon the exact epoch still owns the final impulse.
		var terminal := _project(line, rows, arrival - actor.state.elapsed_s, offer)
		check(tag + ".terminal", _paired(terminal) and terminal.nodes.size() == 2
			and terminal.nodes.back().epoch_s == arrival and terminal.points.back().epoch_s == arrival
			and terminal.companion.back().epoch_s == arrival, true)
		check(tag + ".passive", frozen == _state(line) and inputs == [rows, offer]
			and line.active() == actor and line.companions()[1] == peer, true)


# The two coasts add to one representable step beyond the requested
# interval. A later command must not change the endpoint of this one.
func _manual_end(tag: String, line: Runway, delta: float) -> void:
	var rows := [
		{"id": "node-1", "epoch_s": 76.08, "forward_mps": 2.0, "outward_mps": 0.5, "normal_mps": 0.0},
		{"id": "node-2", "epoch_s": 204.11, "forward_mps": -1.5, "outward_mps": -0.25, "normal_mps": 0.125}]
	var coast := Coast.new()
	var ready := coast.read(line.companions()[1].state)
	var end := 204.11 - 1203.0 / 120.0
	for i in [-1, 0, 1]:
		var key := tag + ".manual.%d" % (i + 1)
		var span: float = end + i * ULP
		var trace := _project(line, rows, span)
		var marks := [["node-1", 76.08]]
		if i >= 0:
			marks.append(["node-2", 204.11 if i == 0 else 204.11 + ULP])
		check(key + ".marks", _marks(trace), marks)
		check(key + ".end", trace.get("ok", false) and _paired(trace)
			and trace.points.back().time_s == span and trace.companion.back().time_s == span, true)
		check(key + ".peer", ready and _peer_samples(trace, coast, delta, span + delta), true)
	var later := {"id": "node-3", "epoch_s": 240.0, "forward_mps": 0.5, "outward_mps": 0.0, "normal_mps": 0.0}
	check(tag + ".later", _project(line, rows, end) == _project(line, rows + [later], end), true)


# A manual preview can hit the same rounding boundary as a transfer.
# An offset smaller than a tick still changes the peer's final instant.
func _offset_grid(tag: String, delta: float) -> void:
	var line := Runway.new()
	var launch := 2.0 + delta
	var ready := line.rehearse({}, {}, 2, 2) and line.berth("end") and line.advance_to(launch) \
		and line.rehearse({}, {}, 2, 2) and line.berth("end") and line.advance_to(12.03125)
	check(tag + ".setup", ready and line.companions().size() == 4 and line.berth_ids().is_empty(), true)
	if not ready or line.companions().size() != 4:
		return
	var actor = line.active()
	var peer = line.companions()[1]
	check(tag + ".clocks", [actor.launch_epoch_s(), actor.state.elapsed_s, actor.state.tick,
		actor.state.partial_tick, peer.state.tick, peer.state.partial_tick],
		[launch, 10.03125 - delta, 1203, 0.75 - 120 * delta, 1443, 0.75])
	var frozen := _state(line)
	_manual_end(tag, line, delta)
	var span := 144.1
	var rows := [{"id": "node-1", "epoch_s": 26.04, "forward_mps": 2.0, "outward_mps": 0.0, "normal_mps": 0.0}]
	var trace := _project(line, rows, span)
	check(tag + ".impulse", trace.get("ok", false) and _marks(trace) == [["node-1", 26.04]], true)
	check(tag + ".paired", _paired(trace), true)
	check(tag + ".end", trace.get("points", []) and trace.get("companion", [])
		and trace.points.back().time_s == span and trace.companion.back().time_s == span, true)
	var coast := Coast.new()
	check(tag + ".peer", coast.read(peer.state) and _peer_samples(trace, coast, delta, span + delta), true)
	var empty := _project(line, [], span)
	var later := rows.duplicate(true)
	later[0].epoch_s = 240.0
	check(tag + ".coast", empty.get("ok", false) and _peer_samples(empty, coast, delta, span + delta), true)
	check(tag + ".waiting", _project(line, later, span) == empty, true)
	check(tag + ".passive", frozen == _state(line) and line.active() == actor and line.companions()[1] == peer, true)


# Estimating the rest of a live burn uses the same paired clock.
# Aim along the thrust axis and take two actual 120 Hz solver steps.
func _firing() -> void:
	var line := Runway.new()
	var now := 1982.0 / 120.0
	var ready := (line.rehearse({}, {}, 2, 2, {"hz": 90}) and line.berth("end")
		and line.rehearse({}, {}, 2, 2) and line.berth("end") and line.advance_to(16.5))
	check("firing.setup", ready and line.companions().size() == 4, true)
	if not ready or line.companions().size() != 4:
		return
	var actor = line.active()
	var peer = line.companions()[1]
	var queue := line.burns()
	var dv := F.rotate(actor.state.attitude_q, F.scale(queue.view(actor).direction, 10.0))
	var command := G.terms(G.axes(actor.state.position_m, actor.state.velocity_mps), 16.5, dv)
	var armed := line.burn("add", command) and line.burn("arm") and line.advance_to(now)
	var view := queue.view(actor)
	var progress: Dictionary = view.progress
	var firing: bool = (armed and progress.get("started_s") == 16.5 and progress.used_kg > 0.0
		and progress.achieved_mps > 0.0 and progress.left_mps > 0.0)
	check("firing.started", firing and actor.state.tick == 1982 and actor.state.partial_tick == 0.0
		and peer.state.tick == 1486 and peer.state.partial_tick == 0.5, true)
	if not firing:
		return
	var frozen := _state(line)
	var target := Coast.new()
	var offset := 0.5 / 90.0
	var cost := Queue.Drive.cost(actor.state.mass_kg, progress.left_mps, view.exhaust_mps)
	var span := (195.5 - now) - ULP
	var control := queue.estimate(actor, span, SAMPLES, peer)
	check("firing.remaining", _marks(control) == [["node-1", now]] and control.fuel_kg == cost, true)
	check("firing.peer", target.read(peer.state) and _peer_samples(control, target, offset, span + offset), true)
	var rows: Array = view.nodes + [{"id": "draft", "epoch_s": 195.5,
		"forward_mps": 2.0, "outward_mps": 0.0, "normal_mps": 0.0}]
	var preview := queue.project(actor, rows, span, SAMPLES, peer, progress)
	check("firing.fuel", preview.get("fuel_kg", -1), cost)
	check("firing.preview", preview == control, true)
	var exact := queue.project(actor, rows, span + ULP, SAMPLES, peer, progress)
	check("firing.exact", _marks(exact) == [["node-1", now], ["draft", 195.5]]
		and exact.fuel_kg > cost and _peer_samples(exact, target, offset, span + ULP + offset), true)
	check("firing.passive", frozen == _state(line) and view == queue.view(actor), true)


func _initialize() -> void:
	_pair("aligned", 12.0, 1440, 0.0, 120.0, 195.5)
	_pair("partial", 12.03125, 1443, 0.75, 120.0, 195.5)
	_pair("decimal", 16.5234375, 1982, 0.8125, 120.03, 195.53)
	_pair("custom", 12.03125, 1443, 0.75, 120.0, 195.5, true)
	_pair("custom_decimal", 16.5234375, 1982, 0.8125, 120.03, 195.53, true)
	_edge("peer60", 120, 60, 75.5, 120.0, 0.0)
	_edge("peer120", 60, 120, 75.5, 120.0, 0.0)
	_edge("receiver90", 120, 90, 75.5, 120.01, 0.0, -ULP)
	_edge("lead90", 90, 120, 75.5, 120.0, 0.0, ULP)
	_edge("lead90_decimal", 90, 120, 75.5, 120.01, 0.0, ULP)
	_edge("early", 120, 120, 76.04, 128.01, -ULP)
	_edge("late", 120, 120, 76.08, 128.03, ULP)
	_edge("interior", 120, 120, 76.08, 129.24, ULP)
	_shared_grid()
	_rounded_age()
	_firing()
	_offset_grid("ahead", ULP)
	_offset_grid("behind", -ULP)
	print("DONE ", count)
	quit(1 if failed else 0)
