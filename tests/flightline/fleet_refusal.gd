extends "res://tests/flightline.gd"
## A stale pilot must refuse the whole range step, even when a powered
## companion would integrate first. Each request starts with fresh flights.
const HALF := 0.5 / 120.0
const INTERVAL := 1.5 / 120.0
const STOP := 2.0 / 120.0


func _prepare(line: Line, owner: String, index: int, mixed := false) -> bool:
	var spire := Library.new().bench.snapshot()
	for i in 2:
		if not line.launch(spire):
			return false
		if i != index and (not line.command("throttle", 1.0) or not line.command("stage")):
			return false
	if not line.select(index) or not line.advance(HALF):
		return false
	if mixed and not _sixty_hz(line.active()):
		return false
	match owner:
		"ascent": return line.guide(150000.0)
		"attitude": return line.steer("engage", {"mode": "hold"})
		"burn":
			var node := {"epoch_s": 30.0, "forward_mps": 10.0, "outward_mps": 0.0, "normal_mps": 0.0}
			return line.burn("add", node) and line.burn("arm")
	return false


func _pilot(line: Line) -> Array:
	var stamp: Dictionary
	match line.control_owner():
		"ascent": stamp = line.computer().state
		"attitude": stamp = line.attitude().snapshot().stamp
		"burn": stamp = line.burns().snapshot().run
		_: return []
	return [line.control_owner(), stamp.tick, stamp.hz]


func _time(s: Dictionary) -> Array:
	return [s.tick, s.hz, s.partial_tick, s.elapsed_s]


func _delivery(s: Dictionary) -> Array:
	return [s.fuel_kg, s.burned_kg, s.impulse_ns]


func _request(line: Line, absolute: bool) -> bool:
	return line.advance_to(STOP) if absolute else line.advance(INTERVAL)


func _trial(tag: String, owner: String, index: int, absolute: bool) -> Variant:
	var line := Line.new()
	var ready := _prepare(line, owner, index)
	check(tag + ".setup", ready, true)
	if not ready:
		return null
	var bodies := line.companions()
	var peer: Line.Craft = bodies[1 - index]
	var half := [0, 120, 0.5, HALF]
	check(tag + ".start", [line.clock_s, line.selected, _pilot(line), _time(line.active().state), _time(peer.state)],
		[HALF, index, [owner, 0, 120], half, half])

	# A matching pilot at this same fractional stop must advance both vehicles.
	var saved := line.snapshot()
	var encoded: Variant = Wire.encode(saved)
	var control := Line.new()
	var loaded: bool = encoded != null and control.restore(Wire.decode(JSON.parse_string(JSON.stringify(encoded)))) \
		and Wire.encode(control.snapshot()) == encoded
	check(tag + ".restore", loaded, true)
	if not loaded:
		return null
	check(tag + ".advance", _request(control, absolute) and control.reason.is_empty(), true)
	var solved: Dictionary = control.companions()[1 - index].state
	var end := [2, 120, 0.0, STOP]
	check(tag + ".endpoint", [control.clock_s, _pilot(control), _time(control.active().state), _time(solved)],
		[STOP, [owner, 2, 120], end, end])
	check(tag + ".powered", solved.fuel_kg < peer.state.fuel_kg and solved.burned_kg > peer.state.burned_kg
		and solved.impulse_ns > peer.state.impulse_ns, true)

	# Deliberately bypass the range once. The body crosses a solver tick
	# while its pilot stays at tick zero and the range is only half a tick behind.
	check(tag + ".separate", line.active().advance(HALF), true)
	check(tag + ".offset", [line.clock_s, _pilot(line), _time(line.active().state)],
		[HALF, [owner, 0, 120], [1, 120, 0.0, 1.0 / 120.0]])
	var before := line.snapshot()
	saved.flights[index].bodies[0] = line.active().snapshot()
	check(tag + ".isolated", Wire.encode(before) == Wire.encode(saved), true)
	var delivery := _delivery(peer.state)
	var accepted := _request(line, absolute)
	var after := line.snapshot()
	check(tag + ".refused", not accepted and not line.reason.is_empty(), true)
	check(tag + ".range", line.clock_s == HALF and line.selected == index and line.focus == 0
		and line.companions() == bodies and _pilot(line) == [owner, 0, 120], true)
	check(tag + ".peer_time", _time(peer.state), half)
	check(tag + ".delivery", _delivery(peer.state), delivery)
	check(tag + ".events", [after.flights[0].events, after.flights[1].events],
		[before.flights[0].events, before.flights[1].events])
	var original: Variant = Wire.encode(before)
	check(tag + ".snapshot", original != null and Wire.encode(after) == original, true)
	return Wire.encode(control.snapshot())


