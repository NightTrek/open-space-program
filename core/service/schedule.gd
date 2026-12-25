extends "res://core/service/dispatch.gd"
## Deterministic service calendar. Schedule only the next demand on each
## line and live shipment checkpoints. Inactive histories never step physics.
const Archive = preload("res://core/service/archive.gd")


func snapshot() -> Dictionary:
	return {"schema": Terms.VERSION, "state": Exchange._wire(state, true)}


func _reject(message: String) -> bool:
	reason = message
	return false


func restore(data: Variant, world) -> bool:
	var candidate := Archive.read(data, world)
	if candidate.is_empty():
		return _reject("The timetable disagrees with the saved fleet, agreements or clock.")
	state = candidate
	reason = ""
	return true


func has_delegate() -> bool:
	for line in state.routes.values():
		if line.enabled and line.terms.delegate:
			return true
	for id in state.active:
		if state.runs[id].terms.delegate:
			return true
	return false


func can_coast(world, seconds := INF) -> bool:
	var aircraft = world.get("aircraft")
	if aircraft is Array:
		for plane in aircraft:
			if not plane.state.secured:
				return false
	var end: float = world.clock_s + seconds
	for line in state.routes.values():
		if line.enabled and line.terms.delegate and line.next_s >= 0 and line.next_s <= end:
			return false
	for id in state.active:
		var r: Dictionary = state.runs[id]
		if r.terms.delegate and r.due_s <= end:
			return false
	return true


func _new_trip(world, line: Dictionary) -> void:
	var id := "trip-%d" % (state.runs.size() + 1)
	var r := Terms.trip(id, line)
	state.runs[id] = r
	state.active.append(id)
	line.last_s = line.next_s
	line.next_s = Terms.plus(line.next_s, line.terms.period_s)
	if line.next_s >= 0 and Terms.plus(line.next_s, maxi(line.terms.window_s, line.terms.deadline_s)) < 0:
		line.next_s = -1
	_event(line.id, "scheduled", r)
	_dispatch(world, r)


func _due(world, line: Dictionary) -> void:
	if not line.enabled or line.next_s < 0:
		return
	var t: Dictionary = line.terms
	# A foreground pilot may have already flown an interval before syncing.
	# Count elapsed windows in one operation without backdating transactions.
	var earliest: int = state.clock_s - mini(t.window_s, t.deadline_s)
	if line.next_s < earliest:
		@warning_ignore("integer_division")
		var n: int = 1 + (earliest - line.next_s - 1) / t.period_s
		line.missed += n
		line.last_s = line.next_s + (n - 1) * t.period_s
		line.next_s = Terms.plus(line.last_s, t.period_s)
		_event(line.id, "skipped", {}, str(n))
	while line.next_s >= 0 and line.next_s - t.lead_s <= state.clock_s:
		_new_trip(world, line)


func sync(world) -> bool:
	var clock: int = world.exchange.state.clock_s
	if clock < state.clock_s or clock != floori(world.clock_s):
		return _reject("The world and exchange must share the same current time.")
	reason = ""
	state.clock_s = clock
	# Existing custody and arrivals precede new demand. IDs are issued
	# numerically to avoid lexicographic reordering after a JSON round trip.
	for id in state.active.duplicate():
		_dispatch(world, state.runs[id])
	for index in state.routes.size():
		_due(world, state.routes["line-%d" % (index + 1)])
	return true


func next_epoch(world) -> float:
	var now: float = world.clock_s
	var result := INF
	for line in state.routes.values():
		if line.enabled and line.next_s >= 0:
			var opening: int = line.next_s - line.terms.lead_s
			if opening > now:
				result = minf(result, opening)
	for id in state.active:
		var r: Dictionary = state.runs[id]
		var t: Dictionary = r.terms
		var epochs := [r.poll_s]
		if r.status in ["waiting", "reserved", "loaded"]:
			var last := Terms.plus(r.due_s, t.window_s)
			epochs.append_array([r.due_s, last, Terms.plus(last, 1)])
		if r.status not in ["turnaround", "returning"]:
			var due := Terms.plus(r.due_s, t.deadline_s)
			epochs.append_array([due, Terms.plus(due, 1)])
		for at in epochs:
			if at > now:
				result = minf(result, at)
	return result


