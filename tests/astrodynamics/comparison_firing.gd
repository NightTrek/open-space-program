extends "res://tests/astrodynamics/powered_pass.gd"
## A finite burn is measured motion through cutoff. A diagnostic coast
## can start at any instant in it, without applying the remaining thrust.
const Comparison = preload("res://core/astrodynamics/coast_comparison.gd")
const Frames = Comparison.Frames
var frames := Frames.vela()
var home := frames.key("vela")


func firing() -> void:
	var path := measured("flight", [0.0, 0.25, 2.0, 3.125, 6.0, 8.0])
	var source := Comparison.snapshot(path, home)
	var settings := Comparison.defaults(source)
	check("coast.no_impulse", Comparison.departure(source).ok, false)
	check("coast.no_shift", settings.start_s, 0.0)
	check("coast.duration", settings.duration_s, 8.0)
	settings.start_s = 2.125
	settings.duration_s = 6.0
	settings.samples = 4
	var witness := path.at(settings.start_s)
	var run := func(): return Comparison.sample(frames, source, home, home, settings)
	var worker := Thread.new()
	check("coast.worker", worker.start(run), OK)
	var fresh := {"position_m": [0.0, 1750000.0, 0.0], "velocity_mps": [0.0, 0.0, -3700.0],
		"environment": System.environment("vela")}
	check("coast.refresh", path.build(fresh, CLOCK + 10.0, 40.0), true)
	var result: Dictionary = worker.wait_to_finish()
	check("coast.status", result.status, "ok")
	if not result.ok:
		print(result.reason)
		return
	check("coast.measured", result.starts_in_firing, true)
	check("coast.warning", "firing" in result.warning_codes, true)
	check("coast.truncated", "coverage" in result.warning_codes, true)
	check("coast.start", result.points.front().position_m, witness.position_m)
	check("coast.velocity", result.points.front().velocity_mps, witness.velocity_mps)
	check("coast.repeated", result == run.call(), true)
	check("coast.rebuilt", path.at(0.0).position_m != result.points.front().position_m, true)
	var model := Forecast.Patch.arc(witness.position_m, witness.velocity_mps, "vela", CLOCK + settings.start_s)
	var end: Dictionary = result.points.back()
	var boundary: Array = result.points.filter(func(p): return p.boundary == "cutoff")
	check("coast.cutoff", boundary.size(), 1)
	check("coast.at_cutoff", boundary.front().time_s, 8.0)
	check("coast.measured_end", boundary.front().forecast.position_m, source.at(8.0).position_m)
	check("coast.after_cutoff", end.forecast, {})
	check("coast.unpowered", end.position_m, model.at(settings.duration_s).position_m)
	check("coast.kinetic", end.velocity_mps, model.at(settings.duration_s).velocity_mps)
	check("coast.perturbation", end.separation_m, 0.0)
	check("coast.distinct", boundary.front().forecast_separation_m > 100.0, true)
	settings.start_s = 8.0
	settings.duration_s = 0.5
	var after: Dictionary = run.call()
	check("coast.after", after.starts_in_firing, false)
	check("coast.no_extra", "firing" in after.warning_codes, false)
	check("coast.cutoff_seed", after.points.front().position_m, source.at(8.0).position_m)
	check("coast.cutoff_speed", after.points.front().velocity_mps, source.at(8.0).velocity_mps)


func _initialize() -> void:
	firing()
	print("DONE ", count)
	quit(1 if failed else 0)
