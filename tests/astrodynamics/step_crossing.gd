extends "res://tests/flightline.gd"
## Both samples of this deliberately grazing Skein flyby are outside the
## sphere. The vehicle enters and leaves it during one physical tick.
const Forecast = preload("res://core/astrodynamics/forecast.gd")
const System = Forecast.System
const F = System.F
const G = Forecast.G
const Craft = Line.Craft
const DT := 1.0 / 120.0
const IN := "Gravity   Vela → Skein"
const OUT := "Gravity   Skein → Vela"


func _seed(offset: float, when := DT * 0.5) -> Dictionary:
	var moon := System.local("skein", when)
	var p := F.add(moon.position_m, [System.sphere("skein") + offset, 0.0, 0.0])
	var v := F.add(moon.velocity_mps, [0.0, -6500.0, 0.0])
	var arc := Forecast.Patch.arc(p, v, "vela", when)
	return arc.at(-when)


func _park(actor: Craft, state: Dictionary) -> bool:
	var raw := actor.snapshot()
	raw.position_m = state.position_m
	raw.velocity_mps = state.velocity_mps
	return actor.restore(raw)


func _events(line: Line) -> Array:
	return line.current().events.filter(func(e): return e.kind.begins_with("Gravity"))


func _flight(tag: String, powered: bool, released := false) -> Line:
	var line := Line.new()
	check(tag + ".launch", line.launch(Library.new().bench.snapshot()), true)
	if powered:
		check(tag + ".ignite", line.command("stage"), true)
		check(tag + ".throttle", line.command("throttle", 0.5), true)
	if released:
		check(tag + ".stage", line.command("stage"), true)
		check(tag + ".pieces", line.pieces().size(), 2)
		check(tag + ".miss", _park(line.active(), _seed(2.0)), true)
	check(tag + ".seed", _park(line.pieces().back(), _seed(-0.00009)), true)
	return line


func _visits(tag: String, powered: bool, released := false) -> void:
	var line := _flight(tag, powered, released)
	var index := 1 if released else 0
	var actor: Craft = line.pieces()[index]
	var s := actor.state
	check(tag + ".hz", s.hz, 120)
	var path := Forecast.new()
	check(tag + ".integrable", path.build(s, 0.0, DT), true)
	check(tag + ".analytical", path.legs.map(func(leg): return leg.primary), ["vela", "skein", "vela"])
	var opening := line.snapshot()
	var twin := Craft.new()
	check(tag + ".twin", twin.restore(actor.snapshot()), true)
	check(tag + ".unpatched", twin.advance(DT), true)
	check(tag + ".outside_initial", System.destination(s.position_m, s.velocity_mps, "vela", 0.0), "vela")
	check(tag + ".outside_final", System.destination(twin.state.position_m, twin.state.velocity_mps, "vela", DT), "vela")
	check(tag + ".partial", line.advance_to(0.375 * DT), true)
	check(tag + ".pending", line.pieces()[index].state.tick, 0)
	check(tag + ".no_early_event", _events(line).size(), 0)
	reopen(line, tag + ".partial")
	check(tag + ".tick", line.advance_to(1.25 * DT), true)
	var events := _events(line)
	check(tag + ".crossings", events.map(func(e): return e.kind), [IN, OUT])
	check(tag + ".identity", events.map(func(e): return e.body), [index, index])
	if events.size() == 2:
		check(tag + ".ordered", events[0].time > 0.0 and events[0].time < events[1].time and events[1].time < DT, true)
		check(tag + ".entry", events[0].time, path.legs[0].finish_s, 1e-7 if powered else 1e-8)
		check(tag + ".exit", events[1].time, path.legs[1].finish_s, 1e-7 if powered else 1e-8)
	var current: Dictionary = line.pieces()[index].state
	check(tag + ".destination", System.primary(current.environment), "vela")
	check(tag + ".ticks", current.tick, 1)
	check(tag + ".phase", current.partial_tick, 0.25, 1e-12)
	check(tag + ".propellant", current.burned_kg, twin.state.burned_kg)
	check(tag + ".used", current.burned_kg > 0.0, powered)
	check(tag + ".attitude", current.attitude_q, twin.state.attitude_q)
	check(tag + ".momentum", current.angular_rps, twin.state.angular_rps)
	check(tag + ".impulse", current.impulse_ns, twin.state.impulse_ns)
	check(tag + ".gravity", F.norm(F.add(current.velocity_mps, twin.state.velocity_mps, -1.0)) > 1e-5, true)
	reopen(line, tag + ".after")
	var replay := Line.new()
	check(tag + ".resume", replay.restore(opening), true)
	check(tag + ".advance", replay.advance_to(1.25 * DT), true)
	check(tag + ".reproducible", replay.snapshot() == line.snapshot(), true)


