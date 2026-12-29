extends "res://tests/flightline.gd"
## A tracking slice ends on a range instant. Subtracting launch and adding
## it back can lose that instant, even when both ships solve the right tick.
const LAUNCH := 409605.0 / 100.0
const FINISH := 12288.125
const HZ := 120


func _next(at: float) -> float:
	var bytes := PackedByteArray()
	bytes.resize(8)
	bytes.encode_double(0, at)
	bytes.encode_u64(0, bytes.decode_u64(0) + 1)
	return bytes.decode_double(0)


func _pair(line: Line, epoch: float) -> bool:
	return line.advance_to(epoch) and line.rehearse({}, {}, 2, 2, {"activate": false}) and line.berth("end")


func _track(line: Line) -> bool:
	return line.steer("engage", {"mode": "target", "target_id": 2})


func _stop(tag: String, line: Line, at: float, tick: int, pending: int, relative := false) -> void:
	var ok := line.advance(at - line.clock_s) if relative else line.advance_to(at)
	check(tag + ".request", [ok, line.reason], [true, ""])
	var phase := (at - LAUNCH) * HZ - tick
	var clocks := line.companions().map(func(c): return [c.state.hz, c.state.tick, c.state.partial_tick])
	# The report's short decimals can print neighbouring range instants
	# identically. Keep the exact clock from the save format alongside it.
	check(tag + ".clock", [line.clock_s, Wire.encode(line.clock_s).payload, clocks],
		[at, Wire.encode(at).payload, [[HZ, tick, phase], [HZ, tick, phase]]])
	var pilot := line.attitude()
	check(tag + ".tracking", [line.control_owner(), pilot.target_id, pilot.due(line.active()),
		pilot.snapshot().get("next_tick")], ["attitude", 2, tick == pending, pending])


func _boundary(tag: String, line: Line, earlier: float, tick: int, mapped: float) -> void:
	var due := _next(earlier)
	var tracker := Line.Pointing.new(line.flights)
	check(tag + ".clip", tracker.until(earlier) == earlier, true)
	check(tag + ".world", tracker.until(FINISH) == due, true)
	check(tag + ".age", LAUNCH + line.attitude().next_sample_s(line.active()) == mapped, true)
	_stop(tag + ".earlier", line, earlier, tick - 1, tick)

	# A checkpoint at the old stall must resume through a relative request.
	var saved: Variant = Wire.encode(line.snapshot())
	var resumed := Line.new()
	var restored := resumed.restore(Wire.decode(JSON.parse_string(JSON.stringify(saved))))
	check(tag + ".restore", restored and Wire.encode(resumed.snapshot()) == saved, true)
	if restored:
		check(tag + ".repeat", resumed.advance_to(resumed.clock_s) and Wire.encode(resumed.snapshot()) == saved, true)
		_stop(tag + ".relative", resumed, FINISH, 983049, 983052, true)

	# Reaching the tick leaves its sample pending. Only a change of flight
	# age consumes it, using the receiver pose at the shared solved tick.
	_stop(tag + ".due", line, due, tick, tick)
	var peer := line.companions()[1].snapshot()
	var run := line.attitude().snapshot()
	var goal := Line.Flight.Attitude.Aim.goal(line.active().state, run, peer) if run else {}
	var later := _next(due)
	if tick == 983046:
		_stop(tag + ".same_age", line, later, tick, tick)
		later = _next(later)
	_stop(tag + ".sample", line, later, tick, tick + 6)
	check(tag + ".aim", goal.has("base_q") and line.attitude().snapshot().get("base_q") == goal.base_q, true)
	_stop(tag + ".finish", line, FINISH, 983049, 983052)
	check(tag + ".parity", line.clock_s == FINISH and line.snapshot() == resumed.snapshot(), true)


