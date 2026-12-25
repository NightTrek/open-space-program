extends SceneTree
## An accepted orbital proposal is still just two editable local burn
## commands. Replay those commands independently through the forecast.
const WindowSolver = preload("res://core/astrodynamics/window.gd")
const Forecast = preload("res://core/astrodynamics/forecast.gd")
const System = preload("res://core/astrodynamics/system.gd")
const Queue = preload("res://core/maneuvers/queue.gd")
const F = preload("res://core/rigid/frame.gd")
const MU := 2.4e13
var count := 0
var failed := 0


func check(id: String, actual: Variant, expected: Variant, tolerance := 0.0) -> void:
	var ok: bool = actual == expected
	if tolerance > 0.0:
		ok = F.number(actual) and absf(actual - expected) <= tolerance
	count += 1
	failed += int(not ok)
	print("CASE ", JSON.stringify({"id": "WINDOW." + id, "ok": ok, "actual": actual,
		"expected": expected, "tolerance": tolerance}))


func orbit(phase: float, tilt: float) -> Dictionary:
	var r := 1750000.0
	var speed := sqrt(MU / r)
	var equator := [0.0, 1.0, 0.0]
	var tangent := [-sin(tilt), 0.0, -cos(tilt)]
	return {"position_m": F.scale(F.add(F.scale(equator, cos(phase)), tangent, sin(phase)), r),
		"velocity_mps": F.scale(F.add(F.scale(equator, -sin(phase)), tangent, cos(phase)), speed),
		"environment": System.environment("vela"), "tick": 63000, "hz": 120, "elapsed_s": 525.0, "mass_kg": 2950.0}


func voyage(s: Dictionary, epoch: float, h: float, tag: String, wait: float) -> void:
	var snapshot := s.duplicate(true)
	var drive := {"available_mps": 2300.0, "exhaust_mps": 3200.0}
	var result := WindowSolver.solve(s, epoch, "skein", h, wait, drive)
	check(tag + ".valid", result.ok, true)
	if not result.ok:
		print(result.reason)
		return
	check(tag + ".untouched", s == snapshot, true)
	check(tag + ".shape", result.nodes.size(), 2)
	check(tag + ".standard", result.nodes.all(func(row): return Queue.Schedule.valid(row, 120)), true)
	check(tag + ".wait", result.nodes[0].epoch_s >= s.elapsed_s + wait, true)
	check(tag + ".fuel", result.fuel_kg, s.mass_kg * (1.0 - exp(-result.required_mps / drive.exhaust_mps)), 1e-8)
	check(tag + ".plan", result.finite, false)
	check(tag + ".residual", result.distance_m, 0.0, 0.02)
	check(tag + ".capture", result.approach_mps > sqrt(1.35e11 / (h + 3e5)), true)
	var path := Forecast.new()
	check(tag + ".forecast", path.build(s, epoch, result.nodes[1].epoch_s - s.elapsed_s + 6000, result.nodes), true)
	check(tag + ".transfer", path.burns.size(), 2)
	check(tag + ".frame", path.legs.back().primary, "skein")
	check(tag + ".arrive", path.at(path.end_s).altitude_m, h, 0.05)
	check(tag + ".circular", path.legs.back().coast.eccentricity, 0.0, 1e-7)
	check(tag + ".budget", path.total_delta_mps, result.required_mps, 1e-7)


func _initialize() -> void:
	voyage(orbit(0.0, 0.0), 525.0, 120000.0, "reference", 0.0)
	voyage(orbit(1.32, 0.02), 62012.5, 80000.0, "tilt", 3500.0)
	voyage(orbit(-1.11, 0.0), 812.5, 30000.0, "low", 100.0)
	var s := orbit(2.0, 0.0)
	s.velocity_mps = F.scale(s.velocity_mps, 1.0015)
	voyage(s, 550.1, 150000.0, "ellipse", 400.0)
	check("bad.destination", WindowSolver.solve(s, 10.0, "missing", 30000.0).ok, false)
	check("bad.surface", WindowSolver.solve(s, 10.0, "skein", -30000.0).ok, false)
	check("bad.altitude", WindowSolver.solve(s, 10.0, "skein", 1.0e7).ok, false)
	check("bad.epoch", WindowSolver.solve(s, INF, "skein", 30000.0).ok, false)
	s.phase = "secured"
	check("bad.secured", WindowSolver.solve(s, 50.0, "skein", 30000.0).ok, false)
	print("DONE ", count)
	quit(1 if failed else 0)
