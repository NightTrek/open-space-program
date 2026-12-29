extends RefCounted
## Check pair clocks and independent flights before a range step can move
## a body or sample a controller.
const Line = preload("res://core/flightline/runway.gd")
const Library = preload("res://core/drafting/library.gd")
const Wire = preload("res://core/storage/wire.gd")
const RATE := 120.0
const SOLVED := 983045


func run(probe) -> void:
	for name in ["early", "clamp", "stage"]:
		_short(probe, name)
	_long(probe, true)
	_long(probe, false)
	_receiver(probe, 1, 4, false)
	_receiver(probe, 2, 4, false)
	_receiver(probe, 1, 2, false)
	_receiver(probe, 2, 4, true)
	for solo_first in [false, true]:
		_playback(probe, solo_first, false)
		_playback(probe, solo_first, true)
	_alignment(probe)


func _next(at: float) -> float:
	var bits := PackedByteArray()
	bits.resize(8)
	bits.encode_double(0, at)
	bits.encode_u64(0, bits.decode_u64(0) + 1)
	return bits.decode_double(0)


func _refs(line: Line) -> Array:
	return line.flights.map(func(f): return [f, f.pilot, f.attitude, f.aircraft, f.burns,
		line.berthing(f.id), f.bodies.duplicate()])


# At a late epoch the next absolute stop puts the younger flight just
# below its first solved tick. Only paired primaries can clamp that age.
func _short(probe, name: String) -> void:
	var tag := "stop.pair." + name
	var line := Line.new()
	var design := Library.new().bench
	var ready := line.advance_to(86400.0)
	if name == "early":
		ready = ready and line.rehearse() and line.berth("guide") and line.advance(0.25 / RATE)
		ready = ready and line.launch(design.snapshot())
	else:
		ready = ready and line.launch(design.snapshot()) and line.advance(0.25 / RATE)
		if name == "stage":
			# Reconnect the primaries after dropping the receiver's booster.
			ready = ready and design.place("haven_125", 1, "top")
			ready = ready and line.rehearse({}, design.snapshot(), 2, design.selected)
			ready = ready and line.berth("end") and line.select(2) and line.command("stage") and line.command("stage")
			ready = ready and line.pieces().size() == 2 and line.pair_flights(2, 3, 2, design.selected)
		else:
			ready = ready and line.rehearse()
		ready = ready and line.berth("guide")
	for i in 3:
		ready = ready and line.advance(1.0 / 360.0)
	ready = ready and line.select(2 if name == "early" else 0)
	probe.check(tag + ".setup", ready, true)
	if not ready:
		return
	var stop := _next(line.clock_s)
	var early := (stop - 86400.0) * RATE
	var late: float = (stop - line.flights[2].epoch_s) * RATE
	probe.check(tag + ".split", stop > line.clock_s and early > 1.25 and early < 1.26 and late > 0.99
		and 1.0 - late > 1e-10 and line.flights[2].bodies[0].state.tick == 1, true)
	var refs := _refs(line)
	var expected := line.snapshot()
	if name == "clamp":
		expected.clock_s = stop
		expected.flights[0].bodies[0].partial_tick = early - 1.0
	var accepted := line.advance_to(stop)
	probe.check(tag + ".accepted", accepted, name == "clamp")
	probe.check(tag + ".status", line.reason.is_empty() == accepted and _refs(line) == refs, true)
	var exact: Variant = Wire.encode(expected)
	probe.check(tag + ".snapshot", exact != null and Wire.encode(line.snapshot()) == exact, true)


func _pad(line: Line) -> bool:
	return line.launch(Library.new().bench.snapshot()) and line.command("cut") and line.command("secure")


func _clocks(line: Line) -> Array:
	return line.companions().map(func(c): return [c.state.tick, c.state.partial_tick, c.state.elapsed_s])