func _tracking() -> void:
	var direct := Line.new()
	var ready := _pair(direct, LAUNCH) and direct.advance(819195.0 / 100.0)
	check("sample.start", ready and direct.clock_s == 12288.0 and direct.active().state.tick == 983034, true)
	if not ready:
		return
	var coast := direct.snapshot()
	check("sample.engage", _track(direct), true)
	var split := Line.new()
	check("sample.copy", split.restore(direct.snapshot()), true)
	_stop("sample.direct", direct, FINISH, 983049, 983052)
	var free := Line.new()
	check("sample.control", free.restore(coast) and free.advance_to(FINISH), true)
	check("sample.receiver", direct.companions()[1].snapshot() == free.companions()[1].snapshot(), true)

	# The first valid range instant is absent from launch + representable age.
	var a := LAUNCH + 983040.0 / HZ
	check("sample.tie", (_next(a) - LAUNCH) * HZ == 983040 and LAUNCH + (_next(a) - LAUNCH) == a, true)
	_boundary("sample.first", split, a, 983040, _next(_next(a)))
	check("sample.direct.parity", direct.clock_s == FINISH and direct.snapshot() == split.snapshot(), true)

	# Start again from free flight so the earlier failure cannot hide this
	# one. Two adjacent world times still leave the second tick unsolved.
	var second := Line.new()
	check("sample.restart", second.restore(coast) and second.advance_to(_next(a)) and _track(second), true)
	var nominal := LAUNCH + 983046.0 / HZ
	var b := _next(nominal)
	check("sample.double", nominal - LAUNCH == b - LAUNCH and (b - LAUNCH) * HZ < 983046
		and _next(b) - LAUNCH == _next(_next(b)) - LAUNCH, true)
	_boundary("sample.second", second, b, 983046, _next(b))


func _unreachable() -> void:
	# At 2^49 seconds the first range increment lands on tick 15. The
	# tracker needs tick 6 and cannot sample it from the tick 0 receiver.
	var epoch := 562949953421312.0
	var line := Line.new()
	check("sample.coarse.start", _pair(line, epoch) and _track(line) and (_next(epoch) - epoch) * HZ == 15, true)
	var before: Variant = Wire.encode(line.snapshot())
	# Even a refused future stop must leave the current target available.
	var tracker := Line.Pointing.new(line.flights)
	var stop := tracker.until(_next(epoch))
	var read := tracker.sample(line.current())
	check("sample.coarse.source", stop <= epoch and read.is_valid() and not read.call(0).is_empty()
		and read.call(6) == {}, true)
	check("sample.coarse.retry", tracker.until(_next(epoch)) == stop, true)
	check("sample.coarse.refuse", not line.advance_to(_next(epoch)) and not line.reason.is_empty(), true)
	check("sample.coarse.unchanged", before != null and Wire.encode(line.snapshot()) == before, true)


func _later_gap(tag: String, first: int, mutual: bool) -> void:
	# At 2^46 s each range step is 1.875 ticks. The first pilot starts at
	# tick 7 and can sample 13, but the next step past 18.75 skips 19.
	var epoch := 70368744177664.0
	var line := Line.new()
	var ready := _pair(line, epoch) and line.advance_to(epoch + 4.0 / 64.0) \
		and (line.selected == first or line.select(first)) \
		and line.steer("engage", {"mode": "target", "target_id": 2 - first})
	if mutual:
		# Start the other pilot at tick 11. Its tick 17 falls between 16.875
		# and 18.75, regardless of which flight the scheduler visits first.
		ready = ready and line.advance_to(epoch + 6.0 / 64.0) and line.select(1 - first) \
			and line.steer("engage", {"mode": "target", "target_id": 1 + first})
	check(tag + ".start", ready and line.active().state.tick == (11 if mutual else 7), true)
	if not ready:
		return
	var finish := epoch + (10.0 if mutual else 11.0) / 64.0
	var saved := line.snapshot()
	var before: Variant = Wire.encode(saved)
	var ok := line.advance(finish - line.clock_s) if mutual else line.advance_to(finish)
	check(tag + ".refuse", not ok and not line.reason.is_empty(), true)
	check(tag + ".atomic", before != null and Wire.encode(line.snapshot()) == before, true)

	var shorter := Line.new()
	var stop := finish - 1.0 / 64.0
	check(tag + ".clip", shorter.restore(saved) and shorter.advance_to(stop) and shorter.clock_s == stop, true)
	var pending := shorter.flights.map(func(f): return f.attitude.snapshot().get("next_tick", -1))
	var expected := [19, 17 if mutual else -1]
	if first == 1:
		expected.reverse()
	check(tag + ".pending", pending, expected)


func _initialize() -> void:
	_tracking()
	_unreachable()
	_later_gap("sample.gap.single", 0, false)
	_later_gap("sample.gap.older_first", 0, true)
	_later_gap("sample.gap.newer_first", 1, true)
	print("DONE ", count)
	quit(1 if failed else 0)
