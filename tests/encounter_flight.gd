extends "res://tests/flightline.gd"
## Compare the active six-axis simulation with an independent trajectory
## forecast in a translating world frame. Time inputs are range epochs.
const System = preload("res://core/astrodynamics/system.gd")
const Forecast = preload("res://core/astrodynamics/forecast.gd")
const Patch = preload("res://core/astrodynamics/patch.gd")
const G = preload("res://core/maneuvers/geometry.gd")
const F = System.F
const Craft = Line.Craft


func _initialize() -> void:
	flyby()
	departure()
	powered()
	guided(false)
	guided(true)
	separation()
	print("DONE ", count)
	quit(1 if failed else 0)


func _start(p: Array, v: Array, epoch: float) -> Line:
	var line := Line.new()
	line.advance_to(epoch)
	line.launch(Library.new().bench.snapshot())
	# A test initial condition outside the atmosphere. Use the actual
	# launcher, controllers, staging, clock, files and command path.
	var snapshot: Dictionary = line.active().snapshot()
	snapshot.position_m = p
	snapshot.velocity_mps = v
	assert(line.active().restore(snapshot))
	return line


func _delta(a: Array, b: Array) -> float:
	return F.norm(F.add(a, b, -1.0))


func _near(tag: String, actual: Dictionary, expected: Dictionary, scale := 1.0) -> void:
	check(tag + ".primary", System.primary(actual.environment), expected.primary)
	check(tag + ".position", _delta(actual.position_m, expected.position_m), 0.0, 0.00005 * scale)
	check(tag + ".velocity", _delta(actual.velocity_mps, expected.velocity_mps), 0.0, 1e-7 * scale)


func _lunar_seed(lead: float, noon: float) -> Dictionary:
	# Continue an inclined, low hyperbolic passage backwards into the
	# parent's frame. None of these instants is constrained to one tick.
	var pass_arc := Patch.arc([0.0, 371000.0, 0.0], [-800.0, 0.0, -1200.0], "skein", noon)
	var dt := pass_arc.crossing_time(System.sphere("skein"), true)
	var earlier := pass_arc.at(-dt)
	var entry := System.convert(earlier.position_m, earlier.velocity_mps, "skein", "vela", noon - dt)
	var seed := Patch.arc(entry.position_m, entry.velocity_mps, "vela", noon - dt).at(-lead)
	return {"position_m": seed.position_m, "velocity_mps": seed.velocity_mps, "epoch": noon - dt - lead, "half": dt}


func flyby() -> void:
	var lead := 450.00381
	var seed := _lunar_seed(lead, 50000.0)
	var line := _start(seed.position_m, seed.velocity_mps, seed.epoch)
	var original := line.snapshot()
	var path := Forecast.new()
	var finish := lead + 2.0 * float(seed.half) + 52.33
	check("patch.forecast", path.build(line.active().state, line.clock_s, finish + 1.0), true)
	check("patch.legs", path.legs.map(func(l): return l.primary), ["vela", "skein", "vela"])
	check("patch.approach", line.advance_to(seed.epoch + lead - 0.005), true)
	check("patch.outside", System.primary(line.active().state.environment), "vela")
	reopen(line, "patch.before")
	check("patch.entry", line.advance_to(seed.epoch + lead + 0.024), true)
	var s: Dictionary = line.active().state
	check("patch.entered", System.primary(s.environment), "skein")
	if System.primary(s.environment) != "skein":
		return
	_near("patch.entry", s, path.at(s.tick / float(s.hz)))
	check("patch.entry_time", line.current().events.back().time, lead, 1e-7)
	check("patch.entry_source", line.current().events.back().body, 0)
	check("patch.trace", line.current().events.back().kind, "Gravity   Vela → Skein")
	reopen(line, "patch.inside")
	check("patch.closest", line.advance_to(50000.0), true)
	s = line.active().state
	_near("patch.closest", s, path.at(s.tick / float(s.hz)))
	check("patch.low", s.altitude_m, 71000.0, 0.001)
	check("patch.vacuum", s.density_kg_m3, 0.0)
	check("patch.passive", s.coast.is_empty(), false)
	check("patch.clean", s.fuel_kg, 25700.0)
	reopen(line, "patch.low")
	check("patch.exit", line.advance_to(seed.epoch + finish), true)
	s = line.active().state
	_near("patch.exit", s, path.at(s.tick / float(s.hz)))
	check("patch.no_chatter", line.current().events.size(), 3)
	check("patch.exit_time", line.current().events.back().time, lead + 2.0 * seed.half, 1e-7)
	reopen(line, "patch.after")
	var replay := Line.new()
	check("patch.restart", replay.restore(original), true)
	check("patch.once", replay.advance_to(seed.epoch + finish), true)
	_near("patch.whole", replay.active().state, path.at(s.tick / float(s.hz)))
	check("patch.parts", replay.active().state.parts == s.parts, true)
	check("patch.last_tick", replay.active().state.tick, s.tick)
	check("patch.no_spurious_spin", replay.active().state.attitude_q, s.attitude_q)
	check("patch.precision", _delta(replay.active().state.position_m, s.position_m), 0.0, 1e-5)
	for key in ["missing", "unknown", "wrong_primary", "wrong_entry", "wrong_role"]:
		var corrupt := line.snapshot()
		var flight: Dictionary = corrupt.flights[0]
		match key:
			"missing": flight.events.remove_at(1)
			"unknown": flight.events[1].kind = "Gravity   Vela → Moon"
			"wrong_primary": flight.bodies[0].environment = System.environment("orra")
			"wrong_entry": flight.events[1].kind = "Gravity   Vela → Orra"
			"wrong_role": flight.events[1].body = 1
		var before := line.snapshot()
		check("patch.reject." + key, line.restore(corrupt), false)
		check("patch.atomic." + key, line.snapshot() == before, true)


