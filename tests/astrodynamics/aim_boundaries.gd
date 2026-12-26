extends "res://tests/astrodynamics/coast_aim.gd"
## A measured reversal, the closest plotted endpoint and a surface
## encounter remain distinct even if their altitudes agree numerically.


func surfaces() -> void:
	var frames := fixture(stationary(0.0, 100.0, 0.0), 10.0)
	var query := request("outward", -4.0, 4.0, 2, 2.0)
	var result := aim(frames, query)
	check("boundary.branches", result.solutions.size(), 2)
	if result.solutions.size() == 2:
		var u := 20.0 * 12.0 / sqrt(10000.0 - 144.0)
		var lower := minf(result.solutions[0].offset_mps, result.solutions[1].offset_mps)
		var upper := maxf(result.solutions[0].offset_mps, result.solutions[1].offset_mps)
		check("boundary.lower", lower, -u, 3e-8)
		check("boundary.upper", upper, u, 3e-8)
	var contact: Dictionary = result.trials[1]
	check("boundary.truncated", contact.status, "contact")
	check("boundary.body", contact.body_key, frames.key("observer"))
	check("boundary.time", contact.elapsed_s, 4.5, 1e-9)
	check("boundary.sign", not contact.has("residual_m") and not contact.has("altitude_m"), true)
	var hits := aim(frames, request("outward", -1.0, 1.0, 2, 0.0))
	check("boundary.only_contact", hits.status, "unresolved")
	check("boundary.no_matches", not hits.selected and not hits.comparison, true)
	check("boundary.no_miss", hits.trials.all(func(row): return row.status == "contact" and not row.has("residual_m")), true)
	var candidates := request("outward", 0.0, 4.0, 1, 2.0)
	candidates.speed_tolerance_mps = 4.0
	var coarse := aim(frames, candidates)
	check("boundary.width", coarse.status, "unresolved")
	check("boundary.limited", coarse.unresolved_intervals, 1)


func endpoints() -> void:
	var query := request("outward", 0.0, 0.0, 1, 5.0)
	var frames := fixture(stationary(0.0, 100.0, 6.0))
	var late := aim(frames, query, {"duration_s": 5.0})
	check("boundary.end", late.status, "unresolved")
	check("boundary.horizon", late.trials.front().status, "endpoint")
	check("boundary.horizon_time", late.trials.front().elapsed_s, 5.0)
	check("boundary.not_signed", not late.trials.front().has("residual_m"), true)
	var now := aim(fixture(stationary(0.0, 0.0, 6.0)), query)
	check("boundary.start", now.trials.front().status, "endpoint")
	check("boundary.start_time", now.trials.front().elapsed_s, 0.0)
	var fixed := func(_epoch, t): return {"position_m": [10006.0, 20.0 * t, 0.0], "velocity_mps": [0.0, 20.0, 0.0]}
	var constant := aim(fixture(fixed), query)
	check("boundary.no_turn", constant.trials.front().status, "endpoint")
	check("boundary.constant", constant.status, "unresolved")
	var single := aim(frames, query, {"duration_s": 0.0})
	check("boundary.zero", single.status, "unresolved")
	var outside := aim(frames, request("outward", 1.0, 3.0, 2, 100.0))
	check("boundary.no_crossing", outside.status, "outside_bracket")
	check("boundary.sampled", outside.evaluations, 3)


func dated_forward() -> void:
	var moving := func(epoch, t):
		if epoch != CLOCK:
			return {}
		return {"position_m": [10000.0 + 5.0 * t, 100.0, -2.0 * t], "velocity_mps": [5.0, 0.0, -2.0]}
	var frames := fixture(moving)
	var target := frames.key("observer")
	var options := {"start_s": 1.25, "duration_s": 8.0, "frame_key": target, "samples": 19,
		"normal_mps": -2.0, "outward_mps": 1.0, "forward_mps": 0.125, "perturber_keys": [target]}
	# At launch the absolute date cannot resolve even a full second.
	# In the moving target frame p=(-6.25,-75,2.5), v=(-4,17.5,0).
	var t := (75.0 * 17.5 - 25.0) / (16.0 + 17.5 ** 2)
	var altitude := sqrt((6.25 + 4.0 * t) ** 2 + (17.5 * t - 75.0) ** 2 + 2.5 ** 2) - 1.0
	for window in [[-6.0, 1.0], [-2.5, 0.0], [-4.0, -2.5]]:
		var tag := "boundary." + str(window[0])
		var query := request("forward", window[0], window[1], 1, altitude)
		var report := aim(frames, query, options)
		check(tag + ".forward", report.status, "solved")
		if report.ok:
			var first: Dictionary = report.comparison.first_approach
			check(tag + ".offset", report.selected.offset_mps, -2.5, 2e-7)
			check(tag + ".delay", first.elapsed_s, t, 5e-8)
			check(tag + ".time", first.time_s, 1.25 + t, 5e-8)
			check(tag + ".forward_edit", report.comparison.adjustment_mps, [1.0, report.selected.offset_mps, -2.0])
			check(tag + ".axes", report.comparison.frame_key, target)
			check(tag + ".frame", first.point.position_m, first.position_m)
			check(tag + ".native", first.point.forecast.primary_key, frames.root())
			check(tag + ".density", report.comparison.samples, 19)
			check(tag + ".preserved", report.settings.perturber_keys, [target])


func analytic_orbit() -> void:
	var frames := Frames.vela()
	var home := frames.key("vela")
	var env := Frames.System.environment("vela")
	var r: float = env.radius_m + 150000.0
	var speed := 1.1 * sqrt(env.mu / r)
	var a := r / (2.0 - 1.1 ** 2)
	var period := TAU * sqrt(a ** 3 / env.mu)
	var state := {"environment": env, "position_m": [r, 0.0, 0.0], "velocity_mps": [0.0, speed, 0.0]}
	var path := Forecast.new()
	assert(path.build(state, 420.0, period))
	var settings := {"duration_s": period * 1.25, "samples": 2}
	var query := request("forward", 0.0, 0.0, 1, 150000.0)
	var orbit := Aim.solve(frames, path, home, home, settings, query)
	check("boundary.orbit", orbit.status, "solved")
	if orbit.ok:
		check("boundary.period", orbit.selected.elapsed_s, period, 1e-8)
		check("boundary.first_pe", orbit.comparison.first_approach.kind, "minimum")
		check("boundary.analytic", orbit.force_evaluations, 0)
	settings.duration_s = period * 0.75
	var early := Aim.solve(frames, path, home, home, settings, query)
	check("boundary.missing_pe", early.status, "unresolved")
	check("boundary.missing_type", early.trials.front().status, "endpoint")


func _initialize() -> void:
	surfaces()
	endpoints()
	dated_forward()
	analytic_orbit()
	finish()
