extends SceneTree

const Vehicle = preload("res://core/flight/vehicle.gd")
const MU := 2.4e13
const R := 1600000.0
const STAGES := [
	{"dry_kg": 3000, "fuel_kg": 20000, "thrust_n": 480000, "exhaust_mps": 3200, "area_m2": 8},
	{"dry_kg": 800, "fuel_kg": 5700, "thrust_n": 105000, "exhaust_mps": 3500, "area_m2": 4},
	{"dry_kg": 300, "fuel_kg": 1800, "thrust_n": 39000, "exhaust_mps": 3650, "area_m2": 2},
]
var count := 0
var failures := 0


func _initialize() -> void:
	manual()
	atmosphere()
	validation()
	staging()
	recovery()
	fly(false, 150000.0)
	fly(true, 200000.0)
	print("DONE ", count)
	quit(1 if failures else 0)


func check(id: String, actual: Variant, expected: Variant, tolerance := 0.0) -> void:
	var ok: bool = absf(actual - expected) <= tolerance if tolerance > 0 else actual == expected
	if not ok:
		failures += 1
	count += 1
	print("CASE ", JSON.stringify({"id": "SIM.flight." + id, "ok": ok, "expected": expected,
		"actual": actual, "tolerance": tolerance}))


func design(heavy := false) -> Dictionary:
	return {
		"stages": STAGES.slice(0, 3 if heavy else 2).duplicate(true),
		"payload_kg": 1200 if heavy else 900, "parachute_area_m2": 400
	}


func manual() -> void:
	var ship := Vehicle.new()
	var parts := design()
	check("configure", ship.configure(parts), true)
	parts.stages[0].thrust_n = 1.0
	check("pad", ship.state.phase, "pad")
	check("initial_mass", ship.state.mass_kg, 30400.0)
	check("initial_fuel", ship.state.fuel_kg, 25700.0)
	check("zero_airspeed", ship.state.airspeed_mps, 0.0)
	check("pitch", ship.command("pitch", 10.0), true)
	check("throttle", ship.command("throttle", 0.75), true)
	ship.advance(1.0)
	check("fuel_flow", ship.state.fuel_kg, 25700.0 - 112.5, 1e-8)
	check("dry_and_remaining", ship.state.mass_kg, 30400.0 - 112.5, 1e-8)
	check("manual_lift", ship.state.vertical_mps > 0, true)
	check("eastward", ship.state.horizontal_mps > 0, true)
	check("drag", ship.state.dynamic_pressure_pa,
		0.5 * ship.state.atmospheric_density * pow(ship.state.speed_mps, 2), 1e-9)
	var fuel: float = ship.state.fuel_kg
	ship.command("coast")
	ship.advance(0.1)
	check("cutoff", ship.state.throttle, 0.0)
	check("coast_fuel", ship.state.fuel_kg, fuel)
	check("bad_input", ship.command("pitch", NAN), false)
	check("malformed", ship.configure({"stages": [{}]}), false)
	check("config_atomic", ship.state.fuel_kg, fuel)
	var precise := Vehicle.new()
	precise.configure(design())
	precise.command("pitch", 10)
	precise.command("throttle", 0.75)
	for i in 144:
		precise.advance(1.0 / 144.0)
	precise.command("coast")
	precise.advance(0.1)
	check("frame_timing", precise.state.altitude_m, ship.state.altitude_m, 1e-12)
	# A day-scale jump explicitly ending on a physics tick must not leave
	# nearly a full tick unadvanced after conversion through seconds.
	precise.configure(design())
	precise.advance(2000005.0 / Vehicle.HZ)
	check("long_tick_boundary", precise.state.tick, 2000005)
	check("long_tick_fraction", precise.state.partial_tick, 0.0, 1e-10)


func atmosphere() -> void:
	check("density_sea", Vehicle.density(0), 1.225)
	check("density_scale", Vehicle.density(7500), 1.225 / exp(1), 1e-12)
	check("density_space", Vehicle.density(80000), 0.0)
	var ship := Vehicle.new()
	var ideal := Vehicle.new()
	var airframe := design()
	ship.configure(airframe)
	airframe.stages[0].area_m2 = 0.0
	ideal.configure(airframe)
	for craft in [ship, ideal]:
		craft.command("throttle", 1.0)
		craft.advance(30)
	check("drag_slows", ship.state.speed_mps < ideal.state.speed_mps, true)
	check("drag_force", ship.state.drag_n, ship.state.dynamic_pressure_pa * 8.0 * 0.4, 1e-8)
	check("mass_flow", ship.state.mass_flow_kg_s, 150.0)
	check("time_remaining", ship.state.burn_remaining_s, 15500.0 / 150.0, 1e-8)
	check("cut_canopy", ship.command("cut"), true)
	check("arm_canopy", ship.command("parachute"), true)
	ship.advance(0.5)
	check("gradual_inflation", ship.state.chute_fraction > 0.0 and ship.state.chute_fraction < 1.0, true)
	ship.command("cut")
	check("released_canopy", ship.state.chute_fraction, 0.0)