func _long(probe, solo_first: bool) -> void:
	var tag := "stop.pair.solo_first" if solo_first else "stop.pair.pair_first"
	var lead := 1 if solo_first else 0
	var solo := 0 if solo_first else 2
	var line := Line.new()
	var ready := not solo_first or (_pad(line) and line.advance(0.26 / RATE))
	# Release the orbiters to coast analytically. Reconnect at tick 983045.
	ready = ready and line.rehearse({}, {}, 0, 0, {"activate": false}) and line.berth("end") and line.advance(8192.0)
	for i in 4:
		ready = ready and line.advance(1.25 / RATE)
	ready = ready and line.pair_flights(lead + 1, lead + 2) and (solo_first or _pad(line))
	ready = ready and line.select(solo) and line.guide(150000.0)
	probe.check(tag + ".setup", ready and line.flights.size() == 3, true)
	if not ready:
		return
	var pair := line.berthing(lead + 1)
	var s: Dictionary = line.active().state
	var stop := _next(line.clock_s)
	var age: float = stop - line.flights[lead].epoch_s
	var pending: float = (stop - line.current().epoch_s) * RATE - s.tick
	var clocks := _clocks(line)
	probe.check(tag + ".links", pair == line.berthing(lead + 2) and pair.primary == line.flights[lead].bodies[0]
		and pair.target == line.flights[lead + 1].bodies[0] and line.berthing() == null, true)
	var solved := [SOLVED, 0.0, SOLVED / RATE]
	probe.check(tag + ".solved", clocks.slice(lead, lead + 2) == [solved, solved], true)
	# Even the solved age itself rounds below the tick when converted back.
	probe.check(tag + ".rounding", stop > line.clock_s and age == pair.primary.state.elapsed_s
		and floori(age * RATE) == SOLVED - 1 and SOLVED - age * RATE > 1e-10, true)
	probe.check(tag + ".due", s.name == "Spire" and s.stage == 0 and s.secured and s.controls.throttle == 0.0
		and line.computer().state.next_tick == s.tick and pending > s.partial_tick and pending < 1.0, true)
	var before := line.snapshot()
	var exact: Variant = Wire.encode(before)
	var refs := _refs(line)
	var reasons := [pair.reason, pair.primary.reason, pair.target.reason]
	probe.check(tag + ".repeat", line.advance_to(line.clock_s) and Wire.encode(line.snapshot()) == exact, true)
	probe.check(tag + ".refused", not line.advance_to(stop) and not line.reason.is_empty(), true)
	var after := line.snapshot()
	s = line.active().state
	probe.check(tag + ".range", line.clock_s == before.clock_s and line.selected == solo
		and line.focus == 0 and line.control_owner() == "ascent" and _refs(line) == refs, true)
	probe.check(tag + ".preflight", [pair.reason, pair.primary.reason, pair.target.reason], reasons)
	probe.check(tag + ".clocks", _clocks(line) == clocks, true)
	probe.check(tag + ".command", [s.stage, s.secured, s.controls.throttle], [0, true, 0.0])
	probe.check(tag + ".delivery", [s.burned_kg, s.impulse_ns], [0.0, 0.0])
	probe.check(tag + ".pilot", after.flights[solo].pilot == before.flights[solo].pilot, true)
	probe.check(tag + ".events", after.flights[solo].events, before.flights[solo].events)
	probe.check(tag + ".pair", after.berths == before.berths and after.flights[lead] == before.flights[lead]
		and after.flights[lead + 1] == before.flights[lead + 1], true)
	probe.check(tag + ".snapshot", exact != null and Wire.encode(after) == exact, true)
	_ordinary(probe, tag + ".ordinary", exact, lead)


func _ordinary(probe, tag: String, exact: Variant, lead: int) -> void:
	var line := Line.new()
	var restored := line.restore(Wire.decode(JSON.parse_string(JSON.stringify(exact))))
	probe.check(tag + ".restore", restored and Wire.encode(line.snapshot()) == exact, true)
	if not restored:
		return
	var refs := _refs(line)
	var stop := line.clock_s + 0.0625
	var expected := []
	for f in line.flights:
		var ticks: float = (stop - f.epoch_s) * RATE
		expected.append([floori(ticks), ticks - floori(ticks), ticks / RATE])
	probe.check(tag + ".accepted", line.advance_to(stop) and line.reason.is_empty() and line.clock_s == stop, true)
	var s: Dictionary = line.active().state
	var events: Array = line.current().events.map(func(e): return e.kind)
	probe.check(tag + ".clocks", _clocks(line) == expected, true)
	probe.check(tag + ".identity", _refs(line) == refs and line.control_owner() == "ascent", true)
	probe.check(tag + ".command", [s.stage, s.secured, s.controls.throttle,
		events.count("Gravity turn"), events.count("Stage 0")], [1, false, 1.0, 1, 1])
	probe.check(tag + ".delivery", s.burned_kg > 0.0 and s.impulse_ns > 0.0, true)
	probe.check(tag + ".pair", line.berthing(lead + 1).snapshot(false).program.next_tick > SOLVED, true)


func _release(line: Line) -> bool:
	return line.rehearse({}, {}, 0, 0, {"activate": false}) and line.berth("end")