func advance(world, seconds: float, step: Callable) -> bool:
	if not step.is_valid() or not is_finite(seconds) or seconds < 0:
		return _reject("Use a nonnegative interval and the fleet clock.")
	var end: float = world.clock_s + seconds
	if not is_finite(end) or end >= float(Exchange.INT_MAX):
		return _reject("The requested epoch exceeds the exchange clock.")
	if not sync(world):
		return false
	# Keep the caller's exact frame interval when no boundary splits it.
	# Adding it to a large epoch and subtracting again would discard low
	# bits before the fleet's compensated clock had a chance to see them.
	var left := seconds
	while left > 0.0:
		var before: float = world.clock_s
		var next := next_epoch(world)
		var segment := left if next >= before + left else next - before
		step.call(segment)
		if world.clock_s <= before:
			return _reject("The fleet clock could not advance to the next service event.")
		if not sync(world):
			return false
		left -= segment
	return true


func _terms(world, action: String, args: Dictionary, line: Dictionary) -> bool:
	var changes := args.duplicate()
	changes.erase("id")
	var proposed: Dictionary = Terms.form(world, args.tag if args.get("tag") is String else "") if line.is_empty() else line.terms.duplicate()
	proposed.merge(changes, true)
	var failure := Terms.problem(world, proposed)
	if not failure.is_empty():
		return _reject(failure)
	if action == "create":
		var id := "line-%d" % (state.routes.size() + 1)
		line = Terms.line(id, proposed)
		state.routes[id] = line
	else:
		var next: int = line.next_s
		if proposed.first_s != line.terms.first_s:
			next = proposed.first_s
		elif proposed.period_s != line.terms.period_s and line.last_s >= 0:
			next = Terms.plus(line.last_s, proposed.period_s)
		if not proposed.delegate and line.terms.delegate:
			_takeover(world, line)
		line.terms = proposed
		line.next_s = next
	_event(line.id, action)
	_due(world, line)
	return true


func command(world, action: String, args := {}) -> bool:
	if not sync(world):
		return false
	if action == "retry":
		return true
	if action == "cancel":
		var run: Dictionary = state.runs.get(args.get("run"), {})
		if run.is_empty() or run.status in Terms.CLOSED:
			return _reject("Choose an open dispatch to cancel.")
		return _cancel(world, run, "cancelled")
	var line: Dictionary = state.routes.get(args.get("id"), {})
	if action != "create" and line.is_empty():
		return _reject("Choose a timetable first.")
	match action:
		"create", "edit":
			return _terms(world, action, args, line)
		"pause", "close":
			line.enabled = false
			if action == "close":
				_takeover(world, line)
				for id in state.active.duplicate():
					var run: Dictionary = state.runs[id]
					if run.line == line.id and not _cancel(world, run, "cancelled"):
						return _reject("Check the open agreement at the exchange.")
		"resume":
			line.next_s = Terms.available_at(line.next_s, line.terms.period_s, ceili(world.clock_s))
			line.enabled = true
		"manual":
			_takeover(world, line)
			return true
		"delegate":
			var proposal: Dictionary = line.terms.duplicate()
			proposal.delegate = true
			var failure := Terms.problem(world, proposal)
			if not failure.is_empty():
				return _reject(failure)
			line.terms.delegate = true
			for id in state.active:
				var r: Dictionary = state.runs[id]
				if r.line != line.id or r.status not in ["waiting", "reserved", "loaded"]:
					continue
				if r.tag == proposal.tag and r.terms.origin == proposal.origin and r.terms.destination == proposal.destination:
					r.terms.delegate = true
		_:
			return _reject("Unknown service action.")
	_event(line.id, action)
	return sync(world)
