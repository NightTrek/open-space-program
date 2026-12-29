extends "res://tests/flightline.gd"
## A command due exactly at the requested stop belongs to the next advance.
const STOP := 0.2
const AFTER := 0.20000000000000004
const Pilot = preload("res://core/autopilot/computer.gd")


func _boundary(line: Line, tag: String) -> void:
	check(tag + ".advance", line.advance_to(STOP), true)
	var s: Dictionary = line.active().state
	var pilot: Dictionary = line.computer().state
	check(tag + ".time", [line.clock_s, s.tick, s.partial_tick, pilot.tick], [STOP, 24, 0.0, 24])
	check(tag + ".due", pilot.next_tick, 24)
	var before := line.snapshot()
	check(tag + ".repeat", line.advance_to(STOP) and line.snapshot() == before, true)
	reopen(line, tag + ".saved")


func _resume(line: Line, tag: String) -> void:
	# Even a fraction smaller than the rounding error of some batches is real
	# when it belongs to the requested age. The solver still has no new tick.
	check(tag + ".advance", line.advance_to(AFTER), true)
	var s: Dictionary = line.active().state
	check(tag + ".phase", s.tick == 24 and s.partial_tick > 0.0 and s.partial_tick == AFTER * s.hz - 24, true)
	check(tag + ".next", line.computer().state.next_tick, 36)


func _refusal(design: Dictionary) -> void:
	var craft := Pilot.Craft.new()
	var pilot := Pilot.new()
	check("refusal.guide", craft.configure(design) and pilot.engage(craft, 150000.0), true)
	check("refusal.stage", pilot.advance(craft, STOP, Callable(), func(): return false)
		and not pilot.active() and not pilot.reason.is_empty(), true)
	var stopped := pilot.snapshot()
	check("refusal.rewind", pilot.advance_to(craft, 0.0), false)
	check("refusal.restore", pilot.snapshot() == stopped and Pilot.new().restore(pilot.snapshot(), craft), true)


func _initialize() -> void:
	var designs := Library.new()
	var direct := Line.new()
	var split := Line.new()
	var through := Line.new()
	check("stop.spire", designs.example("spire"), true)
	check("stop.launch", direct.launch(designs.bench.snapshot()), true)
	check("stop.guide", direct.guide(150000.0), true)
	check("stop.copy", split.restore(direct.snapshot()), true)
	check("stop.through", through.restore(direct.snapshot()), true)
	check("stop.first", split.advance_to(0.002), true)
	check("stop.pending", split.active().state.partial_tick, 0.24)
	reopen(split, "stop.fraction")
	_boundary(direct, "stop.direct")
	_boundary(split, "stop.split")
	check("stop.identical", split.snapshot() == direct.snapshot(), true)
	_resume(direct, "resume.direct")
	_resume(split, "resume.split")
	check("resume.identical", split.snapshot() == direct.snapshot(), true)
	# The same update is due if one long request crosses the boundary.
	_resume(through, "resume.through")
	check("resume.crossed", through.snapshot() == direct.snapshot(), true)
	_refusal(designs.bench.resolved())
	print("DONE ", count)
	quit(1 if failed else 0)