func departure() -> void:
	var r := 1.92e6
	var line := _start([0.0, r, 0.0], [0.0, 0.0, -5000.0], 4.5e6)
	var d := sqrt(System.sphere("vela") / r - 1.0)
	var t := sqrt(2.0 * pow(r, 3.0) / 2.4e13) * (d + pow(d, 3.0) / 3.0)
	var path := Forecast.new()
	check("escape.ok", path.build(line.active().state, line.clock_s, t + 60.0), true)
	check("escape.advance", line.advance(t + 32.111), true)
	var s: Dictionary = line.active().state
	check("escape.star", System.primary(s.environment), "star")
	_near("escape.now", s, path.at(s.tick / float(s.hz)), 5.0)
	check("escape.parabolic", line.current().events.back().time, t, 1e-6)
	check("escape.count", line.current().events.size(), 2)
	reopen(line, "escape")


func powered() -> void:
	var seed := _lunar_seed(0.113, 12000.0)
	var line := _start(seed.position_m, seed.velocity_mps, seed.epoch)
	var before: float = line.active().state.mass_kg
	check("power.start", line.command("stage"), true)
	check("power.throttle", line.command("throttle", 0.5), true)
	check("power.advance", line.advance(0.365), true)
	var s: Dictionary = line.active().state
	check("power.closest", System.primary(s.environment), "skein")
	check("power.debit", s.burned_kg > 0.0, true)
	check("power.conserved", s.burned_kg + s.mass_kg, before, 1.0e-6)
	check("power.force", s.thrust_n > 0.0, true)
	check("power.control", s.controls.throttle, 0.5)
	reopen(line, "power")
	check("power.stage", line.command("stage"), true)
	check("power.shed", line.pieces().size(), 2)
	check("power.primary", System.primary(line.pieces()[0].state.environment), "skein")
	check("power.secondary", System.primary(line.pieces()[1].state.environment), "skein")
	reopen(line, "power.released")


func guided(starve: bool) -> void:
	var tag := "starved" if starve else "armed"
	var seed := _lunar_seed(0.0331 if starve else 0.113, 12000.0)
	var line := _start(seed.position_m, seed.velocity_mps, seed.epoch)
	if starve:
		# Use the last few grams during the first tick. Enter an analytical
		# coast before the first full steering interval can settle the bill.
		var state: Dictionary = line.active().snapshot()
		for tank in state.parts:
			if tank.fuel_kg > 0.0:
				state.burned_kg += tank.fuel_kg - 0.0005
				tank.fuel_kg = 0.0005
		check(tag + ".load", line.active().restore(state), true)
	var s: Dictionary = line.active().state
	var axes := G.axes(s.position_m, s.velocity_mps)
	var desired := F.rotate(s.attitude_q, [0.0, 20.0, 0.0])
	check(tag + ".start", line.command("stage"), true)
	check(tag + ".plan", line.burn("add", G.terms(axes, 0.0, desired)), true)
	check(tag + ".arm", line.burn("arm"), true)
	var snap := line.snapshot()
	check(tag + ".near", line.advance(0.038 if starve else 0.131), true)
	check(tag + ".entered", System.primary(s.environment), "skein")
	check(tag + ".live", line.burns().active(), true)
	reopen(line, tag + ".near")
	check(tag + ".end", line.advance_to(seed.epoch + 2.0), true)
	var receipt: Dictionary = line.burns().view(line.active()).history.back()
	check(tag + ".outcome", receipt.outcome, "No usable thrust" if starve else "Maneuver complete")
	check(tag + ".used", receipt.used_kg > 0.0, true)
	check(tag + ".thrust_axis", _delta(receipt.delta_mps, F.scale(desired, receipt.achieved_mps / 20.0)), 0.0, 2e-8)
	check(tag + ".partial", receipt.achieved_mps < 0.001 if starve else receipt.left_mps <= 0.00005, true)
	var replay := Line.new()
	check(tag + ".initial", replay.restore(snap), true)
	check(tag + ".once", replay.advance_to(seed.epoch + 2.0), true)
	check(tag + ".same", replay.snapshot() == line.snapshot(), true)
	reopen(line, tag + ".ended")


func separation() -> void:
	# Two centres of mass cross the same boundary at different times.
	var seed := _lunar_seed(0.1, 12000.0)
	var line := _start(seed.position_m, seed.velocity_mps, seed.epoch)
	check("split.ignite", line.command("stage"), true)
	check("split.release", line.command("stage"), true)
	check("split.instant", line.advance(0.101), true)
	var worlds := line.pieces().map(func(body): return System.primary(body.state.environment))
	check("split.mixed", worlds.has("vela") and worlds.has("skein"), true)
	reopen(line, "split.different")
	check("split.advance", line.advance(0.1), true)
	check("split.same", line.pieces().map(func(body): return System.primary(body.state.environment)), ["skein", "skein"])
	reopen(line, "split.after")
