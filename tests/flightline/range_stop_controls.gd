extends RefCounted
## The flight deck adds an interval to the range clock and requests that
## absolute stop. A direct relative advance carries the body's prior phase.
const Decimal = preload("res://client/controls/decimal.gd")
const Library = preload("res://core/drafting/library.gd")
const Line = preload("res://core/flightline/runway.gd")
const HZ := 120


func _prepare(line: Line, owner: String, first: float) -> bool:
	var book := Library.new()
	if owner == "aircraft" and not book.example("swift"):
		return false
	if not line.launch(book.bench.snapshot()):
		return false
	if owner == "aircraft" and not line.command("stage"):
		return false
	# Engage with the first sample still due at tick zero.
	if not line.advance_to(first):
		return false
	match owner:
		"attitude": return line.steer("engage", {"mode": "hold"})
		"aircraft": return line.fly_aircraft("engage", {"mode": "circuit"})
		"burn":
			var node := {"epoch_s": 30.0, "forward_mps": 10.0, "outward_mps": 0.0, "normal_mps": 0.0}
			return line.burn("add", node) and line.burn("arm")
	return owner == "manual"


func _clock(line: Line) -> Array:
	var s: Dictionary = line.active().state
	return [line.clock_s, s.hz, s.tick, s.partial_tick, s.elapsed_s]


func _sample(line: Line, owner: String, tick: int, phase: float, requested: bool) -> bool:
	if line.control_owner() != owner or line.current().steering_count() != int(owner != "manual"):
		return false
	var s: Dictionary = line.active().state
	# Hold consumes its initial sample on a positive fractional request.
	# The aircraft and burn controllers wait for a physical tick.
	match owner:
		"manual":
			return s.stage == 0 and s.controls.throttle == 0.0 and s.burned_kg == 0.0 \
				and (s.contact_count > 0) == (tick > 0)
		"attitude":
			var hold := line.attitude().snapshot()
			return hold.mode == "hold" and hold.stamp.hz == HZ and hold.stamp.tick == tick and hold.stamp.phase == phase \
				and hold.next_tick == (6 if requested else 0)
		"aircraft":
			var pilot := line.aircraft().snapshot()
			return pilot.mode == "circuit" and pilot.stamp.hz == HZ and pilot.stamp.tick == tick and pilot.stamp.phase == phase \
				and pilot.next_tick == (6 if tick > 0 else 0) and s.controls.throttle == (1.0 if tick > 0 else 0.0)
		"burn":
			var queue := line.burns().snapshot()
			var order: Dictionary = queue.run
			return queue.nodes.size() == 1 and queue.nodes[0].id == order.id and queue.history.is_empty() \
				and order.hz == HZ and order.tick == tick and order.stamp.tick == tick and order.stamp.partial_tick == phase \
				and order.started_s == -1.0 and order.next_tick == (30 * HZ if tick > 0 else 0) \
				and queue.status == ("Coasting" if tick > 0 else "Armed")
	return false


func _trial(probe, tag: String, owner: String, first: float, step: float, tick: int, absolute: bool) -> Dictionary:
	var line := Line.new()
	var ready := _prepare(line, owner, first)
	probe.check(tag + ".start", ready and _clock(line) == [first, HZ, 0, first * HZ, first] \
		and _sample(line, owner, 0, first * HZ, false), true)
	if not ready:
		return {}
	var finish := first + step
	var span := finish * HZ if absolute else first * HZ + step * HZ
	var phase := span if tick == 0 else 0.0
	var accepted := line.advance_to(finish) if absolute else line.advance(step)
	probe.check(tag + ".request", [accepted, line.reason], [true, ""])
	probe.check(tag + ".endpoint", _clock(line), [finish, HZ, tick, phase, (tick + phase) / HZ])
	probe.check(tag + ".sample", _sample(line, owner, tick, phase, true), true)

	# Both routes must reach the same first solved tick without resampling.
	var next := 1.0 / HZ
	probe.check(tag + ".next", line.advance_to(next) and _clock(line) == [next, HZ, 1, 0.0, next] \
		and _sample(line, owner, 1, 0.0, true), true)
	return line.snapshot()


func run(probe) -> void:
	var first := Decimal.read("0.0001")
	var edge := Decimal.read("0.0082333333325")
	var below := Decimal.read("0.0082333333324")
	var above := Decimal.read("0.0082333333326")
	var scale := 10000000000000.0
	probe.check("stop.control.fields", [first, edge, below, above],
		[1.0 / 10000.0, 82333333325.0 / scale, 82333333324.0 / scale, 82333333326.0 / scale])
	# Rounding the remaining ticks through seconds moves this stop across
	# the carry boundary. The adjacent field values bracket both outcomes.
	var goal := (first + edge) * HZ
	var relative := first * HZ + edge * HZ
	probe.check("stop.control.boundary", 1.0 - goal > 1e-10 and 1.0 - relative <= 1e-10 \
		and ((goal - first * HZ) / HZ) * HZ + first * HZ == relative, true)
	for owner in ["manual", "attitude", "aircraft", "burn"]:
		# Field, duration, absolute tick, relative tick.
		for row in [["edge", edge, 0, 1], ["below", below, 0, 0], ["above", above, 1, 1]]:
			var tag: String = "stop.control." + owner + "." + row[0]
			var direct := _trial(probe, tag + ".absolute", owner, first, row[1], row[2], true)
			var elapsed := _trial(probe, tag + ".relative", owner, first, row[1], row[3], false)
			probe.check(tag + ".rejoined", not direct.is_empty() and direct == elapsed, true)
