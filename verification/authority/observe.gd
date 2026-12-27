extends SceneTree
## Only public Workshop and range commands create these states. Keep floating
## point values in the engine, including the two branches of each retry.
const Workshop = preload("res://core/flightline/workshop.gd")
const Line = Workshop.Runway
const NODE := {"epoch_s": 0.0, "forward_mps": 0.0, "outward_mps": 100.0, "normal_mps": 0.0}
var failure := ""
var path := ""


func _expect(condition: bool, detail: String) -> bool:
	if not condition and not failure:
		failure = path + " / " + detail
	return condition


func _prepare(w: Workshop, fixture: String) -> bool:
	var line := w.line
	if fixture == "docking":
		return line.rehearse() and line.berth("guide") and line.advance_to(26.0)
	if fixture == "runway" and not w.library.example("swift"):
		return false
	if not w.rollout():
		return false
	match fixture:
		"powered", "separated":
			if not line.guide(150000.0, 90.0) or not line.advance(3.125):
				return false
			if fixture == "separated":
				return line.advance(216.875) and line.current().bodies.size() == 2
		"burn":
			if not (line.burn("add", NODE) and line.command("stage") and line.burn("arm")
					and line.advance(0.3125)):
				return false
		"runway":
			if not (line.command("stage") and line.fly_aircraft("engage", {"mode": "circuit"})
					and line.advance(2.003125)):
				return false
		_: return false
	var s: Dictionary = line.active().state
	return s.thrust_n > 0.0 and s.burned_kg > 0.0 and s.controls.throttle > 0.0


func _owners(line: Line, row: Dictionary) -> void:
	_expect(line.current().id == row.selected and line.focus == row.piece, "selected body")
	_expect(line.control_owner() == row.owner, "selected owner " + line.control_owner() + " expected " + row.owner)
	_expect(line.flights.size() == row.claims.size(), "flight count")
	for i in line.flights.size():
		var f: Line.Flight = line.flights[i]
		var live := []
		if f.pilot.active():
			live.append("ascent")
		if f.burns.active():
			live.append("burn")
		if f.aircraft.active():
			live.append("aircraft")
		if f.attitude.active():
			live.append("attitude")
		_expect(f.steering_count() == live.size(), "steering count")
		var pair := line.berthing(f.id)
		if pair:
			live.append("locked" if pair.view().locked else "berthing")
			_expect(line.berth_ids(f.id) == [1, 2] and pair == line.berthing(1)
				and pair.primary == line.flights[0].bodies[0] and pair.target == line.flights[1].bodies[0],
				"shared owner identity")
		else:
			_expect(line.berth_ids(f.id).is_empty(), "residual berth")
		_expect(f.id == i + 1 and live == row.claims[i], "flight %d claims %s expected %s" % [
				f.id, live, row.claims[i]])


func _identities(line: Line) -> Array:
	var refs := [line, line.active()]
	for f in line.flights:
		refs.append_array([f, f.pilot, f.burns, f.aircraft, f.attitude, line.berthing(f.id)])
		refs.append_array(f.bodies)
	return refs


func _mechanics(line: Line) -> Array:
	var readings := [line.clock_s]
	for f in line.flights:
		for body in f.bodies:
			var s: Dictionary = body.state
			readings.append([s.tick, s.partial_tick, s.hz, s.position_m, s.velocity_mps,
					s.attitude_q, s.angular_rps, s.impulse_ns, s.burned_kg])
			for part in s.parts:
				readings.append([part.id, part.fuel_kg])
	return readings.duplicate(true)


func _thrust(line: Line) -> Array:
	var readings := []
	for f in line.flights:
		for body in f.bodies:
			readings.append(body.state.thrust_n)
	return readings


func _event(kind: String, time: float) -> Dictionary:
	return {"body": 0, "kind": kind, "time": time}


# Predict the complete input dictionaries and event suffix independently.
func _pitch(line: Line, old: Dictionary, owner: String) -> void:
	var s: Dictionary = line.active().state
	var solved: float = s.tick / float(s.hz)
	for i in line.flights.size():
		var flight: Line.Flight = line.flights[i]
		var before: Dictionary = old.flights[i]
		for piece in flight.bodies.size():
			var selected := i == line.selected and piece == line.focus
			var controls: Dictionary = before.bodies[piece].controls.duplicate()
			if selected or owner == "berthing":
				if owner in ["ascent", "burn", "berthing"]:
					controls.throttle = 0.0
				if owner not in ["manual", "detached"]:
					for key in ["pitch", "roll", "yaw", "damping"]:
						controls[key] = 0.0
				if selected:
					controls.pitch = -0.5
			_expect(controls == flight.bodies[piece].state.controls, "held inputs %d/%d" % [flight.id, piece])
		var events: Array = before.events.duplicate()
		if owner == "berthing":
			events.append(_event("Berth  /  1 → 2  /  End", s.elapsed_s))
		elif i == line.selected:
			if owner == "burn":
				var queue := flight.burns.snapshot()
				_expect(queue.history.size() == 1 and queue.nodes.is_empty()
						and queue.history[0].outcome == "Interrupted" and queue.history[0].id == "node-1"
						and queue.history[0].used_kg == s.burned_kg and queue.history[0].ended_s == solved,
						"one paid interruption")
				events.append(_event("Interrupted  /  node-1", solved))
			if owner == "aircraft":
				events.append(_event("Aircraft  /  Released", solved))
			if owner == "attitude":
				events.append(_event("Attitude  /  Released", s.elapsed_s))
			if owner in ["ascent", "burn", "aircraft"]:
				events.append(_event("Manual control", s.elapsed_s))
		_expect(flight.events == events, "ordered events for flight %d" % flight.id)


