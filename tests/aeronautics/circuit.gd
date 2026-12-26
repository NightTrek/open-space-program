extends SceneTree
## Fly the same Swift available in the horizontal assembly bay, including
## its installed undercarriage and the range's actual rigid solver.
const Craft = preload("res://core/rigid/craft.gd")
const Library = preload("res://core/drafting/library.gd")
const Pilot = preload("res://core/aeronautics/pilot.gd")
const Wire = preload("res://core/storage/wire.gd")
const Runway = Pilot.AirData.Runway
const F = Craft.F
var count := 0
var failed := 0
var phases := []
var events := []
var c := Craft.new()
var a := Pilot.new()


func check(id: String, actual: Variant, expected: Variant, tolerance := 0.0) -> void:
	var ok: bool = actual == expected if tolerance == 0.0 else absf(actual - expected) <= tolerance
	failed += int(not ok)
	count += 1
	print("CASE ", JSON.stringify({"id": "CIRCUIT." + id, "ok": ok, "actual": actual,
		"expected": expected, "tolerance": tolerance}))


func _phase(status: String, time: float) -> void:
	phases.append([status, time])


func _event(kind: String, time: float) -> void:
	var s := c.state
	var point := Runway.read(s, Runway.DEFAULT, time)
	var up := F.vector(F.rotate(F.conjugate(s.attitude_q), point.up)).normalized()
	var hull: float = F.norm(s.position_m) - s.environment.radius_m + Craft.Contact.clearance(c._rows, c._mass, up, 0)
	events.append({"kind": kind, "time": time, "over": point.over, "cross": point.cross_m,
		"along": point.along_m, "speed": point.ground_mps, "gear": s.controls.gear, "hull": hull,
		"contacts": s.contact_count, "throttle": s.controls.throttle})


func _to(age_s: float, key: String) -> void:
	check(key + ".step", a.advance(c, age_s - c.state.elapsed_s, _event), true)
	check(key + ".clock", c.state.elapsed_s, age_s)


func _resume() -> void:
	var payload := {"craft": c.snapshot(), "controller": a.snapshot()}
	var saved: Dictionary = Wire.decode(JSON.parse_string(JSON.stringify(Wire.encode(payload))))
	check("checkpoint.wire", saved == payload, true)
	var shadow := Craft.new()
	var copy := Pilot.new()
	check("checkpoint.craft", shadow.restore(saved.craft), true)
	check("checkpoint.pilot", copy.restore(saved.controller, shadow), true)
	check("checkpoint.trim", not saved.controller.trim.is_empty(), true)
	check("checkpoint.phase", c.state.partial_tick > 0.0 and saved.controller.next_tick > c.state.tick, true)
	var before := shadow.snapshot()
	var armed := copy.snapshot()
	var projection := copy.view(shadow)
	projection.controls.pitch = 1.0
	projection.options.runway.width_m = 0.0
	projection.wing.controls.roll.clear()
	saved.controller.options.airspeed_mps = 0.0
	check("checkpoint.inspect", before == shadow.snapshot() and armed == copy.snapshot(), true)
	check("checkpoint.detached", not copy.view(shadow).wing.controls.roll.is_empty(), true)
	_to(67.0, "bank.whole")
	var ok := true
	for dt in [0.0009765625, 1.0078125, 0.0625, 0.5, 2.25]:
		ok = ok and copy.advance(shadow, dt)
	ok = ok and copy.advance(shadow, 67.0 - shadow.state.elapsed_s)
	check("checkpoint.slices", ok, true)
	check("checkpoint.equal_pose", c.snapshot() == shadow.snapshot(), true)
	check("checkpoint.equal_schedule", a.snapshot() == copy.snapshot(), true)
	check("checkpoint.equal_readings", a.view(c) == copy.view(shadow), true)
	c = shadow
	a = copy
	a.phase_changed.connect(_phase)


