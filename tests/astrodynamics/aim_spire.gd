extends "res://tests/astrodynamics/comparison_spire.gd"
## The control integrates actual equatorial motion with fixed-step RK4.
## Neither the coast's Kepler reference nor its estimate chooses the
## target for the recovery test. Repeat at the player's round 120 km.
const Aim = preload("res://core/astrodynamics/coast_aim.gd")


func independent(initial: Dictionary, speed: float) -> Dictionary:
	var seed := initial.duplicate()
	seed.velocity_mps = F.scale(initial.velocity_mps, 1.0 + speed / F.norm(initial.velocity_mps))
	return _direct(seed, false, 0.5)


func recover(path: Forecast, options: Dictionary, altitude: float, tag: String) -> void:
	var query := {"axis": "forward", "lower_mps": -14.0, "upper_mps": 0.0, "intervals": 2,
		"target_altitude_m": altitude, "altitude_tolerance_m": 0.1, "speed_tolerance_mps": 1e-6}
	var before := options.duplicate(true)
	var initial := path.at(options.start_s)
	var frozen := Comparison.snapshot(path, home)
	var worker := Thread.new()
	var progress := []
	var update := func(trial):
		progress.append(trial.offset_mps)
		trial.clear()
	var run := func(): return Aim.solve(frames, frozen, home, moon, options, query, Callable(), update)
	check(tag + ".worker", worker.start(run), OK)
	var report: Dictionary = worker.wait_to_finish()
	check(tag + ".status", report.status, "solved")
	check(tag + ".discarded_progress", report.trials.all(func(trial): return trial.has("offset_mps")), true)
	check(tag + ".progress", progress, report.trials.map(func(trial): return trial.offset_mps))
	check(tag + ".count", report.evaluations, report.trials.size())
	check(tag + ".forces", report.force_evaluations > 0, true)
	check(tag + ".options", options == before, true)
	check(tag + ".initial", path.at(options.start_s) == initial, true)
	check(tag + ".grid", progress.slice(0, 3), [-14.0, -7.0, 0.0])
	check(tag + ".one", report.solutions.size(), 1)
	if not report.ok:
		print(report.reason)
		return
	var contact: Dictionary = report.trials[2]
	check(tag + ".contact", contact.status, "contact")
	check(tag + ".surface", contact.body_key, moon)
	check(tag + ".censored", not contact.has("residual_m") and not contact.has("altitude_m"), true)
	check(tag + ".contact_time", contact.elapsed_s, 5003.24277, 1e-4)
	var selected: Dictionary = report.selected
	var control := independent(initial, selected.offset_mps)
	var pass_by: Dictionary = report.comparison.first_approach
	check(tag + ".measured", pass_by.kind, "minimum")
	check(tag + ".frame", pass_by.body_key, moon)
	check(tag + ".choice", report.settings.forward_mps, selected.offset_mps)
	check(tag + ".replay", pass_by.altitude_m, selected.altitude_m)
	check(tag + ".signed_miss", selected.residual_m, pass_by.altitude_m - altitude)
	check(tag + ".budget", absf(selected.residual_m) + selected.uncertainty_m <= query.altitude_tolerance_m, true)
	check(tag + ".control", control.altitude_m, altitude, 0.1)
	check(tag + ".integrator", pass_by.altitude_m, control.altitude_m, 0.01)
	check(tag + ".time", pass_by.elapsed_s, control.time_s, 1e-4)
	check(tag + ".no_contact", report.comparison.contact, {})
	check(tag + ".warnings", "model" in report.comparison.warning_codes and "command" in report.comparison.warning_codes, true)
	check(tag + ".density", report.comparison.samples, options.samples)
	if tag == "aim.recover":
		check(tag + ".speed", selected.offset_mps, -10.0, 5e-6)


func _initialize() -> void:
	var book := Workshop.new()
	var line := book.line
	check("aim.rollout", book.rollout(), true)
	check("aim.guide", line.guide(150000.0), true)
	check("aim.advance", line.advance_to(420.0), true)
	check("aim.orbit", line.computer().status, "Orbit established")
	var before := line.snapshot()
	var craft = line.active()
	var route := WindowSolver.solve(craft.state, line.clock_s, "skein", 120000.0)
	check("aim.plan", route.ok, true)
	if route.ok:
		var path := Forecast.new()
		check("aim.prediction", path.build(craft.state, line.clock_s, route.arrival_s + 2000.0, route.nodes), true)
		var options := Comparison.defaults(path)
		_epoch = path.world_s + options.start_s
		var reference := independent(path.at(options.start_s), -10.0)
		check("aim.known", reference.altitude_m, 112416.841, 0.01)
		recover(path, options, reference.altitude_m, "aim.recover")
		recover(path, options, 120000.0, "aim.round")
	check("aim.unchanged", before == line.snapshot(), true)
	finish()
