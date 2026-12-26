extends "res://tests/astrodynamics/coast_aim.gd"
## Guards for an optional background job. A cancelled, ambiguous or stale
## measurement must never be selectable as a solved coast.


func rejected(report: Dictionary, expected: String) -> bool:
	return not report.ok and report.status == expected and not report.reason.is_empty() \
			and report.cancelled == (expected == "cancelled") and not report.selected \
			and not report.settings and not report.comparison and not report.solutions


func invalid_inputs() -> void:
	var frames := fixture(stationary(0.0, 100.0, 6.0))
	var path := source(frames)
	var home := frames.root()
	var target := frames.key("observer")
	var query := request("outward", -2.0, 2.0, 2, 5.0)
	var invalid := [{"axis": "up"}, {"axis": null}, {"lower_mps": "0"}, {"upper_mps": NAN},
		{"lower_mps": 3.0}, {"upper_mps": INF}, {"lower_mps": -1e308, "upper_mps": 1e308},
		{"target_altitude_m": -1.0}, {"target_altitude_m": NAN}, {"intervals": 0},
		{"intervals": 1.5}, {"intervals": -1}, {"intervals": true}, {"speed_tolerance_mps": 0.0},
		{"speed_tolerance_mps": NAN}, {"altitude_tolerance_m": -0.5}, {"altitude_tolerance_m": INF}]
	for i in invalid.size():
		var result := Aim.solve(frames, path, home, target, BASE, query.merged(invalid[i], true))
		check("guards.aim.query_%d" % i, rejected(result, "invalid_request") and result.evaluations == 0, true)
	for field in query:
		var missing := query.duplicate()
		missing.erase(field)
		var result := Aim.solve(frames, path, home, target, BASE, missing)
		check("guards.aim.missing_" + field, rejected(result, "invalid_request"), true)
	var settings := [{"samples": -1}, {"samples": 1.5}, {"outward_mps": INF}, {"forward_mps": NAN},
		{"duration_s": -0.1}, {"perturber_keys": []}, {"frame_key": {}}, {"start_s": 12.0}]
	for i in settings.size():
		var result := Aim.solve(frames, path, home, target, BASE.merged(settings[i], true), query)
		check("guards.aim.configuration_%d" % i, rejected(result, "invalid_comparison"), true)
	var other := target.merged({"version": 2}, true)
	check("guards.aim.edition", rejected(Aim.solve(frames, path, home, other, BASE, query), "invalid_comparison"), true)
	check("guards.aim.missing_path", rejected(Aim.solve(frames, null, home, target, BASE, query), "invalid_comparison"), true)
	check("guards.aim.missing_frames", rejected(Aim.solve(null, path, home, target, BASE, query), "invalid_comparison"), true)
	var wrong := func(_a, _b): return false
	var bad := Aim.solve(frames, path, home, target, BASE, query, wrong)
	check("guards.aim.cancel_shape", rejected(bad, "invalid_request"), true)
	bad = Aim.solve(frames, path, home, target, BASE, query, Callable(), wrong)
	check("guards.aim.progress_shape", rejected(bad, "invalid_request"), true)


func interruption() -> void:
	var frames := fixture(stationary(0.0, 100.0, 6.0))
	var path := source(frames)
	var home := frames.root()
	var target := frames.key("observer")
	var query := request("outward", -2.0, 2.0, 2, 5.0)
	var before := query.duplicate(true)
	var polls := [0]
	var count_polls := func():
		polls[0] += 1
		return false
	var reference := Aim.solve(frames, path, home, target, BASE, query, count_polls)
	check("guards.aim.reference", reference.ok, true)
	var total: int = polls[0]
	for limit in [1, total >> 1, total - 1]:
		var tag := "guards.aim.stop_" + str(limit)
		polls[0] = 0
		var stop := func():
			polls[0] += 1
			return polls[0] >= limit
		var report := Aim.solve(frames, path, home, target, BASE, query, stop)
		check(tag + ".discard", rejected(report, "cancelled") and not report.trials, true)
		check(tag + ".poll", polls[0], limit)
	var delivered := []
	var on_trial := func(trial):
		delivered.append(trial.offset_mps)
		trial.clear()
	var stop_after_match := func(): return delivered.size() >= 2
	var partial := Aim.solve(frames, path, home, target, BASE, query, stop_after_match, on_trial)
	check("guards.aim.partial", rejected(partial, "cancelled"), true)
	check("guards.aim.stop_after_match", delivered, [-2.0, 0.0])
	check("guards.aim.partial_count", partial.evaluations, 2)
	check("guards.aim.input", query == before, true)
	check("guards.aim.stable", Aim.solve(frames, path, home, target, BASE, query) == reference, true)