func _initialize() -> void:
	var library := Library.new()
	check("design", library.example("swift"), true)
	check("configure", c.configure(library.bench.resolved()), true)
	var initial: float = c.state.mass_kg
	c.stage()
	var s := c.state
	var before := c.snapshot()
	check("engage", a.engage(c, "circuit"), true)
	check("engage.motionless", before == c.snapshot(), true)
	check("engage.phase", a.status, "Launch roll")
	a.phase_changed.connect(_phase)
	_to(5.0, "roll")
	check("roll.wheels", s.contact_count, 3)
	check("roll.ground", s.ground_n > 0.0 and s.ground_n < s.mass_kg * 10, true)
	check("roll.power", s.thrust_n > 0.0 and s.burned_kg > 0.0, true)
	check("roll.gear", s.controls.gear, 1.0)
	_to(12.0, "departure")
	check("departure.climb", s.vertical_mps > 0.0 and s.altitude_m > 12.0, true)
	check("departure.stowed", s.controls.gear, 0.0)
	_to(45.0, "level")
	check("level.climb", s.vertical_mps, 0.0, 0.5)
	check("level.altitude", s.altitude_m, 150.0, 5.0)
	check("level.speed", s.speed_mps, 65.0, 2.0)
	check("airborne", s.contact_count, 0)
	var level := a.view(c)
	check("level.trim", level.trim.converged, true)
	check("level.pitch", level.alpha_deg, level.trim.incidence_deg, 0.05)
	check("level.elevator", s.controls.pitch, level.trim.pitch, 0.01)
	check("level.throttle", s.controls.throttle, level.trim.throttle, 0.005)
	check("level.force", level.lift_n + s.thrust_n * sin(level.alpha), level.weight_n, 20.0)
	_to(60.03125, "bank")
	var bank := a.view(c)
	check("bank.turn", bank.bank_deg, 32.0, 0.5)
	check("bank.slip", bank.beta_deg, 0.0, 1.0)
	check("bank.altitude", bank.altitude_m, 150.0, 4.0)
	check("bank.left_strip", bank.cross_m > 200.0 and not bank.over, true)
	check("bank.load", bank.lift_n / bank.weight_n, 1.0 / cos(bank.bank), 0.05)
	_resume()
	var second := a.view(c)
	var turn_rate: float = (second.track - bank.track) / (second.elapsed_s - bank.elapsed_s)
	check("bank.curvature", turn_rate, bank.g * tan(bank.bank) / bank.airspeed_mps, 0.003)
	_to(130.0, "downwind")
	var down := a.view(c)
	check("downwind.phase", a.status, "Downwind")
	check("downwind.reciprocal", absf(down.track_deg), 180.0, 0.5)
	check("downwind.offset", down.cross_m, down.guidance.turn_radius_m * 2.7, 5.0)
	_to(205.0, "base")
	check("base.phase", a.status, "Base")
	check("base.toward", a.view(c).cross_mps < -40.0, true)
	_to(280.0, "final")
	var final := a.view(c)
	check("final.phase", a.status, "Final")
	check("final.trim", final.approach_trim.converged, true)
	check("final.airspeed", final.airspeed_mps, 48.0, 0.25)
	check("final.slope", rad_to_deg(atan2(-final.climb_mps, final.along_mps)), 3.2, 0.05)
	check("final.centre", final.cross_m, 0.0, 0.5)
	check("final.gear", final.controls.gear, 1.0)
	check("final.flap", final.controls.flap > 0.0, true)
	_to(317.0, "flare")
	var flare := a.view(c)
	check("flare.phase", a.status, "Flare")
	check("flare.shallower", flare.climb_mps > final.climb_mps and flare.climb_mps < 0.0, true)
	check("flare.wheels", flare.wheel_gap_m > 0.0 and flare.wheel_gap_m < 2.0, true)
	_to(322.0, "braking")
	check("braking.phase", a.status, "Rollout")
	check("braking.throttle", c.state.controls.throttle, 0.0)
	check("braking.contact", c.state.contact_count, 3)
	check("braking.drag", c.state.controls.brake > 0.0 and c.state.speed_mps < 36.0, true)
	_to(331.125, "stop")
	var parked := a.view(c)
	check("stop.phase", a.status, "Parked")
	check("stop.released", a.active(), false)
	check("stop.no_tether", c.state.secured, false)
	check("stop.contact", parked.contact_count, 3)
	check("stop.groundspeed", parked.ground_mps, 0.0, 0.12)
	check("stop.impact", parked.impact_mps < 2.0, true)
	check("stop.over", parked.over, true)
	check("stop.remaining", parked.remaining_m > 1400.0, true)
	check("stop.fuel", parked.burned_kg > 20.0 and parked.burned_kg < 30.0, true)
	check("stop.mass", initial - parked.mass_kg, parked.burned_kg, 1e-8)
	check("stop.tank", parked.fuel_kg + parked.burned_kg, 500.0, 1e-8)
	check("stop.observed", events.size(), 2)
	check("stop.route", phases.map(func(p): return p[0]), Pilot.Course.ROUTE.slice(1))
	check("stop.timestamp", phases.back()[1], a.released_s)
	check("stop.remainder", a.released_s < c.state.elapsed_s, true)
	check("lift.kind", events.front().kind, "Liftoff")
	check("lift.on_strip", events.front().over, true)
	check("lift.gear", events.front().gear, 1.0)
	check("land.kind", events.back().kind, "Touchdown")
	check("land.on_strip", events.back().over, true)
	check("land.gear", events.back().gear, 1.0)
	check("land.position", events.back().along, 310.0, 15.0)
	check("land.centred", events.back().cross, 0.0, 1.0)
	check("land.on_rubber", events.back().contacts > 0 and events.back().hull > 0.5, true)
	check("land.event_speed", events.back().speed, 48.0, 1.0)
	print("Swift phases ", phases, "  contacts ", events, "  fuel used ", parked.burned_kg,
		"  impact ", parked.impact_mps, "  along ", parked.along_m, "  cross ", parked.cross_m)
	print("DONE ", count)
	quit(1 if failed else 0)
