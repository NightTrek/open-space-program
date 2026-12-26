extends "res://tests/relaunch/authority.gd"
## Real hardware, nonzero launch epoch and secured coast before departure.
## A complete revolution after cutoff checks that insertion actually holds.
const Reference = preload("res://core/astrodynamics/reference.gd")
const Wire = preload("res://core/storage/wire.gd")


func _case(tag: String, latitude: float, longitude: float, spin: Array, hz: int,
		fill: float, age: float, target: float, bearing: float) -> void:
	var ship := surface(latitude, longitude, spin, hz, fill, age)
	ship.reference = Reference.new(623.125)
	ship.stage()
	# Seat the hardware on its supports before locking it. A geometric
	# anchor alone records no contact impulse for the solver to release.
	ship.advance(1.0/hz)
	check(tag+".weight", ship.state.contact_count > 0, true)
	ship.command("secure")
	var initial := ship.state.duplicate(true)
	var course := Course.resolve(initial, bearing, ship.reference.launch_epoch_s)
	var pilot := Computer.new()
	var events := []
	var observe := func(kind: String, _time: float):
		events.append(kind)
	var stage := func():
		events.append("Unexpected stage")
		return false
	check(tag+".ready", ship.state.secured and ship.state.stage == -1, true)
	check(tag+".guide", pilot.engage(ship, target, bearing), true)
	check(tag+".launch", pilot.advance(ship, 1.3125, observe, stage), true)
	check(tag+".firing", ship.state.thrust_n > 0.0 and not ship.state.secured, true)
	check(tag+".tilt", pilot.state.get("phase"), "climb")
	check(tag+".pitch_over", pilot.advance(ship, 60.0125, observe, stage), true)
	check(tag+".transfer", pilot.state.get("phase"), "transfer")
	check(tag+".cut", ship.state.thrust_n, 0.0)
	check(tag+".low_point", ship.state.periapsis_m > 0.0, true)
	check(tag+".high_point", ship.state.apoapsis_m, target, 150.0)
	if pilot.state.get("phase") != "transfer":
		return
	var before := {"ship": ship.snapshot(), "controller": pilot.snapshot()}
	var data = Wire.decode(JSON.parse_string(JSON.stringify(Wire.encode(before))))
	var fresh := Craft.new()
	fresh.reference = ship.reference
	var other := Computer.new()
	check(tag+".reopen", fresh.restore(data.ship) and other.restore(data.controller, fresh), true)
	check(tag+".mirror", fresh.snapshot() == before.ship and other.snapshot() == before.controller, true)
	var rest: float = (pilot.state.next_tick-ship.state.tick-ship.state.partial_tick)/float(hz)
	var available: float = ship.state.fuel_kg
	check(tag+".coast", pilot.advance(ship, rest, observe, stage), true)
	check(tag+".unchanged", ship.state.fuel_kg, available)
	check(tag+".insertion", pilot.advance(ship, 120.0, observe, stage), true)
	check(tag+".complete", pilot.status, Computer.COMPLETE)
	check(tag+".events", events.has("Liftoff") and events.has(Computer.COMPLETE) and not events.has("Unexpected stage"), true)
	var s := ship.state
	check(tag+".orbit", s.phase, "orbit")
	check(tag+".level", s.thrust_n == 0.0 and s.controls.throttle == 0.0, true)
	check(tag+".cost", initial.mass_kg - s.mass_kg, initial.fuel_kg - s.fuel_kg, 1e-7)
	check(tag+".spent", initial.fuel_kg - s.fuel_kg, s.burned_kg - initial.burned_kg, 1e-7)
	check(tag+".powered", initial.fuel_kg > s.fuel_kg and s.fuel_kg > 0.0, true)
	var energy: float = 0.5*F.dot(s.velocity_mps, s.velocity_mps) - s.environment.mu/F.norm(s.position_m)
	check(tag+".energy", energy, s.specific_energy, 1e-7)
	check(tag+".gain", energy > initial.specific_energy and energy < 0.0, true)
	check(tag+".plane", s.inclination_deg, course.inclination_deg, 0.1)
	check(tag+".peri", s.periapsis_m, target, 150.0)
	check(tag+".apo", s.apoapsis_m, target, 150.0)
	check(tag+".single", other.advance(fresh, rest+120.0), true)
	check(tag+".replayed", fresh.state.velocity_mps, s.velocity_mps)
	check(tag+".same_fuel", fresh.state.fuel_kg, s.fuel_kg)
	print("Achieved orbit ", tag, "   ", s.periapsis_m, " × ", s.apoapsis_m,
		" m   tilt ", s.inclination_deg, "°   fuel used ", initial.fuel_kg-s.fuel_kg, " kg")
	if s.period_s == null:
		return
	var orbit: Array = s.position_m.duplicate()
	var remaining: float = s.fuel_kg
	var distance: float = s.speed_mps / s.hz
	check(tag+".revolution", pilot.advance(ship, s.period_s), true)
	check(tag+".stable", F.norm(F.add(ship.state.position_m, orbit, -1.0)) < distance, true)
	check(tag+".unpowered", ship.state.fuel_kg, remaining)


func _initialize() -> void:
	var phase := OS.get_cmdline_user_args()[0]
	match phase:
		"eastward": _case(phase, 0.0, 141.0, F.ZERO, 30, 0.14, 81.125, 120000.0, 90.0)
		"inclined_launch": _case(phase, 35.0, 177.0, [-0.0005, 0.0, 0.0], 120, 0.2, 902.345, 120000.0, 62.0)
		"polar_launch": _case(phase, -90.0, 0.0, F.ZERO, 120, 0.2, 928.72, 20000.0, 160.0)
		"retrograde_launch": _case(phase, 32.0, 165.0, [-0.00038, 0.0, 0.0], 120, 0.2, 1320.12, 70000.0, 255.0)
		"tilted_world": _case(phase, 33.0, 165.0, [0.00021, 0.00012, 0.00006], 120, 1.0, 900.325, 120000.0, 94.0)
		_: check("unknown_phase", false, true)
	finish()
