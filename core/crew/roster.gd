extends RefCounted
## A single source of custody. Seats are identified by actor and host,
## independent of array order or the currently selected aircraft.
const Catalog = preload("res://core/crew/catalog.gd")
const Schema = preload("res://core/crew/schema.gd")
var state := Catalog.initial()
var reason := ""


func snapshot() -> Dictionary:
	return state.duplicate(true)


func _reject(message: String) -> bool:
	reason = message
	return false


func restore(data: Variant, context := {}) -> bool:
	if not Schema.valid(data, context):
		return _reject("Crew, equipment or transfer history disagrees with the manifest.")
	var next: Dictionary = data.duplicate(true)
	next.revision = int(next.revision)
	for actor in next.people.values():
		actor.flights = int(actor.flights)
		actor.rescues = int(actor.rescues)
	state = next
	reason = ""
	return true


func location(id: String) -> String:
	if not state.people.has(id):
		return ""
	var actor: Dictionary = state.people[id]
	match actor.outside.get("kind", ""):
		"field": return "field/" + actor.bay
		"tether": return "eva/" + id
	return actor.bay


func seat(id: String) -> String:
	if not state.people.has(id) or not state.people[id].outside.is_empty():
		return ""
	return state.people[id].bay + "/seat/" + id


func pilot(tag: String) -> String:
	for id in state.people:
		var actor: Dictionary = state.people[id]
		if actor.pilot and actor.bay == tag:
			return id
	return ""


func person_mass_kg(id: String, include_tools := true) -> float:
	if not state.people.has(id):
		return 0.0
	var actor: Dictionary = state.people[id]
	var mass: float = actor.body_kg + actor.suit_kg
	if include_tools:
		for item in state.gear.values():
			if item.holder == id:
				mass += item.kg
	return mass


func pilot_mass_kg(tag: String) -> float:
	return person_mass_kg(pilot(tag), false)


func mass_kg(tag: String) -> float:
	if tag.is_empty():
		return 0.0
	var mass := 0.0
	for id in state.people:
		if location(id) == tag:
			mass += person_mass_kg(id)
	for item in state.gear.values():
		if item.bay == tag:
			mass += item.kg
	return mass


func manifest_kg(tag: String) -> float:
	# A host expedition owns its walking or driving pilot. Its sample mass
	# already belongs to that expedition, so it never enters this subtotal.
	return mass_kg(tag) + mass_kg("field/" + tag)


func total_kg() -> float:
	var total := 0.0
	for id in state.people:
		total += person_mass_kg(id, false)
	for item in state.gear.values():
		total += item.kg
	return total


func reserve_s(id: String) -> float:
	if not state.people.has(id):
		return 0.0
	var remaining := INF
	for key in Catalog.SUPPLY:
		remaining = minf(remaining, state.people[id].supply[key] / Catalog.PER_SECOND[key])
	return remaining


func _event(id: String, action: String, source: String, target: String, item := "", detail := "") -> void:
	state.revision += 1
	state.log.append({"seq": state.revision, "time": state.clock_s, "person": id,
		"action": action, "source": source, "target": target, "item": item, "detail": detail})


func access(tag: String, context: Dictionary) -> bool:
	var bay: Dictionary = context.vessels.get(tag, {})
	return not bay.is_empty() and not state.closed.has(tag) and bay.get("hatch_open", true) and bay.get("pressurized", true)


func connected(source: String, target: String, context: Dictionary) -> bool:
	var bays: Dictionary = context.vessels
	if not bays.has(source) or not bays.has(target):
		return false
	if source == target:
		return true
	var a: Dictionary = bays[source]
	var b: Dictionary = bays[target]
	return (not a.port.is_empty() and a.port == b.port) or (
		target in a.get("linked", []) and source in b.get("linked", []))


func _path(source: String, target: String, context: Dictionary) -> bool:
	return connected(source, target, context) and access(source, context) and access(target, context)


func _cancel(id: String, detail := "") -> void:
	var ticket: Dictionary = state.pending[id]
	state.pending.erase(id)
	_event(id, "cancel", ticket.source, ticket.target, "", detail)


func _check_paths(context: Dictionary) -> void:
	for id in state.pending.keys():
		var ticket: Dictionary = state.pending[id]
		if not _path(ticket.source, ticket.target, context):
			_cancel(id, "The connection or pressurized path closed.")


func _meters(actor: Dictionary, bay: Dictionary) -> void:
	actor.phase = bay.phase
	actor.last_port = bay.port
	actor.took_off = bay.get("flight_active", false)
	actor.active = bay.get("active", false)
	actor.meter_s = bay.get("flight_s", 0.0)


