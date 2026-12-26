extends "res://tests/astrodynamics/coast_aim.gd"
## Moving the same bounded oscillation farther away can make an
## integration step span several turns. A distant origin can also erase
## an entire small velocity offset before forming the relative vector.


func shifted(reverse: bool) -> Frames.Context:
	var track := func(epoch: float, t: float):
		var state := double_pass(epoch, t)
		var s := sin(PI * t / 4.0)
		var c := cos(PI * t / 4.0)
		state.position_m[0] += 900.0
		if reverse:
			state.position_m[0] -= 0.5 * s ** 3
			state.velocity_mps[0] -= 3.0 * PI / 8.0 * s * s * c
		return state
	return fixture(track, 1.0, 4.0)


func hidden() -> void:
	var settings := BASE.merged({"duration_s": 8.0}, true)
	for reverse in [false, true]:
		var tag := "precision.deeper_first" if reverse else "precision.earlier"
		var frames := shifted(reverse)
		var chart := Chart.sample(frames, source(frames), frames.root(), frames.key("observer"), settings)
		check(tag + ".status", chart.status, "ok")
		check(tag + ".single_step", chart.steps, 1)
		check(tag + ".first", chart.first_approach.elapsed_s, 2.0, 1e-8)
		check(tag + ".height", chart.first_approach.altitude_m, 905.75 if reverse else 906.25, 1e-8)
		check(tag + ".closest", chart.closest.elapsed_s, 2.0 if reverse else 6.0, 1e-8)
		check(tag + ".range", chart.closest.altitude_m, 905.75, 1e-8)
		check(tag + ".epoch", chart.first_approach.epoch_s, CLOCK)
		check(tag + ".motion", chart.first_approach.point.relative_speed_mps, 0.0, 1e-8)
		var query := request("outward", 0.0, 0.0, 1, 905.75)
		var report := aim(frames, query, settings)
		check(tag + ".accepted", report.ok, reverse)
		check(tag + ".earliest", report.trials.front().elapsed_s, 2.0, 1e-8)


func distant_pass() -> void:
	var d := 2.0 ** 55
	var distant_body := func(_epoch, _t):
		return {"position_m": [d + 8.0, 100.0, 6.0], "velocity_mps": F.ZERO}
	var path := Declared.new()
	var state := {"position_m": [d, 0.0, 0.0], "velocity_mps": [0.0, 20.0, 0.0],
		"environment": {"mu": 0.0, "radius_m": 1.0, "surface": false, "density_kg_m3": 0.0, "pressure_pa": 0.0}}
	assert(path.build(state, CLOCK, 10.0))
	path.primary = "fixture"
	path.legs.front().primary = path.primary
	# At u=1, p=(-8,-100,-6) and v=(1,20,0) in the target frame.
	# Adding u*t to d first loses the separation along x.
	var t := 2008.0 / 401.0
	var distance := sqrt(36.0 + 60.0 * 60.0 / 401.0)
	for radius in [1.0, 6.2]:
		var tag := "precision.remote_" + str(radius)
		var frames := Frames.create("survey", 1, DATE, {"fixture": {"parent": "", "radius_m": 1.0, "mu": 0.0},
			"observer": {"parent": "fixture", "mu": 0.0, "radius_m": radius, "split_local": distant_body,
				"near_m": 0.0, "far_m": 2.0 * d, "acceleration_mps2": 0.0, "uncertainty_m": 0.0}})
		path.issued = frames.root()
		var target := frames.key("observer")
		var settings := BASE.merged({"outward_mps": 1.0, "frame_key": target, "samples": 11}, true)
		var chart := Chart.sample(frames, path, path.issued, target, settings)
		check(tag + ".status", chart.status, "ok")
		check(tag + ".distance", chart.closest.distance_m, distance, 1e-9)
		check(tag + ".stamp", chart.closest.elapsed_s, t, 1e-9)
		check(tag + ".separation", chart.closest.position_m[0], t - 8.0, 1e-9)
		check(tag + ".frame", chart.closest.point.position_m[0], t - 8.0, 1e-9)
		check(tag + ".nominal", chart.closest.point.two_body.relative_position_m[0], t - 8.0, 1e-9)
		var query := request("outward", 1.0, 1.0, 1, 5.0)
		var result := Aim.solve(frames, path, path.issued, target, settings, query)
		check(tag + ".false_match", result.ok, false)
		check(tag + ".uncertainty", result.status, "unresolved")