# A fresh receiver may have no nonnegative label for the lead's first
# physical sample. Reconstructing the lead's age in seconds rounds up to
# tick 983041 even though its saved fraction is outside carry tolerance.
func _receiver(probe, lead: int, receiver: int, whole: bool) -> void:
	var tag := "stop.receiver.%d.%d.%d" % [lead, receiver, int(whole)]
	var line := Line.new()
	var step := 1.0 if whole else 0.99999999985
	var ready := _release(line) and line.advance(8192.0) and line.advance(step / RATE) \
		and _release(line) and line.pair_flights(lead, receiver)
	probe.check(tag + ".setup", ready and line.flights.size() == 4, true)
	if not ready:
		return
	var pair := line.berthing(lead)
	var s := pair.primary.state
	var offset: float = pair.snapshot(false).clock_offset_s * RATE
	var equal := receiver == 2
	var valid := equal or whole
	probe.check(tag + ".label", [s.tick, s.partial_tick, s.elapsed_s * RATE, s.tick + ceili(offset)],
		[983040 + int(whole), 0.0 if whole else step, 983041.0, 983040 if equal else (0 if whole else -1)])
	var refs := _refs(line)
	var start := line.clock_s
	var before: Variant = Wire.encode(line.snapshot())
	probe.check(tag + ".repeat", line.advance_to(start) and Wire.encode(line.snapshot()) == before, true)
	var stop := start + 0.125
	var accepted := line.advance_to(stop)
	probe.check(tag + ".result", [accepted, line.reason.is_empty(), line.clock_s],
		[valid, valid, stop if valid else start])
	probe.check(tag + ".references", _refs(line) == refs and line.control_owner() == "berthing", true)
	var after: Variant = Wire.encode(line.snapshot())
	var complete: bool = after == before
	if valid:
		var tick := floori(stop * RATE)
		var older := [tick, stop * RATE - tick, stop]
		var fresh := [15, 0.0, 0.125]
		complete = _clocks(line) == [older, older, fresh, fresh]
	probe.check(tag + ".fleet", complete, true)
	var reopened := Line.new()
	probe.check(tag + ".reopen", reopened.restore(Wire.decode(after)) and Wire.encode(reopened.snapshot()) == after, true)
	probe.check(tag + ".again", line.advance_to(line.clock_s) and line.reason.is_empty() \
		and Wire.encode(line.snapshot()) == after, true)


# A 5× callback can leave the lead just below a whole tick while the
# receiver's launch epoch rounds up. Try playback with the independent
# guided Spire on either side of the pair in the range's dispatch order.
func _playback(probe, solo_first: bool, partial: bool) -> void:
	var tag := "stop.playback.%d.%d" % [int(solo_first), int(partial)]
	var line := Line.new()
	var solo := 0 if solo_first else 2
	var lead := 2 if solo_first else 1
	var ready := (_pad(line) if solo_first else _release(line)) and (_release(line) if solo_first else _pad(line)) \
		and line.advance_to(8192.0) and line.advance_to(8192.05) and line.advance(5.0 / 60.0) and _release(line)
	if partial:
		ready = ready and line.advance_to(line.clock_s + 1.0 / 256.0)
	ready = ready and line.select(solo) and line.guide(150000.0)
	probe.check(tag + ".setup", ready and line.flights.size() == 5, true)
	if not ready:
		return
	var control := Line.new()
	var restored := control.restore(Wire.decode(Wire.encode(line.snapshot())))
	var joined := line.pair_flights(lead, 5, 0, 0, {"activate": false})
	probe.check(tag + ".pair", joined and restored and line.flights[solo].pilot.active(), true)
	if not joined or not restored:
		return
	var pair := line.berthing(lead)
	var s := pair.primary.state
	var start := line.clock_s
	var before: Variant = Wire.encode(line.snapshot())
	var refs := _refs(line)
	var receiver: Dictionary = pair.target.state
	var label: int = s.tick + ceili(pair.snapshot(false).clock_offset_s * RATE)
	var tick := 983056 if partial else 983055
	var phase := 15.0 / 32.0 if partial else 1.0 - 1.0 / 8589934592.0
	probe.check(tag + ".start", [s.tick, s.partial_tick, receiver.tick, receiver.partial_tick, label],
		[tick, phase, 0, phase if partial else 0.0, 0 if partial else -1])
	probe.check(tag + ".pause", line.advance(0.0) and Wire.encode(line.snapshot()) == before, true)
	var dt := 1.0 / 60.0
	var expected: Variant = Wire.encode(control.flights[solo].snapshot())
	if partial:
		probe.check(tag + ".control", control.advance(dt) and control.flights[solo].bodies[0].state.burned_kg > 0.0, true)
		expected = Wire.encode(control.flights[solo].snapshot())
	probe.check(tag + ".forecast", pair.has_method("can_advance") and pair.call("can_advance", dt) == partial, true)
	var ok := line.advance(dt)
	probe.check(tag + ".step", [ok, line.reason.is_empty(), line.clock_s], [partial, partial, start + dt if partial else start])
	probe.check(tag + ".solo", Wire.encode(line.flights[solo].snapshot()) == expected, true)
	var after: Variant = Wire.encode(line.snapshot())
	var moved: bool = s.tick == tick + 2 and s.partial_tick == phase and receiver.tick == 2 and receiver.partial_tick == phase
	probe.check(tag + ".fleet", _refs(line) == refs and (moved if partial else after == before), true)
	var fresh := Line.new()
	probe.check(tag + ".restore", fresh.restore(Wire.decode(after)) and Wire.encode(fresh.snapshot()) == after, true)
	var replay := Line.new()
	var repeated := replay.restore(Wire.decode(before)) and replay.advance(dt) == ok
	probe.check(tag + ".replay", repeated and replay.reason == line.reason and Wire.encode(replay.snapshot()) == after, true)
	probe.check(tag + ".repeat", line.advance(0.0) and Wire.encode(line.snapshot()) == after, true)
	_fraction(probe, tag + ".fraction", before, lead, solo, partial)


