extends RefCounted
## Reconcile a saved set of bodies against the immutable launch order. Never
## attach a half-valid payload to the live flight range.
const Flight = preload("res://core/flightline/flight.gd")
const Craft = preload("res://core/rigid/craft.gd")
const Assembly = preload("res://core/rigid/assembly.gd")
const Plan = preload("res://core/drafting/plan.gd")
const Catalog = preload("res://core/parts/catalog.gd")
const Reference = preload("res://core/astrodynamics/reference.gd")
const BurnQueue = preload("res://core/maneuvers/queue.gd")


static func time_valid(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(value) and value >= 0.0


static func index_valid(value: Variant) -> bool:
	return value >= 0 if value is int else time_valid(value) and value < 9223372036854775808.0 and value == int(value)


static func _steering(flight: Flight, raw: Dictionary) -> bool:
	# A target ID in the live controller must also match the last accepted
	# command. A valid but unrelated companion cannot impersonate it.
	var last := ""
	for i in range(flight.events.size() - 1, -1, -1):
		var event: Dictionary = flight.events[i]
		if event.kind.begins_with(Flight.AIM):
			if event.body != 0:
				return false
			last = event.kind
			break
	if not raw.has("attitude"):
		return last.is_empty() or last == Flight.AIM + "Released"
	if not flight.attitude.restore(raw.attitude, flight.bodies[0]):
		return false
	return flight.attitude.active() and last == flight.steering_label()


## A checkpoint can omit the live pilot only after release or parking.
## Reconcile controller, phase and the starting sample of this engagement.
static func _aircraft(flight: Flight, raw: Dictionary) -> bool:
	var phase := ""
	var started := 0.0
	for event in flight.events:
		if not event.kind.begins_with(Flight.AIR):
			continue
		var label: String = event.kind.trim_prefix(Flight.AIR)
		if event.body != 0:
			return false
		if label in ["Released", "Parked"]:
			if phase.is_empty():
				return false
			phase = ""
		elif label in Flight.Aircraft.Course.ROUTE:
			if phase.is_empty():
				started = event.time
			phase = label
		else:
			return false
	if not raw.has("aircraft"):
		return phase.is_empty()
	var body: Craft = flight.bodies[0]
	if not flight.aircraft.restore(raw.aircraft, body) or not flight.aircraft.active():
		return false
	return phase == flight.aircraft.status and started == raw.aircraft.start_tick / float(body.state.hz)


static func _controllers(flight: Flight, raw: Dictionary, legacy_id: int) -> bool:
	var primary: Craft = flight.bodies[0]
	if not flight.pilot.restore(raw.get("pilot", {}), primary):
		return false
	if legacy_id:
		flight.id = legacy_id
		for event in flight.events:
			if BurnQueue.owns_event(event.kind) or event.kind.begins_with(Flight.AIR):
				return false
		return not raw.has("burns") and not raw.has("id") and not raw.has("attitude") and not raw.has("aircraft")
	if not index_valid(raw.get("id")) or raw.id < 1:
		return false
	flight.id = int(raw.id)
	if not raw.get("pilot") is Dictionary or not raw.pilot:
		return false
	if not raw.get("burns") is Dictionary or not raw.burns or not flight.burns.restore(raw.burns, primary):
		return false
	return _steering(flight, raw) and _aircraft(flight, raw) and flight.steering_count() <= 1 \
		and flight.burns.matches_trace(flight.events)


# Track the frame of the parent at the moment of separation. A coast
# can carry later pieces into different spheres. Never accept a changed
# atmosphere, an invented world or a crossing with the wrong source.
static func _frames(bodies: Array, events: Array, original: Dictionary, trial_mu: Variant, origin: String) -> bool:
	var local := {}
	if trial_mu != null:
		# A custom two-body trial has one explicit field. It cannot
		# acquire an atlas path, or change gas and geometry on reload.
		if events.front().kind != "In formation" or not time_valid(trial_mu):
			return false
		local = Craft.O.environment({"mu": trial_mu})
		if not local or Reference.System.primary(local):
			return false
	var roots := []
	for body in bodies:
		var root_id := 0
		for member in body.state.parts:
			if not member.parent:
				root_id = member.id
				break
		if not root_id:
			return false
		roots.append(root_id)
	var origins := {0: origin}
	var owners := {roots[0]: 0}
	for event in events:
		var piece: int = event.body
		if event.kind == "Separated":
			var root_id: int = roots[piece]
			var ancestor: int = original[root_id].parent
			while ancestor and not owners.has(ancestor):
				ancestor = original[ancestor].parent
			if not ancestor or origins.has(piece):
				return false
			origins[piece] = origins[owners[ancestor]]
			owners[root_id] = piece
		if not origins.has(piece):
			return false
		if local and event.kind.begins_with(Reference.PREFIX):
			return false
		var primary := Reference.successor(origins[piece], event.kind)
		if not primary:
			return false
		origins[piece] = primary
	for i in bodies.size():
		if not origins.has(i):
			return false
		var expected := local if local else Reference.System.environment(origins[i])
		if bodies[i].state.environment != expected:
			return false
	return true


static func read(raw: Variant, epoch: float, legacy_id := 0) -> Flight:
	if not raw is Dictionary or not raw.get("bodies") is Array or raw.bodies.is_empty() or not raw.get("events") is Array:
		return null
	if not time_valid(raw.get("epoch_s")) or raw.epoch_s > epoch:
		return null
	if not raw.get("blueprint") is Dictionary or not raw.blueprint.get("schema") is String:
		return null
	var plan := Plan.new()
	if not plan.restore(raw.get("blueprint")):
		return null
	var source := Assembly.resolve(plan.resolved(), Catalog)
	var original := {}
	for p in source:
		original[p.id] = p
	var bodies := []
	var claimed := {}
	for data in raw.bodies:
		var body := Craft.new()
		if not body.restore(data):
			return null
		var s: Dictionary = body.state
		if s.name != plan.title or s.bay != plan.bay:
			return null
		if not bodies.is_empty() and s.hz != bodies[0].state.hz:
			return null
		# Tick residuals and the public clock can accumulate different
		# sub-tick rounding errors. A whole tick of drift is never legal.
		if absf(s.elapsed_s - (epoch - raw.epoch_s)) >= 1.0 / s.hz:
			return null
		for member in s.parts:
			if not original.has(member.id) or claimed.has(member.id):
				return null
			var p: Dictionary = original[member.id]
			for key in ["part_id", "stage", "enabled", "fill", "p_m", "q"]:
				if p[key] != member[key]:
					return null
			if member.parent != p.parent:
				if member.parent != 0 or not member.released or bodies.is_empty():
					return null
			elif member.parent == 0 and not bodies.is_empty():
				return null
			claimed[member.id] = true
		bodies.append(body)
	if claimed.size() != original.size():
		return null
	var events := []
	var ids := {}
	for e in raw.events:
		if not e is Dictionary or not e.get("kind") is String or not time_valid(e.get("time")):
			return null
		if not index_valid(e.get("body")) or e.body >= bodies.size():
			return null
		if e.kind.is_empty() or (not events.is_empty() and Flight.precedes(e, events.back())):
			return null
		if events.is_empty():
			var origin := "On runway" if plan.bay == "horizontal" else "On pad"
			if e.time != 0 or e.body != 0 or e.kind not in [origin, "In formation"]:
				return null
		var physical = bodies[int(e.body)]
		if e.time > physical.state.elapsed_s + 1.0 / physical.state.hz:
			return null
		if e.kind == "Separated":
			if e.body == 0 or ids.has(int(e.body)):
				return null
			ids[int(e.body)] = true
		events.append({"body": int(e.body), "time": e.time, "kind": e.kind})
	if raw.has("trial_mu") and raw.trial_mu == null:
		return null
	if ids.size() + 1 != bodies.size() or events.is_empty():
		return null
	var origin: Variant = raw.get("origin", Flight.Origins.HOME)
	if not Flight.Origins.environment(origin):
		return null
	if origin != Flight.Origins.HOME and (legacy_id or events.front().kind == "In formation"):
		return null
	if not _frames(bodies, events, original, raw.get("trial_mu"), origin.body_id):
		return null
	var flight := Flight.new()
	flight.origin = origin.duplicate(true)
	flight.blueprint = plan.snapshot()
	flight.epoch_s = raw.epoch_s
	flight.trial_mu = raw.get("trial_mu")
	flight.bodies = bodies
	flight.events = events
	flight.bind_flight_path()
	return flight if _controllers(flight, raw, legacy_id) else null