func validation() -> void:
	var ship := Vehicle.new()
	ship.configure(design())
	var original := ship.state.duplicate(true)
	var bad := {"stage": -1, "tick": 0.5, "phase": "unknown", "vertical_mps": INF,
		"mass_kg": 0, "design": {}, "parachute": 1, "fuel_kg": 999999, "throttle": NAN}
	for key in bad:
		var mutated := original.duplicate(true)
		mutated[key] = bad[key]
		check("reject." + key, ship.restore(mutated), false)
	var inconsistent := {
		"schema_type": {"schema": 4},
		"tick_overflow": {"tick": 1.0e20},
		"contact_altitude": {"phase": "landed", "altitude_m": 200000, "max_altitude_m": 200000},
		"contact_speed": {"phase": "crashed", "horizontal_mps": 11},
		"invalid_peak": {"phase": "ascent", "altitude_m": 100000},
		"derived_speed": {"phase": "ascent", "vertical_mps": 1e200},
		"derived_angular_momentum": {"phase": "ascent", "horizontal_mps": 1e100},
	}
	for id in inconsistent:
		var mutated := original.merged(inconsistent[id], true)
		check("reject." + id, ship.restore(mutated), false)
	check("invalid_preserves_live", ship.state, original)
	check("nonfinite_advance", ship.command("target", INF), false)
	ship.advance(NAN)
	check("nan_preserves_live", ship.state, original)
	var dry := design()
	dry.stages.clear()
	check("unpowered_allowed", ship.configure(dry), true)
	ship.advance(1000)
	check("zero_lift", ship.state.altitude_m, 0.0)
	check("no_phantom_stage", ship.command("stage"), false)
	check("low_target_allowed", ship.command("target", 30000.0), true)
	check("low_target_value", ship.state.target_altitude_m, 30000.0)


func staging() -> void:
	var ship := Vehicle.new()
	ship.configure(design())
	ship.command("throttle", 1.0)
	ship.advance(5.0)
	var height: float = ship.state.altitude_m
	var velocity: float = ship.state.vertical_mps
	check("release", ship.command("stage"), true)
	check("stage_index", ship.state.stage, 1)
	check("stage_mass", ship.state.mass_kg, 7400.0, 1e-8)
	check("stage_fuel", ship.state.fuel_kg, 5700.0, 1e-8)
	check("stage_spent", ship.state.burned_kg, 750.0, 1e-8)
	check("stage_dropped", ship.state.dropped_kg, 22250.0, 1e-8)
	check("same_altitude", ship.state.altitude_m, height)
	check("same_velocity", ship.state.vertical_mps, velocity)
	var partial := design()
	partial.stages[0].fuel_kg = 0.5
	ship.configure(partial)
	ship.command("throttle", 1.0)
	ship.advance(1.0 / 120.0)
	check("fractional_burn", ship.state.burned_kg, 0.5, 1e-12)
	check("no_negative_tank", ship.state.stage_fuel_kg, 0.0)
	check("cutoff_empty", ship.state.thrust_n, 0.0)
	check("manual_no_auto_stage", ship.state.stage, 0)
	ship.configure(partial)
	ship.command("launch")
	var times := []
	ship.advance(1.0 / 120.0, func(_event: String, at: float): times.append(at))
	check("subtick_stage", times.size(), 1)
	check("subtick_burnout", times[0], 0.5 / 150.0, 1e-12)


func recovery() -> void:
	var ship := Vehicle.new()
	ship.configure(design())
	ship.command("launch")
	ship.advance(20.0)
	check("departed_pad", ship.state.altitude_m > 0.0, true)
	check("abort", ship.command("abort"), true)
	check("emergency_chute", ship.state.parachute, true)
	check("jettison_all", ship.state.mass_kg, 900.0, 1e-8)
	ship.advance(1000)
	check("emergency_safe", ship.state.phase, "landed")
	check("emergency_speed", ship.state.impact_mps > 0.0 and ship.state.impact_mps < 8, true)
	ship.configure(design())
	ship.command("throttle", 1.0)
	ship.advance(10)
	ship.command("coast")
	var crash := []
	ship.advance(100, func(event: String, at: float): crash.append([event, at]))
	check("crash_event", crash[0][0], "Crashed")
	check("crash_interpolated", crash[0][1] < ship.state.elapsed_s, true)
	check("ballistic_impact", ship.state.phase, "crashed")
	check("surface", ship.state.altitude_m, 0.0)
	check("impact_record", ship.state.impact_mps > 10, true)
	var at_impact: float = ship.state.elapsed_s
	ship.advance(10)
	check("pause_at_contact", ship.state.elapsed_s, at_impact)
	check("resume_sandbox", ship.command("throttle", 1.0), true)
	ship.advance(1.0)
	check("relaunch", ship.state.altitude_m > 0, true)


