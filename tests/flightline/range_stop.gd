extends "res://tests/flightline.gd"
## At a large launch epoch, three relative thirds solve a tick that the
## absolute range clock cannot quite reproduce. Check the whole transaction.
const Paired = preload("res://tests/flightline/range_stop_pair.gd")
const Controls = preload("res://tests/flightline/range_stop_controls.gd")
const DAY := 86400.0
const HZ := 120.0


func _next(seconds: float) -> float:
	var bytes := PackedByteArray()
	bytes.resize(8)
	bytes.encode_double(0, seconds)
	bytes.encode_u64(0, bytes.decode_u64(0) + 1)
	return bytes.decode_double(0)


func _prepare(line: Line, route: String) -> bool:
	var book := Library.new()
	if not book.example("spire") or not line.advance_to(DAY):
		return false
	var plan := book.bench.snapshot()
	if not line.launch(plan):
		return false
	if route == "powered":
		# Just short of the first tick. The refused stop would deliver
		# another motor impulse before discovering the second clock.
		if not line.command("throttle", 1.0) or not line.command("stage"):
			return false
		if not line.advance_to(DAY + 1.0 / HZ) or not line.advance(5.0 / HZ):
			return false
	elif not line.advance(0.25 / HZ):
		return false
	if not line.launch(plan):
		return false
	for i in 3:
		if not line.advance(1.0 / 360.0):
			return false
	return line.select(0) and (route != "guide" or line.guide(150000.0))


func _meter(line: Line) -> Array:
	var s: Dictionary = line.active().state
	return [s.fuel_kg, s.burned_kg, s.impulse_ns]


func _controls(line: Line) -> Array:
	var s: Dictionary = line.active().state
	return [line.control_owner(), s.stage, s.controls.throttle, line.computer().snapshot()]


func _restore(line: Line, record: Variant) -> bool:
	var decoded = Wire.decode(JSON.parse_string(JSON.stringify(record, "", true, true)))
	return line.restore(decoded) and Wire.encode(line.snapshot()) == record


func _fleet(route: String) -> void:
	var id := "stop.fleet." + route + "."
	var line := Line.new()
	var ready := _prepare(line, route)
	check(id + "setup", ready, true)
	if not ready:
		return
	var first: Line.Craft = line.active()
	var second: Line.Craft = line.flights[1].bodies[0]
	var s := first.state
	var start := line.clock_s
	var stop := _next(start)
	var goal: float = (stop - line.flights[1].epoch_s) * HZ
	check(id + "clocks", [s.tick, second.state.tick, second.state.partial_tick, line.control_owner()],
		[6 if route == "powered" else 1, 1, 0.0, "ascent" if route == "guide" else "manual"])
	check(id + "boundary", stop > start and (stop - DAY) * HZ > s.tick + s.partial_tick
		and goal > 0.0 and 1.0 - goal > 1e-10, true)
	var before = Wire.encode(line.snapshot())
	var replay := Line.new()
	var restored := _restore(replay, before)
	check(id + "restore", restored, true)
	if not restored:
		return
	check(id + "repeat", line.advance_to(start) and Wire.encode(line.snapshot()) == before, true)
	var clock := [s.tick, s.partial_tick, s.elapsed_s]
	var controls := _controls(line).duplicate(true)
	var meter := _meter(line)
	var events: Array = line.current().events.duplicate(true)
	check(id + "reject", [line.advance_to(stop), line.reason.is_empty()], [false, false])
	check(id + "range", [line.clock_s, line.selected, line.focus], [start, 0, 0])
	check(id + "identity", line.active() == first and line.flights[1].bodies[0] == second, true)
	check(id + "clock", [s.tick, s.partial_tick, s.elapsed_s] == clock, true)
	check(id + "controls", _controls(line) == controls, true)
	check(id + "delivery", _meter(line) == meter, true)
	check(id + "events", line.current().events == events, true)
	check(id + "snapshot", Wire.encode(line.snapshot()) == before, true)
	check(id + "replay", not replay.advance_to(stop) and replay.reason == line.reason
		and Wire.encode(replay.snapshot()) == before, true)

	# The next representable time after the refusal is reachable.
	var next := _next(stop)
	check(id + "retry", line.advance_to(next) and line.clock_s == next and line.reason.is_empty(), true)
	check(id + "peer", [second.state.tick, second.state.partial_tick],
		[1, (next - line.flights[1].epoch_s) * HZ - 1.0])
	var ordinary := Line.new()
	var clean := _restore(ordinary, before)
	check(id + "ordinary", clean and ordinary.advance_to(start + 0.125), true)
	check(id + "advance", line.advance_to(start + 0.125) and line.clock_s == start + 0.125, true)
	check(id + "partition", Wire.encode(line.snapshot()) == Wire.encode(ordinary.snapshot()), true)
	check(id + "reopen", _restore(Line.new(), Wire.encode(ordinary.snapshot())), true)


func _initialize() -> void:
	for route in ["guide", "powered", "quiet"]:
		_fleet(route)
	Paired.new().run(self)
	Controls.new().run(self)
	print("DONE ", count)
	quit(1 if failed else 0)
