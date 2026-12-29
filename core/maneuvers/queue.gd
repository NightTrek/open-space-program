extends RefCounted
## Application entry point for one flight body. Drafts never own a craft.
const Craft = preload("res://core/rigid/craft.gd")
const F = Craft.F
const G = preload("res://core/maneuvers/geometry.gd")
const Drive = preload("res://core/maneuvers/drive.gd")
const Schedule = preload("res://core/maneuvers/schedule.gd")
const Estimate = preload("res://core/maneuvers/estimate.gd")
const Pilot = preload("res://core/maneuvers/pilot.gd")
const Impulse = preload("res://core/maneuvers/impulse.gd")
const Record = preload("res://core/maneuvers/record.gd")
const Rehearsal = preload("res://core/maneuvers/rehearsal.gd")
const Rendezvous = preload("res://core/maneuvers/rendezvous.gd")
# A host with moving gravitational origins supplies its map projection.
# Standalone vehicles keep the single-body estimator.
var projector: Callable
var _draft := Schedule.new()
var _run := {}
var _history := []
var status := "Manual"
var reason := ""


func _reject(message: String) -> bool:
	reason = message
	return false


func active() -> bool:
	return not _run.is_empty()


## Let the range check the armed program without copying its draft or burn history.
func matches_clock(craft: Craft) -> bool:
	return active() and craft != null and not craft.state.is_empty() \
		and _run.tick == craft.state.tick and _run.hz == craft.state.hz


func _arm(craft: Craft) -> bool:
	if not _draft.nodes:
		return _reject("Schedule a maneuver before arming.")
	if active():
		return true
	var s := craft.state
	_run = {"tick": s.tick, "hz": s.hz, "phase": "waiting", "next_tick": s.tick,
		"stamp": Record.stamp(s), "id": _draft.nodes[0].id, "goal": [], "achieved": F.ZERO.duplicate(), "spent_mps": 0.0,
		"used_kg": 0.0, "started_s": -1.0, "reference": {}}
	status = "Armed"
	return true


func cancel(craft: Craft) -> void:
	reason = ""
	if active():
		if _run.started_s >= 0.0:
			_close(craft, "Interrupted", Callable(), false)
			return
		Drive.neutral(craft)
	_run = {}
	status = "Draft" if _draft.nodes else "Manual"


func command(craft: Craft, action: String, args: Dictionary = {}) -> bool:
	reason = ""
	if not craft or craft.state.is_empty():
		return _reject("Choose a prepared vehicle.")
	if action == "arm" and not args:
		return _arm(craft)
	if action == "cancel" and not args:
		cancel(craft)
		return true
	if active() and _run.started_s >= 0.0:
		# Protect delivered impulse. The tail has its own reversible draft,
		# including when a later node is brought forward during a burn.
		if action in ["clear", "replace"] or (action in ["edit", "remove"] and args.get("id") == _run.id):
			return _reject("Cancel the firing maneuver before replacing it.")
		var current: Dictionary = _draft.nodes.front()
		_draft.nodes = _draft.nodes.slice(1)
		var issue := _draft.revise(action, args, craft.state.hz)
		_draft.nodes = [current] + _draft.nodes
		return _reject(issue) if issue else true
	var error := _draft.revise(action, args, craft.state.hz)
	if error:
		return _reject(error)
	cancel(craft)
	return true


func view(craft: Craft) -> Dictionary:
	if not craft or craft.state.is_empty():
		return {}
	var out := Drive.read(craft)
	out.merge({"now_s": craft.state.elapsed_s, "epoch_s": craft.state.elapsed_s,
		"nodes": _draft.nodes.duplicate(true), "history": _history.duplicate(true),
		"status": status, "armed": active(), "active_id": _run.get("id", ""), "progress": {}})
	if active():
		out.progress = Impulse.reading(_run, _draft.nodes[0], craft.state)
	return out


func estimate(craft: Craft, span_s: float, samples := 160, companion: Craft = null) -> Dictionary:
	var progress := {}
	if active() and _run.started_s >= 0.0 and craft and craft.state:
		progress = Impulse.reading(_run, _draft.nodes[0], craft.state)
	return project(craft, _draft.nodes, span_s, samples, companion, progress)