func repeated() -> void:
	# Observations at 0, 4 and 8 seconds all look like the same maximum.
	var oscillating := func(epoch: float, t: float):
		if epoch != CLOCK:
			return {}
		return {"position_m": [10908.0 + cos(PI * t), 20.0 * t, 0.0],
			"velocity_mps": [-PI * sin(PI * t), 20.0, 0.0]}
	var frames := fixture(oscillating, 1.0, 10.0)
	var query := request("outward", 0.0, 0.0, 1, 906.0)
	var first := aim(frames, query, {"duration_s": 8.0})
	check("precision.repeated", first.status, "solved")
	if first.ok:
		check("precision.repeated_time", first.selected.elapsed_s, 1.0, 1e-8)
		check("precision.repeated_steps", first.comparison.steps, 1)
	var delayed := aim(frames, query, {"start_s": 1.125, "duration_s": 6.5})
	check("precision.delayed", delayed.status, "solved")
	if delayed.ok:
		check("precision.delay", delayed.selected.elapsed_s, 1.875, 1e-8)
		check("precision.relative", delayed.selected.time_s, 3.0, 1e-8)
		check("precision.split", delayed.comparison.first_approach.epoch_s, CLOCK)


func interrupted() -> void:
	var observations := []
	var track := func(epoch: float, t: float):
		observations.append(t)
		var state := double_pass(epoch, t)
		state.position_m[0] += 900.0
		return state
	var frames := fixture(track, 1.0, 4.0)
	var settings := BASE.merged({"duration_s": 8.0}, true)
	var query := request("outward", 0.0, 0.0, 1, 906.25)
	var stopped := [0]
	var stop := func():
		# This epoch is an interior event probe between RK stages.
		if 2.0 in observations:
			stopped[0] += 1
			return true
		return false
	var report := Aim.solve(frames, source(frames), frames.root(), frames.key("observer"), settings, query, stop)
	check("precision.cancel", report.status, "cancelled")
	check("precision.discarded", not report.solutions and not report.selected and not report.trials, true)
	check("precision.evaluations", report.evaluations, 0)
	check("precision.final_stamp", observations.back(), 2.0)
	check("precision.acknowledge", stopped[0], 1)
	var invalid := Restricted.compare(frames, frames.root(), [], CLOCK,
		{"position_m": [10000.0, 0.0, 0.0], "velocity_mps": [0.0, 20.0, 0.0]},
		[0.0, 8.0], 1e-8, 1e-9, 1e-10, Callable(), 0.0, frames.key("observer"))
	check("precision.missing_body", invalid.status, "invalid")


func multiple_contacts() -> void:
	# Two surface entries occur in the first accepted half step. Its
	# midpoint is clear and its end is inside. Bisection over the whole
	# step would skip the earlier contact and display a subsurface turn.
	var track := func(_epoch, t: float):
		var x := 10908.0 + cos(PI * t) - 0.25 * t
		return {"position_m": [x, 20.0 * t, 0.0], "velocity_mps": [-PI * sin(PI * t) - 0.25, 20.0, 0.0]}
	var frames := fixture(track, 908.25, 10.0)
	var settings := BASE.merged({"duration_s": 8.0}, true)
	var chart := Chart.sample(frames, source(frames), frames.root(), frames.key("observer"), settings)
	# The first crossing is unique on [0, 0.5], where the clearance
	# decreases strictly from 0.75 m to -0.375 m.
	var lo := 0.0
	var hi := 0.5
	while hi - lo > 1e-14:
		var t := 0.5 * (lo + hi)
		if cos(PI * t) - 0.25 * t > 0.25:
			lo = t
		else:
			hi = t
	check("precision.first_hit", chart.status, "collision")
	check("precision.hit_time", chart.contact.elapsed_s, hi, 1e-9)
	check("precision.hit_terminal", chart.points.back().elapsed_s, hi, 1e-9)
	check("precision.no_subsurface_turn", chart.first_approach.is_empty(), true)
	check("precision.crop", chart.points.all(func(row): return row.elapsed_s <= hi + 1e-9), true)
	var query := request("outward", 0.0, 0.0, 1, 1.0)
	var report := aim(frames, query, settings)
	check("precision.hit_rejected", report.status, "unresolved")
	check("precision.censored", report.trials.front().status, "contact")
	check("precision.time", report.trials.front().elapsed_s, hi, 1e-9)
	check("precision.no_signed_miss", not report.trials.front().has("residual_m"), true)


func _initialize() -> void:
	hidden()
	distant_pass()
	repeated()
	interrupted()
	multiple_contacts()
	finish()
