extends SceneTree
## A return starts on the actual local orbit and crosses a moving sphere
## before circularizing. Check both edited command vectors independently.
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
	print("CASE ", JSON.stringify({"id": "HOME." + id, "ok": ok, "actual": actual,
		"expected": expected, "tolerance": tolerance}))


func orbit(r: float, phase: float, tilt: float) -> Dictionary:
	var speed := sqrt(1.35e11 / r)
	var equator := [0.0, 1.0, 0.0]
	var tangent := [-sin(tilt), 0.0, -cos(tilt)]
	return {"position_m": F.scale(F.add(F.scale(equator, cos(phase)), tangent, sin(phase)), r),
		"velocity_mps": F.scale(F.add(F.scale(equator, -sin(phase)), tangent, cos(phase)), speed),
		"environment": System.environment("skein"), "tick": 1500630, "hz": 120, "elapsed_s": 12505.255,
		"partial_tick": 0.6, "mass_kg": 4230.0}


func voyage(s: Dictionary, epoch: float, h: float, tag: String, wait: float) -> void:
	var copy := s.duplicate(true)
	var drive := {"available_mps": 2240.0, "exhaust_mps": 3300.0}
	var result := WindowSolver.solve(s, epoch, "vela", h, wait, drive)
	check(tag + ".valid", result.ok, true)
	if not result.ok:
		print(result.reason)
		return
	check(tag + ".untouched", s == copy, true)
	check(tag + ".shape", result.nodes.size(), 2)
	check(tag + ".standard", result.nodes.all(func(row): return Queue.Schedule.valid(row, 120)), true)
	check(tag + ".wait", result.nodes[0].epoch_s >= s.tick / float(s.hz) + wait, true)
	check(tag + ".fuel", result.fuel_kg, s.mass_kg * (1.0 - exp(-result.required_mps / drive.exhaust_mps)), 1e-8)
	check(tag + ".residual", result.distance_m, 0.0, 0.02)
	check(tag + ".approach", result.approach_mps > sqrt(2.4e13 / (h + 1.6e6)), true)
	var path := Forecast.new()
	check(tag + ".forecast", path.build(s, epoch, result.arrival_s - s.tick / float(s.hz) + 6000, result.nodes), true)
	check(tag + ".transfer", path.burns.size(), 2)
	check(tag + ".boundary", path.events.filter(func(event): return event.kind == "ESCAPE").size(), 1)
	check(tag + ".frame", path.legs.back().primary, "vela")
	check(tag + ".arrive", path.at(path.end_s).altitude_m, h, 0.05)
	check(tag + ".circular", path.legs.back().coast.eccentricity, 0.0, 1e-7)
	check(tag + ".budget", path.total_delta_mps, result.required_mps, 1e-7)


func _initialize() -> void:
	voyage(orbit(420000.0, 0.0, 0.0), 12505.255, 120000.0, "reference", 0.0)
	voyage(orbit(375000.0, 2.03, 0.02), 62012.5, 80000.0, "tilt", 3500.0)
	voyage(orbit(330000.0, -1.11, 0.0), 88532.067, 130000.0, "low", 100.0)
	var s := orbit(450000.0, 2.0, 0.0)
	s.velocity_mps = F.scale(s.velocity_mps, 1.0015)
	voyage(s, 550.1, 150000.0, "ellipse", 400.0)
	check("bad.destination", WindowSolver.solve(s, 10.0, "skein", 30000.0).ok, false)
	check("bad.surface", WindowSolver.solve(s, 10.0, "vela", -30000.0).ok, false)
	check("bad.source", WindowSolver.solve(s, 10.0, "orra", 30000.0).ok, false)
	print("DONE ", count)
	quit(1 if failed else 0)