func project(craft: Craft, nodes: Array, span_s: float, samples: int, companion: Craft,
		progress: Dictionary = {}, offer: Dictionary = {}) -> Dictionary:
	if projector.is_valid():
		return projector.call(craft, nodes, span_s, samples, companion, progress, offer)
	return Estimate.predict(craft, nodes, span_s, samples, companion, progress)


# Flightline owns event order and body selection. Only the maneuver
# context interprets node identifiers, outcomes and controller history.
static func owns_event(kind: String) -> bool:
	return kind == "Maneuvers armed" or kind.contains("  /  node-")


func matches_trace(events: Array) -> bool:
	return Record.matches_trace(_history, _run, _draft.next, events)


func snapshot() -> Dictionary:
	return {"schema": Record.SCHEMA, "nodes": _draft.nodes.duplicate(true), "previous": _draft.previous.duplicate(true),
		"next": _draft.next, "history": _history.duplicate(true), "run": _run.duplicate(true), "status": status}


func _close(craft: Craft, outcome: String, observer: Callable, proceed: bool) -> void:
	var reading := Impulse.reading(_run, _draft.nodes[0], craft.state)
	var delivered: Array = reading.delta_mps
	var target: Array = reading.target_mps
	reading.error_rad = atan2(F.norm(F.cross(delivered, target)), F.dot(delivered, target))
	reading.ended_s = craft.state.tick / float(craft.state.hz)
	reading.outcome = outcome
	if proceed or _run.started_s >= 0.0:
		_history.append(reading)
		_draft.nodes.pop_front()
		if _run.started_s < 0.0:
			_draft.previous.clear()
	_run = {}
	status = outcome
	Drive.neutral(craft)
	if observer.is_valid():
		observer.call(outcome + "  /  " + reading.id, reading.ended_s)
	if proceed and _draft.nodes:
		_arm(craft)


func _update(craft: Craft, observer: Callable) -> void:
	var s := craft.state
	var tick: int = s.tick
	var hz: int = s.hz
	var step := Pilot.ticks(hz)
	var node: Dictionary = _draft.nodes[0]
	var trigger := ceili(float(node.epoch_s) * hz)
	Impulse.evaluate(_run, s)
	if _run.phase == "waiting":
		Drive.neutral(craft)
	if tick < trigger:
		var drive := Drive.read(craft)
		var duration := Pilot.lead(s, drive)
		var wait := trigger - tick
		# Compare the rounded tick budget on both sides. A fractional lead
		# must never schedule the next control update on this same tick.
		var lead_ticks := ceili(duration * hz)
		if _run.phase == "waiting" and wait > lead_ticks:
			_run.next_tick = trigger - lead_ticks
			status = "Coasting"
			return
		if _run.phase == "waiting":
			_run.goal = Pilot.future(s, node, wait / float(hz), craft.reference)
			_run.phase = "slewing"
		if duration > 0.0 and F.norm(_run.goal) > 0.0:
			Pilot.point(craft, drive, _run.goal, step / float(hz))
		_run.next_tick = tick + mini(step, wait)
		status = "Turning"
		return
	if _run.phase != "burning":
		_run.goal = G.vector(G.axes(s.position_m, s.velocity_mps), node)
		_run.phase = "burning"
	var left := F.add(_run.goal, _run.achieved, -1.0)
	if F.norm(left) <= Pilot.ACCURACY_MPS:
		_close(craft, "Maneuver complete", observer, true)
		return
	var drive := Drive.read(craft)
	if drive.thrust_n <= 0.0:
		_close(craft, "No usable thrust", observer, false)
		return
	if drive.wheel_nm == 0.0 and drive.gimbal_nm == 0.0 and _run.spent_mps >= F.norm(_run.goal):
		_close(craft, "Pointing error", observer, false)
		return
	var interval := Pilot.fire(craft, drive, left, step)
	_run.next_tick = tick + mini(interval, Schedule.LIMIT - tick)
	_run.reference = Impulse.anchor(s)
	var lit: bool = s.throttle > 0.0 or s.thrust_n > 0.0
	status = "Firing" if lit else "Turning"
	if lit and _run.started_s < 0:
		_run.started_s = tick / float(hz)
		_draft.previous.clear()
		if observer.is_valid():
			observer.call("Ignition  /  " + node.id, _run.started_s)