func _hatch(bay: Dictionary) -> Dictionary:
	return {"kind": "tether", "mode": "eva", "frame": bay.get("frame", "local"),
		"position_m": bay.get("position_m", [0.0, 0.0, 0.0]).duplicate(),
		"velocity_mps": bay.get("velocity_mps", [0.0, 0.0, 0.0]).duplicate()}


func _duty(id: String, bay: Dictionary, dt: float) -> void:
	var actor: Dictionary = state.people[id]
	var flying: bool = bay.get("active", false)
	var meter: float = bay.get("flight_s", 0.0)
	var measured := maxf(0.0, meter - actor.meter_s)
	# A single host jump can cross both departure and recovery. Terminal
	# spacecraft stop their own clock at touchdown, before the world clock.
	var complete: bool = not flying and not actor.active and actor.phase == "pad" and (
		bay.phase in ["landed", "crashed"] and measured > 0)
	# Flight_active latches at liftoff. An aircraft's clock continues
	# while secured, so its elapsed time cannot establish hours in flight.
	var crossed: bool = bay.kind == "aircraft" and not flying and not actor.active and (
		bay.get("flight_active", false) and (not actor.took_off or (
			not actor.last_port.is_empty() and not bay.port.is_empty() and bay.port != actor.last_port)))
	if (flying and not actor.active) or complete or crossed:
		actor.flights += 1
		_event(id, "launch", actor.bay, actor.bay)
	if actor.active or flying or complete:
		var occupied := dt
		if not flying and bay.kind == "ship":
			occupied = minf(dt, measured)
		actor.flight_s += occupied
		if actor.pilot and actor.outside.is_empty():
			actor.pilot_s += occupied
	if (actor.active and not flying) or complete or crossed:
		_event(id, "land", actor.bay, actor.bay)
	if not actor.outside.is_empty():
		actor.eva_s += dt
		if state.monitor and dt > 0:
			var before := reserve_s(id)
			for key in Catalog.PER_SECOND:
				actor.supply[key] = maxf(0, actor.supply[key] - dt * Catalog.PER_SECOND[key])
			if before > 0 and reserve_s(id) == 0:
				var when: float = state.clock_s - dt + before
				_event(id, "reserve", actor.bay, actor.bay, "", "First depletion at %.3f s" % when)
	if actor.outside.get("kind") == "tether":
		actor.outside = _hatch(bay)
	elif actor.pilot:
		var field: Dictionary = bay.get("field", {})
		if actor.outside.is_empty() and not field.is_empty():
			if state.pending.has(id):
				_cancel(id, "Operator left through the lander hatch.")
			_event(id, "field", actor.bay, "field/" + actor.bay)
		elif not actor.outside.is_empty() and field.is_empty():
			_event(id, "return", "field/" + actor.bay, actor.bay)
		elif not field.is_empty() and actor.outside.mode != field.mode:
			_event(id, "rover" if field.mode == "rover" else "walk", actor.bay, actor.bay)
		actor.outside = field.duplicate(true)
	_meters(actor, bay)


func sync(context: Dictionary) -> bool:
	if not Schema.valid_context(state, context) or context.clock_s < state.clock_s:
		return _reject("Supply the current fleet clock and stable crew locations.")
	var dt: float = context.clock_s - state.clock_s
	state.clock_s = context.clock_s
	_check_paths(context)
	for id in Catalog.PROFILES:
		_duty(id, context.vessels[state.people[id].bay], dt)
	reason = ""
	return true


func _move(id: String, target: String, action: String, context: Dictionary) -> void:
	var actor: Dictionary = state.people[id]
	var source := location(id)
	actor.bay = target
	actor.pilot = false
	actor.outside = {}
	actor.distress = false
	_meters(actor, context.vessels[target])
	_event(id, action, source, target)


func _issue(id: String, action: String, item: String) -> bool:
	if not state.gear.has(item):
		return _reject("Select a piece of equipment.")
	var gear: Dictionary = state.gear[item]
	var where := location(id)
	if action == "take":
		if gear.bay != where:
			return _reject("The item is stored elsewhere or already in hand.")
		gear.bay = ""
		gear.holder = id
		_event(id, action, where, id, item)
	else:
		if gear.holder != id:
			return _reject("Only the current holder can stow that item.")
		gear.bay = where
		gear.holder = ""
		_event(id, action, id, where, item)
	return true