func _unchanged() -> void:
	var line := _flight("clear", true)
	var body: Craft = line.active()
	check("clear.shift", _park(body, _seed(0.05)), true)
	var twin := Craft.new()
	check("clear.twin", twin.restore(body.snapshot()), true)
	check("clear.flight", line.advance(3.0 * DT), true)
	check("clear.coast", twin.advance(3.0 * DT), true)
	check("clear.frames", _events(line), [])
	check("clear.identical", body.snapshot() == twin.snapshot(), true)


func _deflection() -> void:
	# A short one-way passage. Compare the residual acceleration with
	# the difference of the two inertial gravity fields at ingress.
	var t := 0.003875
	var moon := System.local("skein", t)
	var offset := [System.sphere("skein"), 0.0, 0.0]
	var p := F.add(moon.position_m, offset)
	var v := F.add(moon.velocity_mps, [-3600.0, 1100.0, 600.0])
	var start := Forecast.Patch.arc(p, v, "vela", t).at(-t)
	var line := _flight("field", true)
	check("field.start", _park(line.active(), start), true)
	var twin := Craft.new()
	check("field.twin", twin.restore(line.active().snapshot()), true)
	check("field.first", line.advance(DT), true)
	check("field.second", twin.advance(DT), true)
	var events := _events(line)
	check("field.trace", events.map(func(e): return e.kind), [IN])
	if events.size() == 1:
		check("field.epoch", events[0].time, t, 1e-8)
	var s: Dictionary = line.active().state
	check("field.primary", System.primary(s.environment), "skein")
	var parent_mu: float = System.BODIES.vela.mu
	var gravity := Craft.O.gravity(offset, System.BODIES.skein.mu)
	gravity = F.add(gravity, Craft.O.gravity(moon.position_m, parent_mu))
	gravity = F.add(gravity, Craft.O.gravity(p, parent_mu), -1.0)
	var measured := System.convert(s.position_m, s.velocity_mps, "skein", "vela", DT)
	var velocity := F.add(measured.velocity_mps, twin.state.velocity_mps, -1.0)
	var position := F.add(measured.position_m, twin.state.position_m, -1.0)
	check("field.velocity", F.norm(F.add(velocity, gravity, -(DT - t))), 0.0, 2e-7)
	check("field.position", F.norm(F.add(position, gravity, -0.5 * (DT - t) ** 2)), 0.0, 1e-8)
	check("field.fuel", s.burned_kg, twin.state.burned_kg)
	check("field.impulse", s.impulse_ns, twin.state.impulse_ns)
	reopen(line, "field.entered")


func _depletion() -> void:
	var line := _flight("empty", true)
	var snapshot: Dictionary = line.active().snapshot()
	for tank in snapshot.parts:
		if tank.fuel_kg > 0.0:
			snapshot.burned_kg += tank.fuel_kg - 0.00003
			tank.fuel_kg = 0.00003
	check("empty.reset", line.active().restore(snapshot), true)
	var twin := Craft.new()
	check("empty.twin", twin.restore(snapshot), true)
	check("empty.first", line.advance(DT), true)
	check("empty.second", twin.advance(DT), true)
	var events := _events(line)
	var depletion: Array = line.current().events.filter(func(e): return e.kind == "Fuel depleted")
	check("empty.split", depletion.size(), 1)
	check("empty.trace", events.map(func(e): return e.kind), [IN, OUT])
	if events.size() == 2 and depletion:
		check("empty.before", 0.0 < depletion[0].time and depletion[0].time < events[0].time, true)
	check("empty.fuel", line.active().state.burned_kg, twin.state.burned_kg)
	check("empty.impulse", line.active().state.impulse_ns, twin.state.impulse_ns)
	reopen(line, "empty.end")


func _departure() -> void:
	var line := _flight("outer", true)
	var radius := System.sphere("vela")
	var p := [0.0, radius - 30.0, 0.0]
	var v := [0.0, 7000.0, 0.0]
	check("outer.start", _park(line.active(), {"position_m": p, "velocity_mps": v}), true)
	var twin := Craft.new()
	check("outer.twin", twin.restore(line.active().snapshot()), true)
	var original: Array = twin.state.com_m
	check("outer.plain", twin.advance(DT), true)
	check("outer.transport", line.advance(DT), true)
	var events := _events(line)
	check("outer.trace", events.map(func(e): return e.kind), ["Gravity   Vela → Star"])
	# Upright, radial acceleration. Recover the exact quadratic from
	# the unpatched endpoint, including the measured COM migration.
	var speed: float = v[1] + (twin.state.com_m[1] - original[1]) / DT
	var quadratic: float = (twin.state.position_m[1] - p[1] - speed * DT) / DT ** 2
	var expected := 60.0 / (speed + sqrt(speed * speed + 120.0 * quadratic))
	if events.size() == 1:
		check("outer.timing", events[0].time, expected, 1e-9)
	check("outer.primary", System.primary(line.active().state.environment), "star")
	check("outer.fuel", line.active().state.burned_kg, twin.state.burned_kg)
	reopen(line, "outer.arrived")