func _command(w: Workshop, action: String, checkpoint: Dictionary) -> bool:
	var line := w.line
	match action:
		"pitch=2": return line.command("pitch", 2.0)
		"pitch=-0.5": return line.command("pitch", -0.5)
		"hold": return line.steer("engage", {"mode": "hold"})
		"throttle": return line.command("throttle", 0.625)
		"cut": return line.command("cut")
		"arm-empty": return line.burn("arm")
		"guide": return line.guide(150000.0, 90.0)
		"lead", "primary": return line.select(0)
		"receiver": return line.select(1)
		"booster": return line.select(0, 1)
		"release": return line.berth("release")
		"restore": return w.restore(checkpoint)
		"roundtrip": return w.restore(w.snapshot())
	_expect(false, "unknown request")
	return false


func _retry(w: Workshop, direct: Workshop, row: Dictionary, owner: String) -> void:
	var checkpoint := w.snapshot()
	_expect(direct.line.command("pitch", -0.5), "direct command")
	_owners(direct.line, row)
	_expect(checkpoint == direct.snapshot() and _thrust(w.line) == _thrust(direct.line), "direct takeover mismatch")
	var s: Dictionary = w.line.active().state
	var tick: int = s.tick
	var dt: float = 1.0 / s.hz
	var paid: float = s.burned_kg
	var position: Array = s.position_m.duplicate()
	_expect(w.line.advance(dt) and direct.line.advance(dt), "one solved tick")
	_owners(w.line, row)
	_owners(direct.line, row)
	s = w.line.active().state
	_expect(s.tick == tick + 1 and w.snapshot() == direct.snapshot()
			and _thrust(w.line) == _thrust(direct.line), "direct response mismatch")
	if owner in ["ascent", "burn"]:
		_expect(s.thrust_n == 0.0 and s.burned_kg == paid, "continued propulsion after takeover")
	if owner == "ascent":
		_expect(s.position_m != position, "no motion after cutoff")
	if owner == "aircraft":
		_expect(s.thrust_n > 0.0 and s.burned_kg > paid, "unrequested runway cutoff")
	_expect(w.restore(checkpoint) and w.snapshot() == checkpoint, "resume at handoff")


func _replay(fixture: String, rows: Array) -> void:
	var w := Workshop.new()
	path = fixture
	if not _expect(_prepare(w, fixture), "fixture " + w.line.reason):
		return
	var initial := w.snapshot()
	var direct: Workshop
	for row in rows:
		var action: String = row.action
		path += " / " + action
		if action == "start":
			_owners(w.line, row)
		else:
			var before := w.snapshot()
			var ids := _identities(w.line)
			var mechanics := _mechanics(w.line)
			var thrust := _thrust(w.line)
			var owner := w.line.control_owner()
			if action == "pitch=2":
				direct = Workshop.new()
				if not _expect(direct.restore(before) and direct.snapshot() == before, "direct branch"):
					return
			var accepted := _command(w, action, initial)
			_expect(accepted == row.accepted, "acceptance " + w.line.reason)
			_owners(w.line, row)
			if not accepted:
				_expect(w.snapshot() == before and _identities(w.line) == ids
						and _thrust(w.line) == thrust, "rejection changed range")
			elif action == "restore":
				_expect(w.snapshot() == initial, "checkpoint")
			elif action == "roundtrip":
				_expect(w.snapshot() == before, "roundtrip")
			elif action == "pitch=-0.5":
				_expect(_mechanics(w.line) == mechanics, "time, pose, impulse or fuel changed")
				_pitch(w.line, before.line, owner)
				if _expect(direct != null, "missing direct branch"):
					_retry(w, direct, row, owner)
					direct = null
			elif action in ["throttle", "cut"]:
				var demand := 0.625 if action == "throttle" else 0.0
				_expect(w.line.active().state.controls.throttle == demand, "throttle demand")
		if failure:
			return
	if _expect(direct == null, "unconsumed direct branch"):
		print("PASS ", fixture, " ", rows.size())


func _initialize() -> void:
	var cases: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://cases.json"))
	for fixture in cases:
		_replay(fixture, cases[fixture])
		if failure:
			print("FAIL ", failure)
			quit(1)
			return
	quit(0)