func _translate(previous: Dictionary, current: Dictionary) -> void:
	if active() and _run.reference:
		Impulse.evaluate(_run, previous)
		_run.reference = Impulse.anchor(current)


func advance(craft: Craft, seconds: float, observer := Callable()) -> bool:
	if not craft or craft.state.is_empty():
		return _reject("Prepare a vehicle first.")
	if not active():
		return craft.advance(seconds, observer)
	var s := craft.state
	if not matches_clock(craft):
		return _reject("Guidance and flight clocks disagree.")
	var span: float = seconds * s.hz
	if not is_finite(span) or span < 0.0 or span >= 9223372036854775808.0:
		return _reject("Use a representable nonnegative flight interval.")
	var ticks := floori(span)
	var fraction: float = span - ticks + s.partial_tick
	if fraction >= 1.0 or 1.0 - fraction <= 1e-10:
		ticks += 1
		fraction = maxf(0.0, fraction - 1.0)
	if ticks > Schedule.LIMIT - s.tick:
		return _reject("The resulting epoch exceeds the flight clock.")
	var end: int = s.tick + ticks
	return _integrate(craft, end, fraction, observer)


func advance_to_tick(craft: Craft, end: int, fraction: float, observer := Callable()) -> bool:
	if not craft or not craft.can_advance_to_tick(end, fraction):
		return _reject("Choose a valid forward flight tick.")
	reason = ""
	if not active():
		return craft.advance_to_tick(end, fraction, observer)
	if not matches_clock(craft):
		return _reject("Guidance and flight clocks disagree.")
	return _integrate(craft, end, fraction, observer)


func _integrate(craft: Craft, end: int, fraction: float, observer: Callable) -> bool:
	var s := craft.state
	var bank := Drive.Bank.new(craft._library)
	while active() and s.tick < end:
		if s.tick >= _run.next_tick:
			_update(craft, observer)
			if not active() or _run.next_tick == s.tick:
				continue
		var boundary := mini(_run.next_tick, end)
		if _run.phase == "burning":
			Impulse.evaluate(_run, s)
			if not bank.run(craft, boundary, observer, Impulse.measure.bind(_run)):
				return _reject(bank.reason)
			_run.reference = Impulse.anchor(s)
		elif not craft.advance_to_tick(boundary, 0.0, observer, _translate):
			return _reject(craft.reason)
		_run.tick = s.tick
		if s.tick != boundary:
			return _reject("Unable to reach the next flight tick.")
	if end > s.tick or fraction > s.partial_tick:
		if not craft.advance_to_tick(end, fraction, observer, _translate):
			return _reject(craft.reason)
	if active():
		_run.stamp = Record.stamp(craft.state)
	return true


func restore(raw: Variant, craft: Craft) -> bool:
	if not craft or craft.state.is_empty():
		return _reject("Restore the physical vehicle first.")
	if raw is Dictionary and raw.is_empty():
		raw = get_script().new().snapshot()
	if not Record.valid(raw, craft.state):
		return _reject("The saved program disagrees with its vehicle, clock or burn record.")
	_draft = Schedule.new()
	_draft.nodes = raw.nodes.duplicate(true)
	_draft.previous = raw.previous.duplicate(true)
	_draft.next = int(raw.next)
	_history = raw.history.duplicate(true)
	_run = raw.run.duplicate(true)
	status = raw.status
	reason = ""
	return true


func preview(craft: Craft, span_s: float, samples := 160, companion: Craft = null,
		cancelled := Callable()) -> Dictionary:
	return Rehearsal.run(self, craft, span_s, samples, companion, cancelled)


func rendezvous(craft: Craft, companion: Craft, departure_s: float, flight_s: float,
		cancelled := Callable()) -> Dictionary:
	return Rendezvous.solve(self, craft, companion, departure_s, flight_s, cancelled)