func _rescue(id: String, target: String, context: Dictionary) -> bool:
	var actor: Dictionary = state.people[id]
	if not actor.distress and actor.outside.is_empty():
		return _reject("No exterior operator or active rescue call.")
	if not connected(actor.bay, target, context):
		return _reject("Bring the rescue vehicle to the same port or lock a docking joint.")
	if not access(target, context):
		return _reject("The receiving hatch needs an open pressurized path.")
	if actor.outside.is_empty() and (target == actor.bay or not access(actor.bay, context)):
		return _reject("Open the source hatch and select a different receiving vehicle.")
	var leader := pilot(target)
	if not leader.is_empty() and leader != id:
		state.people[leader].rescues += 1
		_event(leader, "assist", target, target, "", id)
	_move(id, target, "rescue", context)
	return true


func command(action: String, id: String, target: String, context: Dictionary, item := "") -> bool:
	if not sync(context):
		return false
	var bays: Dictionary = context.vessels
	if not state.people.has(id):
		return _reject("Select a member of the cooperative.")
	var actor: Dictionary = state.people[id]
	var here: String = actor.bay
	var bay: Dictionary = bays[here]
	if action == "hatch":
		if not bays.has(target):
			return _reject("Select a hatch to operate.")
		if state.closed.has(target):
			state.closed.erase(target)
		else:
			state.closed[target] = true
		_event(id, "close" if state.closed.has(target) else "open", target, target)
		_check_paths(context)
		return true
	if action == "monitor":
		state.monitor = not state.monitor
		_event(id, "monitor", here, here)
		return true
	if action == "distress":
		if actor.distress:
			return _reject("The call for assistance is already active.")
		if state.pending.has(id):
			_cancel(id, "Requesting assistance.")
		actor.distress = true
		_event(id, action, here, here)
		return true
	if action in ["cancel", "complete"]:
		if not state.pending.has(id):
			return _reject("No active reservation. Check both hatches and reserve again.")
		var ticket: Dictionary = state.pending[id]
		if action == "cancel":
			_cancel(id)
			return true
		if ticket.target != target or ticket.source != here or not actor.outside.is_empty():
			return _reject("Select the reserved seat or cancel the transfer.")
		state.pending.erase(id)
		_move(id, target, action, context)
		return true
	if state.pending.has(id):
		return _reject("Complete or cancel the reserved transfer first.")
	if actor.outside.get("kind") == "field":
		return _reject("Use surface controls to return the field operator through the lander hatch.")
	if action == "rescue":
		return _rescue(id, target, context)
	if action == "board" and not actor.outside.is_empty():
		if target != here or not access(target, context):
			return _reject("Use the tether's own open hatch or bring a connected rescue vehicle.")
		_move(id, target, action, context)
		return true
	if not actor.outside.is_empty():
		return _reject("Return through the hatch or request rescue.")
	match action:
		"take", "stow":
			return _issue(id, action, item)
		"refill":
			actor.supply = Catalog.SUPPLY.duplicate()
			_event(id, action, here, here)
		"board", "disembark", "transfer":
			if action == "disembark":
				target = bay.port
			if target == here or not _path(here, target, context):
				return _reject("Select a different host with a connected, open pressurized path.")
			if action == "transfer" or (action == "board" and bay.kind in ["ship", "aircraft"]):
				state.pending[id] = {"source": here, "target": target, "reserved_s": state.clock_s,
					"seat": target + "/seat/" + id}
				_event(id, "transfer", here, target)
			else:
				_move(id, target, action, context)
		"pilot":
			if target != here or bay.kind not in ["ship", "aircraft"]:
				return _reject("Board the selected vehicle to take the controls.")
			if not bay.get("field", {}).is_empty():
				return _reject("Wait for the field operator to return before a change of pilot.")
			var previous := pilot(here)
			if previous == id:
				return _reject("This pilot already has the controls.")
			if previous:
				state.people[previous].pilot = false
				_event(previous, "relieve", here, here)
			actor.pilot = true
			_event(id, action, here, here)
		"relieve":
			if not actor.pilot:
				return _reject("Select the current pilot to restore remote operation.")
			actor.pilot = false
			_event(id, action, here, here)
		"eva":
			if bay.kind == "base" or not access(here, context):
				return _reject("Board a vehicle or station and open its pressurized hatch.")
			actor.pilot = false
			actor.outside = _hatch(bay)
			_event(id, action, here, location(id))
		_:
			return _reject("Unknown crew command.")
	return true
