extends SceneTree

const Vehicle = preload("res://core/flight/vehicle.gd")
const Fleet = preload("res://core/program/fleet.gd")
const Yard = Fleet.Yard
const MU := Vehicle.MU
const BASE := 1920000.0
const DAYS_102 := 102.0 * 86400.0
var count := 0
var failed := false


func check(name: String, actual: Variant, expected: Variant, tolerance := 0.0) -> void:
	var ok: bool = actual == expected
	if tolerance > 0.0:
		ok = is_finite(actual) and absf(actual - expected) <= tolerance
	failed = failed or not ok
	count += 1
	print("CASE ", JSON.stringify({"id": "ESCAPE." + name, "actual": actual, "expected": expected,
		"tolerance": tolerance, "ok": ok}))


func ship(radius: float, radial: float, east: float) -> Vehicle:
	var craft := Vehicle.new()
	craft.configure(Yard.default_design())
	var s := craft.state.duplicate(true)
	s.altitude_m = radius - Vehicle.RADIUS
	s.max_altitude_m = s.altitude_m
	s.vertical_mps = radial
	s.horizontal_mps = east
	s.angle_rad = 7.0
	s.phase = "coast"
	craft.restore(s)
	return craft


func _initialize() -> void:
	# Ask for the number of analytically consumed ticks first. This makes a
	# regression fail immediately instead of running a billion fixed steps.
	var probe := ship(BASE, 0.0, sqrt(3.0 * MU / BASE))
	var ticks := int(DAYS_102 * Vehicle.HZ)
	check("whole_jump", probe._vacuum_coast(ticks), ticks)
	var dry := ship(BASE, 0.0, sqrt(MU / BASE))
	var old: float = dry.state.stage_fuel_kg
	dry.state.stage_fuel_kg = 0.125
	dry.state.fuel_kg -= old - 0.125
	dry.state.burned_kg += old - 0.125
	dry.state.mass_kg -= old - 0.125
	dry.command("throttle", 1.0)
	dry.advance(1.0)
	check("manual_depletion", dry.state.throttle, 0.0)
	check("manual_depletion_state", Vehicle.new().restore(dry.state), true)
	if not failed:
		reference_coasts()
		inbound()
		turns()
		straight()
		air()
		exhausted()
		fleet_jump()
	print("DONE ", count)
	quit(1 if failed else 0)


func energy(s: Dictionary) -> float:
	return 0.5 * (s.vertical_mps ** 2 + s.horizontal_mps ** 2) - MU / (Vehicle.RADIUS + s.altitude_m)


func momentum(s: Dictionary) -> float:
	return s.horizontal_mps * (Vehicle.RADIUS + s.altitude_m)


func invariants(label: String, initial: Dictionary, final: Dictionary) -> void:
	check(label + ".energy", energy(final), energy(initial), 1.0e-6)
	check(label + ".momentum", momentum(final), momentum(initial), 0.0001)
	check(label + ".fuel", final.fuel_kg, initial.fuel_kg)
	check(label + ".mass", final.mass_kg, initial.mass_kg)
	check(label + ".checkpoint", Vehicle.new().restore(final), true)


func reference_coasts() -> void:
	# At r=1,920,000 m, 5,000 m/s is *exactly* escape speed. Independent
	# 70-digit references use the conventional elliptic or hyperbolic Kepler
	# equation and Barker's equation for the middle row (see proposal).
	var reference := [
		[6000.0, 29247439251.847224, 2.131537870307216, 3316.872173325109, 0.3938806368927637],
		[5000.00001, 2029897127.939938, 3.080073124755454, 153.701828850099, 4.72930371054944],
		[5000.0, 2029895407.823436, 3.080073228680847, 153.7015686059002, 4.72930770866349],
		[4999.99999, 2029893687.705689, 3.080073332606355, 153.7013083614186, 4.72931170678722],
		[4999.9, 2012631545.673350, 3.081118233210113, 151.0848502862087, 4.76977915835472],
	]
	for i in reference.size():
		var row: Array = reference[i]
		var label := "reference.%d" % i
		var fast := ship(BASE, 0.0, row[0])
		var start := fast.state.duplicate(true)
		fast.advance(DAYS_102)
		var s := fast.state
		check(label + ".radius", Vehicle.RADIUS + s.altitude_m, row[1], 0.003)
		check(label + ".angle", s.angle_rad, 7.0 + row[2], 1e-10)
		check(label + ".up", s.vertical_mps, row[3], 1e-8)
		check(label + ".east", s.horizontal_mps, row[4], 1e-9)
		check(label + ".closed", s.bound, row[0] < 5000.0)
		check(label + ".clock", s.tick, int(Vehicle.HZ * DAYS_102))
		check(label + ".apo", s.orbital_period_s > 0.0, row[0] < 5000.0)
		invariants(label, start, s)
		var part := ship(BASE, 0.0, row[0])
		for seconds in [1.125, 32.25, 1000.375, 70000.0]:
			part.advance(seconds)
		var saved := JSON.parse_string(JSON.stringify(part.state, "", true, true)) as Dictionary
		check(label + ".read", part.restore(saved), true)
		part.advance(DAYS_102 - 71033.75)
		check(label + ".same_radius", part.state.altitude_m, s.altitude_m, 0.01)
		check(label + ".same_angle", part.state.angle_rad, s.angle_rad, 1e-10)
		check(label + ".same_speed", part.state.speed_mps, s.speed_mps, 1e-8)
		check(label + ".same_tick", part.state.tick, s.tick)