func _late_graze(tag: String, offset: float, phase := 0.5) -> void:
	# The line of centres lies along the moon's instantaneous velocity.
	# Adding a substep to a large absolute epoch can perturb this distance.
	var launch := 10782000.123
	var instant := launch + DT * phase
	var moon := System.local("skein", instant)
	var along := F.scale(moon.velocity_mps, 1.0 / F.norm(moon.velocity_mps))
	var p := F.add(moon.position_m, along, System.sphere("skein") + offset)
	var v := F.add(moon.velocity_mps, [-6500.0, 0.0, 0.0])
	# Back-propagate for the *representable* offset. A nominal fraction
	# can differ from this delay by a fraction of a nanosecond.
	var start := Forecast.Patch.arc(p, v, "vela", instant).at(launch - instant)
	var line := Line.new()
	check(tag + ".epoch", line.advance_to(launch), true)
	check(tag + ".launch", line.launch(Library.new().bench.snapshot()), true)
	var raw: Dictionary = line.active().snapshot()
	raw.position_m = start.position_m
	raw.velocity_mps = start.velocity_mps
	raw.attitude_q = F.spin(F.IDENTITY, [0.0, 0.0, -1.0], PI * 0.5)
	check(tag + ".start", line.active().restore(raw), true)
	check(tag + ".ignite", line.command("stage"), true)
	check(tag + ".throttle", line.command("throttle", 0.5), true)
	var original := line.snapshot()
	check(tag + ".first", line.advance_to(launch + DT * 0.63), true)
	reopen(line, tag + ".paused")
	check(tag + ".second", line.advance_to(launch + DT * 1.5), true)
	var events := _events(line)
	check(tag + ".trace", events.map(func(e): return e.kind), [IN, OUT] if offset < 0.0 else [])
	check(tag + ".primary", System.primary(line.active().state.environment), "vela")
	var replay := Line.new()
	check(tag + ".start_again", replay.restore(original), true)
	check(tag + ".one_jump", replay.advance_to(launch + DT * 1.5), true)
	check(tag + ".same", replay.snapshot() == line.snapshot(), true)


func _guided() -> void:
	var line := _flight("guided", true)
	var s: Dictionary = line.active().state
	var axes := G.axes(s.position_m, s.velocity_mps)
	var node := G.terms(axes, 0.0, F.rotate(s.attitude_q, [0.0, 10.0, 0.0]))
	check("guided.plan", line.burn("add", node), true)
	check("guided.arm", line.burn("arm"), true)
	var opening := line.snapshot()
	var twin := Line.new()
	check("guided.clone", twin.restore(opening), true)
	twin.active().reference = null
	check("guided.live", line.advance_to(1.25 * DT), true)
	check("guided.local", twin.advance_to(1.25 * DT), true)
	check("guided.trace", _events(line).map(func(e): return e.kind), [IN, OUT])
	# Gravity work and origin changes must never enter the receipts.
	var onboard: Dictionary = line.burns().view(line.active()).progress
	var control: Dictionary = twin.burns().view(twin.active()).progress
	check("guided.receipt", onboard == control, true)
	check("guided.consumed", onboard.used_kg > 0.0, true)
	reopen(line, "guided.queue")
	check("guided.end", line.advance_to(2.0), true)
	check("guided.outcome", line.burns().status, "Maneuver complete")
	var replay := Line.new()
	check("guided.reload", replay.restore(opening), true)
	check("guided.direct", replay.advance_to(2.0), true)
	check("guided.same", replay.snapshot() == line.snapshot(), true)


func _initialize() -> void:
	_visits("passive", false)
	_visits("firing", true)
	_visits("released", true, true)
	_unchanged()
	_deflection()
	_depletion()
	_guided()
	_departure()
	_late_graze("late", -0.00009)
	_late_graze("tangent", 0.0)
	_late_graze("tangent.early", 0.0, 0.13)
	_late_graze("tangent.late", 0.0, 0.74)
	_late_graze("outside", 0.00009)
	print("DONE ", count)
	quit(1 if failed else 0)