func fly(heavy: bool, target: float) -> void:
	var tag := "three." if heavy else "two."
	var ship := Vehicle.new()
	ship.configure(design(heavy))
	var initial_mass: float = ship.state.mass_kg
	ship.command("target", target)
	ship.command("launch")
	var events := []
	var on_event := func(event: String, at: float): events.append([event, at])
	ship.advance(140.25, on_event)
	check(tag + "event_first", events[0][0], "Separation")
	check(tag + "event_burn", events[0][1], 20000.0 / 150.0, 1e-8)
	check(tag + "booster_released", ship.state.stage, 1)
	check(tag + "max_q", ship.state.peak_pressure_pa > 10000.0, true)
	var snapshot: Dictionary = JSON.parse_string(JSON.stringify(ship.state, "", true, true))
	var restored := Vehicle.new()
	check(tag + "restore", restored.restore(snapshot), true)
	snapshot.mass_kg += 42.0
	check(tag + "corrupt", restored.restore(snapshot), false)
	check(tag + "intact", restored.state.mass_kg, ship.state.mass_kg, 1e-7)
	ship.advance(360, on_event)
	restored.advance(360)
	check(tag + "event_orbit", events[-1][0], "Orbit")
	check(tag + "event_cutoff", events[-1][1] > 140.25 and events[-1][1] < 500.25, true)
	check(tag + "resume_height", restored.state.altitude_m, ship.state.altitude_m, 1e-5)
	check(tag + "resume_fuel", restored.state.fuel_kg, ship.state.fuel_kg, 1e-7)
	check(tag + "orbit", ship.state.phase, "orbit")
	check(tag + "upper", ship.state.stage, 2 if heavy else 1)
	check(tag + "close_apo", ship.state.apoapsis_m, target, 200.0)
	check(tag + "close_peri", ship.state.periapsis_m, target, 200.0)
	check(tag + "circular", ship.state.speed_mps, sqrt(MU / (R + target)), 0.5)
	check(tag + "vacuum", ship.state.dynamic_pressure_pa, 0.0)
	check(tag + "cutoff", ship.state.throttle, 0.0)
	check(tag + "prograde", ship.state.pitch_deg, 90.0, 0.01)
	check(tag + "balance", ship.state.mass_kg + ship.state.dropped_kg + ship.state.burned_kg,
		initial_mass, 1e-6)
	var period := TAU * sqrt(pow(R + target, 3) / MU)
	var before := ship.state.duplicate(true)
	ship.advance(period)
	check(tag + "coast_peri", ship.state.periapsis_m, before.periapsis_m, 0.1)
	check(tag + "coast_apo", ship.state.apoapsis_m, before.apoapsis_m, 0.1)
	check(tag + "revolution", ship.state.angle_rad - before.angle_rad, TAU, 0.001)
	check(tag + "coast_fuel", ship.state.fuel_kg, before.fuel_kg)
	for i in 100:
		restored.advance(period / 100.0)
	check(tag + "partition_height", ship.state.altitude_m, restored.state.altitude_m, 1e-5)
	check(tag + "partition_angle", ship.state.angle_rad, restored.state.angle_rad, 1e-8)
	ship.command("retrograde")
	check(tag + "retro", sin(deg_to_rad(ship.state.pitch_deg)) < -0.999, true)
	ship.command("return")
	ship.advance(4000, on_event)
	var labels := []
	var ordered := true
	var previous_time := 0.0
	for event in events:
		labels.append(event[0])
		ordered = ordered and event[1] >= previous_time
		previous_time = event[1]
	var expected := ["Separation", "Orbit", "Separation", "Deployment", "Landed"]
	if heavy:
		expected.push_front("Separation")
	check(tag + "event_order", labels, expected)
	check(tag + "event_times", ordered, true)
	check(tag + "event_touchdown", events[-1][1], ship.state.elapsed_s, 1.0 / 120.0)
	check(tag + "recovery", ship.state.phase, "landed")
	check(tag + "splashdown", ship.state.altitude_m, 0.0)
	check(tag + "reefed", ship.state.chute_fraction > 0.9, true)
	check(tag + "impact", ship.state.impact_mps > 0.0 and ship.state.impact_mps < 8, true)
	check(tag + "capsule", ship.state.mass_kg, 1200.0 if heavy else 900.0, 1e-7)
	check(tag + "all_mass", ship.state.mass_kg + ship.state.dropped_kg + ship.state.burned_kg,
		initial_mass, 1e-6)