# Exercise the body loader directly, outside the range controls. At tick
# zero a quarter tick at 60 Hz preserves the exact vehicle age.
func _sixty_hz(body: Line.Craft) -> bool:
	if _time(body.state) != [0, 120, 0.5, HALF]:
		return false
	var data := body.snapshot()
	data.hz = 60
	data.partial_tick = 0.25
	var expected: Variant = Wire.encode(data)
	return expected != null and body.restore(data) and Wire.encode(body.snapshot()) == expected \
		and _time(body.state) == [0, 60, 0.25, HALF]


func _mixed_rates(owner: String) -> void:
	# Configure the second primary before engagement. Its pilot must match
	# that vehicle even when the powered companion runs at a different rate.
	var tag := "fleet." + owner + ".mixed"
	var line := Line.new()
	var ready: bool = _prepare(line, owner, 1, true) and _pilot(line) == [owner, 0, 60] and line.select(0)
	check(tag + ".setup", ready, true)
	if not ready:
		return
	var replay := Line.new()
	var encoded: Variant = Wire.encode(line.snapshot())
	var loaded: bool = encoded != null and replay.restore(Wire.decode(JSON.parse_string(JSON.stringify(encoded)))) \
		and Wire.encode(replay.snapshot()) == encoded
	check(tag + ".restore", loaded, true)
	if not loaded:
		return
	var initial := _delivery(line.active().state)
	check(tag + ".relative", line.advance(INTERVAL) and line.reason.is_empty(), true)
	check(tag + ".absolute", replay.advance_to(STOP) and replay.reason.is_empty(), true)
	var end: Variant = Wire.encode(line.snapshot())
	check(tag + ".same", end != null and end == Wire.encode(replay.snapshot()), true)
	var s: Dictionary = line.active().state
	check(tag + ".endpoint", [line.clock_s, _time(s), _time(line.companions()[1].state)],
		[STOP, [2, 120, 0.0, STOP], [1, 60, 0.0, STOP]])
	check(tag + ".powered", s.fuel_kg < initial[0] and s.burned_kg > initial[1] and s.impulse_ns > initial[2], true)
	check(tag + ".pilot", line.select(1) and _pilot(line) == [owner, 1, 60], true)


func _stale_rate(owner: String, absolute: bool) -> void:
	# Now change only the unselected body's clock after engagement. Neither
	# the tick number nor the age distinguishes it from the valid pair.
	var tag := "fleet." + owner + ".hz." + ("absolute" if absolute else "relative")
	var line := Line.new()
	var ready: bool = _prepare(line, owner, 1) and _pilot(line) == [owner, 0, 120] and line.select(0)
	check(tag + ".setup", ready, true)
	if not ready:
		return
	var bodies := line.companions()
	var saved := line.snapshot()
	check(tag + ".retime", _sixty_hz(bodies[1]), true)
	saved.flights[1].bodies[0] = bodies[1].snapshot()
	var before: Variant = Wire.encode(line.snapshot())
	check(tag + ".isolated", before != null and before == Wire.encode(saved) and line.clock_s == HALF
		and line.active() == bodies[0] and line.control_owner() == "manual", true)
	var delivery := _delivery(bodies[0].state)
	var accepted := _request(line, absolute)
	check(tag + ".refused", not accepted and not line.reason.is_empty(), true)
	check(tag + ".delivery", _delivery(bodies[0].state), delivery)
	check(tag + ".snapshot", line.companions() == bodies and Wire.encode(line.snapshot()) == before, true)


func _initialize() -> void:
	for owner in ["ascent", "burn", "attitude"]:
		for index in [1, 0]:
			var tag: String = "fleet." + owner + (".first" if index == 0 else ".second")
			var relative: Variant = _trial(tag + ".relative", owner, index, false)
			var absolute: Variant = _trial(tag + ".absolute", owner, index, true)
			check(tag + ".controls", relative != null and relative == absolute, true)
	for owner in ["ascent", "burn", "attitude"]:
		_mixed_rates(owner)
		_stale_rate(owner, false)
		_stale_rate(owner, true)
	print("DONE ", count)
	quit(1 if failed else 0)