func resolution() -> void:
	var query := request("outward", 0.0, 0.0, 1, 5.0)
	var exact := stationary(0.0, 100.0, 6.0)
	for uncertainty in [-1.0, 0.02]:
		var uncertain := aim(fixture(exact, 1.0, 0.0, uncertainty), query)
		var tag := "guards.aim.uncertainty_" + str(uncertainty)
		check(tag + ".denied", rejected(uncertain, "unresolved"), true)
		check(tag + ".missing", uncertain.unresolved, 1)
		check(tag + ".explanation", not uncertain.trials.front().reason.is_empty(), true)
	var speed := request("outward", 0.0, 4.0, 1, 10.0)
	speed.speed_tolerance_mps = 5.0
	var coarse := aim(fixture(exact), speed)
	check("guards.aim.bracket_only", rejected(coarse, "unresolved") and coarse.unresolved_intervals == 1, true)
	# A broken provider changes the body between trial and full replay.
	var z := [6.0]
	var moving := func(_epoch, _t):
		return {"position_m": [10000.0, 100.0, z[0]], "velocity_mps": F.ZERO}
	var frames := fixture(moving)
	var change := func(_trial): z[0] += 1.0
	var stale := Aim.solve(frames, source(frames), frames.root(), frames.key("observer"), BASE, query, Callable(), change)
	check("guards.aim.stale", rejected(stale, "unresolved"), true)
	check("guards.aim.replayed", z[0], 7.0)


func discontinuity() -> void:
	# The gap derivative is (t-2)^2 (t-4) (t-6) - u. For u>0
	# a minimum occurs between 2 and 3 s, above 69 m. Otherwise
	# the first minimum is near 6 s, no higher than its 65.2 m
	# clearance at 6 s. The sign jumps across the goal of 67.5 m.
	var track := func(_epoch, t: float):
		var x := 20.0 + t ** 5 / 5.0 - 3.5 * t ** 4 + (68.0 / 3.0) * t ** 3 - 68.0 * t ** 2 + 96.0 * t
		var dx := (t - 2.0) ** 2 * (t - 4.0) * (t - 6.0)
		return {"position_m": [10000.0 + x, 20.0 * t, 0.0], "velocity_mps": [dx, 20.0, 0.0]}
	var query := request("outward", -0.5, 0.5, 1, 67.5)
	query.speed_tolerance_mps = 0.01
	var report := aim(fixture(track, 1.0, 140.0), query, {"duration_s": 7.0})
	check("guards.aim.opposite", report.trials[0].residual_m < 0 and report.trials[1].residual_m > 0, true)
	check("guards.aim.times", report.trials[0].elapsed_s > 5.0 and report.trials[1].elapsed_s < 3.0, true)
	check("guards.aim.search", report.evaluations > 2, true)
	check("guards.aim.jump", rejected(report, "unresolved"), true)
	check("guards.aim.width", report.unresolved_intervals, 1)


func partial_coverage() -> void:
	# The target ephemeris ends at 7 s. The first trial outlasts it.
	# Another trial has a flyby at 1.25 s and hits a different body at
	# 3.5 s, all within the observed coverage.
	var short := func(_epoch, t):
		if t > 7.0:
			return {}
		return {"position_m": [10000.0, 25.0, 6.0], "velocity_mps": F.ZERO}
	var body := {"parent": "fixture", "mu": 0.0, "near_m": 0.0, "far_m": 2e4,
		"acceleration_mps2": 0.0, "uncertainty_m": 0.0}
	var frames := Frames.create("survey", 1, DATE, {"fixture": {"parent": "", "radius_m": 1.0, "mu": 0.0},
		"observer": body.merged({"radius_m": 1.0, "split_local": short}),
		"later": body.merged({"radius_m": 10.0, "split_local": stationary(0.0, 80.0, 0.0)})})
	var query := request("outward", -4.0, 0.0, 1, 5.0)
	var report := aim(frames, query, {"perturber_keys": [frames.key("observer"), frames.key("later")]})
	check("guards.aim.partial_coverage", report.status, "solved")
	if report.ok:
		check("guards.aim.partial_trial", report.trials.front().status, "unresolved")
		check("guards.aim.partial_offset", report.selected.offset_mps, 0.0)
		check("guards.aim.partial_stamp", report.selected.elapsed_s, 1.25, 1e-8)
		check("guards.aim.partial_body", report.comparison.contact.body_key, frames.key("later"))
		check("guards.aim.partial_later", report.comparison.contact.elapsed_s, 3.5, 1e-8)


func _initialize() -> void:
	invalid_inputs()
	interruption()
	resolution()
	discontinuity()
	partial_coverage()
	finish()