func inbound() -> void:
	var craft := ship(BASE, 0.0, 6000.0)
	craft.advance(600.0)
	var s := craft.state
	for sign_value in [-1, 1]:
		var tag := "cross.%d" % sign_value
		var back := ship(s.altitude_m + Vehicle.RADIUS, -s.vertical_mps, sign_value * s.horizontal_mps)
		back.command("retrograde")
		var start := back.state.duplicate(true)
		back.advance(1200)
		check(tag + ".radius", back.state.altitude_m, s.altitude_m, 1e-6)
		check(tag + ".angle", back.state.angle_rad, 7.0 + sign_value * (s.angle_rad - 7) * 2.0, 1e-11)
		check(tag + ".up", back.state.vertical_mps, s.vertical_mps, 1e-8)
		check(tag + ".direction", back.state.horizontal_mps, sign_value * s.horizontal_mps, 1e-8)
		check(tag + ".pitch", back.state.pitch_deg, rad_to_deg(atan2(-back.state.horizontal_mps, -s.vertical_mps)), 1e-8)
		invariants(tag, start, back.state)


func straight() -> void:
	for speed in [5000.0, 6500.0]:
		var label := "radial.%d" % speed
		var craft := ship(BASE, speed, 0)
		var start := craft.state.duplicate(true)
		craft.advance(DAYS_102)
		check(label + ".angle", craft.state.angle_rad, 7.0)
		check(label + ".east", craft.state.horizontal_mps, 0.0)
		check(label + ".outward", craft.state.vertical_mps > 0.0, true)
		invariants(label, start, craft.state)
		if speed == 5000.0:
			var r := pow(pow(BASE, 1.5) + 1.5 * sqrt(2 * MU) * DAYS_102, 2.0 / 3.0)
			check(label + ".radius", craft.state.altitude_m + Vehicle.RADIUS, r, 1e-4)
	# Zero angular momentum is possible on a *bound* trajectory too. Cross
	# the finite turning point and head back toward atmosphere.
	var drop := ship(BASE, 500.0, 0.0)
	var before := drop.state.duplicate(true)
	var apo: float = drop.state.apoapsis_m
	drop.advance(140.0)
	check("radial.was_outbound", drop.state.vertical_mps < 0, true)
	check("radial.peak", drop.state.max_altitude_m, apo, 1e-6)
	invariants("radial.bound", before, drop.state)
	var still := ship(BASE, 0.0, 0.0)
	still.advance(1.0)
	check("radial.from_rest", still.state.vertical_mps < 0 and still.state.altitude_m < BASE - Vehicle.RADIUS, true)


func air() -> void:
	var edge := Vehicle.RADIUS + Vehicle.ATMOSPHERE_M
	var until := (pow(BASE, 1.5) - pow(edge, 1.5)) / (1.5 * sqrt(2.0 * MU))
	var craft := ship(BASE, -5000.0, 0.0)
	var ticks := craft._vacuum_coast(10000000)
	check("entry.boundary", ticks, floori(until * Vehicle.HZ) - 1)
	check("entry.no_skip", craft.state.altitude_m > Vehicle.ATMOSPHERE_M, true)
	craft.advance(2.0 / Vehicle.HZ)
	check("entry.air", craft.state.atmospheric_density > 0.0, true)
	for vx in [0.0, -1800.0, 1800.0]:
		var label := "entry.%d" % vx
		var one := ship(BASE, -5500.0, vx)
		var two := ship(BASE, -5500.0, vx)
		var events := []
		one.advance(DAYS_102, func(key, at): events.append([key, at]))
		for i in 12:
			two.advance(5.0)
		two.advance(2000.0)
		check(label + ".contact", one.state.phase in Vehicle.TERMINAL, true)
		check(label + ".event", events.size(), 1)
		check(label + ".stopped", one.state.elapsed_s < 2000, true)
		check(label + ".tick", one.state.tick, two.state.tick)
		check(label + ".impact", one.state.impact_mps, two.state.impact_mps, 1e-7)
		check(label + ".angle", one.state.angle_rad, two.state.angle_rad, 1e-10)


