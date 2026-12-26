extends "res://tests/encounter_flight.gd"
## A command epoch already expressed in ticks must not pass through a
## floating-point seconds representation on the way to the solver.
const Queue = preload("res://core/maneuvers/queue.gd")
const CONTROL_TICK := 512000005


func _initialize() -> void:
	var r := 1750000.0
	var line := _start([0.0, r, 0.0], [0.0, 0.0, -sqrt(2.4e13/r)], 0.0)
	var craft: Craft = line.active()
	check("program.ignite", line.command("stage"), true)
	var hz: int = craft.state.hz
	var lead := ceili(Queue.Pilot.lead(craft.state, Queue.Drive.read(craft)) * hz)
	check("fixture.roundoff", floori((float(CONTROL_TICK) / hz) * hz), CONTROL_TICK - 1)
	var start := (CONTROL_TICK + lead - 0.25) / hz
	check("program.start", line.burn("add", {"epoch_s": start, "forward_mps": 11.0,
		"normal_mps": 0.0, "outward_mps": 0.0}), true)
	check("program.arm", line.burn("arm"), true)
	var initial := line.snapshot()
	var target := (CONTROL_TICK + 1.25) / hz
	var ok := line.advance_to(target)
	check("single.accepted", ok, true)
	if not ok:
		print("Flight boundary failure ", line.reason, " ", craft.state.tick, " ", craft.state.partial_tick)
		quit(1)
		return
	check("single.tick", craft.state.tick, CONTROL_TICK + 1)
	check("single.phase", craft.state.partial_tick, target * hz - float(CONTROL_TICK + 1))
	check("single.active", line.burns().active(), true)
	# The stock first stage has gimbals and no wheel-slew interval.
	check("single.lead", lead, 0)
	check("single.ignition", line.burns().view(craft).progress.started_s, CONTROL_TICK / float(hz))
	check("single.delivery", craft.state.burned_kg > 0.0 and craft.state.thrust_n > 0.0, true)
	var copy := craft.snapshot()
	check("tick.past", craft.advance_to_tick(CONTROL_TICK), false)
	check("tick.old_phase", craft.advance_to_tick(CONTROL_TICK + 1, 0.125), false)
	check("tick.nan", craft.advance_to_tick(CONTROL_TICK + 2, NAN), false)
	check("tick.overflow", craft.advance_to_tick(CONTROL_TICK + 2, 1.0), false)
	check("tick.safe", copy == craft.snapshot(), true)
	reopen(line, "single")
	var other := Line.new()
	check("split.initial", other.restore(initial), true)
	check("split.first", other.advance_to(120035.125), true)
	check("split.middle", other.advance_to(2100099.0625), true)
	reopen(other, "middle")
	check("split.last", other.advance_to(target), true)
	check("split.same_tick", other.active().state.tick, copy.tick)
	check("split.same_phase", other.active().state.partial_tick, copy.partial_tick)
	check("split.position", _delta(other.active().state.position_m, copy.position_m), 0.0, 1e-7)
	check("split.velocity", _delta(other.active().state.velocity_mps, copy.velocity_mps), 0.0, 1e-10)
	check("split.commands", other.burns().snapshot() == line.burns().snapshot(), true)
	print("DONE ", count)
	quit(1 if failed else 0)
