extends "res://tests/flightline.gd"
## Asking for the current range time must not sample a controller or fire a stage.
const FIRST := 0.0002
const SECOND := 0.0005
const NOW := 0.0007


func _fractions(line: Line, tag: String) -> void:
	check(tag + ".first", line.advance(FIRST), true)
	check(tag + ".second", line.advance(SECOND), true)
	var s: Dictionary = line.active().state
	# Summing the two tick fractions leaves slightly less than converting
	# their total in seconds. Both values describe the current stop.
	check(tag + ".clock", [line.clock_s, s.hz, s.tick], [NOW, 120, 0])
	check(tag + ".phase", s.partial_tick < NOW * s.hz and s.partial_tick == FIRST * s.hz + SECOND * s.hz, true)


func _repeat(line: Line, tag: String) -> void:
	var before: Variant = Wire.encode(line.snapshot())
	check(tag + ".request", line.advance_to(line.clock_s), true)
	check(tag + ".unchanged", before != null and Wire.encode(line.snapshot()) == before, true)
	check(tag + ".again", line.advance_to(line.clock_s) and Wire.encode(line.snapshot()) == before, true)


func _ascent() -> void:
	var line := Line.new()
	var designs := Library.new()
	check("repeat.spire", designs.example("spire") and line.launch(designs.bench.snapshot()), true)
	_fractions(line, "repeat.launch")
	check("repeat.guide", line.guide(150000.0), true)
	reopen(line, "repeat.ready")
	var direct := Line.new()
	check("repeat.copy", direct.restore(line.snapshot()), true)
	_repeat(line, "repeat.ascent")
	check("repeat.due", line.computer().state.next_tick, 0)
	check("repeat.idle", [line.active().state.stage, line.current().events.size()], [0, 2])
	reopen(line, "repeat.pending")
	# The decimal literal for the next representable time parses as NOW.
	var bytes := PackedByteArray()
	bytes.resize(8)
	bytes.encode_double(0, NOW)
	bytes.encode_u64(0, bytes.decode_u64(0) + 1)
	var later := bytes.decode_double(0)
	check("repeat.next", later > NOW and later * 120.0 > NOW * 120.0, true)
	check("repeat.go", line.advance_to(later), true)
	check("repeat.direct", direct.advance_to(later), true)
	var s: Dictionary = line.active().state
	check("repeat.stage", [s.tick, s.partial_tick, s.stage, s.controls.throttle], [0, later * s.hz, 1, 1.0])
	check("repeat.events", line.current().events.map(func(e): return e.kind),
		["On pad", "Vertical departure", "Gravity turn", "Stage 0"])
	check("repeat.match", Wire.encode(line.snapshot()) == Wire.encode(direct.snapshot()), true)
	_repeat(line, "repeat.fired")


func _pointing() -> void:
	var line := Line.new()
	check("repeat.pair", line.rehearse() and line.berth("end"), true)
	_fractions(line, "repeat.pair")
	check("repeat.target", line.steer("engage", {"mode": "target", "target_id": 2}), true)
	var direct := Line.new()
	check("repeat.follow", direct.restore(line.snapshot()), true)
	_repeat(line, "repeat.pointing")
	check("repeat.owner", line.control_owner(), "attitude")
	check("repeat.continue", line.advance_to(0.125) and direct.advance_to(0.125), true)
	check("repeat.tracked", line.attitude().active() and line.attitude().target_id == 2, true)
	check("repeat.both", Wire.encode(line.snapshot()) == Wire.encode(direct.snapshot()), true)


func _late_launch(tag: String, epoch: float, duration: float, tick: int) -> void:
	var line := Line.new()
	check(tag + ".epoch", line.advance_to(epoch), true)
	check(tag + ".launch", line.launch(Library.new().bench.snapshot()), true)
	check(tag + ".elapsed", line.advance(duration) and line.active().state.tick == tick, true)
	# Subtracting a late launch epoch puts the age on the other side of tick 1.
	var ticks: float = (line.clock_s - epoch) * line.active().state.hz
	check(tag + ".rounding", ticks > 1.0 if tick == 0 else ticks < 1.0, true)
	_repeat(line, tag)
	check(tag + ".later", line.advance_to(epoch + 0.125) and line.active().state.tick == 15, true)


func _validation() -> void:
	var line := Line.new()
	check("repeat.pad", line.launch(Library.new().bench.snapshot()), true)
	check("repeat.rewind", line.advance_to(-1.0), false)
	check("repeat.retry", line.advance_to(0.0) and line.reason.is_empty(), true)
	# A vehicle ahead of the range is still an error on an absolute repeat.
	check("repeat.ahead", line.active().advance(0.125), true)
	check("repeat.reject", line.advance_to(line.clock_s), false)
	check("repeat.reason", line.reason, "Flight and range clocks disagree.")


# Moving just the body can leave it a full solver tick ahead of guidance
# while it is only half a tick ahead of the range. A repeat must reject it.
func _stale(owner: String) -> void:
	var line := Line.new()
	var tag := "repeat.stale." + owner
	var half := 0.5 / 120.0
	check(tag + ".launch", line.launch(Library.new().bench.snapshot()) and line.advance(half), true)
	var engaged := false
	match owner:
		"ascent": engaged = line.guide(150000.0)
		"attitude": engaged = line.steer("engage", {"mode": "hold"})
		"burn":
			var node := {"epoch_s": 30.0, "forward_mps": 10.0, "outward_mps": 0.0, "normal_mps": 0.0}
			engaged = line.burn("add", node) and line.burn("arm")
	check(tag + ".start", [engaged, line.control_owner(), line.active().state.tick], [true, owner, 0])
	_repeat(line, tag)
	check(tag + ".advance", line.active().advance(half), true)
	check(tag + ".offset", [line.active().state.tick, line.active().state.elapsed_s - line.clock_s], [1, half])
	var before: Variant = Wire.encode(line.snapshot())
	check(tag + ".refuse", not line.advance_to(line.clock_s) and not line.reason.is_empty(), true)
	check(tag + ".preserve", before != null and Wire.encode(line.snapshot()) == before, true)


func _initialize() -> void:
	_ascent()
	_pointing()
	_validation()
	_late_launch("repeat.before", 4194304.0, 1.0 / 120.0 - 1e-11, 0)
	_late_launch("repeat.after", 86400.0, 1.0 / 120.0, 1)
	for owner in ["ascent", "attitude", "burn"]:
		_stale(owner)
	print("DONE ", count)
	quit(1 if failed else 0)
