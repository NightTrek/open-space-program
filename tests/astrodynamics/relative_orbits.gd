extends SceneTree
## Relative velocities and closest approach are measured at the same epoch.
const Forecast = preload("res://core/astrodynamics/forecast.gd")
const Relative = preload("res://core/astrodynamics/relative.gd")
const F = Forecast.F
const MU := 2.4e13
var count := 0
var failed := 0


func check(id: String, actual: Variant, expected: Variant, tolerance := 0.0) -> void:
	var ok: bool = actual == expected
	if tolerance > 0.0:
		ok = F.number(actual) and absf(actual - expected) <= tolerance
	count += 1
	failed += int(not ok)
	print("CASE ", JSON.stringify({"id": "RELATIVE." + id, "ok": ok, "actual": actual,
		"expected": expected, "tolerance": tolerance}))


func orbit(r: float, phase: float, duration: float, epoch: float) -> Forecast:
	var v := sqrt(MU / r)
	var data := {"position_m": [0.0, r * cos(phase), -r * sin(phase)],
		"velocity_mps": [0.0, -v * sin(phase), -v * cos(phase)], "environment": {}}
	var path := Forecast.new()
	path.build(data, epoch, duration)
	return path


func _initialize() -> void:
	var start := 1230.75
	var target_time := 817.12345
	var r := 1800000.0
	var b := 2100000.0
	var rate := sqrt(MU / r) / r
	var slow := sqrt(MU / b) / b
	var phase := target_time * (rate - slow)
	var source := orbit(r, 0.0, 1300.0, start)
	var peer := orbit(b, phase - slow * 0.003, 1500.0, start - 0.003)
	var now := Relative.read(source, peer, 0.0)
	check("range", now.distance_m, sqrt(r * r + b * b - 2.0 * r * b * cos(phase)), 1e-6)
	check("closure", now.closure_mps, (rate - slow) * r * b * sin(phase) / now.distance_m, 1e-9)
	check("moving_away", Relative.read(source, peer, 1200.0).closure_mps < 0.0, true)
	var closest := Relative.closest(source, peer, source.paths(25))
	check("time", closest.time_s, target_time, 1e-6)
	check("epoch", closest.epoch_s, start + target_time, 1e-6)
	check("distance", closest.distance_m, b - r, 1e-6)
	check("speed", closest.speed_mps, sqrt(MU / r) - sqrt(MU / b), 1e-7)
	check("closure_zero", closest.closure_mps, 0.0, 1e-6)
	check("interior", closest.interior, true)
	var moon := Relative.read(source, "skein", 501.9)
	var t := 501.9
	var z := 1.5 + Forecast.System.rate("skein") * (start + t) - rate * t
	check("moon.position", moon.distance_m, sqrt(r ** 2 + 6.8e6 ** 2 - 2 * r * 6.8e6 * cos(z)), 1e-6)
	check("moon.frame", moon.primary, "vela")
	check("unknown", Relative.read(source, "unknown", t), {})
	check("outside", Relative.read(source, "skein", 1400.0), {})
	var short := orbit(r, 0.0, 300.0, start)
	var boundary := Relative.closest(short, peer, short.paths(20))
	check("end.time", boundary.time_s, 300.0, 1e-8)
	check("end.interior", boundary.interior, false)
	# Co-orbital craft have constant separation. Cancellation noise
	# in a displaced plotting frame must never produce a spurious pass.
	var locked := orbit(r, 0.125, 1300.0, start)
	var expected := 2.0 * r * sin(0.125 * 0.5)
	var primary := Relative.closest(source, "vela", source.paths(90))
	check("primary.flat", primary.time_s, 0.0, 1e-8)
	check("primary.marker", primary.interior, false)
	var same := Relative.closest(source, locked, source.paths(90, "star"))
	check("locked.flat", same.time_s, 0.0, 1e-8)
	check("locked.distance", same.distance_m, expected, 1e-7)
	check("locked.marker", same.interior, false)
	var late := orbit(b, -0.02, 220.0, start + 0.003)
	var overlap := Relative.closest(source, late, source.paths(25))
	check("overlap.first", overlap.time_s, 0.003, 1e-7)
	var early := orbit(b, 0.55, 39.125, start)
	var by_end := Relative.closest(source, early, source.paths(25))
	check("overlap.last", by_end.time_s, 39.125, 1e-7)
	print("DONE ", count)
	quit(1 if failed else 0)