func exhausted() -> void:
	var dry := ship(BASE, 0.0, sqrt(MU / BASE))
	while dry.command("stage"):
		pass
	dry.command("throttle", 1.0)
	check("spent.no_engine", dry.state.throttle, 0.0)
	dry.advance(DAYS_102)
	check("spent.advance", dry.state.elapsed_s, DAYS_102)
	var pad := Vehicle.new()
	pad.configure({"payload_kg": 730, "stages": []})
	pad.command("throttle", 1.0)
	pad.advance(DAYS_102)
	check("spent.pad", pad.state.phase, "pad")
	check("spent.zero", pad.state.speed_mps, 0.0)


func fleet_jump() -> void:
	var world := Fleet.new()
	var d := Yard.default_design()
	d.name = "Meridian"
	d.stages = [Yard.make_stage(1, "anchor", "cistern"), Yard.make_stage(2, "towline", "cask"),
		Yard.make_stage(3, "kite", "drum"), Yard.make_stage(4, "wren", "drum")]
	check("fleet.add", world.add(d), true)
	world.command("launch")
	world.advance(1000.27)
	check("fleet.orbit", world.active().state.phase, "orbit")
	world.command("pitch", 90.0)
	world.command("throttle", 1.0)
	world.advance(600.0)
	var craft: Vehicle = world.active()
	check("fleet.escaped", craft.state.bound, false)
	check("fleet.empty", craft.state.stage_fuel_kg, 0.0)
	check("fleet.cutoff", craft.state.throttle, 0.0)
	var initial: Dictionary = craft.state.duplicate(true)
	world.add(Yard.default_design())
	var start := Time.get_ticks_usec()
	world.advance(DAYS_102)
	print("102 day fleet coast (us) ", Time.get_ticks_usec() - start)
	check("fleet.selection", world.selected, 1)
	check("fleet.clock", world.clock_s, 1600.27 + DAYS_102)
	check("fleet.background", craft.state.tick - initial.tick, int(Vehicle.HZ * DAYS_102))
	check("fleet.credit", craft.state.partial_tick, initial.partial_tick, 1.2e-7)
	check("fleet.unbound", craft.state.bound, false)
	check("fleet.partner", absf(world.loom.state.elapsed_s - world.clock_s) < Vehicle.DT, true)
	check("fleet.archive", Fleet.new().restore(JSON.parse_string(JSON.stringify(world.snapshot(), "", true, true))), true)
	invariants("fleet", initial, craft.state)


func turns() -> void:
	for direction in [1.0, -1.0]:
		var label := "turn.%d" % direction
		var fast := ship(BASE, 0.0, 4999.9 * direction)
		var init := fast.state.duplicate(true)
		var period: float = fast.state.orbital_period_s
		var fraction := ship(BASE, 0.0, 4999.9 * direction)
		fraction.advance(period * 0.25)
		fast.advance(period * 2.25)
		check(label + ".angle", fast.state.angle_rad, fraction.state.angle_rad + direction * TAU * 2.0, 1e-8)
		check(label + ".peak", fast.state.max_altitude_m, init.apoapsis_m, 0.001)
		invariants(label, init, fast.state)
	# Fall back from a near-radial positive-energy orbit that enters air
	# within a few ticks. The initial geometric horizon is not a landing.
	var grazing := ship(Vehicle.RADIUS + Vehicle.ATMOSPHERE_M + 0.001, -6000.0, 0.001)
	var before := grazing.state.duplicate(true)
	check("edge.tick", grazing._vacuum_coast(10000000), 0)
	check("edge.untouched", grazing.state == before, true)
	grazing.advance(Vehicle.DT)
	check("edge.inside", grazing.state.altitude_m < Vehicle.ATMOSPHERE_M, true)
	var out := ship(Vehicle.RADIUS + Vehicle.ATMOSPHERE_M, 8000.0, 0.0)
	check("edge.out", out._vacuum_coast(10000000), 10000000)
	var retro := ship(BASE, 0.0, -6000.0)
	retro.command("retrograde")
	retro.advance(42.0)
	var fuel: float = retro.state.fuel_kg
	retro.command("throttle", 0.5)
	retro.advance(0.5)
	check("engine.after_coast", retro.state.fuel_kg, fuel - 37.5, 1e-8)
	check("engine.opposes_angular_momentum", absf(momentum(retro.state)) < 6000.0 * BASE, true)
