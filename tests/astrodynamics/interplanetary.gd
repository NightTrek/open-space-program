extends SceneTree
## Planetary transfers must cross the actual moving spheres in order and
## arrive on the requested orbit by flying only ordinary burn nodes.
const WindowSolver = preload("res://core/astrodynamics/window.gd")
const Forecast = WindowSolver.Forecast
const System = WindowSolver.System
const Queue = preload("res://core/maneuvers/queue.gd")
const F = System.F
var count := 0
var failed := 0


func check(id: String, actual: Variant, expected: Variant, tolerance := 0.0) -> void:
	var ok: bool = actual == expected
	if tolerance > 0.0:
		ok = F.number(actual) and absf(actual - expected) <= tolerance
	count += 1
	failed += int(not ok)
	print("CASE ", JSON.stringify({"id": "PLANET." + id, "ok": ok, "actual": actual,
		"expected": expected, "tolerance": tolerance}))


func orbit(id: String, height: float, phase: float, tilt: float) -> Dictionary:
	var env := System.environment(id)
	var r: float = env.radius_m + height
	var speed := sqrt(env.mu / r)
	var equator := [0.0, 1.0, 0.0]
	var tangent := [-sin(tilt), 0.0, -cos(tilt)]
	return {"position_m": F.scale(F.add(F.scale(equator, cos(phase)), tangent, sin(phase)), r),
		"velocity_mps": F.scale(F.add(F.scale(equator, -sin(phase)), tangent, cos(phase)), speed),
		"environment": env, "tick": 63000, "hz": 120, "elapsed_s": 525.0, "mass_kg": 4500.0}


func voyage(s: Dictionary, epoch: float, h: float, tag: String, wait: float) -> Dictionary:
	var copy := s.duplicate(true)
	var drive := {"available_mps": 3100.0, "exhaust_mps": 4400.0}
	var source := System.primary(s.environment)
	var destination := "orra" if source == "vela" else "vela"
	var result := WindowSolver.solve(s, epoch, destination, h, wait, drive)
	check(tag + ".valid", result.ok, true)
	if not result.ok:
		print(result.reason)
		return {}
	check(tag + ".untouched", s == copy, true)
	check(tag + ".shape", result.nodes.size(), 3)
	check(tag + ".standard", result.nodes.all(func(row): return Queue.Schedule.valid(row, 120)), true)
	check(tag + ".wait", result.nodes[0].epoch_s >= s.elapsed_s + wait, true)
	check(tag + ".cost", result.required_mps < drive.available_mps and result.required_mps > 1000.0, true)
	check(tag + ".fuel", result.fuel_kg, s.mass_kg * (1.0 - exp(-result.required_mps / drive.exhaust_mps)), 1e-8)
	check(tag + ".residual", result.distance_m, 0.0, 0.1)
	var path := Forecast.new()
	check(tag + ".forecast", path.build(s, epoch, result.arrival_s - s.elapsed_s + 6000, result.nodes), true)
	check(tag + ".transfer", path.burns.size(), 3)
	check(tag + ".frames", path.burns.map(func(item): return item.primary), [source, "star", destination])
	check(tag + ".events", path.events.filter(func(row): return row.kind in ["ESCAPE", "ENCOUNTER"]).map(
		func(item): return item.destination), ["star", destination])
	var half_period := PI * sqrt(((2.0e10 + 2.5e10) * 0.5) ** 3 / 1.6e18)
	check(tag + ".duration", result.encounter_s - result.escape_s, half_period, 150000.0)
	check(tag + ".arrive", path.at(path.end_s).altitude_m, h, 0.3)
	check(tag + ".circular", path.legs.back().coast.eccentricity, 0.0, 1e-7)
	check(tag + ".budget", path.total_delta_mps, result.required_mps, 1e-6)
	var state := path.at(path.end_s)
	state.environment = System.environment(destination)
	state.elapsed_s = s.elapsed_s + path.end_s
	state.mass_kg = s.mass_kg - result.fuel_kg
	return state


func _initialize() -> void:
	var start := orbit("vela", 150000.0, 0.0, 0.0)
	var park := voyage(start, 525.0, 120000.0, "depart", 0.0)
	if park:
		voyage(park, park.epoch_s, 150000.0, "repatriate", 0.0)
	voyage(orbit("orra", 160000.0, 1.22, 0.0), 24253380.0, 130000.0, "inbound", 60000.0)
	var tilted := orbit("vela", 220000.0, 0.55, 0.02)
	tilted.velocity_mps = F.scale(tilted.velocity_mps, 1.00025)
	voyage(tilted, 1254670.25, 80000.0, "inclined", 90000.0)
	print("DONE ", count)
	quit(1 if failed else 0)