# A positive interval below one range-clock increment still samples a
# pending ascent command. Refusal must precede that first command too.
func _fraction(probe, tag: String, saved: Variant, lead: int, solo: int, valid: bool) -> void:
	var direct := Line.new()
	var line := Line.new()
	var ready := direct.restore(Wire.decode(saved)) and line.restore(Wire.decode(saved))
	probe.check(tag + ".setup", ready, true)
	if not ready:
		return
	var pair := direct.berthing(lead)
	var s := pair.primary.state
	var dt := 1e-13
	var start := line.clock_s
	var tick: int = s.tick
	var phase: float = s.partial_tick + dt * RATE
	probe.check(tag + ".boundary", start + dt == start and phase > s.partial_tick and 1.0 - phase > 1e-10, true)
	var ok := pair.advance(dt)
	var moved: bool = s.tick == tick and s.partial_tick == phase and pair.target.state.partial_tick == phase
	probe.check(tag + ".direct", ok == valid and (moved if valid else Wire.encode(direct.snapshot()) == saved), true)
	var refs := _refs(line)
	var accepted := line.advance(dt)
	var pilot: Dictionary = line.flights[solo].bodies[0].state
	probe.check(tag + ".range", accepted == valid and line.clock_s == start and _refs(line) == refs
		and (pilot.partial_tick == phase if valid else Wire.encode(line.snapshot()) == saved), true)
	probe.check(tag + ".command", [pilot.stage, pilot.secured, pilot.controls.throttle, pilot.burned_kg, pilot.impulse_ns],
		[int(valid), not valid, 1.0 if valid else 0.0, 0.0, 0.0])


# The labels of physical steps are nonnegative here. These relative
# advances round to the same range time, but only the second produces
# a nonnegative receiver age when the final clock fractions are aligned.
func _alignment(probe) -> void:
	var tag := "stop.alignment"
	var line := Line.new()
	var ready := _release(line) and line.advance(32768.0) and line.advance(0.004 / RATE) \
		and _release(line) and line.pair_flights(2, 4)
	probe.check(tag + ".setup", ready, true)
	if not ready:
		return
	var pair := line.berthing(2)
	var lead := pair.primary.state
	var offset: float = pair.snapshot(false).clock_offset_s * RATE
	var small := 5e-10 / RATE
	var larger := 1e-9 / RATE
	var start := line.clock_s
	var end := line.clock_s + small
	probe.check(tag + ".boundary", lead.tick + ceili(offset) == 0 and lead.tick + floori(offset) == -1
		and end == line.clock_s + larger and end > line.clock_s and end == lead.elapsed_s, true)
	var refs := _refs(line)
	var saved: Variant = Wire.encode(line.snapshot())
	probe.check(tag + ".forecast", pair.has_method("can_advance") and not pair.call("can_advance", small), true)
	probe.check(tag + ".refused", not line.advance(small) and not line.reason.is_empty(), true)
	probe.check(tag + ".unchanged", Wire.encode(line.snapshot()) == saved and _refs(line) == refs, true)
	var retry := Line.new()
	var absolute := Line.new()
	probe.check(tag + ".restore", retry.restore(Wire.decode(saved)) and absolute.restore(Wire.decode(saved)), true)
	probe.check(tag + ".relative", retry.advance(larger) and retry.clock_s == end
		and retry.berthing(2).primary.state.partial_tick == 0.004 + larger * RATE
		and retry.berthing(2).target.state.tick == 0 and retry.berthing(2).target.state.partial_tick > 0.0, true)
	probe.check(tag + ".absolute", absolute.advance_to(end) and absolute.clock_s == end
		and absolute.berthing(2).target.state.tick == 0 and absolute.berthing(2).target.state.partial_tick == 0.0, true)
	probe.check(tag + ".unpaired", absolute.flights[0].bodies[0].state.partial_tick == end * RATE - 3932160.0
		and absolute.flights[2].bodies[0].state.partial_tick == (end - start) * RATE, true)
