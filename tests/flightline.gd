extends "res://tests/drafting.gd"
## Playable designs must leave their editor and fly through the actual solver.
const Line = preload("res://core/flightline/runway.gd")
const Library = preload("res://core/drafting/library.gd")
const Wire = preload("res://core/storage/wire.gd")


func reopen(line, name: String) -> void:
	var raw: Dictionary = line.snapshot()
	var out = Wire.decode(JSON.parse_string(JSON.stringify(Wire.encode(raw))))
	check(name + ".storage", raw == out, true)
	check(name + ".restore", line.restore(out), true)
	check(name + ".stable", line.snapshot() == out, true)


func _initialize() -> void:
	var designs := Library.new()
	var line := Line.new()
	var stats := Review.inspect(designs.bench.resolved())
	check("deck", line.launch(designs.bench.snapshot()), true)
	check("unchanged", line.active().state.mass_kg, stats.mass_kg)
	check("orders", line.active().state.stage, 0)
	check("ignite", line.command("stage"), true)
	check("flow", line.command("throttle", 1.0), true)
	check("start", line.advance(2.0), true)
	var s: Dictionary = line.active().state
	check("rising", s.vertical_mps > 0.0, true)
	check("fuel", s.fuel_kg < stats.fuel_kg, true)
	check("conservation", s.mass_kg + s.burned_kg, stats.mass_kg, 0.00001)
	check("spool", s.thrust_n > stats.thrust_n * 0.99, true)
	check("pressure", s.pressure_pa < 101325.0, true)
	check("symmetric", absf(s.angular_rps[0]) + absf(s.angular_rps[2]), 0.0, 0.0001)
	reopen(line, "fired")
	check("steer", line.command("pitch", 0.16), true)
	check("rotation", line.advance(0.35), true)
	check("torque", absf(line.active().state.angular_rps[0]) > 0.00001, true)
	check("clear_trim", line.command("pitch", 0.0), true)
	var before: float = line.active().state.mass_kg
	check("release", line.command("stage"), true)
	check("bodies", line.pieces().size(), 2)
	check("weighed", line.mass_kg(), before, 0.0001)
	check("upper", line.active().state.mass_kg, 7248.0, 0.00001)
	check("spent", line.command("stage"), false)
	check("diverge", line.advance(0.5), true)
	check("time", line.pieces()[1].state.elapsed_s, line.active().state.elapsed_s, 0.00001)
	check("track", line.select(0, 1), true)
	check("selected_hardware", line.active().state.parts.size(), 3)
	reopen(line, "split")
	check("stay_selected", line.focus, 1)
	check("old_plan", line.blueprint() == designs.bench.snapshot(), true)
	check("design_again", designs.example("swift"), true)
	check("cut", line.command("cut"), true)
	check("runway", line.launch(designs.bench.snapshot()), true)
	check("multi_flight", line.flights.size(), 2)
	check("airframe", line.active().state.bay, "horizontal")
	check("mass_jet", line.active().state.mass_kg, Review.inspect(designs.bench.resolved()).mass_kg, 0.001)
	check("gear_loaded", line.advance(1.0), true)
	check("runway_reaction", line.active().state.ground_n > 0, true)
	check("jet", line.command("stage"), true)
	check("engine", line.command("throttle", 1.0), true)
	check("damp", line.command("damping", 0.75), true)
	check("rollout", line.advance(8.0), true)
	check("speed", line.active().state.airspeed_mps > 40.0, true)
	check("rotation_input", line.command("pitch", 0.9), true)
	check("climb", line.advance(2.0), true)
	check("airborne", line.active().state.vertical_mps > 0.0, true)
	check("clear_deck", line.active().state.contact_count, 0)
	check("lift", line.active().state.altitude_m > 5.0, true)
	check("wheels_up", line.command("gear", 0.0), true)
	check("trim", line.command("pitch", 0.19), true)
	reopen(line, "climb")
	check("follow", line.advance(2.0), true)
	check("live", line.active().state.vertical_mps > 0, true)
	var flight := line.snapshot()
	for key in ["part", "missing", "extra", "coordinate", "counter", "selected", "clock", "title",
		"unlogged", "out_of_order", "origin", "atmosphere", "frequency", "bad_event"]:
		var bad := flight.duplicate(true)
		var upper: Dictionary = bad.flights[0].bodies[0]
		match key:
			"part": upper.parts[0].part_id = "kite"
			"missing": bad.flights[0].bodies.pop_back()
			"extra": bad.flights[0].bodies.append(upper.duplicate(true))
			"coordinate": upper.parts[0].p_m[0] += 1.0
			"counter": bad.focus = 75
			"selected": bad.selected = -1
			"clock": upper.tick += 120
			"title": upper.name = "Unknown jet"
			"unlogged": bad.flights[0].events = bad.flights[0].events.filter(func(e): return e.kind != "Separated")
			"out_of_order": bad.flights[0].events[1].time = 10.0
			"origin": bad.flights[0].events[0].kind = "On runway"
			"atmosphere": bad.flights[0].bodies[1].environment.sound_mps += 1.0
			"frequency":
				bad.flights[0].bodies[1].hz *= 2
				bad.flights[0].bodies[1].tick *= 2
			"bad_event": bad.flights[0].events[1].kind = ""
		check("reject." + key, line.restore(bad), false)
		check("preserve." + key, line.snapshot() == flight, true)
	print("DONE ", count)
	quit(1 if failed else 0)
